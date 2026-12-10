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
-- debug trace (getgenv().PollenixMMDebug = true): every read / click goes to Pollenix_mm_debug.txt
local function dbg(msg)
    if getgenv and getgenv().PollenixMMDebug then
        pcall(appendfile, "Pollenix_mm_debug.txt", os.date("%H:%M:%S ") .. tostring(msg) .. "\n")
    end
end
M.dbg = dbg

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
    dbg(("click %s face=%s chances=%s"):format(slot.Name .. "@" .. tostring(slot.AbsolutePosition), tostring((faceImage(slot) or "nil"):match("%d+$")), tostring(M.chances and M.chances())))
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

-- face-up? the live tile's ObjContent (face) is hidden while the card back shows (verified dump)
local function revealed(slot)
    local t = liveTile(slot)
    local c = t:FindFirstChild("ObjContent", true)
    return c and c.Visible == true
end
-- click a tile and wait until it really turned over (a click during the previous flip animation
-- is ignored by the game: pairs then got out of step and every miss cost a chance - reported)
local function flip(slot)
    if revealed(slot) then return true end
    for _ = 1, 3 do
        clickSlot(slot)
        local t0 = os.clock()
        while os.clock() - t0 < 1.2 do
            if revealed(slot) then task.wait(0.15); return true end
            task.wait(0.05)
        end
    end
    dbg("tile did not turn over")
    return false
end
M.flip = flip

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
            if not (revealed(g[i]) and revealed(g[i + 1])) then     -- already matched pairs stay up
                local before = M.chances and M.chances()
                if flip(g[i]) then flip(g[i + 1]) end
                task.wait(0.5)
                dbg(("pair done, chances %s -> %s"):format(tostring(before), tostring(M.chances and M.chances())))
            end
        end
    end
    return true
end

-- flip-and-remember: learn faces as we flip, match pairs as soon as we know them
local function flipRemember(ts)
    -- card back = the image most tiles show now
    local cnt, back, bestN = {}, nil, 0
    for _, s in ipairs(ts) do local f = faceImage(s); if f then cnt[f] = (cnt[f] or 0) + 1 end end
    for f, n in pairs(cnt) do if n > bestN then back, bestN = f, n end end

    -- read a tile's face by flipping it: whichever image inside the slot changed and isn't the
    -- back is the face (the game may show it on a different label than the face-down one)
    local function snap(slot)
        local m = {}
        for _, x in ipairs(slot:GetDescendants()) do
            if x:IsA("ImageLabel") or x:IsA("ImageButton") then m[x] = x.Image end
        end
        return m
    end
    local function flipRead(slot)
        local before = snap(slot)
        clickSlot(slot)
        for _ = 1, 8 do
            task.wait(0.12)
            for x, img in pairs(before) do
                local now = x.Image
                if now ~= img and now ~= back and now ~= "" then return now end
            end
            local f = faceImage(slot)
            if f and f ~= back then return f end
        end
        return nil
    end

    local known, matched, unreadable = {}, {}, 0
    local function nextUnknown(skip)
        for _, s in ipairs(ts) do
            if not matched[s] and s ~= skip then
                local seen = false
                for _, k in pairs(known) do if k == s then seen = true end end
                if not seen then return s end
            end
        end
    end
    local guard = 0
    while findBoard() and guard < #ts do
        guard += 1
        -- a known pair? take it
        local pairDone = false
        local byFace = {}
        for f, s in pairs(known) do if not matched[s] then byFace[f] = s end end
        -- (known holds one slot per face; pairs are completed below as soon as a 2nd shows up)
        local a = nextUnknown()
        if not a then break end
        local fa = flipRead(a)
        if not fa then
            unreadable += 1
            if unreadable >= 2 then M.gaveUpOn = findBoard(); return end   -- can't read faces: stop, don't burn chances
        end
        if fa and byFace[fa] then
            clickSlot(byFace[fa]); task.wait(0.6)
            matched[a] = true; matched[byFace[fa]] = true; known[fa] = nil
            pairDone = true
        else
            local b = nextUnknown(a)
            if fa then known[fa] = a end
            if b then
                local fb = flipRead(b)
                if fb and fa and fb == fa then
                    matched[a] = true; matched[b] = true; known[fa] = nil
                elseif fb then
                    if known[fb] and known[fb] ~= b then
                        -- b matches an earlier tile: remember, pair it next turn
                        local other = known[fb]
                        task.wait(0.8)
                        clickSlot(b); task.wait(0.35); clickSlot(other); task.wait(0.6)
                        matched[b] = true; matched[other] = true; known[fb] = nil
                    else
                        known[fb] = b
                    end
                end
                task.wait(0.8)   -- let a miss flip back
            end
        end
    end
end

local function chances(board)
    for _, d in ipairs((board or findBoard() or plr.PlayerGui):GetDescendants()) do
        if d.Name == "CountLabel" and d:IsA("TextLabel") then return tonumber(d.Text) end
    end
end
M.chances = chances
function M.isOpen() return findBoard() ~= nil end

function M.solve()
    local board = findBoard()
    if not board then return false end
    if board == M.gaveUpOn or board == M.doneOn then return false end
    local ts = tiles(board)
    if #ts == 0 then return false end
    do
        local fs = {}
        for i, sl in ipairs(ts) do fs[#fs + 1] = i .. "=" .. tostring((faceImage(sl) or "nil"):match("%d+$")) end
        dbg(("board %d tiles, chances %s, faces: %s"):format(#ts, tostring(chances(board)), table.concat(fs, " ")))
    end
    if tryReadAll(ts) then dbg("solved by read-all"); M.doneOn = board; return true end
    dbg("faces hidden: flip-and-remember")
    flipRemember(ts)
    M.doneOn = board   -- one full pass per board; never loop over the same board again
    return true
end

return M
end
