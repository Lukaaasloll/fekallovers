-- memory.lua — Memory Match solver (internal, GUI-driven)
-- Board (from in-game dump): MemoryMatchFrame > GuiGrid > MemoryMatchGuiSlot,
-- each slot has ObjCard [ImageButton] and ObjContent > ObjImage [ImageLabel].
-- Flipping doesn't fire a ReplicatedStorage.Events remote, so we drive the tiles'
-- own click handlers via getconnections(). Two modes:
--   1) read-all: if every face image is already readable face-down, pair + click.
--   2) flip-and-remember: flip, read, match pairs — works even if faces are hidden.
return function(req)
local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local M = {}

local function visible(gui)
    local n = gui
    while n and n ~= plr.PlayerGui do
        if n:IsA("GuiObject") and n.Visible == false then return false end
        if n:IsA("ScreenGui") and n.Enabled == false then return false end
        n = n.Parent
    end
    return true
end

local function findBoard()
    for _, d in ipairs(plr.PlayerGui:GetDescendants()) do
        if d.Name == "MemoryMatchFrame" and visible(d) then return d end
    end
end

local function tiles(board)
    local t = {}
    for _, d in ipairs(board:GetDescendants()) do
        if d.Name == "MemoryMatchGuiSlot" then t[#t + 1] = d end
    end
    return t
end

-- each slot holds a template set and the live tile ("GuiTile"): GuiTile > ObjContent > ObjImage
-- is the face (readable even while face-down), GuiTile > ObjButton takes the click (Activated)
local function liveTile(slot) return slot:FindFirstChild("GuiTile", true) or slot end
local function faceImage(slot)
    local t = liveTile(slot)
    local content = t:FindFirstChild("ObjContent")
    local img = (content and content:FindFirstChild("ObjImage")) or t:FindFirstChild("ObjImage", true)
    return img and img.Image or nil
end

local function clickSlot(slot)
    local t = liveTile(slot)
    if not getconnections then return end
    for _, bname in ipairs({ "ObjButton", "ObjCard" }) do
        local btn = t:FindFirstChild(bname, true)
        if btn then
            for _, name in ipairs({ "Activated", "MouseButton1Click", "MouseButton1Down" }) do
                local ok, sig = pcall(function() return btn[name] end)
                if ok and sig then
                    local ok2, conns = pcall(getconnections, sig)
                    if ok2 and conns and #conns > 0 then
                        for _, c in ipairs(conns) do pcall(function() c:Fire() end) end
                        return
                    end
                end
            end
        end
    end
end

-- try to solve the whole board at once (faces already readable)
local function tryReadAll(ts)
    local faceOf, distinct = {}, {}
    for _, slot in ipairs(ts) do
        local f = faceImage(slot)
        if f and f ~= "" then faceOf[slot] = f; distinct[f] = (distinct[f] or 0) + 1 end
    end
    if not next(distinct) then return false end
    for _, cnt in pairs(distinct) do if cnt ~= 2 then return false end end  -- not a clean pairing
    local groups = {}
    for slot, f in pairs(faceOf) do groups[f] = groups[f] or {}; table.insert(groups[f], slot) end
    for _, g in pairs(groups) do
        clickSlot(g[1]); task.wait(0.3)
        clickSlot(g[2]); task.wait(0.45)
    end
    return true
end

-- flip-and-remember: learn faces as we flip, match pairs as soon as we know them
local function flipRemember(ts)
    local known, matched = {}, {}
    local function firstUnknown(skip)
        for _, s in ipairs(ts) do if not matched[s] and s ~= skip then return s end end
    end
    local pending = #ts
    local guard = 0
    while pending > 0 and guard < #ts * 3 do
        guard += 1
        -- 1) if we already know a full pair, match it
        local did = false
        local seen = {}
        for img, s in pairs(known) do
            if not matched[s] then
                if seen[img] and not matched[seen[img]] then
                    clickSlot(seen[img]); task.wait(0.3)
                    clickSlot(s); task.wait(0.5)
                    matched[seen[img]] = true; matched[s] = true
                    pending -= 2; did = true; break
                end
                seen[img] = s
            end
        end
        if not did then
            -- 2) flip an unknown tile and learn it
            local a = firstUnknown()
            if not a then break end
            clickSlot(a); task.wait(0.35)
            local ia = faceImage(a)
            if ia and ia ~= "" and known[ia] and not matched[known[ia]] and known[ia] ~= a then
                clickSlot(known[ia]); task.wait(0.5)
                matched[a] = true; matched[known[ia]] = true
                pending -= 2
            else
                if ia and ia ~= "" then known[ia] = a end
                -- flip a second unknown to not waste the turn
                local b = firstUnknown(a)
                if b then
                    clickSlot(b); task.wait(0.35)
                    local ib = faceImage(b)
                    if ib and ib ~= "" then
                        if ib == ia then
                            matched[a] = true; matched[b] = true; pending -= 2
                        else
                            known[ib] = b
                        end
                    end
                    task.wait(0.4)  -- let the non-match flip back
                end
            end
        end
    end
end

function M.solve()
    local board = findBoard()
    if not board then return false end
    local ts = tiles(board)
    if #ts == 0 then return false end
    if tryReadAll(ts) then return true end
    flipRemember(ts)
    return true
end

return M
end
