-- Vesper TDS. These are starting settings, not imported macros or guaranteed rewards.
local P = {}

-- Roblox can finish loading the place well before TDS mounts its interface.
-- Match voting can precede both the hotbar contents and the map geometry.
function P.hudReady(gui, lobby)
    if not gui then return false end
    for _,screen in ipairs(gui:GetChildren()) do
        local name = screen.Name
        if screen:IsA("ScreenGui") and screen.Enabled and
            ((lobby and name == "ReactLobbyHud") or
             (not lobby and (name == "ReactUniversalHotbar" or name:match("^ReactGame")))) then
            return true
        end
    end
    return false
end

P.list = {
    { key="Coins", title="Coins", mode="Easy", map="Dead Ahead", opening=2,
      towers="Militant", hint="Prefer Dead Ahead. Add modifiers manually if unlocked.",
      roles={{"Militant", "Soldier", "Scout", "Crook Boss", "Shotgunner"}},
      priority={Militant=3, Soldier=1.5} },
    { key="Gems", title="Gems", mode="Hardcore", opening=3,
      towers="Scout  /  Pyromancer  /  Engineer", hint="Aim for wave 22+. Keep going while the base holds.",
      roles={{"Scout", "Soldier", "Militant", "Crook Boss", "Shotgunner"},
             {"Pyromancer", "Ace Pilot", "Demoman", "Mortar"},
             {"Engineer", "Minigunner", "Militant", "Ranger", "Ace Pilot"}},
      priority={Scout=1.5, Pyromancer=2, Engineer=2.5} },
    { key="Event", title="Event", mode="Krampus Frosthold", opening=4,
      towers="Star Cannon  /  Crook Boss  /  Ace Pilot  /  Pyromancer  /  DJ",
      hint="Enter Krampus Frosthold solo from the event lobby. Choose difficulty there.",
      roles={{"Crook Boss", "Soldier", "Scout", "Militant", "Shotgunner"},
             {"Star Cannon", "Engineer", "Minigunner", "Ranger"},
             {"Ace Pilot", "Pursuit", "Sniper", "Ranger"},
             {"Pyromancer", "Demoman", "Mortar", "Rocketeer"},
             {"DJ Booth", "Commander", "Medic"}},
      priority={["Star Cannon"]=2.5, ["Ace Pilot"]=2, Pyromancer=2, ["Crook Boss"]=1.5} },
}
function P.get(key)
    for _,p in ipairs(P.list) do if p.key == key then return p end end
end

-- Each row is one role. Keep the route's first choice, then prefer an active
-- Golden perk among replacements. Never count the same tower twice.
function P.selectTowers(p, owned, golden, slots)
    local names, used = {}, {}
    for i,role in ipairs(p.roles) do
        if #names >= slots then break end
        local pick
        for j,name in ipairs(role) do
            if owned[name] and not used[name] then
                pick = pick or name
                if j == 1 or golden[name] then pick = name break end
            end
        end
        if pick then
            table.insert(names, pick)
            used[pick] = true
        elseif i == 1 then
            return nil, "No opening tower available."
        end
    end
    return names
end

-- Preserve real slot indices even when the hotbar has gaps.
function P.bar(data)
    if type(data) ~= "table" or type(data.Troops) ~= "table" then return end
    local slots = tonumber(data.TroopSlots or data.MaxTroops or 5)
    if not slots or slots < 1 or slots > 5 or slots % 1 ~= 0 then return end
    local names, index, seen = {}, {}, {}
    for key,name in pairs(data.Troops) do
        local slot = tonumber(key)
        if not slot or slot < 1 or slot > slots or slot % 1 ~= 0 or seen[slot] then return end
        seen[slot] = true
        if name ~= false and name ~= "" then
            if type(name) ~= "string" or index[name] then return end
            index[name] = slot
            table.insert(names, name)
        end
    end
    table.sort(names, function(a,b) return index[a] < index[b] end)
    return names, slots, index
end

function P.activeGolden(equipped, golden)
    golden = golden or {}
    if type(equipped.GoldenPerks) == "table" then
        for k,v in pairs(equipped.GoldenPerks) do
            if v == true then golden[k] = true
            elseif v == false then golden[k] = nil
            elseif type(v) == "string" then golden[v] = true end
        end
    end
    return golden
end

function P.apply(f, key)
    local p = assert(P.get(key))
    f.goal, f.source, f.opening = key, "Auto", p.opening
    f.autoJoin, f.autoReady = key ~= "Event", key ~= "Event"
    f.joinMode = key == "Gems" and "hardcore" or "survival"
    f.difficulty, f.autoDifficulty = "Easy", key == "Coins"
    f.autoSkip, f.skipFrom = key ~= "Event", 1
    f.afterGame, f.learnMode = "Play again", "Best only"
end

function P.stop(f)
    f.goal, f.source, f.afterGame = "Custom", "Off", "Nothing"
    f.autoJoin, f.autoReady, f.autoDifficulty, f.autoSkip = false, false, false, false
end

function P.difficulty(f)
    return f.joinMode == "hardcore" and "Hardcore" or f.difficulty
end

function P.eventMap(map)
    local s = tostring(map):lower()
    return s:find("krampus", 1, true) ~= nil or s:find("frosthold", 1, true) ~= nil
end

-- Don't subtract a zero placeholder while currency values are still replicating.
function P.delta(value, start)
    if type(value) == "number" and type(start) == "number" then return value - start end
end
function P.rate(gain, seconds)
    if gain and seconds > 0 then return math.floor(gain * 3600 / seconds + 0.5) end
end
function P.score(run, goal)
    local seconds = run.seconds or (run.minutes or 0) * 60
    local gain = goal == "Gems" and run.gems or (goal == "Coins" and run.coins)
    if gain and gain > 0 and seconds > 0 then return 100000 + P.rate(gain, seconds) end
    if run.win then return 1000 + (run.hp or 0)*3 + (run.coinsPerMin or 0)*0.5 - (run.minutes or 0) end
    return (run.waves or 0)*10 + (run.hp or 0)*0.1
end
function P.usable(run, goal)
    return run.win or (goal == "Gems" and (run.gems or 0) > 0)
end

-- Each pass searches around the last valid winner, never a rounded world position.
-- At most 81 + 3*24 probes, even if a ledge rejects every fine candidate.
function P.refine(probe)
    local best, score, bx, bz, distance = nil, nil, 0, 0, math.huge
    for i,step in ipairs({0.5, 0.125, 0.03125, 0.01}) do
        local x0,z0,r = bx,bz,i == 1 and 4 or 2
        for x=-r,r do
            for z=-r,r do
                if i > 1 and x == 0 and z == 0 then continue end
                local dx,dz = x0+x*step,z0+z*step
                local pos, quality = probe(dx,dz)
                local d = dx*dx+dz*dz
                if pos and (not score or quality > score or (quality == score and d < distance)) then
                    best,score,bx,bz,distance = pos,quality,dx,dz,d
                end
            end
        end
        if not best then break end
    end
    return best
end
return P
