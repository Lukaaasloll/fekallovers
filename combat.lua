-- combat.lua — auto-kill bosses / mobs / Vicious / Wild Windy / Stick Bug + Auto Ant Challenge.
-- Self-starting: a supervisor runs the loop whenever any combat toggle is on.
-- While fighting, C.busy = true so the farm loop pauses (no fighting over movement).
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local Move, A, S, Cfg = req("movement"), req("actions"), req("state"), req("config")
local Hive = req("hive")
local C = { running = false, busy = false, fieldOverride = nil, skipUntil = {} }
local lastStinger, lastAnt = 0, 0

-- level from the model name ("Vicious Bee (Lvl 9)") or a Level attribute
local function levelOf(m)
    local lv = tonumber(tostring(m.Name):match("[Ll][Vv][Ll]%.?%s*(%d+)"))
    if not lv then pcall(function() local v = m:FindFirstChild("Level"); lv = v and tonumber(v.Value) end) end
    if not lv then pcall(function() lv = tonumber(m:GetAttribute("Level")) end) end
    return lv
end

-- live monsters in workspace.Monsters
local function monsters()
    local out = {}
    local folder = workspace:FindFirstChild("Monsters")
    if not folder then return out end
    for _, m in ipairs(folder:GetChildren()) do
        local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
        local hum = m:FindFirstChildOfClass("Humanoid")
        if root and (not hum or hum.Health > 0) then
            out[#out + 1] = { model = m, root = root, hum = hum, name = m.Name, lvl = levelOf(m) }
        end
    end
    return out
end

local function has(name, sub) return name:lower():find(sub:lower(), 1, true) ~= nil end
local function inRange(lv, lo, hi)
    if not lv then return true end
    return lv >= (tonumber(lo) or 1) and lv <= (tonumber(hi) or 999)
end

local BOSSES = { "Crab", "Commando Chick", "King Beetle", "Tunnel Bear", "Mondo Chick", "Stump Snail" }
local MOBS = { "Ladybug", "Rhino Beetle", "Spider", "Mantis", "Scorpion", "Werewolf" }

-- is this monster something we're told to kill? returns kind ("boss","mob","special") or nil
local function wanted(m)
    local f = Cfg.flags
    for _, b in ipairs(BOSSES) do if f["boss_" .. b] and has(m.name, b) then return "boss" end end
    if f.vicious and has(m.name, "Vicious") and inRange(m.lvl, f.viciousMin, f.viciousMax) then return "special" end
    if f.windy and has(m.name, "Windy") and inRange(m.lvl, f.windyMin, f.windyMax) then return "special" end
    if f.stickbug and has(m.name, "Stick Bug") and inRange(m.lvl, f.stickMin, f.stickMax) then return "special" end
    for _, n in ipairs(MOBS) do if f["mob_" .. n] and has(m.name, n) then return "mob" end end
    return nil
end

-- "Only Kill When All Available": every enabled mob type must be alive before we go
local function allMobsUp(list)
    for _, n in ipairs(MOBS) do
        if Cfg.flags["mob_" .. n] then
            local up = false
            for _, m in ipairs(list) do if has(m.name, n) then up = true; break end end
            if not up then return false end
        end
    end
    return true
end

local function alive(mon)
    if not (mon.root and mon.root.Parent) then return false end
    if mon.hum then return mon.hum.Health > 0 end
    return mon.model.Parent ~= nil
end

-- attack radius from the monster's Config (Coconut Crab 25, Stump Snail 15); unknown -> 25
local function reach(mon)
    local r
    pcall(function() r = mon.model.Config.AttackRadius.Value end)
    return tonumber(r) or 25
end

-- keep the player floating at a point (BodyVelocity hold, like Macroware hovering)
local function hold(root, on)
    local bv = root:FindFirstChild("KSHold")
    if on and not bv then
        bv = Instance.new("BodyVelocity")
        bv.Name = "KSHold"; bv.MaxForce = Vector3.new(9e9, 9e9, 9e9); bv.Velocity = Vector3.zero
        bv.Parent = root
    elseif not on and bv then
        bv:Destroy()
    end
end

-- attack one monster: hover above it OUT of its attack radius, bees do the damage
local function attack(mon, maxTime, noLoot)
    local t0 = os.clock()
    local f = Cfg.flags
    local useStinger =
        (f.stingerboss and f.stingerBoss and f.stingerBoss ~= "" and has(mon.name, f.stingerBoss))
        or (f.windystinger and has(mon.name, "Windy"))
    local up = Vector3.new(0, reach(mon) + 12, 0)
    -- Coconut Crab: hover still in the air over the middle of Coconut Field (it can't reach up there)
    local crabSpot
    if has(mon.name, "Coconut Crab") then
        local fz = workspace:FindFirstChild("FlowerZones")
        local cf = fz and fz:FindFirstChild("Coconut Field")
        if cf then crabSpot = cf.Position + up end
    end
    while C.running and alive(mon) and S.alive() do
        local _, root = S.char()
        if not root then break end
        local goal = mon.root.Position + up
        if crabSpot then goal = crabSpot end
        if (root.Position - goal).Magnitude > 8 then
            hold(root, false)
            Move.tweenTo(goal)
        end
        hold(root, true)
        root.CFrame = CFrame.new(goal) * (root.CFrame - root.CFrame.Position)
        if useStinger and os.clock() - lastStinger > 20 then
            pcall(A.useActive, "Stinger"); lastStinger = os.clock()
        end
        if os.clock() - t0 > (maxTime or 300) then break end
        task.wait(0.2)
    end
    local _, root = S.char()
    if root then hold(root, false) end
    -- drop down and grab the loot where it died
    if not noLoot and C.running and S.alive() and mon.root then
        Move.tweenTo(mon.root.Position)
        for _ = 1, 10 do if not C.running then break end pcall(A.collect); task.wait(0.2) end
    end
end

-- bosses only spawn when you come to their spawner: when the timer is up, fly there and wait
-- {menu name, MonsterTimes / MonsterSpawners key, respawn cooldown s}
local SPAWNERS = {
    { "Crab", "CoconutCrab", 129600 },
    { "Tunnel Bear", "TunnelBear", 172800 },
    { "Commando Chick", "Commando Chick", 1800 },
    { "Stump Snail", "StumpSnail", 345600 },
    { "King Beetle", "King Beetle Cave", 86400 },
}
local nextTry = {}

local function spawnerPos(key)
    local ms = workspace:FindFirstChild("MonsterSpawners")
    local sp = ms and ms:FindFirstChild(key)
    if not sp then return end
    local ok, pos = pcall(function() return sp:IsA("BasePart") and sp.Position or sp:GetPivot().Position end)
    return ok and pos or nil
end

local function bossReady(key, cd)
    local st = Hive.stats(30)
    local last = st and st.MonsterTimes and tonumber(st.MonsterTimes[key])
    return (not last) or (last + cd <= os.time())
end

-- returns true if it went somewhere (the main loop then looks for the spawned boss)
local function visitSpawner(list)
    for _, b in ipairs(SPAWNERS) do
        local name, key, cd = b[1], b[2], b[3]
        if Cfg.flags["boss_" .. name] and os.clock() >= (nextTry[key] or 0) and bossReady(key, cd) then
            local present = false
            for _, m in ipairs(list) do if has(m.name, name) then present = true end end
            if not present then
                local pos = spawnerPos(key)
                if pos then
                    nextTry[key] = os.clock() + 600  -- didn't spawn? try again in 10 min
                    C.busy = true
                    Move.tweenTo(pos + Vector3.new(0, 4, 0))
                    local t0 = os.clock()
                    while C.running and os.clock() - t0 < 12 do
                        for _, m in ipairs(monsters()) do if has(m.name, name) then return true end end
                        task.wait(0.5)
                    end
                    C.busy = false
                end
            end
        end
    end
    return false
end

-- Auto Ant Challenge: fly to the pad, start it, fight the ants until they stop coming
function C.antChallenge()
    local toys = workspace:FindFirstChild("Toys")
    local pad = toys and toys:FindFirstChild("Ant Challenge")
    local part = pad and (pad:IsA("BasePart") and pad or pad:FindFirstChildWhichIsA("BasePart", true))
    if not part then return end
    C.busy = true
    Move.tweenTo(part.Position + Vector3.new(0, 4, 0)); task.wait(0.5)
    if Cfg.flags.sparkstaff then pcall(A.equip, "Spark Staff", "Tool") end
    pcall(A.antChallenge)
    task.wait(18) -- "Spend 1 Ant Pass to Play" countdown, must stay on the pad
    local t0, lastSeen = os.clock(), os.clock()
    while C.running and os.clock() - t0 < 240 do
        local target
        for _, m in ipairs(monsters()) do if has(m.name, "Ant") then target = m; break end end
        if target then
            lastSeen = os.clock()
            attack(target, 10, true)
        else
            pcall(A.collect)
            if os.clock() - lastSeen > 15 then break end
            task.wait(0.5)
        end
    end
    if Cfg.flags.sparkstaff and Cfg.flags.defaultTool then pcall(A.equip, Cfg.flags.defaultTool, "Tool") end
    C.busy = false
end

function C.run()
    C.running = true
    while C.running do
        if Cfg.flags.antchallenge and os.clock() - lastAnt > 600 then
            lastAnt = os.clock()
            C.antChallenge()
        end
        local list = monsters()
        local target, snail
        local mobsOk = (not Cfg.flags.killallavail) or allMobsUp(list)
        for _, m in ipairs(list) do
            local kind = wanted(m)
            local base = m.name:gsub("%s*%(.*$", "")   -- "Commando Chick (Lvl 14)" -> "Commando Chick"
            if kind and (kind ~= "mob" or mobsOk) and os.clock() >= (C.skipUntil[base] or 0) then
                -- Stump Snail sits in its stump: no hovering, just farm Stump Field until it dies
                if has(m.name, "Stump Snail") then snail = m
                elseif not target then target = m end
            end
        end
        C.fieldOverride = snail and "Stump Field" or nil
        if target and S.alive() then
            C.busy = true
            -- a long boss fight (Commando Chick blocks a lot at higher levels) shouldn't stall the
            -- farm for half an hour: after 12 min on one monster, farm 10 min and come back
            -- (boss HP is saved, so nothing is lost)
            local base = target.name:gsub("%s*%(.*$", "")
            if C.fightName ~= base then C.fightName, C.fightStart = base, os.clock() end
            attack(target)
            if alive(target) and os.clock() - C.fightStart > 720 then
                C.skipUntil[base] = os.clock() + 600
                C.fightName = nil
            end
            if not alive(target) then C.fightName = nil end
            C.busy = false
        elseif S.alive() and visitSpawner(list) then
            -- boss spawned at its spawner; next loop picks it up as target
        else
            C.busy = false
            task.wait(1)
        end
        task.wait(0.2)
    end
    C.busy = false
end

function C.start() if not C.running then task.spawn(C.run) end end
function C.stop() C.running = false; C.busy = false; C.fieldOverride = nil end
function C.anyEnabled()
    local f = Cfg.flags
    if f.vicious or f.windy or f.stickbug or f.antchallenge then return true end
    for k, v in pairs(f) do if v and (k:sub(1, 4) == "mob_" or k:sub(1, 5) == "boss_") then return true end end
    return false
end

-- supervisor: run the combat loop exactly while some combat toggle is on
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if C.anyEnabled() then C.start() elseif C.running then C.stop() end
        task.wait(1)
    end
end)

return C
end
