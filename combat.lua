-- combat.lua — auto-kill bosses / mobs / Vicious / Wild Windy / Stick Bug + Auto Ant Challenge.
-- Self-starting: a supervisor runs the loop whenever any combat toggle is on.
-- While fighting, C.busy = true so the farm loop pauses (no fighting over movement).
return function(req)
local SID = getgenv and getgenv().AstraSID  -- a newer inject stops this copy's loops
local Move, A, S, Cfg = req("movement"), req("actions"), req("state"), req("config")
-- Combat travel owns its movement; on-foot bosses use separate routines after arrival.
local function flyTo(p) return (Move.flyFor or Move.fly or Move.tweenTo)(p) end
local Hive = req("hive")
local Report = req("nightreport")
local C = { running = false, busy = false, fieldOverride = nil, skipUntil = {} }
local FarmBoss = req("farmboss")
local BossStatus = req("boss_status").new(os.clock)
local Windy = req("windy")
local FieldBounds = req("fieldbounds")
local BattleTokens = req("battle_tokens")
local WalkSpeed,Pickup = req("walkspeed"),req("pickup")
local function farmOwns(name)
    local priority = C.farmPriority
    local core = getgenv and getgenv().Astra
    return priority and core and core.farmOn and not core.stopped and not core.paused and not core.converting
        and not core.roboRound and core.requestedField and core.requestedField()==priority.field
        and (not name or priority.name:find(name,1,true)~=nil)
end
-- A menu reload on the same client must not cancel an active recovery break.
local previous = getgenv and getgenv().Astra
for name,deadline in pairs(previous and previous.Combat and previous.Combat.skipUntil or {}) do
    if type(deadline) == "number" and deadline > os.clock() then C.skipUntil[name] = deadline end
end
local function on() return C.running and (not getgenv or getgenv().AstraSID == SID) end
local Flight = req("bossflight")
local Commando = req("commando")
local function flyBoss(goal, via, name)
    return Move.flyDirect(goal, via, function()
        return on() and S.alive() and (not name or Cfg.flags["boss_" .. name] or farmOwns(name))
    end, name == "Crab" and via and 1.5 or 0)
end
-- the trip TO a fight: a Walk account walks there (the walk uses the Red Cannon and the glider when the place is
-- far or up high, owner 27.12: "ať tam chodí, i kdyby to mělo být někde, kam se nedostane, použije cannon"),
-- then the last few studs the exact way (spawners sit in the air). Tween accounts fly as before.
local function groundUnder(p)
    local params = RaycastParams.new()
    local char = game:GetService("Players").LocalPlayer.Character
    params.FilterDescendantsInstances = { char, workspace:FindFirstChild("Collectibles"), workspace:FindFirstChild("Monsters") }
    params.FilterType = Enum.RaycastFilterType.Exclude
    local hit = workspace:Raycast(p + Vector3.new(0, 2, 0), Vector3.new(0, -120, 0), params)
    return hit and (hit.Position + Vector3.new(0, 3, 0)) or p
end
local function approach(goal, name)
    if Move.method == "Walk" and Move.walkFor then
        local walked=Move.walkFor(groundUnder(goal))
        if walked==false then return false end
        if not on() or not S.alive() then return false end
        local p = S.position()
        if p and (p - goal).Magnitude < 4 then return true end
    end
    if name then return flyBoss(goal, nil, name) end
    return flyTo(goal)
end
local lastStinger = 0
local Hook do local ok, w = pcall(req, "webhook"); Hook = ok and w or nil end
C.kills, C.deaths = {}, {}
for _,death in ipairs(previous and previous.Combat and previous.Combat.deaths or {}) do
    if os.clock() - death.t < 3600 then table.insert(C.deaths, death) end
