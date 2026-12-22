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
-- skipFrom: skip every wave from this one on (nil = never skip); noSkip: waves never skipped;
-- skipWaves: only these waves are skipped. abilities: ability names (parts) the strategy uses all game.
-- djTrack: { [wave] = "Purple" / "Red" / "Green" }. Extra steps: { w, "target", id, mode }, { w, "sellall" }.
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

-- GEMS - "solo farm gems strategy" by Biaroslav (youtube.com/watch?v=WHhUpuE7qg8, Nov 2026; doc
-- docs.google.com/document/d/1HjC-wgC0-RmtsbaME-uafp8CZfD57R0fuyx5t8l_oSc): Hardcore (30 waves) on Wretched Front,
-- Farm / Boomerang / Crook Boss / Minigunner, skip every wave. ~2.3k gems / hour reported (comments: 2-2.6k).
-- Positions: the doc's placement map fitted to the path's last bends (homography on 6 path corners,
-- < 1 stud error); the defense sits between the path's last two U turns. Farms have no spot in the doc.
do
    local st = {}
    seq(st, 1, "place", "Farm", "f", 5, 1)                                         -- wave 1-3: 5 farms lv 1
    st[#st + 1] = { 4, "place", "Boomerang", "b", { x = 6.0, z = 16.7 } }         -- wave 4: boomerang lv 1
    for i = 1, 5 do st[#st + 1] = { 4, "up", "f" .. i, 2 } end                     -- wave 4-6: farms lv 2 + 1 more
    st[#st + 1] = { 4, "place", "Farm", "f6" } st[#st + 1] = { 4, "up", "f6", 2 }
    st[#st + 1] = { 7, "place", "Farm", "f7" } st[#st + 1] = { 7, "up", "f7", 2 } -- wave 7: 1 more lv 2 farm
    st[#st + 1] = { 7, "up", "b", 2 }                                              -- wave 7: boomerang lv 2
    for i = 1, 3 do st[#st + 1] = { 7, "up", "f" .. i, 3 } end                     -- wave 7-9: 2-3 farms lv 3
    st[#st + 1] = { 10, "up", "b", 3 }                                             -- wave 10: boomerang lv 3
    st[#st + 1] = { 11, "place", "Farm", "f8" }                                    -- wave 11: 1 more farm, all lv 3
    for i = 1, 8 do st[#st + 1] = { 11, "up", "f" .. i, 3 } end
    st[#st + 1] = { 12, "place", "Crook Boss", "c1", { x = 2.1, z = 30.0 } }       -- wave 12-13: crook lv 2
    st[#st + 1] = { 12, "up", "c1", 2 }
    st[#st + 1] = { 14, "place", "Farm", "f9" } st[#st + 1] = { 14, "up", "f9", 3 } -- wave 14: 1 more lv 3 farm
    st[#st + 1] = { 16, "up", "b", 4 }                                             -- wave 16: boomerang lv 4
    local mg = { { 6.5, 22.1 }, { -0.5, 21.1 }, { -2.6, 15.1 }, { -6.5, 21.4 } }
    for i = 1, 4 do                                                                -- wave 16-18: 4 minigunners lv 2
        st[#st + 1] = { 16, "place", "Minigunner", "m" .. i, { x = mg[i][1], z = mg[i][2] } }
        st[#st + 1] = { 16, "up", "m" .. i, 2 }
    end
    st[#st + 1] = { 19, "up", "m1", 3 }                                            -- wave 19-20: 1 minigunner lv 3
    st[#st + 1] = { 23, "place", "Crook Boss", "c2", { x = -5.2, z = 29.6 } }      -- wave 23-24: 2 more crooks lv 2
    st[#st + 1] = { 23, "up", "c2", 2 }
    st[#st + 1] = { 23, "place", "Crook Boss", "c3", { x = -1.6, z = 32.8 } }
    st[#st + 1] = { 23, "up", "c3", 2 }
    for i = 2, 4 do st[#st + 1] = { 24, "up", "m" .. i, 3 } end                    -- wave 24-29: 3-4 minis + 1 crook lv 3
    st[#st + 1] = { 24, "up", "c1", 3 }
    table.insert(P.strats, { key = "GemFarmWF", goal = "Gems", title = "Biaroslav gem farm (Wretched Front)",
        mode = "hardcore", maps = { "Wretched Front" }, towers = { "Farm", "Boomerang", "Crook Boss", "Minigunner" },
        skipFrom = 1, note = "~2.3k gems / hour (reported, Nov 2026)", steps = st })
end

-- GEMS - "Gem Grind" by CrazRex (doc linked from youtube.com/watch?v=vF0opy8vLlk, Nov 2026, "works as of
-- v2.17"): Hardcore on Wretched Front, autoskip on. 4 lv2 Farms > lv2 Boomerang > 6 more lv2 Farms (10) >
-- 2 lv3 Boomerangs > 2 lv3 Freezers > Farms to lv3 > max Boomerangs > 5 lv2 Crook Bosses > Crook Bosses lv3.
-- Once wave 29 is skipped: SELL EVERYTHING (the run ends, gems are paid per wave). 1.1k gems/h reported.
do
    local st = {}
    seq(st, 0, "place", "Farm", "f", 4, 2)
    -- positions: the doc's placement map, matched to the map's path (corner of the path's last U, between it
    -- and the diagonal): Boomerangs 1 / 2, Freezers in the blue box, Crook Bosses in the red L and box
    st[#st + 1] = { 0, "place", "Boomerang", "b1", { x = 0.7, z = 23.2 } }
    st[#st + 1] = { 0, "up", "b1", 2 }
    for i = 5, 10 do st[#st + 1] = { 0, "place", "Farm", "f" .. i } st[#st + 1] = { 0, "up", "f" .. i, 2 } end
    st[#st + 1] = { 0, "up", "b1", 3 }
    st[#st + 1] = { 0, "place", "Boomerang", "b2", { x = 2.6, z = 23.2 } }
    st[#st + 1] = { 0, "up", "b2", 3 }
    st[#st + 1] = { 0, "place", "Freezer", "z1", { x = 1.0, z = 21.2 } }
    st[#st + 1] = { 0, "up", "z1", 3 }
    st[#st + 1] = { 0, "place", "Freezer", "z2", { x = 3.2, z = 21.2 } }
    st[#st + 1] = { 0, "up", "z2", 3 }
    for i = 1, 10 do st[#st + 1] = { 0, "up", "f" .. i, 3 } end
    st[#st + 1] = { 0, "up", "b1", 99 }
    st[#st + 1] = { 0, "up", "b2", 99 }
    local cb = { { -3.7, 23.2 }, { -1.9, 23.2 }, { -1.9, 21.2 }, { -1.1, 26.8 }, { 0.5, 26.8 } }
    for i = 1, 5 do
        st[#st + 1] = { 0, "place", "Crook Boss", "c" .. i, { x = cb[i][1], z = cb[i][2] } }
        st[#st + 1] = { 0, "up", "c" .. i, 2 }
    end
    for i = 1, 5 do st[#st + 1] = { 0, "up", "c" .. i, 3 } end
    st[#st + 1] = { 30, "sellall" }
    table.insert(P.strats, { key = "GemGrindWF", goal = "Gems", title = "Gem Grind (Wretched Front)",
        mode = "hardcore", maps = { "Wretched Front" }, towers = { "Farm", "Boomerang", "Freezer", "Crook Boss" },
        skipFrom = 1, note = "~1.1k gems / hour (reported)", steps = st })
end

-- COINS - "ASSASSIN Frost Melter" by @Lpea42 (doc linked from the same video): Frost (Survival) on Simplicity.
-- Assassins lv2+ on Strongest, DJ purple track on 16, red on 28 / 30 / 33, skip wave 11 quickly, chain Call To
-- Arms and spam APCs. ~5.9-6.7k coins/h without timescale (reported runs).
do
    local st = {
        { 0, "place", "Assassin", "a1" }, { 0, "place", "Assassin", "a2" },
        { 0, "up", "a1", 2 }, { 0, "target", "a1", "Strongest" }, { 0, "up", "a2", 2 }, { 0, "target", "a2", "Strongest" },
    }
    for i = 3, 6 do
        st[#st + 1] = { 0, "place", "Assassin", "a" .. i }
        st[#st + 1] = { 0, "up", "a" .. i, 2 }
        st[#st + 1] = { 0, "target", "a" .. i, "Strongest" }
    end
    st[#st + 1] = { 0, "place", "DJ Booth", "dj" }
    seq(st, 0, "place", "Crook Boss", "c", 3, 2)
    st[#st + 1] = { 0, "up", "dj", 3 }
    st[#st + 1] = { 0, "place", "Commander", "m1" }
    st[#st + 1] = { 0, "up", "m1", 2 }
    for i = 1, 6 do st[#st + 1] = { 0, "up", "a" .. i, 3 } end
    for i = 7, 8 do
        st[#st + 1] = { 0, "place", "Assassin", "a" .. i }
        st[#st + 1] = { 0, "up", "a" .. i, 3 }
        st[#st + 1] = { 0, "target", "a" .. i, "Strongest" }
    end
    -- waves 21-29
    for i = 4, 5 do st[#st + 1] = { 21, "place", "Crook Boss", "c" .. i } st[#st + 1] = { 21, "up", "c" .. i, 2 } end
    for i = 2, 3 do st[#st + 1] = { 21, "place", "Commander", "m" .. i } st[#st + 1] = { 21, "up", "m" .. i, 2 } end
    seq(st, 21, "place", "Turret", "t", 3, 2)
    for i = 1, 3 do st[#st + 1] = { 21, "up", "t" .. i, 3 } end
    st[#st + 1] = { 21, "up", "dj", 5 }
    -- waves 30-40
    for i = 1, 5 do st[#st + 1] = { 30, "up", "c" .. i, 3 } end
    for i = 1, 3 do st[#st + 1] = { 30, "up", "t" .. i, 4 } end
    for i = 1, 3 do st[#st + 1] = { 30, "up", "m" .. i, 99 } end
    for i = 1, 5 do st[#st + 1] = { 30, "up", "c" .. i, 99 } end
    for i = 1, 3 do st[#st + 1] = { 30, "up", "t" .. i, 99 } end
    for i = 1, 8 do st[#st + 1] = { 30, "up", "a" .. i, 99 } end
    for i = 9, 30 do
        st[#st + 1] = { 30, "place", "Assassin", "a" .. i }
        st[#st + 1] = { 30, "up", "a" .. i, 99 }
        st[#st + 1] = { 30, "target", "a" .. i, "Strongest" }
    end
    table.insert(P.strats, { key = "FrostMelter", goal = "Coins", title = "Frost Melter (Simplicity)",
        mode = "survival", difficulty = "Frost", maps = { "Simplicity" },
        towers = { "Assassin", "DJ Booth", "Crook Boss", "Commander", "Turret" },
        skipWaves = { 11 }, abilities = { "call", "apc" },
        djTrack = { [16] = "Purple", [28] = "Red", [30] = "Red", [33] = "Red" },
        note = "~6k coins / hour without timescale (reported)", steps = st })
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
                near = opt.near and idx[opt.near], at = opt.at,
                x = opt.x, y = opt.y, z = opt.z, fromDoc = opt.x ~= nil }
        elseif kind == "up" and idx[step[3]] then
            acts[#acts + 1] = { kind = "upto", wave = w, idx = idx[step[3]], level = step[4] }
        elseif kind == "target" and idx[step[3]] then
            acts[#acts + 1] = { kind = "target", wave = w, idx = idx[step[3]], mode = step[4] }
        elseif kind == "sellall" then
            acts[#acts + 1] = { kind = "sellall", wave = w }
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
