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

local UI = {}
function UI.notify(text, dur)
    pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Pollenix", Text = text, Duration = dur or 5 }) end)
end

local CFG_FILE = "Pollenix_aotr.json"
local S = {
    running = true, conns = {}, status = "Idle",
    flags = {
        esp = false, napeVisible = false, extend = false, extendMulti = 1, erenExtend = false,
        escape = true, bladeRefill = true, antiInjury = false, autoRetry = false, antiAfk = true,
        autoFarm = false, legit = false, farmSpeed = 150, dashSpeed = 220,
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
local function findObj()
    for _, v in ipairs(getgc(true)) do
        if type(v) == "table" and type(rawget(v, "Modules")) == "table" and type(rawget(v, "Cache")) == "table" and rawget(v, "Loadout") ~= nil then
            return v
        end
    end
end
local function aliveTitan(t)
    local h = t and t.Parent and t:FindFirstChildOfClass("Humanoid")
    return h and h.Health > 0
end
local function pick(hrp)
    local best, bd
    local tf = workspace:FindFirstChild("Titans")
    if not tf then return end
    for _, t in ipairs(tf:GetChildren()) do
        local hb = t:FindFirstChild("Hitboxes")
        local n = hb and hb:FindFirstChild("Hit") and hb.Hit:FindFirstChild("Nape")
        if n and aliveTitan(t) and not t:GetAttribute("Grabbing") then
            local d = (n.Position - hrp.Position).Magnitude
            if not bd or d < bd then best, bd = t, d end
        end
    end
    return best
end

-- movement: "approach" flies to a run-up point next to the nape, "dash" passes straight through the nape fast
-- (the server scales nape damage with your speed, so standing still in the nape does nothing on harder missions)
local F = { mode = "approach", target = nil, nape = nil, a = nil, b = nil, dir = nil }
local function runUp(hrp)
    local n = F.nape
    local away = hrp.Position - n.Position
    away = Vector3.new(away.X, 0, away.Z)
    if away.Magnitude < 1 then away = Vector3.new(1, 0, 0) end
    if plr:GetAttribute("PX_Legit") then
        -- a fresh, slightly different run-up for every pass
        F.ru = F.ru or { d = math.random(30, 55), h = math.random(8, 22), side = math.random(-12, 12) }
        local side = away.Unit:Cross(Vector3.yAxis) * F.ru.side
        return n.Position + away.Unit * F.ru.d + side + Vector3.new(0, F.ru.h, 0)
    end
    return n.Position + away.Unit * 40 + Vector3.new(0, 12, 0)
end
local mv = RunService.Heartbeat:Connect(function(dt)
    if not plr:GetAttribute("PX_Farm") or not (F.nape and F.nape.Parent) then return end
    local c = plr.Character
    local hrp = c and c.PrimaryPart
    if not hrp then return end
    for _, p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide = false end end
    local legit = plr:GetAttribute("PX_Legit")
    if F.mode == "idle" then
        -- legit: short breather after a kill, drifting gently instead of freezing in the air
        hrp.AssemblyLinearVelocity = Vector3.new(math.sin(os.clock() * 1.7) * 4, math.sin(os.clock() * 2.3) * 2, math.cos(os.clock() * 1.3) * 4)
        hrp.CFrame = hrp.CFrame + hrp.AssemblyLinearVelocity * dt
        return
    end
    if F.mode == "approach" then
        F.a = runUp(hrp)
        local goal = F.a
        if legit then
            -- go over buildings instead of through them: climb until the straight line is clear
            local rp = RaycastParams.new()
            rp.FilterType = Enum.RaycastFilterType.Exclude
            rp.FilterDescendantsInstances = { c, workspace:FindFirstChild("Titans") }
            local dir = F.a - hrp.Position
            if dir.Magnitude > 5 and workspace:Raycast(hrp.Position, dir, rp) then
                goal = Vector3.new(hrp.Position.X, math.max(hrp.Position.Y, F.a.Y) + 30, hrp.Position.Z) + dir.Unit * 10
            end
        end
        local off = goal - hrp.Position
        local speed = plr:GetAttribute("PX_FarmSpeed") or 150
        if legit then speed = math.min(speed, 105) * (0.9 + 0.2 * math.noise(os.clock() * 0.5)) end
        local step = math.min(off.Magnitude, speed * dt)
        local pos = off.Magnitude > 0.5 and (hrp.Position + off.Unit * step) or F.a
        hrp.CFrame = CFrame.lookAt(pos, legit and (pos + off.Unit) or F.nape.Position)
        hrp.AssemblyLinearVelocity = off.Magnitude > 0.5 and off.Unit * speed or Vector3.zero
        if (F.a - hrp.Position).Magnitude < 3 then
            F.ru = nil
            F.dir = (F.nape.Position - hrp.Position).Unit
            F.b = F.nape.Position + F.dir * 25
            F.mode = "dash"
            F.dashStart = os.clock()
        end
    elseif F.mode == "dash" then
        -- keep aiming at the (moving) nape until we are through it
        local toN = F.nape.Position - hrp.Position
        if toN:Dot(F.dir) > 0 then F.dir = toN.Unit; F.b = F.nape.Position + F.dir * 25 end
        local off = F.b - hrp.Position
        local speed = plr:GetAttribute("PX_DashSpeed") or 220
        if legit then speed = math.min(speed, 175) end
        local step = math.min(off.Magnitude, speed * dt)
        hrp.CFrame = CFrame.lookAt(hrp.Position + off.Unit * step, hrp.Position + off.Unit * (step + 1))
        hrp.AssemblyLinearVelocity = off.Unit * speed
        if off.Magnitude < 2 or os.clock() - F.dashStart > 1.5 then F.mode = "approach" end
    end
end)

local obj
while plr:GetAttribute("PX_Farm") do
    local c = plr.Character
    local hrp = c and c.PrimaryPart
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    obj = obj or findObj()
    if hrp and hum and obj then
        plr:SetAttribute("PX_FarmNote", nil)
        if not aliveTitan(F.target) then
            if F.target then
                plr:SetAttribute("PX_FarmKills", (plr:GetAttribute("PX_FarmKills") or 0) + 1)
                if plr:GetAttribute("PX_Legit") then
                    F.mode = "idle"
                    task.wait(1 + math.random() * 2.2)
                end
            end
            F.target = pick(hrp)
            F.nape = F.target and F.target.Hitboxes.Hit.Nape
            F.mode = "approach"
        end
        if F.mode == "dash" and F.nape then
            -- wind up at the start of the pass, release while going through the nape
            plr:SetAttribute("PX_FarmSwings", (plr:GetAttribute("PX_FarmSwings") or 0) + 1)
            local zones = obj.Modules.Zones
            pcall(obj.Modules.ODMG.M1, obj, false)
            local t0 = os.clock()
            while F.mode == "dash" and F.nape and F.nape.Parent and (F.nape.Position - hrp.Position).Magnitude > math.max(F.nape.Size.X, F.nape.Size.Z) / 2 + 3 and os.clock() - t0 < 1.2 do
                RunService.Heartbeat:Wait()
            end
            pcall(obj.Modules.Input.Slash, obj, hrp, hum)
            task.wait(0.06)
            local hitList = zones and zones.Hit or {}
            if F.nape and F.nape.Parent and (F.nape.Position - hrp.Position).Magnitude < math.max(F.nape.Size.X, F.nape.Size.Z) + 6 and not table.find(hitList, F.nape) then
                table.insert(hitList, F.nape)
                pcall(obj.Send, obj, "Hitboxes", "Register", F.nape, zones and zones.Time_Difference or 0.25)
                plr:SetAttribute("PX_FarmSent", (plr:GetAttribute("PX_FarmSent") or 0) + 1)
            end
            while F.mode == "dash" do task.wait() end
            task.wait(0.15)
        else
            task.wait(0.05)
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
    plr:SetAttribute("PX_DashSpeed", F.dashSpeed)
    plr:SetAttribute("PX_Legit", F.legit or nil)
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
                S.status = ("%s: %d alive, swings %d, sent %d, kills %d %s"):format(F.legit and "Legit farm" or "Farm", n, plr:GetAttribute("PX_FarmSwings") or 0,
                    plr:GetAttribute("PX_FarmSent") or 0, plr:GetAttribute("PX_FarmKills") or 0, plr:GetAttribute("PX_FarmNote") or "")
            else
                S.status = n .. " titans alive"
            end
        end
    end
end

---------------------------------------------------------------- UI (laid out like Tekkit Hub: dark panel, tabs on the left,
-- option boxes in two columns with a red/green toggle square, Close -> small reopen button, RightShift / ; toggles)
local UIS = game:GetService("UserInputService")
local function make(class, props, parent)
    local x = Instance.new(class)
    for k, v in pairs(props or {}) do x[k] = v end
    if parent then x.Parent = parent end
    return x
end
local function round(o, r) make("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function stroke(o, t, c) return make("UIStroke", { Thickness = t or 2, Color = c or Color3.new(1, 1, 1) }, o) end
local BOLD = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local RED, GREEN = Color3.fromRGB(171, 0, 0), Color3.fromRGB(0, 200, 0)

local guiRoot = (gethui and gethui()) or game:GetService("CoreGui")
pcall(function() local o = guiRoot:FindFirstChild("PollenixAOTR") if o then o:Destroy() end end)
pcall(function() local o = guiRoot:FindFirstChild("PollenixAOTR_Open") if o then o:Destroy() end end)
local gui = make("ScreenGui", { Name = "PollenixAOTR", DisplayOrder = 999, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
if not pcall(function() gui.Parent = guiRoot end) or not gui.Parent then gui.Parent = plr:WaitForChild("PlayerGui") end
local openGui = make("ScreenGui", { Name = "PollenixAOTR_Open", DisplayOrder = 999, ResetOnSpawn = false, Enabled = false })
openGui.Parent = gui.Parent

local main = make("Frame", { Name = "main", Size = UDim2.fromOffset(600, 360), Position = UDim2.new(0.6, -100, 0.3, 0),
    BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.25, BorderSizePixel = 0, Active = true }, gui)
round(main, 25) stroke(main, 2)

local function box(parent, pos, size, name)
    local f = make("Frame", { Name = name or "box", Position = pos, Size = size, BackgroundColor3 = Color3.fromRGB(41, 41, 41), BorderSizePixel = 0 }, parent)
    round(f, 16) stroke(f, 1)
    return f
end
local function label(parent, text, size, pos, ts)
    return make("TextLabel", { Text = text, FontFace = BOLD, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0,
        TextScaled = not ts, TextSize = ts or 14, TextWrapped = true, BackgroundTransparency = 1, Size = size or UDim2.fromScale(1, 1),
        Position = pos or UDim2.new() }, parent)
end

-- header: title, status, mode
local title = box(main, UDim2.fromOffset(12, 10), UDim2.fromOffset(160, 40), "title")
label(title, "Pollenix Hub", UDim2.new(1, -12, 1, -8), UDim2.fromOffset(6, 4))
local statusBox = box(main, UDim2.fromOffset(182, 10), UDim2.fromOffset(406, 40), "status")
local statusLabel = label(statusBox, "...", UDim2.new(1, -16, 1, 0), UDim2.fromOffset(8, 0), 14)
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

-- drag by the header area
do
    local dragging, start, startPos
    local grip = make("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), ZIndex = 0 }, main)
    conn(grip.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, start, startPos = true, i.Position, main.Position
        end
    end))
    conn(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - start
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
    conn(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end))
end

-- pages + left tab column
local pages, tabStrokes = {}, {}
local function showPage(name)
    for n, p in pairs(pages) do p.Visible = n == name end
    for n, s in pairs(tabStrokes) do s.Color = n == name and Color3.new(1, 1, 1) or Color3.fromRGB(100, 100, 100) end
end
local tabY = 62
local function tab(name, cb)
    local f = box(main, UDim2.fromOffset(12, tabY), UDim2.fromOffset(100, 44), name .. "B")
    tabStrokes[name] = f:FindFirstChildOfClass("UIStroke")
    local b = make("TextButton", { Text = name, FontFace = BOLD, TextScaled = true, TextColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1, Size = UDim2.new(1, -10, 1, -14), Position = UDim2.fromOffset(5, 7) }, f)
    conn(b.Activated:Connect(cb or function() showPage(name) end))
    tabY = tabY + 54
    return b
end
local function page(name)
    local p = make("Frame", { Name = name, BackgroundTransparency = 1, Position = UDim2.fromOffset(124, 62), Size = UDim2.new(1, -136, 1, -74), Visible = false }, main)
    make("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, 44), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }, p)
    pages[name] = p
    return p
end
local order = 0
local function cell(p)
    order = order + 1
    local f = make("Frame", { BackgroundTransparency = 1, LayoutOrder = order }, p)
    round(f, 12) stroke(f, 2)
    return f
end
-- option with the red/green square on the right (like Tekkit's toggles)
local toggles = {}
local function opt(p, text, key, after)
    local f = cell(p)
    label(f, text, UDim2.new(0.68, -8, 0.8, 0), UDim2.new(0, 8, 0.1, 0)).TextXAlignment = Enum.TextXAlignment.Left
    local sq = make("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = F[key] and GREEN or RED, BorderSizePixel = 0,
        Size = UDim2.new(0.22, 0, 0.72, 0), Position = UDim2.new(0.74, 0, 0.14, 0) }, f)
    round(sq, 8)
    local function paint() sq.BackgroundColor3 = F[key] and GREEN or RED end
    toggles[#toggles + 1] = paint
    conn(sq.Activated:Connect(function()
        F[key] = not F[key] save() paint()
        if after then task.spawn(after) end
    end))
    return f
end
-- option with a number box (Tekkit's "Nape Multi")
local function numBox(p, text, key, lo, hi, after)
    local f = cell(p)
    label(f, text, UDim2.new(0.68, -8, 0.8, 0), UDim2.new(0, 8, 0.1, 0)).TextXAlignment = Enum.TextXAlignment.Left
    local tb = make("TextBox", { Text = tostring(F[key]), FontFace = BOLD, TextSize = 14, TextColor3 = Color3.new(0, 0, 0),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ClearTextOnFocus = false,
        Size = UDim2.new(0.24, 0, 0.72, 0), Position = UDim2.new(0.73, 0, 0.14, 0) }, f)
    round(tb, 8)
    conn(tb.FocusLost:Connect(function()
        local v = tonumber(tb.Text)
        if v and v >= lo and v <= hi then F[key] = v save() if after then task.spawn(after) end
        else UI.notify(("%s: put a value between %s and %s"):format(text, lo, hi)) end
        tb.Text = tostring(F[key])
    end))
    return f
end
-- plain action / cycle button
local function action(p, text, cb)
    local f = cell(p)
    local b = make("TextButton", { Text = text, FontFace = BOLD, TextScaled = true, TextColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0.7, 0), Position = UDim2.new(0, 8, 0.15, 0) }, f)
    conn(b.Activated:Connect(function() task.spawn(cb, b) end))
    return b
end
local function note(p, text)
    local f = cell(p)
    local l = label(f, text, UDim2.new(1, -12, 1, -6), UDim2.fromOffset(6, 3), 11)
    l.TextColor3 = Color3.fromRGB(255, 200, 120)
    return f
end

-- Main
local pMain = page("Main")
opt(pMain, "Titan ESP", "esp", applyEsp)
opt(pMain, "Auto Grab Escape", "escape")
opt(pMain, "Nape Extend", "extend", applyNapes)
opt(pMain, "Blade Refill", "bladeRefill")
numBox(pMain, "Nape Multi", "extendMulti", 0, 2, function() if F.extend then applyNapes() end end)
opt(pMain, "Anti-Injury", "antiInjury")
opt(pMain, "Nape Visible", "napeVisible", applyNapes)
opt(pMain, "Extend Eren Weakpoint", "erenExtend", applyEren)

-- Farm (Tekkit's "Testing" page)
local pFarm = page("Farm")
opt(pFarm, "Auto Farm", "autoFarm", syncFarm)
opt(pFarm, "Legit Mode", "legit", syncFarm)
opt(pFarm, "Auto Retry", "autoRetry")
local afterBtn = action(pFarm, "After Mission: " .. F.afterMission, function(b)
    F.afterMission = F.afterMission == "Retry" and "Lobby" or "Retry" save()
    b.Text = "After Mission: " .. F.afterMission
end)
numBox(pFarm, "Fly Speed", "farmSpeed", 60, 200, syncFarm)
numBox(pFarm, "Dash Speed", "dashSpeed", 120, 320, syncFarm)
action(pFarm, "TP To Refill", tpRefill)
opt(pFarm, "Anti-AFK", "antiAfk", function() if F.antiAfk then antiAfk() end end)
note(pFarm, "These features are in testing and may ban you, use at your own risk.")
note(pFarm, "Legit Mode: ODM speeds, pauses, flies over walls.")

-- Lobby
local pLobby = page("Lobby")
action(pLobby, "Map: " .. F.map, function(b)
    local i = table.find(MAPS, F.map) or 0
    F.map = MAPS[i % #MAPS + 1] save()
    b.Text = "Map: " .. F.map
end)
action(pLobby, "Difficulty: " .. F.difficulty, function(b)
    local i = table.find(DIFFS, F.difficulty) or 0
    F.difficulty = DIFFS[i % #DIFFS + 1] save()
    b.Text = "Difficulty: " .. F.difficulty
end)
opt(pLobby, "Auto Start Mission", "autoStart")
action(pLobby, "Start Mission Now", function()
    if IN_MISSION then UI.notify("You are already in a mission") return end
    startMission()
end)
note(pLobby, "Best = highest difficulty you have unlocked.")
note(pLobby, "After Mission = Lobby lets Auto Start pick it.")

tab("Main")
tab("Farm")
tab("Lobby")
tab("ShadowBan", function() task.spawn(shadowban) end)
tab("Close", function() gui.Enabled = false openGui.Enabled = true end)
showPage("Main")

-- small reopen button (top right, like Tekkit's "Open")
local ob = make("Frame", { Size = UDim2.fromOffset(110, 40), Position = UDim2.new(1, -130, 0, 60), BackgroundColor3 = Color3.new(0, 0, 0),
    BackgroundTransparency = 0.3, BorderSizePixel = 0 }, openGui)
round(ob, 12) stroke(ob, 2)
local obb = make("TextButton", { Text = "Pollenix", FontFace = BOLD, TextScaled = true, TextColor3 = Color3.new(1, 1, 1),
    BackgroundTransparency = 1, Size = UDim2.new(1, -12, 1, -10), Position = UDim2.fromOffset(6, 5) }, ob)
conn(obb.Activated:Connect(function() gui.Enabled = true openGui.Enabled = false end))
conn(UIS.InputEnded:Connect(function(i, gp)
    if i.KeyCode == Enum.KeyCode.RightShift or (not gp and i.KeyCode == Enum.KeyCode.Semicolon) then
        gui.Enabled = not gui.Enabled
        openGui.Enabled = not gui.Enabled
    end
end))
local w = { destroy = function() pcall(function() gui:Destroy() end) pcall(function() openGui:Destroy() end) end }

---------------------------------------------------------------- start
S.syncFarm, S.applyAll, S.save = syncFarm, function() applyEsp() applyNapes() applyEren() end, save
function S.stop()
    S.running = false
    plr:SetAttribute("PX_Farm", nil)
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    pcall(function() w.destroy() end)
end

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
