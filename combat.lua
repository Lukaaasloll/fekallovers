-- combat.lua — auto-kill bosses / mobs / Vicious / Wild Windy / Stick Bug + Auto Ant Challenge.
-- Self-starting: a supervisor runs the loop whenever any combat toggle is on.
-- While fighting, C.busy = true so the farm loop pauses (no fighting over movement).
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local Move, A, S, Cfg = req("movement"), req("actions"), req("state"), req("config")
local Hive = req("hive")
local C = { running = false, busy = false, fieldOverride = nil, skipUntil = {} }
local function on() return C.running and (not getgenv or getgenv().PollenixSID == SID) end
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
-- boss loot: walk over every token that dropped around where it died (tokens are picked up on
-- touch), nearest first, until none are left within reach or ~20 s passed
local function grabLoot(pos)
    if not pos then return end
    local t0, visited = os.clock(), {}
    while on() and S.alive() and os.clock() - t0 < 20 do
        local col = workspace:FindFirstChild("Collectibles")
        local _, root = S.char()
        if not (col and root) then break end
        local best, bd
        for _, c in ipairs(col:GetChildren()) do
            local part = c:IsA("BasePart") and c or c:FindFirstChildWhichIsA("BasePart")
            if part and not visited[c] and (part.Position - pos).Magnitude < 60 then
                local d = (part.Position - root.Position).Magnitude
                if not bd or d < bd then best, bd = c, d end
            end
        end
        if not best then break end
        visited[best] = true
        local part = best:IsA("BasePart") and best or best:FindFirstChildWhichIsA("BasePart")
        if part then
            pcall(Move.tweenTo, Vector3.new(part.Position.X, root.Position.Y, part.Position.Z))
            task.wait(0.08)
        end
    end
end

local function attack(mon, maxTime, noLoot, force)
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
    -- Coconut Crab throws coconuts at where you are: keep circling over the field so they miss
    -- (verified: hovering still got the player killed in ~30 s and the crab reset to full health)
    local CIRCLE_R, CIRCLE_SPEED = 20, 22          -- studs, studs per second
    while on() and alive(mon) and S.alive() and (force or wanted(mon)) do
        local _, root = S.char()
        if not root then break end
        local goal = mon.root.Position + up
        if crabSpot then
            -- its hits take ~65% health about every 20 s: below 70% back off, heal to 95%, come back
            -- (two hits in a row killed the player and reset the crab)
            local _, _, hum = S.char()
            if hum then
                local frac = hum.Health / math.max(1, hum.MaxHealth)
                if frac < 0.7 then C.crabRetreat = true elseif frac >= 0.95 then C.crabRetreat = false end
            end
            if C.crabRetreat then
                -- leaving the field heals the crab to full and despawns it, so heal high above the field instead
                goal = crabSpot + Vector3.new(0, 45, 0)
            else
                local a = (os.clock() - t0) * CIRCLE_SPEED / CIRCLE_R
                goal = crabSpot + Vector3.new(math.cos(a) * CIRCLE_R, 0, math.sin(a) * CIRCLE_R)
            end
        end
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
        task.wait(crabSpot and 0.05 or 0.2)
    end
    local _, root = S.char()
    if root then hold(root, false) end
    -- drop down and grab the loot where it died
    if not noLoot and C.running and S.alive() and mon.root then
        local pos = mon.root.Position
        Move.tweenTo(pos)
        task.wait(0.8)            -- tokens pop out a moment after the kill
        grabLoot(pos)
    end
end

-- Commando Chick / King Beetle: fight on foot like a normal player - stand near the boss just
-- outside its reach, back off when it walks in, close up when it walks away, and side-step when it
-- charges/lunges at you. No flying, no circling.
local function kite(mon, maxTime)
    local t0 = os.clock()
    local rr = reach(mon)
    local near, far = rr + 4, rr + 14
    local _, root = S.char()
    if root and (root.Position - mon.root.Position).Magnitude > far + 30 then
        local away = (root.Position - mon.root.Position)
        away = Vector3.new(away.X, 0, away.Z)
        away = away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)
        Move.tweenTo(mon.root.Position + away * (near + 4))
    end
    local side = 1
    while on() and alive(mon) and S.alive() and wanted(mon) do
        local _, r, hum = S.char()
        if not (r and hum) then break end
        local bp = mon.root.Position
        local me = Vector3.new(r.Position.X, 0, r.Position.Z)
        local flat = me - Vector3.new(bp.X, 0, bp.Z)
        local d = flat.Magnitude
        local dir = d > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
        local v = mon.root.AssemblyLinearVelocity
        v = Vector3.new(v.X, 0, v.Z)
        local y = r.Position.Y
        if v.Magnitude > 18 and v.Unit:Dot(-dir) > 0.6 then
            -- it's charging at us: step out of its line to the side
            local perp = Vector3.new(-dir.Z, 0, dir.X) * side
            side = -side
            hum:MoveTo(Vector3.new(me.X, y, me.Z) + perp * 14)
            task.wait(0.6)
        elseif d < near then
            hum:MoveTo(Vector3.new(bp.X, y, bp.Z) + dir * (near + 5))      -- too close: back off
        elseif d > far then
            hum:MoveTo(Vector3.new(bp.X, y, bp.Z) + dir * (near + 5))      -- drifted away: close up
        else
            hum:MoveTo(r.Position)                                          -- good spot: stand still
        end
        pcall(A.collect)
        if os.clock() - t0 > (maxTime or 300) then break end
        task.wait(0.15)
    end
    -- grab the loot where it died
    if C.running and S.alive() and mon.root and not alive(mon) then
        local pos = mon.root.Position
        Move.tweenTo(pos)
        task.wait(0.8)
        grabLoot(pos)
    end
