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
-- after a teleport the queued loader can run before the game has finished loading or even created LocalPlayer
if not game:IsLoaded() then game.Loaded:Wait() end
local plr = Players.LocalPlayer
while not plr do task.wait(0.1) plr = Players.LocalPlayer end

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
        autoStart = false, map = "Shiganshina", difficulty = "Best", afterMission = "Retry", bestCap = 0, bestWins = 0,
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

-- events for the SSB Discord bot (it tails this file): {"type":..., "game":..., "time":...}
local EVENT_FILE = "Pollenix_bridge/ssb_events.txt"
local function ssbEvent(t)
    t.game = "Attack on Titan Revolution"
    t.time = os.time()
    pcall(function()
        local line = Http:JSONEncode(t) .. "\n"
        if appendfile and isfile and isfile(EVENT_FILE) then appendfile(EVENT_FILE, line) else writefile(EVENT_FILE, line) end
    end)
end

local Remotes = RS:WaitForChild("Assets", 20) and RS.Assets:WaitForChild("Remotes", 20)
local GET = Remotes and Remotes:WaitForChild("GET", 10)
local POST = Remotes and Remotes:WaitForChild("POST", 10)
local function invoke(...) local a = { ... } local ok, r = pcall(function() return GET:InvokeServer(unpack(a)) end) return ok and r end
local function fire(...) local a = { ... } pcall(function() POST:FireServer(unpack(a)) end) end

