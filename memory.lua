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
local Cfg=req("config")
Cfg.flags=Cfg.flags or {}
if Cfg.flags.mmHints==nil then Cfg.flags.mmHints=true end
local hintModel=req("memory_hints").new()
local SID=getgenv and getgenv().AstraSID
-- debug trace (getgenv().AstraMMDebug = true): every read / click goes to Astra_mm_debug.txt
local function dbg(msg)
    if getgenv and getgenv().AstraMMDebug then
        pcall(appendfile, "Astra_mm_debug.txt", os.date("%H:%M:%S ") .. tostring(msg) .. "\n")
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
local function faceObject(slot)
    local t = liveTile(slot)
    local content = t:FindFirstChild("ObjContent", true)
    local img = (content and content:FindFirstChild("ObjImage", true)) or t:FindFirstChild("ObjImage", true)
    return img
end
local function faceImage(slot) local img=faceObject(slot); return img and img.Image or nil end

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

-- flip-and-remember (faces hidden: every tile shows the same placeholder face until turned - Mega,
-- verified). One turn = two flips: a known pair first; else an unknown tile, then its known twin if we
-- have seen that face, else another unknown tile. A miss turns back by itself - wait for that.
local function waitSettled(ts)
    -- the board slides in: clicks during that were ignored (verified) - wait until a tile stops moving
    local probe = ts[1]
    local last, still = nil, 0
    for _ = 1, 40 do
        local p = probe.AbsolutePosition
        if last and (p - last).Magnitude < 0.5 then still += 1 else still = 0 end
        if still >= 4 then return end
        last = p
        task.wait(0.1)
    end
end
local function flipRemember(ts)
    waitSettled(ts)
    -- the placeholder = the image most tiles show (tile 1 can already be a matched, face-up pair)
    local cnt, back, bestN = {}, nil, 0
    for _, sl in ipairs(ts) do local f = faceImage(sl); if f then cnt[f] = (cnt[f] or 0) + 1 end end
    for f, n in pairs(cnt) do if n > bestN then back, bestN = f, n end end
    local seen, matched = {}, {}                -- slot -> face, slot -> true
    -- tiles already face-up when we start are matched pairs: leave them alone
    for _, sl in ipairs(ts) do if revealed(sl) then matched[sl] = true end end
    local function face(slot)
        local f = faceImage(slot)
        if f and f ~= back and f ~= "" then return f end
    end
    local function unknown(skip)
        for _, sl in ipairs(ts) do
            if not matched[sl] and not seen[sl] and sl ~= skip then return sl end
        end
    end
    local function twinOf(f, skip)
        for sl, ff in pairs(seen) do
            if ff == f and sl ~= skip and not matched[sl] then return sl end
        end
    end
    local function knownPair()
        for sl, f in pairs(seen) do
            if not matched[sl] then
                local t = twinOf(f, sl)
                if t then return sl, t end
            end
        end
    end
    local function turnedBack(x, y)
        local t0 = os.clock()
        while os.clock() - t0 < 3 do
            if not revealed(x) and not revealed(y) then return end
            task.wait(0.1)
        end
    end
    for turn = 1, #ts * 2 do
        if not findBoard() then break end
        local ch = M.chances and M.chances()
        if ch and ch <= 0 then dbg("no chances left"); break end
        local ch0 = ch
        local a, b = knownPair()
        if not a then
            a = unknown()
            if not a then dbg("all tiles matched"); break end
        end
        if not flip(a) then break end
        local fa = face(a); if fa then seen[a] = fa end
        if not b then
            b = (fa and twinOf(fa, a)) or unknown(a)
            if not b then break end
        end
        if not flip(b) then break end
        local fb = face(b); if fb then seen[b] = fb end
        dbg(("turn %d: %s / %s -> %s"):format(turn, tostring(fa and fa:match("%d+$")), tostring(fb and fb:match("%d+$")),
            (fa and fa == fb) and "MATCH" or "miss"))
        if fa and fa == fb then
            matched[a], matched[b] = true, true
        else
            turnedBack(a, b)
        end
        -- the game books the turn ~1-2 s later (chances counter drops, also on a match); a click
        -- before that is ignored and had to be repeated (seen in the debug log) - wait for it
        local tw = os.clock()
        while ch0 and os.clock() - tw < 2.5 and M.chances and M.chances() == ch0 do task.wait(0.1) end
        task.wait(0.15)
    end
end

local function chances(board)
    for _, d in ipairs((board or findBoard() or plr.PlayerGui):GetDescendants()) do
        if d.Name == "CountLabel" and d:IsA("TextLabel") then return tonumber(d.Text) end
    end
end
M.chances = chances
function M.isOpen() return findBoard() ~= nil end