end
local function dodges(mon) return has(mon.name, "Commando Chick") or has(mon.name, "King Beetle") end

-- simple mobs: no fighting moves at all - just farm the field they live in; they spawn when you
-- are near, walk to you and the bees kill them. Field = where a live wanted mob is, else the
-- field of a READY spawner (its TimerLabel is hidden while ready).
local MOB_SPAWNERS = {
    Ladybug = { "Ladybug", "Mushroom" }, ["Rhino Beetle"] = { "Rhino", "PineappleBeetle" },
    Spider = { "Spider" }, Mantis = { "Mantis" }, Scorpion = { "RoseBush" }, Werewolf = { "Werewolf" },
}
local function fieldOf(pos)
    local fz = workspace:FindFirstChild("FlowerZones"); if not fz then return nil end
    local best, bd
    for _, f in ipairs(fz:GetChildren()) do
        if f:IsA("BasePart") then
            if math.abs(pos.X - f.Position.X) <= f.Size.X / 2 and math.abs(pos.Z - f.Position.Z) <= f.Size.Z / 2 then
                return f.Name
            end
            local d = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(f.Position.X, 0, f.Position.Z)).Magnitude
            if not bd or d < bd then best, bd = f.Name, d end
        end
    end
    return best
end
local spawnerSkip, mobVisit = {}, {}
local function readySpawner(names)
    local ms = workspace:FindFirstChild("MonsterSpawners"); if not ms then return end
    for _, sp in ipairs(ms:GetChildren()) do
        for _, n in ipairs(names) do
            if sp.Name:find(n, 1, true) and os.clock() >= (spawnerSkip[sp] or 0) then
                local tl = sp:FindFirstChild("TimerLabel", true)
                if tl and not tl.Visible then
                    local ok, pos = pcall(function() return sp:IsA("BasePart") and sp.Position or sp:GetPivot().Position end)
                    if ok and pos then return sp, pos end
                end
            end
        end
    end
end
local function mobField(list, mobsOk)
    if not mobsOk then return nil end
    for _, m in ipairs(list) do
        if wanted(m) == "mob" then return fieldOf(m.root.Position) end
    end
    for name, pats in pairs(MOB_SPAWNERS) do
        if Cfg.flags["mob_" .. name] then
            local sp, pos = readySpawner(pats)
            if sp then
                -- went there and nothing spawned for 45 s? leave that spawner alone for 10 min
                mobVisit[sp] = mobVisit[sp] or os.clock()
                if os.clock() - mobVisit[sp] > 45 then spawnerSkip[sp] = os.clock() + 600; mobVisit[sp] = nil
                else return fieldOf(pos) end
            end
        end
    end
    return nil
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
    -- the boss spawns when you enter its Territory (e.g. Coconut Crab: the Coconut Field), not at the
    -- spawner marker (that one sits outside the field) - verified in game
    local terr = sp:FindFirstChild("Territory")
    local tv = terr and terr.Value
    if tv and tv:IsA("BasePart") then return tv.Position end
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
                    while on() and os.clock() - t0 < 12 do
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
    while on() and os.clock() - t0 < 240 do
        local target
        for _, m in ipairs(monsters()) do if has(m.name, "Ant") then target = m; break end end
        if target then
            lastSeen = os.clock()
            attack(target, 10, true, true)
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
    while on() do
        -- a Robo Bear Challenge round owns the character: no mob fields / boss fights meanwhile
        local core = getgenv and getgenv().Pollenix
        if core and core.roboRound then
            C.fieldOverride, C.busy = nil, false
            task.wait(1)
        else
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
            if kind and kind ~= "mob" and os.clock() >= (C.skipUntil[base] or 0) then
                -- Stump Snail sits in its stump: no hovering, just farm Stump Field until it dies
                if has(m.name, "Stump Snail") then snail = m
                elseif not target then target = m end
            end
        end
        C.snail = snail ~= nil
        C.fieldOverride = (snail and "Stump Field") or mobField(list, mobsOk)
        if target and S.alive() then
            C.busy = true
            -- a long boss fight (Commando Chick blocks a lot at higher levels) shouldn't stall the
            -- farm for half an hour: after 12 min on one monster, farm 10 min and come back
            -- (boss HP is saved, so nothing is lost)
            local base = target.name:gsub("%s*%(.*$", "")
            if C.fightName ~= base then C.fightName, C.fightStart = base, os.clock() end
            if dodges(target) then kite(target) else attack(target) end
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
        end -- not in a Robo round
        task.wait(0.2)
    end
    C.busy = false
end

function C.start() if not on() then task.spawn(C.run) end end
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