-- the lobby (Town Central) and the start menu are the only non-mission places; titans load a moment after the map
local LOBBY_PLACES = { [14916516914] = true, [13379208636] = true }
local IN_MISSION = not LOBBY_PLACES[game.PlaceId] or workspace:FindFirstChild("Titans") ~= nil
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
                        -- remember how "Best" did: a failed (timed-out) run lowers the cap, 3 wins in a row raise it again
                        local state = ""
                        pcall(function() state = plr.PlayerGui.Interface.Rewards.Main.Info.State.Text end)
                        local diff = workspace:GetAttribute("Difficulty")
                        local idx = table.find(REAL_DIFFS, diff or "")
                        local kills = "?"
                        pcall(function() kills = plr.PlayerGui.Interface.Rewards.Main.Info.Main.Stats.Kills.Amount.Text end)
                        ssbEvent({ type = "mission", state = state, difficulty = diff, kills = kills,
                            map = workspace:GetAttribute("Map") or "?" })
                        if F.difficulty == "Best" and idx then
                            if state:find("FAILED") then
                                F.bestCap = math.min(idx + 1, #REAL_DIFFS)  -- REAL_DIFFS goes hardest -> easiest
                                F.bestWins = 0
                                UI.notify(("%s failed - next run one difficulty lower"):format(diff), 6)
                            elseif state:find("COMPLETED") then
                                F.bestWins = (F.bestWins or 0) + 1
                                if F.bestWins >= 3 and (F.bestCap or 0) > 1 then F.bestCap = F.bestCap - 1 F.bestWins = 0 end
                            end
                            save()
                        end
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
            ssbEvent({ type = "prompt", expires = os.time() + 18 })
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
local SKIP = setmetatable({}, { __mode = "k" })  -- titans left for later (too many passes without a kill)
local function pick(hrp)
    local best, bd
    local tf = workspace:FindFirstChild("Titans")
    if not tf then return end
    for _, t in ipairs(tf:GetChildren()) do
        local hb = t:FindFirstChild("Hitboxes")
        local n = hb and hb:FindFirstChild("Hit") and hb.Hit:FindFirstChild("Nape")
        if n and aliveTitan(t) and not t:GetAttribute("Grabbing") and not ((SKIP[t] or 0) > os.clock()) then
            local d = (n.Position - hrp.Position).Magnitude
            if not bd or d < bd then best, bd = t, d end
        end
    end
    return best
end

-- movement: "approach" flies to a run-up point next to the nape, "dash" passes straight through the nape fast
-- (the server scales nape damage with your speed, so standing still in the nape does nothing on harder missions)
local F = { mode = "approach", target = nil, nape = nil, a = nil, b = nil, dir = nil, passes = 0 }
local function runUp(hrp)
    -- the run-up offset is chosen once per pass and kept relative to the nape, so the point does not slide around
    -- with you (that made the character orbit the titan)
    local n = F.nape
    if not F.off then
        local away = hrp.Position - n.Position
        away = Vector3.new(away.X, 0, away.Z)
        if away.Magnitude < 1 then away = Vector3.new(1, 0, 0) end
        if plr:GetAttribute("PX_Legit") then
            local side = away.Unit:Cross(Vector3.yAxis) * math.random(-12, 12)
            F.off = away.Unit * math.random(30, 55) + side + Vector3.new(0, math.random(8, 22), 0)
        else
            F.off = away.Unit * 40 + Vector3.new(0, 12, 0)
        end
    end
    return n.Position + F.off
end
local function step(dt)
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
            -- cruise above the rooftops while far away, drop down to the run-up point only when close
            local flat = Vector3.new(F.a.X - hrp.Position.X, 0, F.a.Z - hrp.Position.Z)
            if flat.Magnitude > 60 then
                local cruise = math.max(F.a.Y + 45, math.min(hrp.Position.Y, F.a.Y + 200))
                goal = Vector3.new(hrp.Position.X, cruise, hrp.Position.Z) + flat.Unit * math.min(flat.Magnitude, 80)
            end
        end
        local off = goal - hrp.Position
        local speed = plr:GetAttribute("PX_FarmSpeed") or 150
        if legit then speed = math.min(speed, 105) * (0.9 + 0.2 * math.noise(os.clock() * 0.5)) end
        local step = math.min(off.Magnitude, speed * dt)
        local pos = off.Magnitude > 0.5 and (hrp.Position + off.Unit * step) or F.a
        local look = legit and Vector3.new(off.X, 0, off.Z) or (F.nape.Position - pos)
        if look.Magnitude < 0.1 then look = hrp.CFrame.LookVector end
        hrp.CFrame = CFrame.lookAt(pos, pos + look.Unit)
        hrp.AssemblyLinearVelocity = off.Magnitude > 0.5 and off.Unit * speed or Vector3.zero
        if (F.a - hrp.Position).Magnitude < 3 then
            F.off = nil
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
end
local mv = RunService.Heartbeat:Connect(function(dt)
    local ok, err = pcall(step, dt)
    plr:SetAttribute("PX_FarmMode", F.mode .. (F.nape and ("/%.0f"):format((F.nape.Position - (plr.Character and plr.Character.PrimaryPart and plr.Character.PrimaryPart.Position or F.nape.Position)).Magnitude) or "/-"))
    if not ok then plr:SetAttribute("PX_FarmErr", tostring(err)) end
end)

local obj
local function tick()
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
            F.target = pick(hrp) or F.target
            F.nape = F.target and F.target.Hitboxes.Hit.Nape
            F.mode = "approach"
            F.off = nil
            F.passes = 0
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
            -- a titan that shrugs off many passes (armoured / special) is left for later
            F.passes = F.passes + 1
            if F.passes >= 8 and F.target then
                SKIP[F.target] = os.clock() + 25
                local nxt = pick(hrp)
                if nxt then F.target, F.nape, F.passes, F.off = nxt, nxt.Hitboxes.Hit.Nape, 0, nil end
            end
            task.wait(0.15)
        else
            task.wait(0.05)
        end
    else
        plr:SetAttribute("PX_FarmNote", obj and "no character" or "game client object not found")
        task.wait(0.5)
    end
end
while plr:GetAttribute("PX_Farm") do
    plr:SetAttribute("PX_FarmTick", (plr:GetAttribute("PX_FarmTick") or 0) + 1)
    local ok, err = pcall(tick)
    if not ok then plr:SetAttribute("PX_FarmErr", tostring(err)) task.wait(0.5) end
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
    local list = { F.difficulty }
    if F.difficulty == "Best" then
        list = {}
        for i = math.max(F.bestCap or 0, 1), #REAL_DIFFS do list[#list + 1] = REAL_DIFFS[i] end
    end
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
    local tf = workspace:WaitForChild("Titans", 90)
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
        -- the character Actor appears a little after the map; (re)start the farm until it is running there
        if F.autoFarm and not plr:GetAttribute("PX_FarmActor") then pcall(syncFarm) end
        local tf2 = titans()
        if tf2 then
            local n = 0
            for _, t in ipairs(tf2:GetChildren()) do if t:IsA("Model") and titanAlive(t) then n = n + 1 end end
            if F.autoFarm then
                S.status = ("%s: %d alive, swings %d, sent %d, kills %d %s"):format(F.legit and "Legit farm" or "Farm", n, plr:GetAttribute("PX_FarmSwings") or 0,
                    plr:GetAttribute("PX_FarmSent") or 0, plr:GetAttribute("PX_FarmKills") or 0,
                    (plr:GetAttribute("PX_FarmNote") or "") .. " " .. tostring(plr:GetAttribute("PX_FarmMode") or "") .. " t" .. tostring(plr:GetAttribute("PX_FarmTick") or 0) .. " " .. tostring(plr:GetAttribute("PX_FarmErr") or ""))
            else
                S.status = n .. " titans alive"
            end
        end
    end
end

local UIS = game:GetService("UserInputService")
---------------------------------------------------------------- UI (Pollenix look, organised like Tekkit Hub: Main / Farm / Lobby / Other)
local LUI = loadstring(game:HttpGet(BASE .. "games/lib_ui.lua"), "=lib_ui")()
local win = LUI.window("Pollenix", "Attack on Titan Revolution", "PollenixAOTR")
if not win.tab then function win:tab(name) self:section(name) end end  -- older lib_ui without tabs
local function T(text, key, after)
    return win:toggle(text, function() return F[key] end, function(v) F[key] = v save() if after then task.spawn(after) end end)
end

win:tab("Main")
T("Titan ESP", "esp", applyEsp)
T("Auto Grab Escape", "escape")
T("Blade Refill", "bladeRefill")
T("Anti-Injury", "antiInjury")
T("Nape Extend", "extend", applyNapes)
win:slider("Nape Multi (x10%)", 1, 20, function() return math.floor(F.extendMulti * 10 + 0.5) end,
    function(v) F.extendMulti = v / 10 save() if F.extend then applyNapes() end end)
T("Nape Visible", "napeVisible", applyNapes)
T("Extend Eren Weakpoint", "erenExtend", applyEren)

win:tab("Farm")
T("Auto Farm", "autoFarm", syncFarm)
T("Legit Mode", "legit", syncFarm)
win:info("Legit Mode: ODM-like speeds, a different run-up every pass, short pauses after kills, flies over buildings instead of through them.")
T("Auto Retry", "autoRetry")
win:choice("After a mission", { "Retry", "Lobby" }, function() return F.afterMission end, function(v) F.afterMission = v save() end)
win:slider("Dash Speed (damage)", 120, 320, function() return F.dashSpeed end, function(v) F.dashSpeed = v save() syncFarm() end)
win:slider("Fly Speed", 60, 200, function() return F.farmSpeed end, function(v) F.farmSpeed = v save() syncFarm() end)
win:button("TP To Refill", tpRefill)
win:info("These features are in testing and may ban you, use at your own risk.")

win:tab("Lobby")
local mapBtn, diffBtn
mapBtn = win:button("Map: " .. F.map, function()
    local i = table.find(MAPS, F.map) or 0
    F.map = MAPS[i % #MAPS + 1] save()
    mapBtn.Text = "Map: " .. F.map
end)
diffBtn = win:button("Difficulty: " .. F.difficulty, function()
    local i = table.find(DIFFS, F.difficulty) or 0
    F.difficulty = DIFFS[i % #DIFFS + 1] save()
    diffBtn.Text = "Difficulty: " .. F.difficulty
end)
T("Auto Start Mission", "autoStart")
win:button("Start Mission Now", function()
    if IN_MISSION then UI.notify("You are already in a mission") return end
    startMission()
end)
win:info("Best = the highest difficulty you have unlocked. With After a mission = Lobby, every run goes back here and Auto Start picks the map and difficulty.")

win:tab("Other")
win:button("Check ShadowBan", shadowban)
T("Anti-AFK", "antiAfk", function() if F.antiAfk then antiAfk() end end)
win:info("RightShift or ; hides the window. Settings are saved and carry over between missions.\nWhen the game asks if you are still playing, you answer it - Pollenix only warns you.")

conn(UIS.InputEnded:Connect(function(i)
    if i.KeyCode == Enum.KeyCode.RightShift then win.frame.Visible = not win.frame.Visible end
end))
local w = { destroy = function() pcall(function() win:destroy() end) end }
win.onClose = function() if S.running then S.stop() end end

---------------------------------------------------------------- start
S.syncFarm, S.applyAll, S.save = syncFarm, function() applyEsp() applyNapes() applyEren() end, save

---------------------------------------------------------------- API for the SSB Discord bot (bridge jobs call handle)
local function answerPrompt()
    -- the person tapped "YES" in Discord: press the game's own YES button for them
    local yes
    pcall(function() yes = plr.PlayerGui.Interface.Playing.Yes end)
    if not (yes and yes.Parent.Visible) then return false, "no question on screen (already answered or timed out)" end
    local ok = pcall(function()
        if firesignal then firesignal(yes.MouseButton1Click)
        else for _, c in ipairs(getconnections(yes.MouseButton1Click)) do c:Fire() end end
    end)
    task.wait(0.3)
    return ok and not yes.Parent.Visible, ok and "answered YES" or "could not press the button"
end
env.PollenixSSB = {
    game = "Attack on Titan Revolution",
    handle = function(cmd, arg)
        if cmd == "status" then
            local lines = {}
            local h = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
            lines[#lines + 1] = (IN_MISSION and ("Mission: %s %s"):format(workspace:GetAttribute("Map") or "?", workspace:GetAttribute("Difficulty") or "") or "In the lobby")
            lines[#lines + 1] = "Status: " .. tostring(S.status)
            lines[#lines + 1] = ("Level %s, streak %s, HP %s"):format(tostring(plr:GetAttribute("Level")), tostring(plr:GetAttribute("Streak")),
                h and math.floor(h.Health) or "?")
            lines[#lines + 1] = ("Auto Farm %s%s, Auto Retry %s, after mission: %s, Auto Start %s (%s, %s)"):format(
                F.autoFarm and "on" or "off", F.legit and " (legit)" or "", F.autoRetry and "on" or "off", F.afterMission,
                F.autoStart and "on" or "off", F.map, F.difficulty)
            if plr:GetAttribute("Prompt") == true then lines[#lines + 1] = "⚠ The game is asking if you are still playing!" end
            return { ok = true, game = env.PollenixSSB.game, lines = lines }
        elseif cmd == "farm" then
            F.autoFarm = arg == true save() syncFarm()
            return { ok = true, text = "Auto Farm " .. (F.autoFarm and "on" or "off") }
        elseif cmd == "legit" then
            F.legit = arg == true save() syncFarm()
            return { ok = true, text = "Legit Mode " .. (F.legit and "on" or "off") }
        elseif cmd == "retry" then
            if not IN_MISSION then return { ok = false, text = "Not in a mission" } end
            invoke("Functions", "Retry", "Add")
            return { ok = true, text = "Voted to retry" }
        elseif cmd == "lobby" then
            if not IN_MISSION then return { ok = false, text = "Already in the lobby" } end
            fire("Functions", "Teleport")
            return { ok = true, text = "Going to the lobby" }
        elseif cmd == "start" then
            if IN_MISSION then return { ok = false, text = "Already in a mission" } end
            return { ok = startMission(), text = S.status }
        elseif cmd == "yes" then
            local ok, why = answerPrompt()
            return { ok = ok, text = why }
        end
        return { ok = false, text = "This command does not apply to " .. env.PollenixSSB.game }
    end,
}
function S.stop()
    S.running = false
    plr:SetAttribute("PX_Farm", nil)
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    S.conns = {}
    pcall(function() w.destroy() end)
end

task.spawn(function()
    while alive() do
        pcall(function() win.subtitle.Text = S.status end)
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
