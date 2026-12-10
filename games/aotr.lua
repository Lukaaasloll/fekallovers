-- games/aotr.lua — Pollenix for Attack on Titan Revolution (GameId 4658598196)
-- Loaded by hub.lua in the lobby (Town Central) and in every mission place.
--
-- Same feature set as the public "Tekkit Hub" (read from its source), rebuilt cleanly:
--   Titan ESP, Nape Visible, Nape Extend (+multiplier), Extend Eren Weakpoint, Auto Grab Escape,
--   Blade Refill, Anti-Injury, TP To Refill, Check ShadowBan, Auto Retry, Anti-AFK
-- plus Pollenix extras: auto start a mission from the lobby, Auto Farm (experimental), settings saved
-- to Pollenix_aotr.json so everything keeps running across the lobby <-> mission teleports.
-- Not copied: Tekkit's Discord webhooks (they report every execution / your mythic drops to its author).
--
-- Game protocol (from the decompiled client):
--   remotes ReplicatedStorage.Assets.Remotes.GET (RemoteFunction) / POST (RemoteEvent), first two args = category, action
--   lobby:   GET("S_Missions","Create",{Name,Difficulty,Type,Objective}) -> GET("S_Missions","Start")
--   mission: POST("Attacks","Slash_Escape") when grabbed, GET("Blades","Reload"), GET("Functions","Retry","Add")
--   hits:    the client's blade hitbox touches workspace.Titans.<id>.Hitboxes.Hit.<part> while slashing and sends
--            POST("Hitboxes","Register", part, timeDifference); the server checks it, a bare Register does nothing.
--   The character controller runs inside an Actor, so Auto Farm runs there and uses the game's own M1 + slash release.

local env = (getgenv and getgenv()) or _G
local HUB = env.PollenixHub or {}
local BASE = HUB.base or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"

pcall(function() if env.PollenixAOTR and env.PollenixAOTR.stop then env.PollenixAOTR.stop() end end)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Http = game:GetService("HttpService")
local plr = Players.LocalPlayer

local UI = loadstring(game:HttpGet(BASE .. "games/lib_ui.lua"), "=lib_ui")()

