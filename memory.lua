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

-- an old board can stay "visible" but parked off-screen after a game ends: take the one on screen
local function findBoard()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1e5, 1e5)
    local best, bestD
    for _, d in ipairs(plr.PlayerGui:GetDescendants()) do
        if d.Name == "MemoryMatchFrame" and d:IsA("GuiObject") and visible(d) then
            -- the live board sits in the middle of the screen; take the one closest to the centre
            local c = d.AbsolutePosition + d.AbsoluteSize / 2
            local dist = (c - vp / 2).Magnitude
            if dist < vp.Magnitude * 0.3 and (not bestD or dist < bestD) then best, bestD = d, dist end
        end
    end
    return best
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
    local content = t:FindFirstChild("ObjContent", true)
    local img = (content and content:FindFirstChild("ObjImage", true)) or t:FindFirstChild("ObjImage", true)
    return img and img.Image or nil
end

-- click the tile like a player: a real mouse click on the tile's centre (VirtualInputManager)
local GuiService = game:GetService("GuiService")
local function clickSlot(slot)
    -- the slot frame itself (ObjButton is hidden until hover) - real click at its centre
    local btn = slot
    if not btn:IsA("GuiObject") then return end
    local inset = GuiService:GetGuiInset()
    local p = btn.AbsolutePosition + btn.AbsoluteSize / 2 + inset
    local vim = game:GetService("VirtualInputManager")
    pcall(function()
        vim:SendMouseButtonEvent(p.X, p.Y, 0, true, game, 0)
        task.wait(0.05)
        vim:SendMouseButtonEvent(p.X, p.Y, 0, false, game, 0)
    end)
end

-- try to solve the whole board at once (faces already readable)
local function tryReadAll(ts)
    local faceOf, distinct = {}, {}
    for _, slot in ipairs(ts) do
        local f = faceImage(slot)
        if f and f ~= "" then faceOf[slot] = f; distinct[f] = (distinct[f] or 0) + 1 end
    end
    if not next(distinct) then return false end
    local multi, most = 0, 0
    for _, cnt in pairs(distinct) do
        if cnt >= 2 then multi = multi + 1 end
        if cnt > most then most = cnt end
    end
    if multi == 0 then return false end
    -- face-down tiles showing the card back (one image on most tiles) = faces hidden:
    -- never "pair" those, flip-and-remember instead (Extreme hides faces, verified)
    if most > #ts / 2 then return false end
    -- faces are readable face-down: click every same-face pair (a face can appear 2, 4, ... times)
    local groups = {}
    for _, slot in ipairs(ts) do
        local f = faceOf[slot]
        if f then groups[f] = groups[f] or {}; table.insert(groups[f], slot) end
    end
    for _, g in pairs(groups) do
        for i = 1, #g - 1, 2 do
            if not findBoard() then return true end
            clickSlot(g[i]); task.wait(0.35)
            clickSlot(g[i + 1]); task.wait(0.6)
        end
    end
    return true
end

-- flip-and-remember: learn faces as we flip, match pairs as soon as we know them
local function flipRemember(ts)
    local known, matched = {}, {}
    -- the card back = the image most tiles show right now; a face read as the back isn't known yet
    local cnt, back, bestN = {}, nil, 0
    for _, s in ipairs(ts) do local f = faceImage(s); if f then cnt[f] = (cnt[f] or 0) + 1 end end
    for f, n in pairs(cnt) do if n > bestN then back, bestN = f, n end end
    local rawFace = faceImage
    local function faceImage(slot)
        local f = rawFace(slot)
        if f == back then task.wait(0.3); f = rawFace(slot) end
        if f == back then return nil end
        return f
    end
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

function M.isOpen() return findBoard() ~= nil end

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
