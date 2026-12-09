-- games/spts.lua — Pollenix for Super Power Training Simulator (PlaceId 2202352383, GameId 767752328)
-- Loaded by hub.lua. Auto training for all 5 stats in the best zone you can use.
--
-- How the game trains (from the remote capture):
--   Fist Strength  = "Fist Training" equipped while standing in a FistStrength zone (server ticks FS_Gained_Handler)
--   Body Toughness = "Push Up" equipped in a BodyToughness zone (BT_Gained_Handler)
--   Psychic Power  = "Meditate" equipped in a PsychicPower zone (its LocalScript sends Meditation_Request true)
--   Movement Speed / Jump Force = AFK run belts / trampolines; the client sends Add_MS_Request / Add_JF_Request
-- Best zone = the game's own training guide (ScreenGui.GuideBtns_Frame, attribute GuideTarget),
-- fallback = requirement text on Map.Training_WarnBbGuis.

local env = (getgenv and getgenv()) or _G
local HUB = env.PollenixHub or {}
local BASE = HUB.base or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"

pcall(function() if env.PollenixSPTS and env.PollenixSPTS.stop then env.PollenixSPTS.stop() end end)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local plr = Players.LocalPlayer
local Remote = RS:WaitForChild("RemoteEvent", 10)
local Map = workspace:WaitForChild("Map", 10)

local UI = loadstring(game:HttpGet(BASE .. "games/lib_ui.lua"), "=lib_ui")()