-- Independent of Auto Memory Match: manual flips and solver flips use the same
-- visible ObjContent. Draw our own click-through hint after a seen card closes.
local hintBoard,annotations=nil,{}
local hintsStopped=false
local function clearHints()
    for slot,annotation in pairs(annotations) do annotation:Destroy(); annotations[slot]=nil end
    hintModel.clear(); hintBoard=nil
end
local function onScreen(board)
    if not board or not board.Parent or not visible(board) then return false end
    local vp=workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
    return vp and (board.AbsolutePosition+board.AbsoluteSize/2-vp/2).Magnitude<vp.Magnitude*0.3
end
local function makeHint(slot)
    local frame=Instance.new("Frame")
    frame.Name="AstraRememberedCard"; frame.Size=UDim2.fromScale(0.92,0.92)
    frame.Position=UDim2.fromScale(0.04,0.04); frame.BackgroundColor3=Color3.fromRGB(24,22,32)
    frame.BackgroundTransparency=0.16; frame.BorderSizePixel=0
    local top=slot.ZIndex or 1
    local tile=liveTile(slot)
    if tile:IsA("GuiObject") then top=math.max(top,tile.ZIndex) end
    for _,child in ipairs(tile:GetDescendants()) do if child:IsA("GuiObject") then top=math.max(top,child.ZIndex) end end
    frame.Active=false; frame.Selectable=false; frame.ZIndex=math.min(top+8,9998)
    local round=Instance.new("UICorner"); round.CornerRadius=UDim.new(0,7); round.Parent=frame
    local border=Instance.new("UIStroke"); border.Color=Color3.fromRGB(185,170,232); border.Transparency=0.25; border.Parent=frame
    local image=Instance.new("ImageLabel")
    image.Name="AstraFace"; image.BackgroundTransparency=1; image.Size=UDim2.fromScale(0.7,0.7)
    image.Position=UDim2.fromScale(0.15,0.06); image.ScaleType=Enum.ScaleType.Fit
    image.Active=false; image.Selectable=false; image.ZIndex=frame.ZIndex+1; image.Parent=frame
    local label=Instance.new("TextLabel")
    label.Name="AstraSeen"; label.BackgroundTransparency=1; label.Size=UDim2.fromScale(1,0.22)
    label.Position=UDim2.fromScale(0,0.76); label.Text="Seen"; label.TextColor3=Color3.fromRGB(210,198,239)
    label.TextSize=10; label.Font=Enum.Font.BuilderSansBold; label.Active=false; label.Selectable=false
    label.ZIndex=frame.ZIndex+1; label.Parent=frame
    frame.Parent=slot
    return frame
end
function M.updateHints()
    if hintsStopped or Cfg.flags.mmHints==false then clearHints(); return false end
    local board=onScreen(hintBoard) and hintBoard or findBoard()
    if board~=hintBoard then clearHints(); hintBoard=board end
    if not board then return false end
    local snapshots={}
    for _,slot in ipairs(tiles(board)) do
        local img=faceObject(slot)
        local faceVisible=img and visible(img) and (img.ImageTransparency or 0)<1
        snapshots[#snapshots+1]={slot=slot,tile=liveTile(slot),up=revealed(slot) and faceVisible,visible=visible(slot),
            face=img and {image=img.Image,offset=img.ImageRectOffset,size=img.ImageRectSize,tint=img.ImageColor3} or nil}
    end
    local wanted=hintModel.observe(board,snapshots,chances(board))
    for slot,annotation in pairs(annotations) do
        if not wanted[slot] or not slot.Parent or not annotation.Parent then annotation:Destroy(); annotations[slot]=nil end
    end
    for slot,face in pairs(wanted) do
        local annotation=annotations[slot]
        if not annotation then annotation=makeHint(slot); annotations[slot]=annotation end
        local image=annotation:FindFirstChild("AstraFace")
        image.Image=face.image
        if face.offset then image.ImageRectOffset=face.offset end
        if face.size then image.ImageRectSize=face.size end
        if face.tint then image.ImageColor3=face.tint end
    end
    return true
end
function M.stopHints() hintsStopped=true; clearHints() end
task.spawn(function()
    while not hintsStopped and (not getgenv or getgenv().AstraSID==SID) do
        local ok,active=pcall(M.updateHints)
        if not ok then pcall(clearHints) end
        task.wait(ok and active and 0.1 or 1)
    end
    clearHints()
end)

function M.solve()
    local board = findBoard()
    if not board then return false end
    if board == M.gaveUpOn or board == M.doneOn then return false end
    local ts = tiles(board)
    if #ts == 0 then return false end
    waitSettled(ts)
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