local CFG_FILE = "Pollenix_aotr.json"
local S = {
    running = true, conns = {}, status = "Idle",
    flags = {
        esp = false, napeVisible = false, extend = false, extendMulti = 1, erenExtend = false,
        escape = true, bladeRefill = true, antiInjury = false, autoRetry = false, antiAfk = true,
        autoFarm = false, farmSpeed = 150,
        autoStart = false, map = "Shiganshina", difficulty = "Best", afterMission = "Retry",
    },
}
env.PollenixAOTR = S
local F = S.flags
local function conn(c) S.conns[#S.conns + 1] = c return c end
local function alive() return S.running and env.PollenixAOTR == S end

pcall(function()
    if isfile and isfile(CFG_FILE) then
        local saved = Http:JSONDecode(readfile(CFG_FILE))
        for k, v in pairs(saved) do if F[k] ~= nil and type(v) == type(F[k]) then F[k] = v end end
    end
end)
local function save() pcall(function() writefile(CFG_FILE, Http:JSONEncode(F)) end) end

local Remotes = RS:WaitForChild("Assets", 20) and RS.Assets:WaitForChild("Remotes", 20)
local GET = Remotes and Remotes:WaitForChild("GET", 10)
local POST = Remotes and Remotes:WaitForChild("POST", 10)
local function invoke(...) local a = { ... } local ok, r = pcall(function() return GET:InvokeServer(unpack(a)) end) return ok and r end
local function fire(...) local a = { ... } pcall(function() POST:FireServer(unpack(a)) end) end

local IN_MISSION = workspace:FindFirstChild("Titans") ~= nil
local MAPS = { "Shiganshina", "Trost", "Forest", "Outskirts", "Utgard", "Docks", "Stohess", "Chapel" }
local DIFFS = { "Best", "Easy", "Normal", "Hard", "Severe", "Aberrant", "Freedom" }
local REAL_DIFFS = { "Freedom", "Aberrant", "Severe", "Hard", "Normal", "Easy" }  -- "Best" tries these top-down

local function char() return plr.Character end
local function root() local c = char() return c and (c.PrimaryPart or c:FindFirstChild("HumanoidRootPart")) end
local function titans() return workspace:FindFirstChild("Titans") end
local function napeOf(t)
    local hb = t:FindFirstChild("Hitboxes")
    local hit = hb and hb:FindFirstChild("Hit")
    return hit and hit:FindFirstChild("Nape")
end
local function titanAlive(t)
    local h = t:FindFirstChildOfClass("Humanoid")
    return h and h.Health > 0
end

---------------------------------------------------------------- ESP
local function applyEsp()
    local tf = titans()
    if not tf then return end
    local hl = tf:FindFirstChild("PX_Highlight")
    if F.esp and not hl then
        hl = Instance.new("Highlight")
        hl.Name = "PX_Highlight"
        hl.FillColor, hl.OutlineColor = Color3.new(1, 1, 1), Color3.new(1, 1, 1)
        hl.FillTransparency, hl.OutlineTransparency = 0.9, 0.1
        hl.Adornee = tf
        hl.Parent = tf
    elseif not F.esp and hl then
        hl:Destroy()
    end
    for _, t in ipairs(tf:GetChildren()) do
        local header = t:FindFirstChild("Fake") and t.Fake:FindFirstChild("Head") and t.Fake.Head:FindFirstChild("Header")
        if header then pcall(function() header.Enabled = F.esp end) end
    end
end

---------------------------------------------------------------- nape visible / extend
local origSize = setmetatable({}, { __mode = "k" })
local function styleNape(n, big)
    if not origSize[n] then origSize[n] = n.Size end
    if big then
        n.Size = Vector3.new(60, 60, 60) * math.max(F.extendMulti, 0.1)
        n.Material = Enum.Material.Neon
        n.Color = Color3.new(1, 1, 1)
    else
        n.Size = origSize[n]
    end
    n.Transparency = (F.napeVisible or big) and 0.96 or 1
end
local function applyNapes()
    local tf = titans()
    if not tf then return end
    for _, t in ipairs(tf:GetChildren()) do
        local n = napeOf(t)
        if n and t.Name ~= "Attack_Titan" then pcall(styleNape, n, F.extend) end
    end
end

-- Attack Titan raid: only the part the game marks as the current weak point is enlarged
local function applyEren()
    local tf = titans()
    local eren = tf and tf:FindFirstChild("Attack_Titan")
    if not eren then return end
    local hit = eren:FindFirstChild("Hitboxes") and eren.Hitboxes:FindFirstChild("Hit")
    local marker = eren:FindFirstChild("Marker")
    if not hit then return end
    for _, p in ipairs(hit:GetChildren()) do
        if p:IsA("BasePart") then
            if not origSize[p] then origSize[p] = p.Size end
            local target = F.erenExtend and marker and marker.Adornee == p
            p.Size = target and Vector3.new(95, 95, 95) or origSize[p]
            p.Transparency = target and 0.94 or 1
        end
    end
end

---------------------------------------------------------------- escape / blades / injuries
local function hookEscape()
    local iface = plr:WaitForChild("PlayerGui"):WaitForChild("Interface", 20)
    local buttons = iface and iface:WaitForChild("Buttons", 20)
    if not buttons then return end
    conn(buttons.ChildAdded:Connect(function(b)
        if not (alive() and F.escape) then return end
        task.wait(0.15)
        fire("Attacks", "Slash_Escape")
        pcall(function() b:Destroy() end)
    end))
end

local function bladePart()
    local c = char()
    local rig = c and c:FindFirstChild("Rig_" .. plr.Name)
    local lh = rig and rig:FindFirstChild("LeftHand")
    return lh and lh:FindFirstChild("Blade_1")
end
local function bladeLoop()
    while alive() do
        task.wait(1)
        if F.bladeRefill then
            local b = bladePart()
            local c = char()
            if b and b.Transparency == 1 and c and c:GetAttribute("IFrames") == nil then
                local t0 = os.clock()
                while alive() and F.bladeRefill and b.Parent and b.Transparency == 1 and os.clock() - t0 < 30 do
                    invoke("Blades", "Reload")
                    task.wait(0.5)
                end
            end
        end
        if F.antiInjury then
            local inj = char() and char():FindFirstChild("Injuries")
            if inj then for _, x in ipairs(inj:GetChildren()) do pcall(function() x:Destroy() end) end end
        end
    end
end

---------------------------------------------------------------- refill station
local function refillPart()
    local u = workspace:FindFirstChild("Unclimbable")
    local r = u and u:FindFirstChild("Reloads")
    local g = r and r:FindFirstChild("GasTanks")
    return g and g:FindFirstChild("Refill")
end
local function tpRefill()
    local r, hrp = refillPart(), root()
    if not (r and hrp) then UI.notify("No refill station here") return end
    local goal = r.Position + Vector3.new(0, 2, 0)
    local t = (goal - hrp.Position).Magnitude / 225
    local tw = TweenService:Create(hrp, TweenInfo.new(t, Enum.EasingStyle.Linear), { CFrame = CFrame.new(goal) })
    tw:Play()
end

---------------------------------------------------------------- shadowban
local function shadowban()
    local data = invoke("Data", "Get")
    if type(data) ~= "table" then UI.notify("Could not read your data") return end
    for k in pairs(data) do
        local key = tostring(k)
        if key:lower():match("blacklist") and key ~= "Is_Blacklisted" and key ~= "Is_Blacklisted_NEW" then
            UI.notify("Shadow banned (" .. key .. ")", 8) return
        end
    end
    UI.notify("You are safe - no shadow ban", 6)
end

---------------------------------------------------------------- auto retry
local function retryLoop()
    local voted = false
    while alive() do
        task.wait(1)
        if F.autoRetry or F.afterMission == "Lobby" and F.autoStart then
            local ok, title = pcall(function()
                return plr.PlayerGui.Interface.Rewards.Main.Info.Main.Buttons.Retry.Title.Text
            end)
            if ok and title then
                local have, total = title:match("%((%d+)/(%d+)%)")
                total = tonumber(total)
                if total and total > 0 and not title:find("STARTING") then
                    if not voted then
                        if plr:GetAttribute("Prompt") == true then
                            S.status = "Confirm you're still playing (game check) - waiting for you"
                        elseif F.afterMission == "Lobby" then
                            fire("Functions", "Teleport")
                            voted = true
                            S.status = "Going to the lobby"
                        else
                            invoke("Functions", "Retry", "Add")
                            voted = true
                            S.status = "Retry voted"
                        end
                    end
                else
                    voted = false
                end
            end
        end
    end
end

---------------------------------------------------------------- "are you still playing?" check (answered by you, never by the script)
local function promptWatch()
    local warned = false
    while alive() do
        task.wait(1)
        local up = plr:GetAttribute("Prompt") == true
        local frame
        pcall(function() frame = plr.PlayerGui.Interface.Playing end)
        if frame then up = up and frame.Visible end
        if up and not warned then
            warned = true
            UI.notify("The game asks if you are still playing - click YES within 20 s", 15)
            pcall(function()
                local snd = Instance.new("Sound")
                snd.SoundId = "rbxassetid://9118823101"
                snd.Volume = 1
                snd.Parent = workspace
                snd:Play()
                game:GetService("Debris"):AddItem(snd, 5)
            end)
        elseif not up then
            warned = false
        end
    end
end

---------------------------------------------------------------- anti-AFK
local function antiAfk()
    local ok = pcall(function()
        for _, c in ipairs(getconnections(plr.Idled)) do
            if c.Disable then c:Disable() elseif c.Disconnect then c:Disconnect() end
        end
    end)
    if not ok then
        local vu = game:GetService("VirtualUser")
        conn(plr.Idled:Connect(function()
            if F.antiAfk then vu:CaptureController() vu:ClickButton2(Vector2.new()) end
        end))
    end
end

---------------------------------------------------------------- auto farm (runs inside the character Actor)
-- The flag lives as an attribute on the local player so the Actor's own VM can read it.
local ACTOR_FARM = [==[
local plr = game:GetService("Players").LocalPlayer
if plr:GetAttribute("PX_FarmActor") then return end
plr:SetAttribute("PX_FarmActor", true)
local RunService = game:GetService("RunService")
local obj
local function findObj()
    for _, v in ipairs(getgc(true)) do
        if type(v) == "table" and type(rawget(v, "Modules")) == "table" and type(rawget(v, "Cache")) == "table" and rawget(v, "Loadout") ~= nil then
            return v
        end
    end
end
local target, nape
local function pick(hrp)
    local best, bd
    local tf = workspace:FindFirstChild("Titans")
    if not tf then return end
    for _, t in ipairs(tf:GetChildren()) do
        local h = t:FindFirstChildOfClass("Humanoid")
        local hb = t:FindFirstChild("Hitboxes")
        local n = hb and hb:FindFirstChild("Hit") and hb.Hit:FindFirstChild("Nape")
        if h and h.Health > 0 and n then
            local d = (n.Position - hrp.Position).Magnitude
            if not bd or d < bd then best, bd = t, d end
        end
    end
    return best
end
local mv = RunService.Heartbeat:Connect(function(dt)
    if not plr:GetAttribute("PX_Farm") or not (target and nape and nape.Parent) then return end
    local c = plr.Character
    local hrp = c and c.PrimaryPart
    if not hrp then return end
    for _, p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide = false end end
    -- stand inside the nape box: the blade hitbox then overlaps it on every swing, no circling round the titan
    local goal = nape.Position + Vector3.new(0, 1, 0)
    local off = goal - hrp.Position
    local speed = plr:GetAttribute("PX_FarmSpeed") or 130
    local step = math.min(off.Magnitude, speed * dt)
    local pos = off.Magnitude > 0.5 and (hrp.Position + off.Unit * step) or goal
    hrp.CFrame = CFrame.lookAt(pos, nape.Position)
    hrp.AssemblyLinearVelocity = Vector3.zero
end)
while plr:GetAttribute("PX_Farm") do
    local c = plr.Character
    local hrp = c and c.PrimaryPart
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    obj = obj or findObj()
    if hrp and hum and obj then
        if not (target and target.Parent and nape and nape.Parent and target:FindFirstChildOfClass("Humanoid") and target:FindFirstChildOfClass("Humanoid").Health > 0) then
            if target and not (target.Parent and target:FindFirstChildOfClass("Humanoid") and target:FindFirstChildOfClass("Humanoid").Health > 0) then
                plr:SetAttribute("PX_FarmKills", (plr:GetAttribute("PX_FarmKills") or 0) + 1)
            end
            target = pick(hrp)
            nape = target and target.Hitboxes.Hit.Nape
        end
        if nape and (nape.Position - hrp.Position).Magnitude < math.max(nape.Size.X, nape.Size.Z) / 2 + 4 then
            plr:SetAttribute("PX_FarmSwings", (plr:GetAttribute("PX_FarmSwings") or 0) + 1)
            local zones = obj.Modules.Zones
            pcall(obj.Modules.ODMG.M1, obj, false)
            task.wait(0.25)
            pcall(obj.Modules.Input.Slash, obj, hrp, hum)
            task.wait(0.12)
            -- the game's own hitbox normally reports the nape; if it did not, report it the same way the client does
            local hitList = zones and zones.Hit or {}
            if nape.Parent and not table.find(hitList, nape) then
                table.insert(hitList, nape)
                pcall(obj.Send, obj, "Hitboxes", "Register", nape, zones and zones.Time_Difference or 0.25)
                plr:SetAttribute("PX_FarmSent", (plr:GetAttribute("PX_FarmSent") or 0) + 1)
            end
            task.wait(0.55)
        else
            task.wait(0.1)
        end
    else
        plr:SetAttribute("PX_FarmNote", obj and "no character" or "game client object not found")
        task.wait(0.5)
    end
end
mv:Disconnect()
plr:SetAttribute("PX_FarmActor", nil)
]==]
plr:SetAttribute("PX_Farm", nil)
local function syncFarm()
    plr:SetAttribute("PX_Farm", (IN_MISSION and F.autoFarm) or nil)
    plr:SetAttribute("PX_FarmSpeed", F.farmSpeed)
    if not (IN_MISSION and F.autoFarm) then return end
    if plr:GetAttribute("PX_FarmActor") then return end
    if not (run_on_actor and getactors) then UI.notify("Your executor has no run_on_actor - Auto Farm needs it") return end
    for _, a in ipairs(getactors()) do pcall(run_on_actor, a, ACTOR_FARM) end
    S.status = "Auto Farm running"
end

---------------------------------------------------------------- lobby: auto start a mission
local function startMission()
    local list = F.difficulty == "Best" and REAL_DIFFS or { F.difficulty }
    local m, used
    for _, d in ipairs(list) do
        m = invoke("S_Missions", "Create", { Name = F.map, Difficulty = d, Type = "Missions", Objective = "Skirmish" })
        if m then used = d break end
        task.wait(0.5)
    end
    if not m then S.status = "Create failed (map or difficulty locked)" return false end
    task.wait(1.5)
    invoke("S_Missions", "Start")
    S.status = ("Starting %s (%s)"):format(F.map, used)
    return true
end
local function lobbyLoop()
    task.wait(6)
    while alive() do
        if F.autoStart then startMission() task.wait(20) else task.wait(2) end
    end
end

---------------------------------------------------------------- mission watchers
local function missionLoop()
    local tf = titans()
    if tf then
        conn(tf.ChildAdded:Connect(function(t)
            task.wait(0.2)
            if not alive() then return end
            applyEsp() applyNapes()
            if t.Name == "Attack_Titan" then
                local marker = t:WaitForChild("Marker", 5)
                if marker then conn(marker:GetPropertyChangedSignal("Adornee"):Connect(applyEren)) end
                applyEren()
            end
        end))
    end
    applyEsp() applyNapes() applyEren()
    while alive() do
        task.wait(3)
        local tf2 = titans()
        if tf2 then
            local n = 0
            for _, t in ipairs(tf2:GetChildren()) do if t:IsA("Model") and titanAlive(t) then n = n + 1 end end
            if F.autoFarm then
                S.status = ("Farm: %d alive, swings %d, sent %d, kills %d %s"):format(n, plr:GetAttribute("PX_FarmSwings") or 0,
                    plr:GetAttribute("PX_FarmSent") or 0, plr:GetAttribute("PX_FarmKills") or 0, plr:GetAttribute("PX_FarmNote") or "")
            else
                S.status = n .. " titans alive"
            end
        end
    end
end

---------------------------------------------------------------- UI
local w = UI.window("Pollenix", "Attack on Titan Revolution" .. (IN_MISSION and " - mission" or " - lobby"), "PollenixAOTR")
local statusLabel
local function T(text, key, after)
    return w:toggle(text, function() return F[key] end, function(v) F[key] = v save() if after then after() end end)
end

w:section("Status")
statusLabel = w:info("...")

w:section("Main")
T("Titan ESP", "esp", applyEsp)
T("Auto Grab Escape", "escape")
T("Blade Refill", "bladeRefill")
T("Nape Extend", "extend", applyNapes)
w:slider("Nape Extend Multiplier (x10%)", 1, 20, function() return math.floor(F.extendMulti * 10 + 0.5) end,
    function(v) F.extendMulti = v / 10 save() if F.extend then applyNapes() end end)
T("Nape Visible", "napeVisible", applyNapes)
T("Extend Eren Weakpoint", "erenExtend", applyEren)
T("Anti-Injury", "antiInjury")

w:section("Farm")
T("Auto Farm (experimental)", "autoFarm", syncFarm)
w:slider("Farm Fly Speed", 60, 200, function() return F.farmSpeed end, function(v) F.farmSpeed = v save() plr:SetAttribute("PX_FarmSpeed", v) end)
T("Auto Retry", "autoRetry")
w:choice("After a mission", { "Retry", "Lobby" }, function() return F.afterMission end, function(v) F.afterMission = v save() end)
w:button("TP To Refill", tpRefill)

w:section("Lobby")
local mapBtn, diffBtn
mapBtn = w:button("Map: " .. F.map, function()
    local i = table.find(MAPS, F.map) or 0
    F.map = MAPS[i % #MAPS + 1] save()
    mapBtn.Text = "Map: " .. F.map
end)
diffBtn = w:button("Difficulty: " .. F.difficulty, function()
    local i = table.find(DIFFS, F.difficulty) or 0
    F.difficulty = DIFFS[i % #DIFFS + 1] save()
    diffBtn.Text = "Difficulty: " .. F.difficulty
end)
T("Auto Start Mission (in lobby)", "autoStart")
w:button("Start Mission Now", function()
    if IN_MISSION then UI.notify("You are already in a mission") return end
    startMission()
end)

w:section("Other")
w:button("Check ShadowBan", shadowban)
T("Anti-AFK", "antiAfk")
w:info("Toggle the window with ; (semicolon). Settings are saved and carry over between missions.\nAfter a mission: Retry repeats the same mission; Lobby goes back so Auto Start can pick the map and the best difficulty you unlocked.\nWhen the game asks if you are still playing, you answer it - Pollenix only warns you.\nAuto Farm and Nape Extend can get you banned - use them at your own risk.")

---------------------------------------------------------------- start
S.syncFarm, S.applyAll, S.save = syncFarm, function() applyEsp() applyNapes() applyEren() end, save
function S.stop()
    S.running = false
    plr:SetAttribute("PX_Farm", nil)
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    pcall(function() w:destroy() end)
end
w.onClose = function() if S.running then S.stop() end end

task.spawn(function()
    while alive() do
        pcall(function() statusLabel.Text = S.status end)
        task.wait(0.5)
    end
end)
if F.antiAfk then task.spawn(antiAfk) end
if IN_MISSION then
    task.spawn(hookEscape)
    task.spawn(bladeLoop)
    task.spawn(retryLoop)
    task.spawn(promptWatch)
    task.spawn(missionLoop)
    task.delay(3, syncFarm)
else
    S.status = "Lobby"
    task.spawn(lobbyLoop)
end
UI.notify("Attack on Titan Revolution loaded")
