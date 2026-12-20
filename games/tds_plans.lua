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
      towers="Molten: Farm / Shotgunner / DJ / Commander / Ranger",
      hint="Plays the Molten farm strategy when you own its towers, else Easy with Militant.",
      roles={{"Militant", "Soldier", "Scout", "Crook Boss", "Shotgunner"}},
      priority={Militant=3, Soldier=1.5} },
    { key="Gems", title="Gems", mode="Hardcore", opening=3,
      towers="Scout  /  Pyromancer  /  Engineer", hint="Hardcore run to wave ~22, then the next one (gems per wave).",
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

---------------------------------------------------------------- scripted strategies
-- One click on Coins / Gems: the first strategy whose towers are all owned is used. It sets the queue,
-- difficulty, skipping and the map vote, equips its towers and plays its steps in the match. A strategy
-- whose towers you don't own is skipped, not deleted. With none playable the goal's adaptive preset runs.
--
-- skipFrom: skip every wave from this one on (nil = never skip); noSkip: waves never skipped.
-- steps: { wave, "place", tower, id [, {at = "curve1"} | {near = id}] }  place a new tower named id on the
--                                      planner's best spot, or as close as it can to the path's first bend /
--                                      to an earlier tower of the strategy (how the guides describe the layout)
--        { wave, "up", id, level }      upgrade that tower until it reaches level (99 = as far as it goes)
-- Steps run in order; a step waits for its wave and for the money. Nothing else happens while a strategy
-- runs: no planner decisions, no selling, no boss moves, no abilities; once the steps are done it spends
-- nothing more. A strategy with maps is voted onto them when one is offered.
local function seq(list, w, kind, tower, prefix, n, level, opt)
    for i = 1, n do
        local id = prefix .. i
        list[#list + 1] = { w, "place", tower, id, opt }
        if level and level > 0 then list[#list + 1] = { w, "up", id, level } end
    end
end

P.strats = {}

-- GEMS 1 - Scout / Pyromancer / Engineer suicide run (tds.wiki/f/701784, Dec 2026): a level 1 Pyromancer
-- on the first curve, 8 level 2 Scouts round it one by one, 6 level 2 Engineers one by one before wave 17,
-- one level 2 Pyromancer, then nothing: the wave 21 balloon swarm ends it on ~22. Reported 69 gems / ~5 min.
do
    local st = { { 0, "place", "Pyromancer", "p1", { at = "curve1" } }, { 0, "up", "p1", 1 } }
    seq(st, 0, "place", "Scout", "s", 8, 2, { near = "p1" })
    seq(st, 0, "place", "Engineer", "e", 6, 2, { near = "p1" })
    st[#st + 1] = { 0, "place", "Pyromancer", "p2", { near = "p1" } }
    st[#st + 1] = { 0, "up", "p2", 2 }
    table.insert(P.strats, { key = "GemsSuicide22", goal = "Gems", title = "Scout / Pyro / Engineer to wave 22",
        mode = "hardcore", towers = { "Scout", "Pyromancer", "Engineer" }, skipFrom = 1, after = "idle",
        note = "~69 gems per run, ~5 min (reported)", steps = st })
end

-- GEMS 2 - Marissa's Solo Gem Grind (Farm economy into maxed Ace Pilots, ends on wave 41, 300+/h reported).
do
    local st = {
        { 0, "place", "Farm", "f1" }, { 0, "up", "f1", 1 }, { 0, "place", "Farm", "f2" }, { 0, "up", "f2", 1 },
        { 0, "place", "Farm", "f3" }, { 0, "up", "f3", 1 },
        { 5, "place", "Ace Pilot", "a1" }, { 5, "place", "Farm", "f4" }, { 5, "up", "f4", 1 },
        { 6, "up", "a1", 1 }, { 6, "place", "Farm", "f5" }, { 6, "up", "f5", 1 },
        { 7, "up", "f1", 2 }, { 7, "place", "Farm", "f6" },
        { 8, "up", "f2", 2 }, { 8, "up", "f6", 1 }, { 9, "up", "f1", 3 },
        { 10, "place", "Crook Boss", "cb" }, { 10, "up", "cb", 3 },
        { 12, "up", "a1", 2 }, { 12, "up", "f3", 2 },
        { 13, "up", "f2", 3 }, { 13, "up", "f4", 2 }, { 13, "place", "Farm", "f7" },
        { 14, "up", "f3", 3 }, { 14, "up", "f5", 2 }, { 14, "up", "f7", 1 },
        { 15, "up", "f4", 3 }, { 15, "up", "f5", 3 },
        { 16, "place", "Pyromancer", "p1" }, { 16, "up", "p1", 2 }, { 16, "place", "Pyromancer", "p2" }, { 16, "up", "p2", 2 },
        { 17, "up", "a1", 99 }, { 21, "place", "Commander", "c1" }, { 21, "up", "c1", 1 },
        { 22, "place", "Ace Pilot", "a2" }, { 22, "up", "a2", 99 }, { 25, "up", "c1", 2 },
    }
    seq(st, 27, "place", "Ace Pilot", "x", 8, 99)
    table.insert(P.strats, { key = "GemsMarissa41", goal = "Gems", title = "Marissa's Farm / Ace Pilot to wave 41",
        mode = "hardcore", towers = { "Farm", "Ace Pilot", "Crook Boss", "Pyromancer", "Commander" }, skipFrom = 1,
        after = "idle", note = "300+ gems / hour (reported)", steps = st })
end

-- COINS 1 - "Final Brain Cell" style Molten run (guides 2026: Molten, short maps Grass Isle / Pizza Party /
-- Toyboard, Farm economy, Shotgunner early, Commander + DJ buffs, Ranger as boss killer; ~17.5k/h with boosts).
-- The guides give the rules, not a wave list: these steps follow them; the planner covers what's left.
do
    local st = {
        { 0, "place", "Shotgunner", "s1", { at = "curve1" } }, { 1, "place", "Farm", "f1" }, { 2, "up", "f1", 1 },
        { 2, "place", "Farm", "f2" }, { 3, "up", "f2", 1 }, { 3, "place", "Shotgunner", "s2", { near = "s1" } },
        { 4, "up", "s1", 2 }, { 4, "place", "Farm", "f3" }, { 5, "up", "f1", 2 }, { 5, "up", "f2", 2 },
        { 6, "up", "f3", 2 }, { 7, "place", "DJ Booth", "dj" }, { 7, "up", "s2", 2 },
        { 8, "up", "f1", 3 }, { 8, "up", "f2", 3 }, { 9, "place", "Commander", "c1" }, { 9, "up", "dj", 1 },
        { 10, "place", "Ranger", "r1", { near = "s1" } }, { 11, "up", "r1", 2 }, { 11, "up", "f3", 3 },
        { 12, "up", "c1", 2 }, { 12, "up", "dj", 2 }, { 13, "up", "r1", 3 },
        { 15, "up", "r1", 4 }, { 15, "place", "Ranger", "r2", { near = "r1" } }, { 17, "up", "r2", 3 }, { 18, "up", "c1", 3 },
        { 20, "up", "r1", 99 }, { 20, "up", "r2", 4 }, { 20, "up", "f1", 4 }, { 20, "up", "f2", 4 },
        { 23, "up", "r2", 99 }, { 23, "place", "Ranger", "r3", { near = "r1" } }, { 24, "up", "r3", 99 }, { 26, "up", "c1", 99 },
    }
    table.insert(P.strats, { key = "CoinsMolten", goal = "Coins", title = "Molten farm rush (Final Brain Cell)",
        mode = "survival", difficulty = "Molten", maps = { "Grass Isle", "Pizza Party", "Toyboard" },
        -- the guides: build up first, skip "as soon as the button lights up" once the defense holds (~wave 20)
        towers = { "Farm", "Shotgunner", "DJ Booth", "Commander", "Ranger" }, skipFrom = 20, after = "idle",
        note = "up to ~17.5k coins / hour with boosts (reported)", steps = st })
end

function P.strat(key)
    for _,s in ipairs(P.strats) do if s.key == key then return s end end
end
-- first strategy for this goal whose towers are all owned (owned = set of tower names)
function P.pickStrat(goal, owned)
    for _,s in ipairs(P.strats) do
        if s.goal == goal then
            local ok = true
            for _,t in ipairs(s.towers) do if not owned[t] then ok = false break end end
            if ok then return s end
        end
    end
end
-- a preset whose roles are exactly the strategy's towers (for the loadout)
function P.stratPreset(base, s)
    local roles = {}
    for _,t in ipairs(s.towers) do roles[#roles + 1] = { t } end
    return setmetatable({ roles = roles, strat = s }, { __index = base })
end
-- the strategy's own queue / difficulty / skipping
function P.applyStrat(f, s)
    f.strat = s and s.key or ""
    if not s then return end
    f.joinMode = s.mode
    if s.mode == "survival" then f.difficulty, f.autoDifficulty = s.difficulty or "Easy", true end
    f.autoSkip, f.skipFrom = s.skipFrom ~= nil, s.skipFrom or 1
end
-- the step list as planner actions (ids -> indexes)
function P.stratActions(s)
    local acts, idx, n = {}, {}, 0
    for _,step in ipairs(s.steps) do
        local w, kind = step[1], step[2]
        if kind == "place" then
            n += 1
            idx[step[4]] = n
            local opt = step[5] or {}
            acts[#acts + 1] = { kind = "place", wave = w, name = step[3], idx = n,
                near = opt.near and idx[opt.near], at = opt.at }
        elseif kind == "up" and idx[step[3]] then
            acts[#acts + 1] = { kind = "upto", wave = w, idx = idx[step[3]], level = step[4] }
        end
    end
    return acts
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
    f.strat = ""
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