local S = {
    running = true, conns = {},
    flags = {
        autoTrain = false, stat = "FS", cycleMins = 10, speed = 220,
        sendRequests = true, requestRate = 5, weight = 0, antiAfk = true,
    },
    status = "Idle", sid = tostring(os.clock()),
}
env.PollenixSPTS = S
local function conn(c) S.conns[#S.conns + 1] = c return c end
local function alive() return S.running and env.PollenixSPTS == S end

---------------------------------------------------------------- stats (read from the game's own GUI)
local STATS = {
    FS = { name = "Fist Strength", label = "FSTxt", folder = "FistStrength", tools = { "Fist Training2", "Fist Training" } },
    BT = { name = "Body Toughness", label = "BTTxt", folder = "BodyToughness", tools = { "Push Up", "BTWeight" } },
    PP = { name = "Psychic Power", label = "PPTxt", folder = "PsychicPower", tools = { "Meditate" } },
    MS = { name = "Movement Speed", label = "MSTxt", pads = "AFK_MS", request = "Add_MS_Request" },
    JF = { name = "Jump Force", label = "JFTxt", pads = "AFK_JS", request = "Add_JF_Request" },
}
local ORDER = { "FS", "BT", "PP", "MS", "JF" }
local SUFFIX = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud", "Dd", "Td" }
local MULT = {}
for i, s in ipairs(SUFFIX) do MULT[s:lower()] = 10 ^ (3 * i) end

local function parseNum(text)
    if not text then return nil end
    local num, suf = text:match("([%d%.]+)%s*(%a*)")
    num = tonumber(num)
    if not num then return nil end
    if suf and suf ~= "" then
        local m = MULT[suf:lower()]
        if m then num = num * m end
    end
    return num
end
local function short(n)
    if not n then return "?" end
    if n < 1000 then return ("%d"):format(n) end
    local i = math.min(#SUFFIX, math.floor(math.log10(n) / 3))
    return ("%.2f%s"):format(n / 10 ^ (3 * i), SUFFIX[i])
end

local labelCache = {}
local function statLabel(key)
    local l = labelCache[key]
    if l and l.Parent then return l end
    local sg = plr.PlayerGui:FindFirstChild("ScreenGui")
    if not sg then return nil end
    l = sg:FindFirstChild(STATS[key].label, true)
    labelCache[key] = l
    return l
end
local function statValue(key)
    local l = statLabel(key)
    return l and parseNum(l.Text:match(":%s*(.+)$") or l.Text) or nil
end

---------------------------------------------------------------- character helpers
local function char() return plr.Character end
local function hrp() local c = char() return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = char() return c and c:FindFirstChildOfClass("Humanoid") end
local function isAlive() local h = hum() return h and h.Health > 0 and hrp() ~= nil end

local function fire(...)
    if Remote then pcall(function(...) Remote:FireServer({ ... }) end, ...) end
end

local function findTool(names)
    local bp = plr:FindFirstChildOfClass("Backpack")
    local c = char()
    for _, n in ipairs(names) do
        local t = (c and c:FindFirstChild(n)) or (bp and bp:FindFirstChild(n))
        if t and t:IsA("Tool") then return t end
    end
    return nil
end
local function equip(names)
    local t = findTool(names)
    local h = hum()
    if t and h and t.Parent ~= char() then pcall(function() h:EquipTool(t) end) end
    return t
end
local function unequipAll()
    local h = hum()
    if h then pcall(function() h:UnequipTools() end) end
end

---------------------------------------------------------------- movement: tween flight + pin in place
local pinCF = nil       -- while set, the character is held at this CFrame (stays inside the zone)
local noclip = false

conn(RunService.Stepped:Connect(function()
    local c = char()
    if not c then return end
    if noclip then
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
        end
    end
end))
conn(RunService.Heartbeat:Connect(function()
    if not pinCF then return end
    local r = hrp()
    if r then
        r.AssemblyLinearVelocity = Vector3.zero
        r.AssemblyAngularVelocity = Vector3.zero
        if (r.Position - pinCF.Position).Magnitude > 0.5 then r.CFrame = pinCF end
    end
end))

local function flyTo(pos, label)
    local r = hrp()
    if not r then return false end
    pinCF = nil
    noclip = true
    local h = hum()
    if h then pcall(function() h:ChangeState(Enum.HumanoidStateType.Physics) end) end
    local ok = true
    while alive() and S.flags.autoTrain do
        r = hrp()
        if not r or not isAlive() then ok = false break end
        local delta = pos - r.Position
        local dist = delta.Magnitude
        if dist < 2 then break end
        S.status = ("Flying to %s — %d studs"):format(label or "target", dist)
        local dt = RunService.Heartbeat:Wait()
        local step = math.min(dist, S.flags.speed * dt)
        local np = r.Position + delta.Unit * step
        r.CFrame = CFrame.new(np, np + Vector3.new(delta.X, 0, delta.Z + 1e-3))
        r.AssemblyLinearVelocity = Vector3.zero
    end
    noclip = false
    h = hum()
    if h then pcall(function() h:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
    r = hrp()
    if ok and r and alive() then
        r.CFrame = CFrame.new(pos) * (r.CFrame - r.CFrame.Position)
        pinCF = r.CFrame
    end
    return ok and alive() and S.flags.autoTrain
end

-- where to stand inside a zone part: on the floor under its centre (or the centre if there is none)
local function standPoint(part)
    local size, centre = part.Size, part.Position
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true
    local ignore = { char() }
    for _, n in ipairs({ "Training_Collisions", "Training_WarnBbGuis" }) do
        local f = Map:FindFirstChild(n)
        if f then ignore[#ignore + 1] = f end
    end
    local top = centre + Vector3.new(0, size.Y / 2 + 2, 0)
    for _ = 1, 12 do
        params.FilterDescendantsInstances = ignore
        local hit = workspace:Raycast(top, Vector3.new(0, -(size.Y + 8), 0), params)
        if not hit then break end
        if hit.Instance.CanCollide or hit.Instance:IsA("Terrain") then
            return hit.Position + Vector3.new(0, 3, 0)
        end
        ignore[#ignore + 1] = hit.Instance
    end
    return centre
end

---------------------------------------------------------------- choosing the zone
local function resolvePath(path)
    if type(path) ~= "string" then return nil end
    local cur = game
    for name in path:gmatch("[^%.]+") do
        if cur == game and name == "Workspace" then cur = workspace
        else
            cur = cur:FindFirstChild(name)
            if not cur then return nil end
        end
    end
    return cur
end

local function clickButton(btn)
    if getconnections then
        for _, sig in ipairs({ btn.MouseButton1Click, btn.Activated, btn.MouseButton1Down }) do
            local cs = getconnections(sig)
            if #cs > 0 then
                for _, c in ipairs(cs) do pcall(function() c:Fire() end) end
                return true
            end
        end
    end
    if firesignal then pcall(firesignal, btn.MouseButton1Click) return true end
    return false
end

-- ask the game's training guide which zone it recommends for this stat
local function guideZone(key)
    local sg = plr.PlayerGui:FindFirstChild("ScreenGui")
    local frame = sg and sg:FindFirstChild("GuideBtns_Frame")
    if not frame then return nil end
    local function current()
        if frame:GetAttribute("ActiveGuideStat") == key and frame:GetAttribute("GuideStatus") == "Guiding" then
            return resolvePath(frame:GetAttribute("GuideTarget"))
        end
    end
    local z = current()
    if z then return z end
    local btn = frame:FindFirstChild(key)
    if not btn then return nil end
    for _ = 1, 2 do
        if not clickButton(btn) then return nil end
        for _ = 1, 15 do
            task.wait(0.1)
            z = current()
            if z then return z end
        end
    end
    return nil
end

-- fallback: highest requirement on Training_WarnBbGuis that our stat meets
local function warnZone(key)
    local f = Map:FindFirstChild("Training_WarnBbGuis")
    f = f and f:FindFirstChild(STATS[key].folder)
    if not f then return nil end
    local mine = statValue(key) or 0
    local best, bestReq = nil, -1
    for _, p in ipairs(f:GetChildren()) do
        if p:IsA("BasePart") then
            local req
            for _, d in ipairs(p:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" then
                    local n = parseNum(d.Text:gsub(",", ""))
                    if n then req = n break end
                end
            end
            req = req or 0
            if req <= mine and req > bestReq then best, bestReq = p, req end
        end
    end
    return best
end

local function pickZone(key)
    local z = guideZone(key)
    if z and z:IsA("BasePart") then return z, "guide" end
    z = warnZone(key)
    if z then return z, "requirements" end
    return nil
end

local function pickPad(key)
    local f = Map:FindFirstChild(STATS[key].pads)
    if not f then return nil end
    local r = hrp()
    local pads = {}
    for _, p in ipairs(f:GetChildren()) do if p:IsA("BasePart") then pads[#pads + 1] = p end end
    -- the free pad (no other player standing on it) closest to us
    local best, bestD
    for _, p in ipairs(pads) do
        local taken = false
        for _, other in ipairs(Players:GetPlayers()) do
            local oc = other ~= plr and other.Character
            local or_ = oc and oc:FindFirstChild("HumanoidRootPart")
            if or_ and (or_.Position - p.Position).Magnitude < 6 then taken = true break end
        end
        local d = r and (r.Position - p.Position).Magnitude or 0
        if not taken and (not bestD or d < bestD) then best, bestD = p, d end
    end
    return best or pads[1]
end

---------------------------------------------------------------- training loop
local function currentStat()
    if S.flags.stat ~= "Cycle" then return S.flags.stat end
    local cyc = { "FS", "BT", "PP" }
    local slot = math.floor(os.clock() / (S.flags.cycleMins * 60)) % #cyc
    return cyc[slot + 1]
end

local session = 0
local function train(key)
    local st = STATS[key]
    local mySession = session
    local target, label, how
    if st.folder then
        local zone
        zone, how = pickZone(key)
        if not zone then S.status = "No " .. st.name .. " zone found" task.wait(3) return end
        target, label = standPoint(zone), zone.Name
    else
        local pad = pickPad(key)
        if not pad then S.status = "No AFK pad found" task.wait(3) return end
        target, label, how = standPoint(pad), pad.Name, "pad"
    end
    local r = hrp()
    if r and (r.Position - target).Magnitude > 6 then
        unequipAll()
        if not flyTo(target, label) then return end
    else
        pinCF = r and CFrame.new(target) * (r.CFrame - r.CFrame.Position)
    end

    -- equip the right tool
    if st.tools then
        equip(st.tools)
    elseif key == "MS" and S.flags.weight > 0 then
        equip({ "Weight" })
        fire("EquipWeight_Request", S.flags.weight)
    end

    local lastReq, lastCheck = 0, os.clock()
    while alive() and S.flags.autoTrain and session == mySession and currentStat() == key and isAlive() do
        S.status = ("Training %s in %s (%s)"):format(st.name, label, how or "")
        if st.tools then
            local t = findTool(st.tools)
            if t and t.Parent ~= char() then equip(st.tools) end
        elseif S.flags.sendRequests and st.request then
            local now = os.clock()
            if now - lastReq >= 1 / math.max(1, S.flags.requestRate) then
                lastReq = now
                fire(st.request)
            end
            local h = hum()
            if h and key == "MS" then h:Move(Vector3.new(0, 0, -1), true) end
            if h and key == "JF" then h.Jump = true end
        end
        -- every 30 s re-check the guide: a better zone may have unlocked
        if st.folder and os.clock() - lastCheck > 30 then
            lastCheck = os.clock()
            local z = pickZone(key)
            if z and z.Name ~= label then break end
        end
        task.wait(0.1)
    end
    pinCF = nil
end

task.spawn(function()
    while alive() do
        if S.flags.autoTrain and isAlive() then
            local ok, err = pcall(train, currentStat())
            if not ok then S.status = "Error: " .. tostring(err) warn("[Pollenix SPTS] " .. tostring(err)) task.wait(2) end
        else
            pinCF = nil
            if S.flags.autoTrain then S.status = "Waiting for respawn..." elseif S.status:find("^Training") or S.status:find("^Flying") then S.status = "Idle" end
            task.wait(0.5)
        end
        task.wait(0.1)
    end
end)

conn(plr.CharacterAdded:Connect(function() pinCF = nil noclip = false session = session + 1 end))

conn(plr.Idled:Connect(function()
    if not S.flags.antiAfk then return end
    local VU = game:GetService("VirtualUser")
    VU:CaptureController()
    VU:ClickButton2(Vector2.new())
end))

---------------------------------------------------------------- menu
local w = UI.window("Pollenix", "Super Power Training Simulator", "PollenixSPTS")
local F = S.flags

w:section("Training")
w:toggle("Auto train", function() return F.autoTrain end, function(v)
    F.autoTrain = v
    session = session + 1
    if not v then pinCF = nil noclip = false S.status = "Idle" end
end)
w:choice("Stat", { "FS", "BT", "PP", "MS", "JF", "Cycle" }, function() return F.stat end, function(v) F.stat = v session = session + 1 end)
w:slider("Cycle FS/BT/PP every (min)", 1, 30, function() return F.cycleMins end, function(v) F.cycleMins = v end)
local statusLbl = w:info("Idle")

w:section("Stats")
local statsLbl = w:info("Reading stats...")

w:section("Speed & jump")
w:toggle("Send requests on AFK pads", function() return F.sendRequests end, function(v) F.sendRequests = v end)
w:slider("Requests per second", 1, 15, function() return F.requestRate end, function(v) F.requestRate = v end)
w:slider("Weight while training speed (0 = off)", 0, 10, function() return F.weight end, function(v) F.weight = v end)

w:section("Movement")
w:slider("Flight speed (studs/s)", 60, 600, function() return F.speed end, function(v) F.speed = v end)

w:section("Other")
w:toggle("Anti AFK", function() return F.antiAfk end, function(v) F.antiAfk = v end)
w:button("Reset character", function() fire("ResetCharacter") end)
w:button("Scan this game", function(b)
    b.Text = "Scanning..."
    local ok = pcall(function() loadstring(game:HttpGet(BASE .. "universal_scan.lua"), "=universal_scan")() end)
    b.Text = ok and "Scan done — saved to Pollenix_dumps" or "Scan failed (F9)"
    task.wait(4)
    b.Text = "Scan this game"
end)

-- live stats with gain per minute
local history = {}
task.spawn(function()
    while alive() do
        local now = os.clock()
        local lines = {}
        for _, k in ipairs(ORDER) do
            local v = statValue(k)
            local h = history[k] or {}
            history[k] = h
            if v then h[#h + 1] = { now, v } end
            while #h > 1 and now - h[1][1] > 60 do table.remove(h, 1) end
            local rate = ""
            if #h > 1 and h[#h][1] - h[1][1] > 5 then
                local per = (h[#h][2] - h[1][2]) / (h[#h][1] - h[1][1]) * 60
                if per > 0 then rate = ("   <font color=\"#9CC3A5\">+%s/min</font>"):format(short(per)) end
            end
            lines[#lines + 1] = ("<b>%s</b>  %s%s"):format(k, short(v), rate)
        end
        statsLbl.Text = table.concat(lines, "\n")
        statusLbl.Text = S.status
        task.wait(1)
    end
end)

function S.stop()
    S.running = false
    F.autoTrain = false
    pinCF = nil
    noclip = false
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    pcall(function() w:destroy() end)
end
w.onClose = function() if S.running then S.stop() end end

UI.notify("Super Power Training Simulator loaded")