end
previous = nil
-- Keep the recent death history through a reload so repeat failures back off.
-- (before this, Tunnel Bear killed the player 9 times in a minute and the loop kept going back)
pcall(function()
    local plr = game:GetService("Players").LocalPlayer
    local g = getgenv and getgenv() or {}
    if g.AstraDeathConn then pcall(function() g.AstraDeathConn:Disconnect() end) end
    -- the last ~20 s of every fight (where we were, HP, the nearest monsters and who they chase), written
    -- to Pollenix_bridge/death_<fight><account>.txt when we die in it: the alt died to King Beetle three
    -- times with no clue (not even inside the on-foot fight - its black box stayed empty)
    local trail = {}
    task.spawn(function()
        while getgenv and getgenv().AstraSID == SID do
            if C.busy then
                pcall(function()
                    local ch = plr.Character
                    local r = ch and ch:FindFirstChild("HumanoidRootPart")
                    local h = ch and ch:FindFirstChildOfClass("Humanoid")
                    if not r then return end
                    local ms = {}
                    for _, m in ipairs(workspace.Monsters:GetChildren()) do
                        local mr = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
                        if mr and (mr.Position - r.Position).Magnitude < 120 then
                            local tg = m:FindFirstChild("Target")
                            ms[#ms + 1] = ("%s d%.0f ->%s"):format(m.Name, (mr.Position - r.Position).Magnitude, tostring(tg and tg.Value))
                        end
                    end
                    trail[#trail + 1] = ("%s %s hp %d me (%.0f,%.0f,%.0f) | %s"):format(os.date("%H:%M:%S"), tostring(C.fightName),
                        h and h.Health or -1, r.Position.X, r.Position.Y, r.Position.Z, table.concat(ms, "; "))
                    if #trail > 80 then table.remove(trail, 1) end
                end)
            end
            task.wait(0.25)
        end
    end)
    local function watch(char)
        local hum = char:WaitForChild("Humanoid", 10)
        if hum then hum.Died:Connect(function()
            if getgenv and getgenv().AstraSID ~= SID then return end
            Report.record("player","all","deaths")
            if C.busy and C.activeTarget then
                Report.record("bosses", C.activeTarget, "deaths")
                table.insert(C.deaths, { t = os.clock(), name = C.activeTarget })
                if writefile then
                    local tag = (getgenv and getgenv().AstraAcctTag) or ""
                    pcall(writefile, "Pollenix_bridge/death_" .. tostring(C.activeTarget):gsub("[^%w]", "") .. tag .. ".txt",
                        os.date("%Y-%m-%d %H:%M:%S died fighting ") .. tostring(C.activeTarget) .. "\n" .. table.concat(trail, "\n"))
                end
            end
        end) end
    end
    if plr.Character then task.spawn(watch, plr.Character) end
    g.AstraDeathConn = plr.CharacterAdded:Connect(watch)
end)
local function deathGuard(name)
    local n = 0
    for _, d in ipairs(C.deaths) do if d.name == name and os.clock() - d.t < 3600 then n = n + 1 end end
    -- one death: leave it alone for 30 min (going straight back just dies again), the second: 3 hours
    if n >= 1 then
        local mins = n >= 2 and 180 or 30
        C.skipUntil[name] = os.clock() + mins * 60
        C.lastError = os.date("%H:%M ") .. "died to " .. name .. " - skipping it for " .. mins .. " min"
        if n >= 2 then
            for i = #C.deaths,1,-1 do
                if C.deaths[i].name == name then table.remove(C.deaths,i) end
            end
        end
        return true
    end
end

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
-- Boss attacks show a red warning disk (ParticleTools.MakeWarningDisk) ~2.5 s before they land:
-- the Coconut Crab's coconuts are r=22 disks aimed at the player (height does not matter, verified:
-- 28 studs above the disk still took 67 health). Record hostile disks (friendly ones have a colour)
-- so the fight loops can stay out of them.
C.hazards = C.hazards or {}
pcall(function()
    local PT = require(game.ReplicatedStorage.ParticleTools)
    local g = getgenv and getgenv() or {}
    if not g.AstraDiskHook then
        local orig = PT.MakeWarningDisk
        g.AstraDiskHook = orig
        PT.MakeWarningDisk = function(pos, r, dur, color, ...)
            local hz = g.AstraHazards
            if hz and color == nil and typeof(pos) == "Vector3" then
                hz[#hz + 1] = { pos = pos, r = tonumber(r) or 20, untilT = os.clock() + (tonumber(dur) or 2.6) + 0.5 }
            end
            return orig(pos, r, dur, color, ...)
        end
    end
    g.AstraHazards = C.hazards
end)

local function flat(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
-- is a point clear of every live warning disk (with a margin)?
local function safe(p, margin)
    local now, hz = os.clock(), C.hazards
    for i = #hz, 1, -1 do
        local h = hz[i]
        if h.untilT < now then table.remove(hz, i)
        elseif flat(p, h.pos) < h.r + (margin or 6) then return false end
    end
    return true
end
-- goal if it is safe, else the nearest safe point around it (inside box = {center, half size} if given)
local function dodge(goal, from, box)
    if safe(goal) then return goal end
    local best, bestD
    for _, d in ipairs({ 15, 30, 45, 60 }) do
        for k = 0, 15 do
            local a = k * math.pi / 8
            local p = goal + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
            local inside = not box or (math.abs(p.X - box[1].X) <= box[2].X and math.abs(p.Z - box[1].Z) <= box[2].Z)
            if inside and safe(p) then
                local dd = (p - from).Magnitude
                if not bestD or dd < bestD then best, bestD = p, dd end
            end
        end
        if best then return best end
    end
    return goal
end
C.safe, C.dodge = safe, dodge

local function inRange(lv, lo, hi)
    if not lv then return true end
    return lv >= (tonumber(lo) or 1) and lv <= (tonumber(hi) or 999)
end

local BOSSES = { "Crab", "Commando Chick", "King Beetle", "Tunnel Bear", "Mondo Chick", "Stump Snail" }
local MOBS = { "Ladybug", "Rhino Beetle", "Spider", "Mantis", "Scorpion", "Werewolf" }

-- is it OUR monster? On a shared server other players' bosses (their Coconut Crab, ...) are in the same
-- Monsters folder. A monster that names its target/owner (ObjectValue or attribute "Target"/"Owner") must
-- name us; a boss whose spawn timer says we already killed ours is someone else's.
local plr = game:GetService("Players").LocalPlayer
local BOSS_KEY = { Crab = { "CoconutCrab", 129600 }, ["Tunnel Bear"] = { "TunnelBear", 172800 },
    ["Stump Snail"] = { "StumpSnail", 345600 }, ["King Beetle"] = { "King Beetle Cave", 86400 } }
local function mine(m)
    local model = m.model
    local ours = S.mobTarget(model)
    if ours ~= nil then return ours end
    -- nobody targeted yet (Target = nil): another player's monster can stand there too (a server with
    -- HONZE2222 / the main: the alt walked into someone else's King Beetle and died). Ours matches OUR spawner:
    -- the spawner shows our level for it (King Beetle Cave: 7 on the alt) and ours isn't on cooldown.
    local mt = model:FindFirstChild("MonsterType")
    local kind = mt and mt:IsA("StringValue") and mt.Value or nil
    local sp, spD
    pcall(function()
        for _, s in ipairs(workspace.MonsterSpawners:GetChildren()) do
            local smt = s:FindFirstChild("MonsterType")
            if smt and kind and smt.Value == kind then
                local ok, pos = pcall(function() return s:IsA("BasePart") and s.Position or s:GetPivot().Position end)
                local d = ok and (pos - m.root.Position).Magnitude
                if d and (not spD or d < spD) then sp, spD = s, d end
            end
        end
    end)
    if sp then
        local lv = sp:FindFirstChild("MonsterLevel")
        local ml = m.lvl or (model:FindFirstChild("Level") and tonumber(model.Level.Value))
        if lv and tonumber(lv.Value) and ml and tonumber(ml) ~= tonumber(lv.Value) then return false end
        local st = Hive.stats(30)
        local last = st and st.MonsterTimes and tonumber(st.MonsterTimes[sp.Name])
        local cd
        pcall(function() cd = tonumber(model.Config.RespawnCooldown.Value) end)
        cd = cd or (sp:FindFirstChild("Cooldown") and tonumber(sp.Cooldown.Value))
        if last and cd and os.time() - last < cd - 30 then return false end   -- ours is still respawning
    end
    for name, k in pairs(BOSS_KEY) do
        if has(m.name, name) then
            local st = Hive.stats(30)
            local last = st and st.MonsterTimes and tonumber(st.MonsterTimes[k[1]])
            -- we killed ours less than its respawn time ago: this one isn't ours
            if last and os.time() - last < k[2] - 60 then return false end
        end
    end
    return true
end

-- is this monster something we're told to kill? returns kind ("boss","mob","special") or nil
local function wanted(m)
    if Move.method == "Walk" and has(m.name,"Commando Chick") and Commando.vinesClosed() then
        local p = S.position()
        if not p or Commando.outside(p,Commando.arena()) then return nil end
    end
    if not mine(m) then return nil end
    if farmOwns(m.name:gsub("%s*%(.*$", "")) then return "boss" end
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
local function reach(mon, fallback)
    local r
    pcall(function() r = mon.model.Config.AttackRadius.Value end)
    return tonumber(r) or fallback or 25
end

-- keep the player floating (BodyVelocity hold, like Macroware hovering)
local function hold(root, on)
    local bv = root:FindFirstChild("KSHold")
    if on and not bv then
        bv = Instance.new("BodyVelocity")
        bv.Name = "KSHold"; bv.MaxForce = Vector3.new(9e9, 9e9, 9e9); bv.Velocity = Vector3.zero
        bv.P = 3000
        bv.Parent = root
    elseif not on then
        if bv then bv:Destroy() end
        local g = root:FindFirstChild("KSGyro"); if g then g:Destroy() end
    end
end

-- smooth combat flight: no CFrame jumps - the hold's velocity pulls the character toward the goal
-- (full speed far away, slowing down as it gets close, so it glides in without overshooting)
-- and a gyro turns it smoothly to face where it's going (or `face`, e.g. the boss)
local function steer(root, goal, maxSpeed, face)
    hold(root, true)
    local bv = root:FindFirstChild("KSHold")
    local d = goal - root.Position
    local dist = d.Magnitude
    local speed = math.min(maxSpeed or 60, dist * 5)
    bv.Velocity = dist > 0.3 and d.Unit * speed or Vector3.zero
    local look = face and (face - root.Position) or d
    look = Vector3.new(look.X, 0, look.Z)
    if look.Magnitude > 1 then
        local g = root:FindFirstChild("KSGyro")
        if not g then
            g = Instance.new("BodyGyro"); g.Name = "KSGyro"
            g.MaxTorque = Vector3.new(0, 4e5, 0); g.P = 6000; g.D = 400
            g.Parent = root
        end
        g.CFrame = CFrame.lookAt(root.Position, root.Position + look)
    end
end

-- attack one monster: hover above it OUT of its attack radius, bees do the damage
-- boss loot: walk over every token that dropped around where it died (tokens are picked up on
-- touch), nearest first, until none are left within reach or ~20 s passed
local function grabLoot(pos, radius, maxTime, box, dropsOnly, walkOnly)
    if not pos then return end
    radius, maxTime = radius or 70, maxTime or 60
    -- dropsOnly (mob fields): only what the mobs dropped - item tokens that were there within 3 s of the
    -- start. Bee ability tokens keep popping up on a field forever, and chasing them kept us there for
    -- the whole maxTime instead of going back to farming (told by the user)
    local Tok = req("tokens")
    local born, startAt = {}, os.clock()
    local function isDrop(c)
        if not dropsOnly then return true end
        if not born[c] then born[c] = os.clock() end
        if born[c] - startAt > 3 then return false end
        local name = Tok.name(c)
        return name == nil or Tok.items[name] == true
    end
    -- walk over EVERY token around the kill: nearest first, re-try ones we passed but didn't pick up
    -- (up to 3 times), and keep waiting while drops are still popping out - stop only once nothing has
    -- been left to grab for 3 s (or after maxTime)
    local t0, tries, idleSince = os.clock(), {}, nil
    while on() and S.alive() and os.clock() - t0 < maxTime do
        local col = workspace:FindFirstChild("Collectibles")
        local _, root = S.char()
        if not (col and root) then break end
        local best, bd
        for _, c in ipairs(col:GetChildren()) do
            local part = c:IsA("BasePart") and c or c:FindFirstChildWhichIsA("BasePart")
            if part and (tries[c] or 0) < 3 and Tok.available(part) and isDrop(c)
                and (Vector3.new(part.Position.X - pos.X, 0, part.Position.Z - pos.Z)).Magnitude < radius
                and (not box or (math.abs(part.Position.X - pos.X) <= box.X / 2 + 3 and math.abs(part.Position.Z - pos.Z) <= box.Z / 2 + 3
                    and math.abs(part.Position.Y - pos.Y) < 12)) then
                local d = (part.Position - root.Position).Magnitude
                if not bd or d < bd then best, bd = c, d end
            end
        end
        if best then
            idleSince = nil
            tries[best] = (tries[best] or 0) + 1
            local part = best:IsA("BasePart") and best or best:FindFirstChildWhichIsA("BasePart")
            if part then
                -- walk through the tokens like a player (picked up on touch); fly only when it's far
                -- or high above / below us (a ledge)
                local _, r2, hum = S.char()
                local far = (part.Position - root.Position).Magnitude > 60 or math.abs(part.Position.Y - root.Position.Y) > 12
                if walkOnly and not hum then break end
                if not walkOnly and (far or not hum) then
                    pcall(flyTo, part.Position)
                else
                    Pickup.walk(part,{char=S.char,timeout=2,active=function()
                        local _,r=S.char()
                        return on() and S.alive() and r==r2
                    end})
                end
                -- on to the next one straight away (picked up on touch; a missed one comes up again)
            end
        else
            idleSince = idleSince or os.clock()
            if os.clock() - idleSince > 1.5 then break end
            task.wait(0.1)
        end
    end
end

local fieldOf   -- defined further down (mob spawners)
local mobFieldVisit
-- after a kill: the game's own MonsterTypes say how the loot drops. "FieldScatter" (Coconut Crab,
-- Mondo Chick, verified) spreads it over the whole field, so sweep the field the boss died in;
-- anything else drops around the body
local lootTypes = {}
local function lootTypeOf(mon)
    local base = mon.name:gsub("%s*%(.*$", "")
    if lootTypes[base] == nil then
        lootTypes[base] = false
        pcall(function()
            local t = require(game:GetService("ReplicatedStorage").MonsterTypes[base])
            lootTypes[base] = t.LootDropType or false
        end)
    end
    return lootTypes[base]
end
local function afterKill(mon, pos, radius, maxTime)
    if not pos then return end
    if lootTypeOf(mon) == "FieldScatter" then
        local fz = workspace:FindFirstChild("FlowerZones")
        local name = fieldOf and fieldOf(pos)
        local f = fz and name and fz:FindFirstChild(name)
        if f then
            local c = f.Position
            flyTo(c)
            task.wait(1.5)
            grabLoot(c, math.max(f.Size.X, f.Size.Z) / 2 + 10, 90)
            return
        end
    end
    flyTo(pos)
    task.wait(0.8)            -- tokens pop out a moment after the kill
    grabLoot(pos, radius, maxTime, nil, true)
end

-- too strong for your bees? measure its HP over 40 s; if killing it would take > 20 min, give up and leave it
-- for 2 h (verified: Lvl 12 Coconut Crab 250k HP at ~60 HP/s, Lvl 14 Commando Chick 500k at ~290 HP/s)
local function tooStrong(mon, st)
    if not (mon.hum and mon.hum.MaxHealth > 0) then return false end
    if not st.at then st.at, st.hp = os.clock(), mon.hum.Health; return false end
    if os.clock() - st.at < 40 then return false end
    -- it healed (reset) meanwhile: that says nothing about our damage, measure again
    if mon.hum.Health > st.hp + 1 then st.at, st.hp = os.clock(), mon.hum.Health; return false end
    local rate = (st.hp - mon.hum.Health) / (os.clock() - st.at)
    local left = rate > 0 and mon.hum.Health / rate or math.huge
    st.at, st.hp = os.clock(), mon.hum.Health
    if left <= 1200 then return false end
    local base = mon.name:gsub("%s*%(.*$", "")
    C.skipUntil[base] = os.clock() + 7200
    C.lastError = os.date("%H:%M ") .. ("%s too strong for now (~%s min to kill) - skipping it for 2 h")
        :format(base, left == math.huge and "?" or tostring(math.floor(left / 60)))
    return true
end

local function approachCrab()
    local zones = workspace:FindFirstChild("FlowerZones")
    local field = zones and zones:FindFirstChild("Coconut Field")
    local from = S.position()
    if not field or not from then return false end
    if Move.method=="Walk" and Move.walkFor and (math.abs(from.X-field.Position.X)>field.Size.X/2
        or math.abs(from.Z-field.Position.Z)>field.Size.Z/2 or from.Y<field.Position.Y-8) then
        Move.walkFor(field.Position)
        if not on() or not S.alive() then return false end
        from=S.position()
        if not from or math.abs(from.X-field.Position.X)>field.Size.X/2
            or math.abs(from.Z-field.Position.Z)>field.Size.Z/2 or from.Y<field.Position.Y-8 then return false end
    end
    local territories = workspace:FindFirstChild("Territories")
    local territory = territories and territories:FindFirstChild("CoconutTerritory")
    local npcs = workspace:FindFirstChild("NPCs")
    local shrine = npcs and npcs:FindFirstChild("Wind Shrine")
    local goal, via = Flight.crab(field, territory, shrine, from)
    if not via and (goal-from).Magnitude < 4 then return true end
    return flyBoss(goal, via, "Crab")
end

local crabPad   -- the invisible platform over the Coconut Field (Coconut Crab "Above" style)
-- landing on the pad = every kind of flying off: no hold/gyro, no leftover move velocity, tween cancelled,
-- normal humanoid state - you just stand (and can walk) on the platform
local function releaseFlight(root, hum)
    hold(root, false)
    for _, n in ipairs({ "KSMove", "KSHold", "KSGyro" }) do local o = root:FindFirstChild(n); if o then o:Destroy() end end
    -- cancels a running tween and switches the flight noclip off (halt on + off = reset, nothing stays blocked)
    pcall(function() Move.halt(true); Move.halt(false) end)
    Move._gen = (Move._gen or 0) + 1                   -- any trip still running gives up
    root.Anchored = false
    if hum then
        hum.PlatformStand = false
        hum:Move(Vector3.zero,false)
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.Running) end)
    end
    root.AssemblyLinearVelocity = Vector3.zero
end
-- on the crab platform: walk over the tokens next to you (owner 27.12: "dá se ten avatar dát ještě trošku k těm
-- tokenům" - they popped up a few studs away and stayed there). Only tokens at platform height, inside the field box,
-- within 30 studs and off warning disks, so you never step off the pad or out of the field.
local TokMod
local function crabTokens(root, hum, box)
    if Cfg.flags.crabTokens == false or not (root and hum and box) then return end
    TokMod = TokMod or req("tokens")
    local col = workspace:FindFirstChild("Collectibles")
    if not col then return end
    local cur = C.crabTokPart
    if cur and cur.Parent and TokMod.available(cur) and os.clock() - (C.crabTokAt or 0) < 2.5 then return end
    local best, bd
    for _, c in ipairs(col:GetChildren()) do
        local part = c:IsA("BasePart") and c or c:FindFirstChildWhichIsA("BasePart")
        if part and TokMod.available(part) and math.abs(part.Position.Y - root.Position.Y) < 9
            and math.abs(part.Position.X - box[1].X) <= box[2].X - 2 and math.abs(part.Position.Z - box[1].Z) <= box[2].Z - 2
            and safe(part.Position, 2) then
            local d = flat(part.Position, root.Position)
            if d < 30 and (not bd or d < bd) then best, bd = part, d end
        end
    end
    C.crabTokPart, C.crabTokAt = best, os.clock()
    if best then hum:MoveTo(Vector3.new(best.Position.X, root.Position.Y, best.Position.Z)) end
end
local function fieldWalker()
    local rp=RaycastParams.new()
    rp.FilterType=Enum.RaycastFilterType.Exclude;rp.RespectCanCollide=true
    return function(from,to)
        local _,root=S.char();if not root then return false end
        rp.CollisionGroup=root.CollisionGroup
        rp.FilterDescendantsInstances={root.Parent,workspace:FindFirstChild("Monsters"),workspace:FindFirstChild("Collectibles")}
        local delta=Vector3.new(to.X-from.X,0,to.Z-from.Z)
        local length=delta.Magnitude
        local side=length>.1 and Vector3.new(-delta.Z/length*1.5,0,delta.X/length*1.5) or Vector3.zero
        if length>.1 then
            for _,offset in ipairs({Vector3.zero,side,-side}) do
                if workspace:Raycast(from+offset,delta,rp) then return false end
            end
        end
        for _,t in ipairs({.5,1}) do
            local floor=workspace:Raycast(from+delta*t+Vector3.new(0,5,0),Vector3.new(0,-18,0),rp)
            if not floor or math.abs(floor.Position.Y-to.Y+3)>5 then return false end
        end
        return true
    end
end
local function windyFight(mon)
    local dps={}
    local walkable=fieldWalker()
    local battle=BattleTokens.new(os.clock,plr)
    local paceRelease
    local function pace(goal,token)
        if paceRelease then paceRelease();paceRelease=nil end
        local _,root,hum=S.char()
        if not root or not hum then return end
        local distance=goal and flat(root.Position,goal) or math.huge
        paceRelease=WalkSpeed.limit(hum,token and distance<=12 and 16 or 28)
        if goal and (not token or distance>.9) then hum:MoveTo(goal) else hum:Move(Vector3.zero,false) end
    end
    local function fields()
        local folder=workspace:FindFirstChild("FlowerZones")
        local out={}
        for _,field in ipairs(folder and folder:GetChildren() or {}) do
            if field:IsA("BasePart") then out[#out+1]=field end
        end
        return out
    end
    local function current() return not getgenv or getgenv().AstraSID==SID end
    local function active()
        local core=getgenv and getgenv().Astra
        return on() and S.alive() and wanted(mon) and not C.antPlaying
            and not (core and (core.stopped or core.paused or core.roboRound))
    end
    pace(nil,false)
    local ok,err=pcall(Windy.fight,{target=mon,active=active,current=current,alive=function() return alive(mon) end,char=S.char,fields=fields,safe=safe,
        release=function() local _,root,hum=S.char();if root and current() and not Move.stopped then releaseFlight(root,hum) end end,
        fly=function(goal,keepGoing)
            local from=S.position()
            if not from then return false end
            local zones=workspace:FindFirstChild("FlowerZones")
            local mountain=zones and zones:FindFirstChild("Mountain Top Field")
            local path=mountain and req("mountainroute").route(from,goal,mountain.Position+Vector3.new(0,3,0))
            return Move.flyDirect(goal,path and #path>1 and path[1] or nil,keepGoing)
        end,
        walkable=walkable,
        walk=pace,
        tokens=function(field,me,boss,healthy)
            local folder=workspace:FindFirstChild("Collectibles")
            return battle.pick(field,me,boss,healthy,safe,walkable,folder and folder:GetChildren() or {})
        end,
        collect=A.collect,tooStrong=function() return tooStrong(mon,dps) end,
        stinger=function()
            if Cfg.flags.windystinger and os.clock()-lastStinger>20 then pcall(A.useActive,"Stinger");lastStinger=os.clock() end
        end,
        status=function(phase,field) C.windyPhase,C.windyField=phase,field end})
    if paceRelease then paceRelease() end
    if not ok then error(err,0) end
    if on() and S.alive() and mon.root and not alive(mon) then afterKill(mon,groundUnder(mon.root.Position)) end
end

local function attack(mon, maxTime, noLoot, force)
    local t0 = os.clock()
    local f = Cfg.flags
    local useStinger =
        (f.stingerboss and f.stingerBoss and f.stingerBoss ~= "" and has(mon.name, f.stingerBoss))
        or (f.windystinger and has(mon.name, "Windy"))
    local dps = {}
    local up = Vector3.new(0, reach(mon) + (has(mon.name, "Mondo") and 30 or 12), 0)
    -- under a roof (King Beetle's cave: ceiling ~23 studs over the beetle) stay UNDER it: hovering on top of
    -- the cave puts you outside the fight - the beetle drops you as its target and heals (verified)
    pcall(function()
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { mon.model, plr.Character, workspace:FindFirstChild("Monsters") }
        rp.RespectCanCollide = true
        local hit = workspace:Raycast(mon.root.Position, up + Vector3.new(0, 8, 0), rp)
        if hit and not has(mon.name, "Tunnel Bear") then
            up = Vector3.new(0, math.max(3, hit.Position.Y - mon.root.Position.Y - 5), 0)
        end
    end)
    C.crabPadY, C.crabLanded, C.crabReleased = nil, false, false
    C.crabBox, C.crabBoxSaved, C.crabNoclipOff, C.crabKilled = {}, false, false, false
    local crabSpot, box
    if has(mon.name, "Coconut Crab") then
        local fz = workspace:FindFirstChild("FlowerZones")
        local cf = fz and fz:FindFirstChild("Coconut Field")
        if cf then
            local here = S.position()
            if not here then return end
            if math.abs(here.X-cf.Position.X) > cf.Size.X/2 or math.abs(here.Z-cf.Position.Z) > cf.Size.Z/2 then
                if not approachCrab() then return end
            end
            crabSpot = cf.Position + up
            -- stay over the field: leaving it (even straight up 45 studs) heals the crab and despawns it
            box = { cf.Position, Vector3.new(cf.Size.X / 2 - 6, 0, cf.Size.Z / 2 - 6) }
        end
    end
    while on() and S.alive() do
        -- the game sometimes swaps the crab's model mid-fight (new model, same crab): follow the new one
        -- instead of calling it dead (that ended the fight right after landing and ran the loot trip next
        -- to the living crab, verified 17:40)
        if crabSpot and not alive(mon) then
            -- really killed? the game writes the kill time (MonsterTimes.CoconutCrab); otherwise wait up to 6 s
            -- for the new model on the platform before giving up (no loot trip next to a living crab)
            local t1 = os.clock()
            while os.clock() - t1 < 6 and on() and S.alive() do
                local st = Hive.stats(0)
                local k = st and st.MonsterTimes and tonumber(st.MonsterTimes.CoconutCrab)
                if k and os.time() - k < 120 then C.crabKilled = true; break end
                local found
                for _, m in ipairs(monsters()) do
                    if has(m.name, "Coconut Crab") and alive(m) and mine(m) then found = m; break end
                end
                if found then mon = found; break end
                task.wait(0.5)
            end
        end
        if not (alive(mon) and (force or wanted(mon))) then break end
        local _, root = S.char()
        if not root then break end
        local goal = mon.root.Position + up
        local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
        local onPad = false
        if crabSpot then
            local cf, size = mon.model:GetBoundingBox()
            -- the height is fixed for the whole fight: following its top moved the platform up when the crab
            -- jumped and threw you off (verified, 100 -> 3 HP)
            -- the platform height is fixed for the whole fight (following the crab's top moved it up when the
            -- crab jumped and threw you off). 20 over its top (its jump reaches ~8 over it), BUT you must stay
            -- inside its Territory box (top y ~116.9): standing above it the game resets the crab - new model,
            -- full HP, "dead" to us (verified 17:40 / 17:47 with the pad at 117-118)
            if not C.crabPadY then
                -- height over its top: "Crab Platform Height" (default 10). 20 was too high - the bees didn't
                -- come up to you and dropped the tokens on the field (told by the user)
                local want = cf.Position.Y + size.Y / 2 + math.clamp(tonumber(Cfg.flags.crabPadHeight) or 10, 3, 25)
                local terr = workspace:FindFirstChild("Territories") and workspace.Territories:FindFirstChild("CoconutTerritory")
                local hh = hum and hum.HipHeight or 2
                -- Keep the standing root beyond melee range, allowing for the crab's jump.
                want = math.max(want, mon.root.Position.Y + reach(mon) + 10 - hh - root.Size.Y / 2)
                if terr and terr:IsA("BasePart") then
                    -- the whole character (head too) inside the box: with the head just over it the crab reset
                    want = math.min(want, terr.Position.Y + terr.Size.Y / 2 - hh - root.Size.Y / 2 - 5)
                end
                C.crabPadY = want
            end
            local padY = C.crabPadY
            local standY = padY + (hum and hum.HipHeight or 2) + root.Size.Y / 2   -- HRP height standing on it
            if not crabPad or not crabPad.Parent then
                crabPad = Instance.new("Part")
                crabPad.Name = "AstraCrabPad"; crabPad.Anchored = true; crabPad.CanCollide = true
                crabPad.Transparency = 1; crabPad.CanQuery = false; crabPad.CanTouch = false
                crabPad.Parent = workspace
            end
            crabPad.Size = Vector3.new(box[2].X * 2, 1, box[2].Z * 2)
            crabPad.CFrame = CFrame.new(box[1].X, padY - 0.5, box[1].Z)
            -- solid only when your feet are above it: coming up from below with it solid got the torso stuck
            -- INSIDE it (Freefall, couldn't walk or lift out, verified 17:47); standing on it (HRP = standY) it's solid
            crabPad.CanCollide = root.Position.Y > standY - 1.2
            goal = Vector3.new(box[1].X, standY + 0.5, box[1].Z)
            onPad = flat(root.Position, goal) < 1 and root.Position.Y > standY - 1 and root.Position.Y < standY + 2.5
            -- once you've landed, the script lets go: you STAND on the platform (no flying, no hold) and can
            -- walk around on it yourself; it only takes over again if you fall off below it
            if onPad then C.crabLanded = true end
            if C.crabLanded then
                if root.Position.Y > padY - 3 then onPad = true else C.crabLanded, C.crabReleased = false, false end
            end
            -- over the spot: flight noclip off BEFORE setting down, so you land ON the pad, not in it
            if not onPad and flat(root.Position, goal) < 10 and not C.crabNoclipOff then
                C.crabNoclipOff = true
                pcall(function() Move.halt(true); Move.halt(false) end)
            end
            -- get there from ABOVE: below / level with the pad -> straight up first (it isn't solid from below),
            -- then across high, then down onto it - gliding over at crab height killed you (verified)
            if not onPad and root.Position.Y < standY - 1 then
                goal = Vector3.new(root.Position.X, standY + 1, root.Position.Z)
            elseif not onPad and flat(root.Position, goal) > 6 then
                goal = Vector3.new(goal.X, math.max(root.Position.Y, standY + 1), goal.Z)
            end
        else
            -- ordinary mobs / bosses: fly straight above it (out of its reach) and wait there; only
            -- move again when it has walked away (no more hopping up and down while dodging)
            local still = C.holdAt and flat(C.holdAt, mon.root.Position) < 12
            goal = still and C.holdAt or goal
            C.holdAt = still and C.holdAt or goal
            if still and (root.Position - goal).Magnitude < 4 then onPad = true end
        end
        if onPad and not crabSpot then
            hold(root, true)                   -- hovering still above the mob
        elseif onPad then
            -- Stop at the centre, then walk over the tokens that pop up on the platform (crabTokens).
            local padY = C.crabPadY
            local standY = padY + (hum and hum.HipHeight or 2) + root.Size.Y / 2
            if root.Position.Y < standY - 1 then
                -- sunk into the platform (landed with the flight noclip on: torso stuck inside it, Freefall,
                -- couldn't walk - verified). Lift out with velocity, NOT a teleport (a CFrame snap made the
                -- game reset the crab: new model at full HP, verified 17:40)
                steer(root, Vector3.new(root.Position.X, standY + 2, root.Position.Z), 20)
                C.crabReleased = false
            elseif not C.crabReleased then
                releaseFlight(root, hum); C.crabReleased = true
            else
                crabTokens(root, hum, box)
            end
        elseif (root.Position - goal).Magnitude > 120 then
            hold(root, false)
            if wanted(mon) == "boss" then flyBoss(goal) else flyTo(goal) end
        else
            -- glide (no blocking tween, so a new warning disk is still seen and dodged on the way)
            steer(root, goal, crabSpot and 70 or 55, mon.root.Position)
        end
        if crabSpot then
            C.crabBox = C.crabBox or {}
            local cb = C.crabBox
            if os.clock() - (C.crabBoxAt or 0) > 0.25 then
                C.crabBoxAt = os.clock()
                local _, csz = mon.model:GetBoundingBox()
                cb[#cb + 1] = string.format("%.2f me=%.1f,%.1f,%.1f hp=%s crab=%.1f,%.1f,%.1f (h%.0f) d=%.1f pad=%s land=%s safe=%s hz=%d",
                    os.clock(), root.Position.X, root.Position.Y, root.Position.Z, hum and math.floor(hum.Health) or "?",
                    mon.root.Position.X, mon.root.Position.Y, mon.root.Position.Z, csz.Y, flat(root.Position, mon.root.Position),
                    tostring(C.crabPadY and math.floor(C.crabPadY)), tostring(C.crabLanded),
                    tostring(safe(root.Position, 0)), #(C.hazards or {}))
                if #cb > 100 then table.remove(cb, 1) end
            end
            if hum and hum.Health <= 0 and writefile and not C.crabBoxSaved then
                C.crabBoxSaved = true
                pcall(writefile, "Astra_crabdeath.txt", os.date("%Y-%m-%d %H:%M:%S") .. "\n" .. table.concat(cb, "\n"))
            end
        end
        if tooStrong(mon, dps) then break end
        if useStinger and os.clock() - lastStinger > 20 then
            pcall(A.useActive, "Stinger"); lastStinger = os.clock()
        end
        -- the crab gets no time limit: leaving the platform heals it to full (verified: 124k left -> 247k)
        if os.clock() - t0 > (maxTime or (crabSpot and 3600 or 300)) then break end
        task.wait(crabSpot and 0.05 or 0.1)
    end
    local _, root = S.char()
    if root then hold(root, false) end
    C.holdAt = nil
    -- why did the fight stop? (status line + the crab black box)
    local why = (not on() and "stopped") or (not alive(mon) and "it died") or (not S.alive() and "you died")
        or (not (force or wanted(mon)) and ("not wanted any more (mine=" .. tostring(mine(mon)) .. ")"))
        or (os.clock() - t0 > (maxTime or (crabSpot and 3600 or 300)) and "time limit") or "too strong / other"
    C.lastExit = os.date("%H:%M ") .. mon.name .. ": " .. why
    if crabSpot and writefile and C.crabBox then
        pcall(writefile, "Astra_crabfight.txt", os.date("%Y-%m-%d %H:%M:%S ") .. "exit: " .. why .. "\n" .. table.concat(C.crabBox, "\n"))
    end
    if crabSpot and alive(mon) and S.alive() and root and C.crabLanded then
        -- left the fight while the crab lives: go UP before the platform disappears (dropping onto the
        -- field next to a living crab killed you, verified 17:34)
        flyTo(root.Position + Vector3.new(0, 40, 0))
    end
    if crabPad then crabPad:Destroy(); crabPad = nil end
    -- drop down and grab the loot where it died - only if it DID die (picking up tokens next to a crab you
    -- just gave up on flew you into it, verified)
    if not noLoot and C.running and S.alive() and mon.root and not alive(mon) and (not crabSpot or C.crabKilled) then
        afterKill(mon, mon.root.Position)
    end
end

-- Commando Chick / King Beetle / Mondo Chick: fight on foot like a normal player - stand near the boss just
-- outside its reach, back off when it walks in, close up when it walks away, and side-step when it
-- charges/lunges at you. No flying, no circling.
local function kite(mon, maxTime)
    local t0 = os.clock()
    local arena = has(mon.name, "Commando Chick") and Commando.arena()
    local simulation = arena and game:GetService("RunService").PreSimulation
    local drive = arena and {}
    local nextCollect = 0
    -- Mondo Chick: no flying - walk BEHIND it, a bit further out than its reach, and follow it around
    -- (asked for; standing in front inside its reach killed you before: 2 hits, 100 -> 0 HP)
    local front = has(mon.name, "Mondo")
    if front then maxTime = maxTime or 900 end
    -- King Beetle: the same on foot behind it, at the normal distance (asked for: no hovering over it)
    local behind = front or has(mon.name, "King Beetle")
    if behind then maxTime = maxTime or 900 end
    local rr = reach(mon)
    local near, far = rr + 4, rr + 14
    -- Mondo (47 a hit, 100 HP = 2 hits, it lunges at you): keep well clear (verified: hit at 14 studs)
    if front then near, far = rr + 10, rr + 24 end
    -- King Beetle lunges too (black box 16.12 19:53: it stood still at 20 studs, then a 156 studs/s dash
    -- hit for 40 HP - twice in 5 s, dead): the same wide gap as Mondo
    if behind and not front then near, far = rr + 18, rr + 30 end   -- its dash covered 32 studs (20:00)
    local _, root = S.char()
    if arena and root then
        hold(root, false)
        if Commando.outside(root.Position, arena) and not flyBoss(arena.entry, nil, "Commando Chick") then return end
    elseif root and (root.Position - mon.root.Position).Magnitude > far + 30 then
        local away = (root.Position - mon.root.Position)
        away = Vector3.new(away.X, 0, away.Z)
        away = away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)
        flyBoss(mon.root.Position + away * (front and (far + 10) or (near + 4)) + Vector3.new(0, 3, 0))   -- land on OUR side of it, not over it
    end
    local side = 1
    local dps = {}
    local lastPos, stuckT, healing = nil, os.clock(), false
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    -- an open direction away from the boss (it pinned the player into a corner and killed him: verified)
    local function escape(r, bp)
        rp.FilterDescendantsInstances = { r.Parent, workspace:FindFirstChild("Monsters") }
        local best, bs
        for k = 0, 15 do
            local a = k * math.pi / 8
            local dir = Vector3.new(math.cos(a), 0, math.sin(a))
            local hit = workspace:Raycast(r.Position, dir * 20, rp)
            local floor = workspace:Raycast(r.Position + dir * 18 + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), rp)
            if not hit and floor then
                local t = r.Position + dir * 18
                local sc = (Vector3.new(t.X, 0, t.Z) - Vector3.new(bp.X, 0, bp.Z)).Magnitude
                if not bs or sc > bs then best, bs = t, sc end
            end
        end
        return best
    end
    -- a spot `dist` from the boss toward `pref` that has ground under it (Mondo's Mountain Top is a plateau:
    -- backing straight away walked you off the edge, 100 studs down, and you stayed there - verified 21:07)
    local function hasFloor(p, r)
        rp.FilterDescendantsInstances = { r.Parent, workspace:FindFirstChild("Monsters") }
        return workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), rp) ~= nil
    end
    local function groundSpot(bp, y, pref, dist, r)
        local base = math.atan2(pref.Z, pref.X)
        for _, off in ipairs({ 0, 25, -25, 50, -50, 80, -80, 115, -115, 150, -150, 180 }) do
            local a = base + math.rad(off)
            local p = Vector3.new(bp.X + math.cos(a) * dist, y, bp.Z + math.sin(a) * dist)
            if hasFloor(p, r) then return p end
        end
        return nil
    end
    -- black box: what happened in this fight (written when it ends - the alt died to King Beetle at once
    -- and nothing said why)
    local box, boxT = {}, 0
    local function boxLine(r, hum, bp, d, v, note)
        if os.clock() - boxT < 0.3 and not note then return end
        boxT = os.clock()
        if drive then
            note = ("%s input=%s emote=%s ws=%.1f"):format(note or "", drive.mode or "entry",
                tostring(drive.emote or "-"), hum.WalkSpeed)
        end
        box[#box + 1] = ("%6.1f hp %3d/%d d %5.1f boss v %4.1f me (%.0f,%.0f,%.0f) boss (%.0f,%.0f,%.0f)%s%s"):format(os.clock() - t0,
            hum.Health, hum.MaxHealth, d, v.Magnitude, r.Position.X, r.Position.Y, r.Position.Z, bp.X, bp.Y, bp.Z,
            healing and " healing" or "", note and (" " .. note) or "")
        if #box > 900 then table.remove(box, 1) end
    end
    local function boxWrite(why)
        if not writefile then return end
        local tag = (getgenv and getgenv().AstraAcctTag) or ""
        pcall(writefile, "Pollenix_bridge/fight_" .. tostring(mon.name):gsub("[^%w]", "") .. tag .. ".txt",
            os.date("%Y-%m-%d %H:%M:%S ") .. tostring(mon.name) .. " - " .. why .. "\n" .. table.concat(box, "\n"))
    end
    while on() and alive(mon) and S.alive() and wanted(mon) do
        local _, r, hum = S.char()
        if not (r and hum) then break end
        local bp = mon.root.Position
        do
            local vv = mon.root.AssemblyLinearVelocity
            boxLine(r, hum, bp, (Vector3.new(r.Position.X, 0, r.Position.Z) - Vector3.new(bp.X, 0, bp.Z)).Magnitude,
                Vector3.new(vv.X, 0, vv.Z), (not safe(r.Position)) and "on a warning disk" or nil)
        end
        if arena then
            -- Reapply analog input each physics frame after player controls.
            -- Zero input also cancels the last walk when the shell closes.
            local emote = mon.model:FindFirstChild("Emote")
            drive.emote = emote and emote.Value
            local v = Commando.step(arena, r.Position, bp, mon.root.AssemblyLinearVelocity, safe, drive.emote)
            drive.mode = Commando.drive(drive, arena, hum, r.Position, v, os.clock())
            if drive.mode == "stalled" then
                C.skipUntil["Commando Chick"] = os.clock() + 1800
                C.lastError = os.date("%H:%M ") .. "Commando Chick: no movement, retrying in 30 min"
                boxLine(r, hum, bp, (r.Position-bp).Magnitude, mon.root.AssemblyLinearVelocity, "leaving")
                break
            end
            if os.clock() >= nextCollect then
                nextCollect = os.clock()+0.05
                pcall(A.collect)
            end
            if tooStrong(mon, dps) or os.clock()-t0 > (maxTime or 300) then break end
            simulation:Wait()
        elseif front and (r.Position.Y < bp.Y - 15 or (Vector3.new(r.Position.X, 0, r.Position.Z) - Vector3.new(bp.X, 0, bp.Z)).Magnitude > far + 70) then
            -- fell off the plateau / far behind: go back up, landing on our side of it
            local away = Vector3.new(r.Position.X - bp.X, 0, r.Position.Z - bp.Z)
            away = away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)
            hold(r, false)
            flyBoss((groundSpot(bp, bp.Y, away, far + 6, r) or (bp + away * (far + 6))) + Vector3.new(0, 3, 0))
            local _, r2 = S.char(); if r2 then hold(r2, false) end
            task.wait(0.3)
        else
        local me = Vector3.new(r.Position.X, 0, r.Position.Z)
        local flat = me - Vector3.new(bp.X, 0, bp.Z)
        local d = flat.Magnitude
        local dir = d > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
        local v = mon.root.AssemblyLinearVelocity
        v = Vector3.new(v.X, 0, v.Z)
        local y = r.Position.Y
        -- King Beetle and Mondo retreat to heal on foot.
        local frac = hum.Health / math.max(1, hum.MaxHealth)
        if frac < 0.45 then healing = true elseif frac > 0.9 then healing = false end
        if not healing and r:FindFirstChild("KSHold") then hold(r, false) end
        if not healing and not safe(r.Position) then
            -- a warning disk under us: walk out of it first
            local t = dodge(r.Position, r.Position)
            hum:MoveTo(Vector3.new(t.X, y, t.Z))
            task.wait(0.15)
        elseif healing and behind and not front then
            -- King Beetle at low HP: walking away on foot got pinned against the lair wall and it followed
            -- (black box 16.12 20:32: stuck at 5 HP, 28 studs from it, dead). Leave instead - its HP is kept -
            -- heal while farming and come back in ~100 s (HP regen is ~1/s)
            C.skipUntil[(tostring(mon.name):gsub("%s*%(.*$", ""))] = os.clock() + 100
            C.lastError = os.date("%H:%M ") .. "King Beetle: low HP - healing, back in ~2 min"
            boxLine(r, hum, bp, d, v, "low HP - leaving to heal")
            break
        elseif healing and behind then
            -- Mondo: no floating up to heal (hovering over it got you killed, 21:00) - walk away out of its
            -- reach and wait there until you're healed, then come back behind it
            if d < far + 25 then
                local t = groundSpot(bp, y, dir, far + 30, r)
                hum:MoveTo(t or r.Position)
            else hum:MoveTo(r.Position) end
        elseif d < near and lastPos and (r.Position - lastPos).Magnitude < 1 and os.clock() - stuckT > 0.4 then
            -- backing off goes nowhere: we're against a wall - take the most open way out
            local t = escape(r, bp)
            if t then hum:MoveTo(t) end
            hum.Jump = true
            stuckT = os.clock()
            task.wait(0.4)
        elseif v.Magnitude > 18 and v.Unit:Dot(-dir) > 0.6 then
            -- it's charging at us: step out of its line to the side
            local perp = Vector3.new(-dir.Z, 0, dir.X) * side
            side = -side
            hum:MoveTo(Vector3.new(me.X, y, me.Z) + perp * 14)
            task.wait(0.6)
        elseif d < near then
            local t = behind and groundSpot(bp, y, dir, near + 5, r) or (Vector3.new(bp.X, y, bp.Z) + dir * (near + 5))
            hum:MoveTo(t or r.Position)                                     -- too close: back off
        elseif behind then
            -- stand behind it (opposite to where it's looking), just outside its reach, walking there
            local lk = mon.root.CFrame.LookVector
            lk = Vector3.new(lk.X, 0, lk.Z)
            lk = lk.Magnitude > 0.1 and lk.Unit or dir
            local spot = groundSpot(bp, y, -lk, near + 6, r) or r.Position
            -- never walk THROUGH its reach to get there (black box 16.12 20:00: the straight line from its
            -- front to its back ran past King Beetle at 10 studs - hit for 40 twice, dead): go round it,
            -- 35 degrees at a time on the circle just outside its reach
            local am = math.atan2(me.Z - bp.Z, me.X - bp.X)
            local as = math.atan2(spot.Z - bp.Z, spot.X - bp.X)
            local da = (as - am + math.pi) % (2 * math.pi) - math.pi
            if math.abs(da) > math.rad(35) then
                local a = am + math.rad(35) * (da > 0 and 1 or -1)
                local step = Vector3.new(math.cos(a), 0, math.sin(a))
                spot = groundSpot(bp, y, step, near + 6, r) or r.Position
            end
            if (Vector3.new(spot.X, 0, spot.Z) - me).Magnitude > 4 then hum:MoveTo(spot) else hum:MoveTo(r.Position) end
        elseif d > far then
            hum:MoveTo(Vector3.new(bp.X, y, bp.Z) + dir * (near + 5))      -- drifted away: close up
        else
            hum:MoveTo(r.Position)                                          -- good spot: stand still
        end
        if not lastPos or (r.Position - lastPos).Magnitude >= 1 then stuckT = os.clock() end
        lastPos = r.Position
        pcall(A.collect)
        if tooStrong(mon, dps) then break end
        if os.clock() - t0 > (maxTime or 300) then break end
        task.wait(0.15)
        end -- not fallen off
    end
    if arena then
        local _, _, hum = S.char()
        if hum then hum:Move(Vector3.zero, false) end
    end
    boxWrite((not alive(mon) and "it died") or (not S.alive() and "you died") or (not on() and "stopped")
        or (os.clock() - t0 > (maxTime or 300) and "time limit") or "left (too strong / not wanted)")
    local _, r = S.char()
    if r then hold(r, false) end
    -- grab the loot where it died
    if on() and S.alive() and mon.root and not alive(mon) then
        if arena then
            local pos = mon.root.Position
            local _, _, hum = S.char()
            if hum then hum:MoveTo(Vector3.new(pos.X,arena.y,pos.Z)) end
            task.wait(0.8)
            grabLoot(pos, 55, 30, Vector3.new(110,24,110), true, true)
        else
            afterKill(mon, mon.root.Position)
        end
    end
end
-- The top of the roof is outside the fight volume. Follow below the ceiling
-- with enough horizontal clearance for the bear's reach and its initial drop.
local function tunnelTerritory()
    local territories = workspace:FindFirstChild("Territories")
    return territories and territories:FindFirstChild("TunnelBearTunnel")
end
local function exitTunnel(terr)
    local toys = workspace:FindFirstChild("Toys")
    local portal = toys and toys:FindFirstChild("Tunnel Portal")
    local pad = portal and portal:FindFirstChild("Platform")
    local destination = portal and portal:FindFirstChild("Destination")
    local exit = destination and destination.Value
    local function inside()
        local p = S.position()
        if not p then return false end
        local d = terr.CFrame:PointToObjectSpace(p)
        local half = terr.Size/2
        return math.abs(d.X)<half.X+5 and math.abs(d.Y)<half.Y+5 and math.abs(d.Z)<half.Z+5
    end
    if not inside() or not (on() and S.alive()) then return end
    if pad and exit and exit.Name=="Tunnel Exit" and not portal:FindFirstChild("CostType") then
        if not flyBoss(pad.Position+Vector3.new(0,3,0),nil,"Tunnel Bear") then return end
        task.wait(0.25)
        if not inside() or not (on() and S.alive()) then return end
        if (S.position()-pad.Position).Magnitude<=8 then
            A.useToy("Tunnel Portal")
            for _=1,30 do
                task.wait(0.1)
                if not inside() or not (on() and S.alive()) then return end
            end
        end
    end
    -- Never start an ordinary walking route against the sealed tunnel wall.
    if exit and exit.Name=="Tunnel Exit" and exit:IsA("BasePart") and inside() then
        flyBoss(exit.Position+Vector3.new(0,3,0),nil,"Tunnel Bear")
    end
end
local function tunnelFight(mon)
    local terr = tunnelTerritory()
    if not terr then return end
    local t0, last = os.clock(), nil
    local pad = Instance.new("Part")
    pad.Name, pad.Size = "AstraTunnelPad", Vector3.new(28,1,14)
    pad.Anchored, pad.Transparency = true, 1
    pad.CanCollide, pad.CanTouch, pad.CanQuery = false, false, false
    pad.Parent = workspace
    local ok,err = pcall(function()
        -- Fix the landing point once. The bear can walk under the platform
        -- without pulling either the pad or the player along with it.
        local goal = Flight.tunnel(terr, mon.root.Position, reach(mon,15))
        local _,root,hum = S.char()
        if not (root and hum) then return end
        hold(root,false)
        if not flyBoss(goal,nil,"Tunnel Bear") then return end
        if not on() or not S.alive() or not alive(mon) then return end
        pad.Position = goal - Vector3.new(0,3.5,0)
        pad.CanCollide = true
        releaseFlight(root,hum)
        while on() and alive(mon) and S.alive() and wanted(mon) and os.clock()-t0 < 300 do
            last = mon.root.Position
            task.wait(0.1)
        end
    end)
    pad:Destroy()
    if not ok then error(err,0) end
    if on() and S.alive() and not alive(mon) and last then
        task.wait(1)
        local st = Hive.stats(0)
        local killed = st and st.MonsterTimes and tonumber(st.MonsterTimes.TunnelBear)
        if killed and os.time() - killed < 120 then
            grabLoot(last, 90, 45)
            exitTunnel(terr)
        end
    end
end

-- kited on foot: Commando Chick, Mondo Chick and King Beetle (behind it; hovering over the beetle under
-- the cave roof was asked to go, 14.12.)
-- Mondo Chick: on foot again, but BEHIND it and further out (in front, inside its reach, it killed you:
-- 2 hits, 100 -> 0 HP); no hovering over it (asked for)
-- the floor under/near a point, ignoring Particles (the thorn itself), tokens, monsters and you (+3 = standing HRP)
local function floorAt(p)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = { game:GetService("Players").LocalPlayer.Character, workspace:FindFirstChild("Particles"),
        workspace:FindFirstChild("Collectibles"), workspace:FindFirstChild("Monsters") }
    params.FilterType = Enum.RaycastFilterType.Exclude
    local hit = workspace:Raycast(p + Vector3.new(0, 15, 0), Vector3.new(0, -80, 0), params)
    return hit and (hit.Position + Vector3.new(0, 3, 0)) or p
end
-- Vicious Bee: fought ON FOOT, always moving (owner 27.12: "přece se jí má vyhýbat"). Hovering out of its reach did
-- no damage at all (HONZE 27.12 16:39: 40 s over a Lvl 6, 0 HP off it -> "too strong ~? min"): the bees only hit what
-- is attacking you. Its spikes (Particles.Thorn) come up where you stand, so never stand still: run around a circle
-- in its field, skipping points next to a fresh spike or a warning disk.
local function viciousFight(mon, maxTime)
    local t0 = os.clock()
    maxTime = maxTime or 300
    local _, root, hum = S.char()
    if not (root and hum) then return end
    local fname = fieldOf and fieldOf(mon.root.Position)
    local fz = workspace:FindFirstChild("FlowerZones")
    local zone = fname and fz and fz:FindFirstChild(fname)
    if not zone then C.lastExit="Vicious Bee: no field found";return end
    local centre = zone.Position
    local rad = math.clamp(math.min(zone.Size.X, zone.Size.Z) / 2 - 8, 1, 24)
    local actor=root
    if not FieldBounds.onField(zone,root.Position) then
        if Move.method == "Walk" and Move.walkFor then
            if not Move.walkFor(centre) then return end
        elseif not flyTo(centre) then return end
    end
    _, root, hum = S.char()
    if not (root and hum) or root~=actor or not on() or not S.alive() or not FieldBounds.onField(zone,root.Position) then return end
    releaseFlight(root, hum)
    local spikes, conn = {}, nil
    local parts = workspace:FindFirstChild("Particles")
    if parts then
        local function trackSpike(c)
            if c.Name == "Thorn" and c:IsA("BasePart") then spikes[#spikes + 1] = { part = c, t = os.clock() } end
        end
        conn=parts.ChildAdded:Connect(trackSpike)
        for _,part in ipairs(parts:GetChildren()) do trackSpike(part) end
    end
    local function clear(p)
        if not safe(p, 4) then return false end
        for i = #spikes, 1, -1 do
            local sp = spikes[i]
            if os.clock() - sp.t > 4 or not sp.part.Parent then table.remove(spikes, i)
            elseif flat(p, sp.part.Position) < 9 then return false end
        end
        return true
    end
    local battle=BattleTokens.new(os.clock,plr)
    local walkable=fieldWalker()
    local ang = math.atan2(root.Position.Z - centre.Z, root.Position.X - centre.X)
    local dir, st, why = 1, {}, "time limit"
    while on() and S.alive() and wanted(mon) do
        if not alive(mon) then why = "it died"; break end
        if os.clock() - t0 > maxTime then break end
        local _, r, h = S.char()
        if not (r and h) or r~=actor then why="character changed";break end
        if not FieldBounds.onField(zone,r.Position,-20) then
            h:Move(Vector3.zero,false)
            if Move.method=="Walk" and Move.walkFor then Move.walkFor(centre) else flyTo(centre) end
            local _,returned=S.char()
            if not on() or not S.alive() or returned~=actor then break end
            if not FieldBounds.onField(zone,returned.Position) then why="could not return to field";break end
            continue
        end
        local goal,tokenName
        local folder=workspace:FindFirstChild("Collectibles")
        if FieldBounds.onField(zone,r.Position) then
            goal,tokenName=battle.pick(zone,r.Position,mon.root.Position,h.Health/math.max(1,h.MaxHealth)>.35,clear,walkable,folder and folder:GetChildren() or {})
        end
        if not goal then
            if not FieldBounds.onField(zone,r.Position) then
                goal=FieldBounds.recover(zone,r.Position,clear)
            else
                for _,step in ipairs({.7,1.2,-.7,-1.2,1.8,-1.8}) do
                    local a=ang+dir*step
                    local p=Vector3.new(centre.X+math.cos(a)*rad,centre.Y+3,centre.Z+math.sin(a)*rad)
                    if FieldBounds.contains(zone,p) and clear(p) then
                        goal,ang=p,a
                        if step<0 then dir=-dir end
                        break
                    end
                end
            end
        end
        if not goal then   -- boxed in: straight away from the bee
            local away = Vector3.new(r.Position.X - mon.root.Position.X, 0, r.Position.Z - mon.root.Position.Z)
            local preferred=r.Position + (away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)) * 14
            goal=FieldBounds.recover(zone,r.Position,clear,nil,preferred)
        end
        if goal then h:MoveTo(goal) else h:Move(Vector3.zero,false) end
        local w0 = os.clock()
        repeat
            task.wait(.1)
        until not on() or not S.alive() or not wanted(mon) or select(2,S.char())~=actor or not alive(mon)
            or os.clock()-w0>=(tokenName and .15 or 1.2) or not goal or flat(r.Position,goal)<=(tokenName and 1 or 4)
            or not FieldBounds.onField(zone,r.Position) or (goal and not clear(goal))
        if not on() or not S.alive() or select(2,S.char())~=actor then break end
        pcall(A.collect)
        if tooStrong(mon, st) then why = "too strong"; break end
        if h.Health < h.MaxHealth * 0.25 then
            C.skipUntil["Vicious Bee"] = os.clock() + 900
            C.lastError = os.date("%H:%M ") .. "Vicious Bee: low health, leaving it for 15 min"
            why = "low health"
            break
        end
    end
    if conn then conn:Disconnect() end
    local _, r, h = S.char()
    if h and r==actor and (not getgenv or getgenv().AstraSID==SID) then h:Move(Vector3.zero,false) end
    C.lastExit = os.date("%H:%M ") .. mon.name .. ": " .. why .. " (on foot)"
    if C.running and S.alive() and mon.root and not alive(mon) then afterKill(mon, mon.root.Position) end
end

local function dodges(mon) return has(mon.name, "Commando Chick") or has(mon.name, "Mondo") or has(mon.name, "King Beetle") end

-- simple mobs: no fighting moves at all - just farm the field they live in; they spawn when you
-- are near, walk to you and the bees kill them. Field = where a live wanted mob is, else the
-- field of a READY spawner (its TimerLabel is hidden while ready).
local MOB_SPAWNERS = {
    Ladybug = { "Ladybug", "Mushroom" }, ["Rhino Beetle"] = { "Rhino", "PineappleBeetle" },
    Spider = { "Spider" }, Mantis = { "Mantis" }, Scorpion = { "RoseBush" }, Werewolf = { "Werewolf" },
}
function fieldOf(pos)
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
-- a field your bee count has unlocked (the mob trip flies there itself: a Rhino Beetle quest sent a
-- 5-bee account to Pineapple Patch, 10 bees, 14.12.)
local function open(field)
    local core = getgenv and getgenv().Astra
    return not field or not (core and core.fieldOpen) or core.fieldOpen(field)
end
local function mobField(list, mobsOk)
    if not mobsOk then return nil end
    for _, m in ipairs(list) do
        if wanted(m) == "mob" then
            local f = fieldOf(m.root.Position)
            if open(f) then return f end
        end
    end
    for name, pats in pairs(MOB_SPAWNERS) do
        if Cfg.flags["mob_" .. name] then
            local sp, pos = readySpawner(pats)
            if sp and not open(fieldOf(pos)) then sp = nil end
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
    -- a spawner that names its field (Coconut Crab: Zone = "Coconut Field"): its centre, just above the
    -- flowers. The Territory part's centre is up in the cliff (y 94) - flying there killed the player (verified)
    local zone = sp:FindFirstChild("Zone")
    local fz = workspace:FindFirstChild("FlowerZones")
    local field = zone and zone:IsA("StringValue") and fz and fz:FindFirstChild(zone.Value)
    if field and field:IsA("BasePart") then return field.Position + Vector3.new(0, 2, 0) end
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

-- Mondo Chick has no spawner: it lands on Mountain Top Field at the start of every hour (xx:00)
-- and flies off after ~20 min if it isn't killed
local function mondoWindow() return tonumber(os.date("%M")) < 18 end
local function visitMondo(list)
    if not (Cfg.flags["boss_Mondo Chick"] and mondoWindow() and os.clock() >= (nextTry.Mondo or 0)) then return false end
    for _, m in ipairs(list) do if has(m.name, "Mondo") then return false end end
    local fz = workspace:FindFirstChild("FlowerZones")
    local mt = fz and fz:FindFirstChild("Mountain Top Field")
    if not mt then return false end
    nextTry.Mondo = os.clock() + 120
    C.busy = true
    if not approach(mt.Position + Vector3.new(0, 7, 0), "Mondo Chick") then C.busy = false; return false end
    local t0 = os.clock()
    while on() and os.clock() - t0 < 10 do
        for _, m in ipairs(monsters()) do if has(m.name, "Mondo") then return true end end
        task.wait(0.5)
    end
    C.busy = false
    return false
end

-- A high spawn point needs a hover until the boss appears.
local function waitForSpawn(name)
    local _, root = S.char()
    local hover = root and (name == "Crab" or name == "Tunnel Bear")
    if hover then hold(root, true) end
    local ok, spawned = pcall(function()
        local untilT = os.clock() + 12
        while on() and Cfg.flags["boss_" .. name] and S.alive() and os.clock() < untilT do
            for _, m in ipairs(monsters()) do
                if has(m.name, name) and mine(m) then return true end
            end
            task.wait(0.2)
        end
        return false
    end)
    if hover then hold(root, false) end
    if not ok then error(spawned, 0) end
    return spawned
end

-- Rogue Vicious Bee waits under a small thorn (Particles.WTs.WaitingThorn, seen 27.12 in Pepper Patch, the paused
-- "Vicious Bee (Lvl N)" model right above it) in Clover / Spider / Cactus / Rose / Mountain Top / Pepper. It only
-- wakes when a player steps on the thorn (owner 27.12). With Auto Vicious on: go there, stand on it, and the fight
-- loop takes the bee once it targets us.
local VICIOUS_LVL = { ["Clover Field"] = 3, ["Spider Field"] = 4, ["Cactus Field"] = 7, ["Rose Field"] = 7,
    ["Mountain Top Field"] = 8, ["Pepper Patch"] = 12 }
local function visitVicious(list)
    local f = Cfg.flags
    if not f.vicious or os.clock() < (nextTry.Vicious or 0) then return false end
    local parts = workspace:FindFirstChild("Particles")
    local wts = parts and parts:FindFirstChild("WTs")
    if not wts then return false end
    local core = getgenv and getgenv().Astra
    for _, t in ipairs(wts:GetChildren()) do
        if t:IsA("BasePart") and t.Name == "WaitingThorn" then
            local pos = t.Position
            local field = fieldOf and fieldOf(pos)
            local lvl
            for _, m in ipairs(list) do
                if has(m.name, "Vicious") and (m.root.Position - pos).Magnitude < 30 then lvl = m.lvl end
            end
            lvl = lvl or (field and VICIOUS_LVL[field])
            local open = true
            if field and core and core.fieldOpen then
                local okO, o = pcall(core.fieldOpen, field); open = not okO or o ~= false
            end
            if field and open and inRange(lvl, f.viciousMin, f.viciousMax) then
                nextTry.Vicious = os.clock() + 45
                C.busy = true
                C.visitLog = ("%s Vicious (Lvl %s): going to its thorn in %s"):format(os.date("%H:%M:%S"), tostring(lvl), field)
                -- the thorn has to be TOUCHED on foot. Before: the ground ray hit the thorn itself, the last studs
                -- were flown and the flight hold kept you floating over it, so it never woke (owner 27.12).
                -- Now: land on the floor 10 studs before it, drop every flight, and walk across it.
                local floor = floorAt(pos)
                local _, r0 = S.char()
                local from = r0 and Vector3.new(r0.Position.X - pos.X, 0, r0.Position.Z - pos.Z)
                from = (from and from.Magnitude > 0.1) and from.Unit or Vector3.new(1, 0, 0)
                local spot = floorAt(pos + from * 10)
                if Move.method == "Walk" and Move.walkFor then Move.walkFor(spot) end
                local p = S.position()
                if on() and S.alive() and (not p or flat(p, spot) > 12) then flyTo(spot) end
                local _, root, hum = S.char()
                if root then releaseFlight(root, hum) end
                local across = { floor - from * 5, floor + from * 5 }
                local k, t0 = 1, os.clock()
                while on() and S.alive() and os.clock() - t0 < 10 do
                    for _, m in ipairs(monsters()) do
                        if has(m.name, "Vicious") and S.mobTarget(m.model) then
                            C.visitLog = C.visitLog .. ", it woke up"
                            return true
                        end
                    end
                    local _, _, h = S.char()
                    if h then h:MoveTo(across[k]) end
                    k = k % 2 + 1
                    task.wait(0.8)
                end
                C.busy = false
                return false
            end
        end
    end
    return false
end

local function visitSpawner(list)
    if visitVicious(list) then return true end
    if visitMondo(list) then return true end
    C.spawnInfo = C.spawnInfo or {}
    for _, b in ipairs(SPAWNERS) do
        local name, key, cd = b[1], b[2], b[3]
        if name == "Commando Chick" and Cfg.flags["boss_" .. name]
            and Move.method == "Walk" and Commando.vinesClosed() then
            C.spawnInfo[name] = "Waiting for Vines to open"
            continue
        end
        if Cfg.flags["boss_" .. name] then
            C.spawnInfo[name] = (os.clock() < (nextTry[key] or 0)) and ("retry in " .. math.floor(nextTry[key] - os.clock()) .. "s")
                or (not bossReady(key, cd) and "cooldown") or "ready"
        end
        local skipped = false
        for base, untilT in pairs(C.skipUntil) do if has(base, name) and os.clock() < untilT then skipped = true end end
        if skipped and Cfg.flags["boss_" .. name] then C.spawnInfo[name] = "skipped (died / too strong)" end
        if not skipped and Cfg.flags["boss_" .. name] and os.clock() >= (nextTry[key] or 0) and bossReady(key, cd) then
            local present = false
            for _, m in ipairs(list) do if has(m.name, name) then present = true end end
            if not present then
                local pos = spawnerPos(key)
                if pos then
                    nextTry[key] = os.clock() + 600  -- didn't spawn? try again in 10 min
                    C.busy = true
                    local tf = os.clock()
                    local okFly
                    if name == "Crab" then
                        okFly = approachCrab()
                    elseif name == "Tunnel Bear" then
                        local terr = tunnelTerritory()
                        okFly = terr and flyBoss(Flight.tunnel(terr), nil, name)
                    elseif name == "Commando Chick" then
                        okFly = flyBoss(Commando.arena().entry, nil, name)
                    else
                        okFly = approach(pos + Vector3.new(0, 7, 0), name)
                    end
                    C.visitLog = ("%s %s: flew ok=%s in %.1fs"):format(os.date("%H:%M:%S"), name, tostring(okFly), os.clock() - tf)
                    if okFly and waitForSpawn(name) then
                        C.visitLog = C.visitLog .. ", spawned"
                        return true
                    end
                    if not okFly then nextTry[key] = os.clock() + 10 end
                    C.busy = false
                end
            end
        end
    end
    return false
end

req("challenges")(C,on,monsters,flyTo,safe,mine)

-- Pine Tree mantises can stand still 43+ studs from the centre for the
-- entire visit. After eight seconds without damage, walk partway towards
-- the nearest one, then resume jumping in place. Never chase it off-field.
local function approachStalledMantis(stall, mob, distance, field, now)
    if not mob or distance <= 30 or not has(mob.name, "Mantis") or not mob.hum then
        stall.model = nil
        return
    end
    if stall.model ~= mob.model or stall.hp ~= mob.hum.Health then
        stall.model, stall.hp, stall.since = mob.model, mob.hum.Health, now
        return
    end
    if now - stall.since < 8 then return end
    stall.since = now
    local _, root, hum = S.char()
    if not root or not hum or root.Anchored or Move.stopped then return end
    local delta = (mob.root.Position - root.Position) * Vector3.new(1, 0, 1)
    local goal = root.Position + delta.Unit * math.min(25, distance - 21)
    local offset = goal - field.Position
    if math.abs(offset.X) <= field.Size.X / 2 - 5 and math.abs(offset.Z) <= field.Size.Z / 2 - 5 then
        hum:MoveTo(goal)
    end
end

local spacing = req("mobspacing")
-- mob field visit: start at the centre, jump and keep clear of the mobs (they spawn when you
-- arrive; jumping keeps them from hitting you), then walk through the tokens they dropped. Leaves after 45 s
-- if nothing spawned.
function mobFieldVisit(fieldName)
    local fz = workspace:FindFirstChild("FlowerZones")
    local f = fz and fz:FindFirstChild(fieldName)
    if not f then return end
    local center = f.Position
    local _, root = S.char()
    if not root then return end
    if flat(root.Position, center) > 6 then approach(center) end
    local t0, lastSeen, sawAny, jumpAt = os.clock(), os.clock(), false, 0
    local stall, moveAt = {}, 0
    while on() and S.alive() and os.clock() - t0 < 120 do
        -- Keep the jump cadence independent of retreat steps.
        -- one jump every ~1.5 s, not non-stop (asked for)
        if os.clock() - jumpAt > 1.5 then
            pcall(function()
                local _, _, hum = S.char()
                if hum and hum.FloorMaterial ~= Enum.Material.Air then hum.Jump = true; jumpAt = os.clock() end
            end)
        end
        local nearest, distance
        local positions = {}
        for _, m in ipairs(monsters()) do
            if wanted(m) == "mob" and alive(m) and fieldOf(m.root.Position) == fieldName then
                positions[#positions + 1] = m.root.Position
                local d = flat(root.Position, m.root.Position)
                if not distance or d < distance then nearest, distance = m, d end
            end
        end
        local now = os.clock()
        if nearest then
            lastSeen, sawAny = now, true
            if now - moveAt > 0.25 and not root.Anchored and not Move.stopped then
                moveAt = now
                local goal = spacing(root.Position, positions, center, f.Size, false)
                local _, _, hum = S.char()
                if goal and hum then hum:MoveTo(goal) end
            end
        end
        approachStalledMantis(stall, nearest, distance, f, now)
        if sawAny and os.clock() - lastSeen > 3 then break end          -- all dead
        if not sawAny and os.clock() - t0 > 45 then return end          -- nothing came
        pcall(A.collect)
        task.wait(0.15)
    end
    task.wait(0.8)            -- tokens pop out a moment after the last kill
    -- the field's tokens only: a round radius took one up on the ledge behind Clover Field (y 65)
    grabLoot(center, math.max(f.Size.X, f.Size.Z) / 2 + 6, 20, f.Size, true)
end

local farmList, farmListAt
local function bossFieldAt(pos)
    local zones=workspace:FindFirstChild("FlowerZones")
    for _,zone in ipairs(zones and zones:GetChildren() or {}) do
        if zone:IsA("BasePart") and math.abs(pos.Y-zone.Position.Y)<45
            and math.abs(pos.X-zone.Position.X)<=zone.Size.X/2+6 and math.abs(pos.Z-zone.Position.Z)<=zone.Size.Z/2+6 then return zone.Name end
    end
end
function C.farmBoss(field,list,includeSkipped)
    local core = getgenv and getgenv().Astra
    if not (core and core.farmOn) or core.stopped or core.paused or core.converting or core.roboRound or C.antPlaying then return end
    field = field or (core.requestedField and core.requestedField())
    if not field then return end
    if not list then
        if not farmListAt or os.clock()-farmListAt>.25 then farmList, farmListAt=monsters(),os.clock() end
        list=farmList
    end
    return FarmBoss.choose(field,list,{fieldOf=bossFieldAt,alive=alive,mine=mine,now=os.clock(),skipUntil=C.skipUntil,
        includeSkipped=includeSkipped}),field
end
local function snailFirst(mon)
    local zones=workspace:FindFirstChild("FlowerZones")
    local zone=zones and zones:FindFirstChild("Stump Field")
    if not zone or not approach(zone.Position) then return end
    local _,root,hum=S.char()
    if not root or not hum then return end
    hum:Move(Vector3.zero,false)
    local began=os.clock()
    while on() and S.alive() and alive(mon) and farmOwns("Stump Snail") and os.clock()-began<60 do
        pcall(A.collect)
        task.wait(.2)
    end
end
function C.bossStatus()
    local core=getgenv and getgenv().Astra
    local target=C.statusTarget
    if not (target and alive(target)) then
        target=nil
        for _,mob in ipairs(monsters()) do
            if C.activeTarget and mob.name:gsub("%s*%(.*$", "")==C.activeTarget and alive(mob) and mine(mob) then target=mob;break end
        end
    end
    local field
    if not target then target,field=C.farmBoss(nil,nil,true) end
    if not target then BossStatus.clear();return nil end
    local name=target.name:gsub("%s*%(.*$", "")
    local h=target.hum
    local data=BossStatus.sample(target.model,h and h.Health,h and h.MaxHealth)
    data.name=name;data.field=C.windyField or field or C.farmPriority and C.farmPriority.field
    local wait=Move.routeStatus and Move.routeStatus()
    local recovery=math.max(0,(C.skipUntil[name] or 0)-os.clock())
    if core and core.stopped then data.reason="Automation stopped"
    elseif core and core.paused then data.reason="Farm paused"
    elseif core and core.converting then data.reason="Converting honey"
    elseif core and core.roboRound or C.antPlaying then data.reason="Challenge has control"
    elseif wait then data.reason=("Retrying the approach in %ds"):format(wait.seconds)
    elseif recovery>0 then data.reason=("Recovery break: %ds remaining"):format(math.ceil(recovery))
    elseif C.windyPhase then data.reason=C.windyPhase
    elseif C.busy then data.reason=Move.owner=="combat" and "Approaching boss" or (C.farmPriority and "Clearing the field before farming" or "Fighting; farming is paused")
    else data.reason="Waiting for combat to take control" end
    return data
end
function C.run()
    C.running = true
    while on() do
        -- a Robo Bear Challenge round owns the character: no mob fields / boss fights meanwhile
        local core = getgenv and getgenv().Astra
        if core and core.roboRound then
            C.fieldOverride, C.busy = nil, false
            task.wait(1)
        else
        local list = monsters()
        local priority,priorityField = C.farmBoss(nil,list)
        C.farmPriority = priority and {name=priority.name:gsub("%s*%(.*$", ""),field=priorityField} or nil
        if not priority and C.antChallenge() then continue end
        C.loopAt = os.clock()
        local target, snail, bestScore = priority,nil,priority and -math.huge or nil
        if priority then priority.isBoss=true end
        local mobsOk = (not Cfg.flags.killallavail) or allMobsUp(list)
        local _, myRoot = S.char()
        for _, m in ipairs(list) do
            local kind = wanted(m)
            local base = m.name:gsub("%s*%(.*$", "")   -- "Commando Chick (Lvl 14)" -> "Commando Chick"
            if kind and kind ~= "mob" and os.clock() >= (C.skipUntil[base] or 0) then
                -- Stump Snail sits in its stump: no hovering, just farm Stump Field until it dies
                if has(m.name, "Stump Snail") then snail = m
                else
                    -- bosses before Vicious / Windy / Stick Bug, the nearest first; stay on the current fight
                    local d = myRoot and (m.root.Position - myRoot.Position).Magnitude or 0
                    local score = (kind == "boss" and 0 or 10000) + d - (base == C.fightName and 5000 or 0)
                    if not bestScore or score < bestScore then target, bestScore = m, score; target.isBoss = kind == "boss" end
                end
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
            C.activeTarget = base
            C.statusTarget=target
            local began = os.clock()
            if has(target.name,"Stump Snail") then snailFirst(target)
            elseif dodges(target) then kite(target)
            elseif has(target.name, "Tunnel Bear") then tunnelFight(target)
            elseif has(target.name, "Vicious") then
                local _,_,h=S.char()
                local release=WalkSpeed.limit(h,16)
                local ok,err=pcall(viciousFight,target)
                release()
                if not ok then error(err,0) end
            elseif has(target.name, "Windy") then windyFight(target)
            else attack(target) end
            Report.record("bosses", base, "seconds", os.clock()-began)
            if alive(target) and os.clock() - C.fightStart > 720 and not has(target.name, "Coconut Crab") then
                C.skipUntil[base] = os.clock() + 600
                C.fightName = nil
            end
            -- a boss with a spawn timer only counts as killed when the game wrote the kill time (a despawned
            -- Tunnel Bear counted as a kill before)
            local confirmed = true
            for bname, k in pairs(BOSS_KEY) do
                if has(target.name, bname) then
                    task.wait(1)
                    local st = Hive.stats(0)
                    local last = st and st.MonsterTimes and tonumber(st.MonsterTimes[k[1]])
                    confirmed = last ~= nil and os.time() - last < 180
                end
            end
            if not alive(target) and S.alive() and not confirmed then
                C.lastError = os.date("%H:%M ") .. target.name:gsub("%s*%(.*$", "") .. " vanished without being killed (it reset)"
            elseif not alive(target) and S.alive() then
                Report.record("bosses", base, "kills")
                C.kills[base] = (C.kills[base] or 0) + 1
                if target.isBoss then C.bossKills = (C.bossKills or 0) + 1 end
                if Hook and Hook.event and Cfg.flags["whs_Send on boss kill"] then
                    pcall(Hook.event, ("Killed %s (%d this session)"):format(target.name, C.kills[base]))
                end
                C.fightName = nil
            elseif not S.alive() then
                deathGuard(base)
            end
            C.activeTarget = nil
            C.statusTarget=nil
            C.windyPhase,C.windyField=nil,nil
            C.busy = false
        elseif S.alive() and visitSpawner(list) then
            continue -- hand off the hover to the fight without dropping between ticks
        elseif S.alive() and C.fieldOverride and not snail then
            -- mob field (Rhino Beetle, Ladybug, Spider, ...): fly there, keep clear until the bees have
            -- killed the mobs, then walk through the dropped tokens
            C.busy = true
            pcall(mobFieldVisit, C.fieldOverride)
            C.busy = false
            C.fieldOverride = nil
        else
            C.busy = false
            task.wait(1)
        end
        end -- not in a Robo round
        task.wait(0.2)
    end
    C.busy = false
end

-- an error inside the fight loop must not leave C.busy set (that would pause the farm forever):
-- catch it, remember it for the status line, clear the state - the supervisor restarts the loop
function C.start()
    if on() then return end
    task.spawn(function()
        local ok, err = pcall(C.run)
        if not ok then
            C.lastError = os.date("%H:%M ") .. "combat: " .. tostring(err)
            warn("[Astra] " .. C.lastError)
            C.running, C.busy, C.fieldOverride, C.activeTarget, C.statusTarget = false, false, nil, nil, nil
            C.windyPhase,C.windyField=nil,nil
        end
    end)
end
function C.stop() C.running = false; C.busy = false; C.fieldOverride = nil; C.farmPriority=nil;C.statusTarget=nil;C.activeTarget=nil;C.windyPhase=nil;C.windyField=nil;BossStatus.clear() end
function C.anyEnabled()
    if C.farmBoss() then return true end
    local f = Cfg.flags
    if f.vicious or f.windy or f.stickbug or f.antchallenge or C.antNeeded or C.antPlaying then return true end
    for k, v in pairs(f) do if v and (k:sub(1, 4) == "mob_" or k:sub(1, 5) == "boss_") then return true end end
    return false
end

-- supervisor: run the combat loop exactly while some combat toggle is on
task.spawn(function()
    while (not getgenv or getgenv().AstraSID == SID) do
        if C.anyEnabled() then C.start() elseif C.running then C.stop() end
        task.wait(1)
    end
end)

return C
end
