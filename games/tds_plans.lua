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

-- GEMS - "The EASIEST & FASTEST Solo Gem Grind With BUFFED Ace Pilot" by VexelVee (youtube.com/watch?v=5cZPpRpjkFA,
-- 20.12.2026): Hardcore on Outskirts Commune, skip every wave until the base falls (the video: wave 23 of 45 in
-- 2m31s with timescale, 96 gems + 229 XP; ~1.1k gems / hour, 2.2k with timescale). No farms.
-- Pyro lv 2 on Random > Ace Pilot lv 4 flying in reverse > Ace Pilot lv 3 on Strongest > 5 Military Bases
-- lv 0 > 1 > 2. Spots: Pyro and the first Ace from the video (camera pose fitted to the red path highlight at 0:56,
-- the statue lands within 1.3 studs); the second Ace and the Military Bases inside the same loop of the path,
-- the bases by its far corner as at 1:50 (not fitted exactly).
do
    local st = {
        { 1, "place", "Pyromancer", "p", { x = -6.8, z = 33.6 } }, { 1, "up", "p", 2 }, { 1, "target", "p", "Random" },
        { 1, "place", "Ace Pilot", "a1", { x = -10.8, z = 31.3 } }, { 1, "up", "a1", 4 }, { 1, "reverse", "a1", true },
        { 1, "place", "Ace Pilot", "a2", { x = -7.5, z = 29.5 } }, { 1, "up", "a2", 3 }, { 1, "target", "a2", "Strongest" },
    }
    local mb = { { -14.0, 24.0 }, { -10.8, 23.2 }, { -7.6, 23.6 }, { -14.2, 27.6 }, { -11.0, 26.8 } }
    for i = 1, 5 do st[#st + 1] = { 1, "place", "Military Base", "m" .. i, { x = mb[i][1], z = mb[i][2] } } end
    for lv = 1, 2 do for i = 1, 5 do st[#st + 1] = { 1, "up", "m" .. i, lv } end end
    table.insert(P.strats, { key = "AceGemsOC", goal = "Gems", title = "VexelVee Ace Pilot gems (Outskirts Commune)",
        mode = "hardcore", maps = { "Outskirts Commune" }, towers = { "Pyromancer", "Ace Pilot", "Military Base" },
        skipFrom = 1, note = "~1.1k gems / hour (2.2k with timescale), dies around wave 23 (reported)", steps = st })
end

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

-- COINS - CARNAGE "Fallen | Level 50+" (doc docs.google.com/document/d/11LQ0D96qKSdHw1R9BVLJcWIcSN-5ptCPjZWNcsKdxuU,
-- v1.1.0 for game 2.21.1, linked from CrazRex youtube.com/watch?v=JiugskCJdpY, 6.12.2026): Fallen on Simplicity,
-- ~6.45k coins / hour. Skip all waves (not 35-37), Assassins Lv 2+ on Strongest, DJ green by default, purple on
-- 16 and 19, red from 30; chain Call To Arms, use Drop the Beat. DPS slot: Accelerator (the doc ranks Juggernaut >
-- Kingpin > Accelerator > Turret). Steps in the doc's order; placement: next to the first Assassin until the map
-- is calibrated.
do
    local st = {}
    st[#st + 1] = { 1, "place", "Assassin", "a1", { at = "curve1" } }
    st[#st + 1] = { 1, "place", "Assassin", "a2", { near = "a1" } }
    for i = 1, 2 do st[#st + 1] = { 1, "up", "a" .. i, 2 } st[#st + 1] = { 1, "target", "a" .. i, "Strongest" } end
    for i = 3, 6 do
        st[#st + 1] = { 1, "place", "Assassin", "a" .. i, { near = "a1" } }
        st[#st + 1] = { 1, "up", "a" .. i, 2 } st[#st + 1] = { 1, "target", "a" .. i, "Strongest" }
    end
    st[#st + 1] = { 1, "place", "Commander", "c1", { near = "a1" } } st[#st + 1] = { 1, "up", "c1", 1 }
    st[#st + 1] = { 1, "place", "DJ Booth", "dj", { near = "a1" } } st[#st + 1] = { 1, "up", "dj", 1 }
    for i = 1, 6 do st[#st + 1] = { 1, "up", "a" .. i, 3 } end
    st[#st + 1] = { 1, "up", "dj", 3 }
    st[#st + 1] = { 1, "up", "c1", 2 }
    for i = 1, 6 do st[#st + 1] = { 1, "up", "a" .. i, 99 } end
    for i = 2, 3 do st[#st + 1] = { 1, "place", "Commander", "c" .. i, { near = "c1" } } st[#st + 1] = { 1, "up", "c" .. i, 2 } end
    for i = 1, 5 do st[#st + 1] = { 1, "place", "Crook Boss", "cb" .. i, { near = "a1" } } st[#st + 1] = { 1, "up", "cb" .. i, 2 } end
    st[#st + 1] = { 1, "up", "dj", 4 }
    for i = 1, 3 do st[#st + 1] = { 1, "up", "c" .. i, 3 } end
    for i = 1, 5 do st[#st + 1] = { 1, "up", "cb" .. i, 3 } end
    st[#st + 1] = { 1, "up", "dj", 99 }
    for i = 7, 26 do                       -- spam Assassins, leaving slots for 2 DPS (37 placements in all)
        st[#st + 1] = { 1, "place", "Assassin", "a" .. i, { near = "a1" } }
        st[#st + 1] = { 1, "up", "a" .. i, 99 } st[#st + 1] = { 1, "target", "a" .. i, "Strongest" }
    end
    for i = 1, 3 do st[#st + 1] = { 1, "up", "c" .. i, 99 } end
    for i = 1, 5 do st[#st + 1] = { 1, "up", "cb" .. i, 99 } end
    for i = 1, 2 do st[#st + 1] = { 1, "place", "Accelerator", "d" .. i, { near = "a1" } } st[#st + 1] = { 1, "up", "d" .. i, 99 } end
    table.insert(P.strats, { key = "CarnageFallen", goal = "Coins", title = "CARNAGE Fallen (Simplicity)",
        mode = "survival", difficulty = "Fallen", maps = { "Simplicity" },
        towers = { "Assassin", "Accelerator", "Crook Boss", "DJ Booth", "Commander" },
        skipFrom = 1, noSkip = { 35, 36, 37 }, abilities = { "call", "beat" }, chain = { "call" },
        djTrack = { [1] = "Green", [16] = "Purple", [17] = "Green", [19] = "Purple", [20] = "Green", [30] = "Red" },
        note = "~6.45k coins / hour (reported, Dec 2026)", steps = st })
end

-- COINS - "ASSASSIN Frost Melter" by @Lpea42 (doc linked from CrazRex, youtube.com/watch?v=vF0opy8vLlk): Frost (Survival) on Simplicity.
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

-- Strategies exported in the "TDS:" script format other macros share (TDS:Loadout / Mode / GameInfo / Place /
-- Upgrade / SetOption / Sell / VoteSkip / Ready, with "-- [ Wave N ] --" comments). Read as data, never run:
-- every placement keeps its exact recorded spot. Mode Hardcore -> a Gems strategy, any other -> Coins.
local function splitArgs(s)
    local out, i = {}, 1
    while i <= #s do
        local c = s:sub(i, i)
        if c == '"' then
            local j = s:find('"', i + 1, true) or #s + 1
            out[#out + 1] = s:sub(i + 1, j - 1); i = j + 1
        elseif c == "{" then
            local depth, j = 0, i
            repeat
                local ch = s:sub(j, j)
                if ch == "{" then depth += 1 elseif ch == "}" then depth -= 1 end
                j += 1
            until depth == 0 or j > #s
            out[#out + 1] = s:sub(i, j - 1); i = j
        elseif c:match("[%d%-%.]") then
            local num = s:match("^[%d%-%.eE]+", i)
            out[#out + 1] = tonumber(num); i += #num
        else
            i += 1
        end
    end
    return out
end
function P.importScript(text, key)
    local st, towers, maps, mods, skipWaves = {}, {}, {}, {}, {}
    local mode, difficulty, wave, count, levels, abilities = "survival", "Easy", 1, 0, {}, {}
    for line in (tostring(text) .. "\n"):gmatch("([^\n]*)\n") do
        local w = line:match("%-%-%s*%[%s*Wave%s+(%d+)")
        if w then wave = tonumber(w) end
        local fn, args = line:match("^%s*TDS:(%w+)%((.*)%)%s*$")
        if line:match("AutoGatling%s*=%s*true") then abilities[#abilities + 1] = "gatling" end
        if fn then
            local a = splitArgs(args)
            if fn == "Loadout" then
                for _, n in ipairs(a) do if type(n) == "string" then towers[#towers + 1] = n end end
            elseif fn == "Mode" then
                local m = tostring(a[1] or "")
                if m == "Hardcore" then mode, difficulty = "hardcore", "Easy"
                elseif m == "Voidcore" then mode, difficulty = "hardcore", "Hard"
                else mode, difficulty = "survival", m end
            elseif fn == "GameInfo" then
                if type(a[1]) == "string" then maps[1] = a[1] end
                for name, on in tostring(a[2] or ""):gmatch("(%w+)%s*=%s*(%w+)") do if on == "true" then mods[#mods + 1] = name end end
            elseif fn == "Place" and type(a[1]) == "string" and a[2] and a[4] then
                count += 1
                levels[count] = 0
                st[#st + 1] = { wave, "place", a[1], "t" .. count, { x = a[2], y = a[3], z = a[4] } }
            elseif fn == "Upgrade" and a[1] and levels[a[1]] then
                levels[a[1]] += 1
                st[#st + 1] = { wave, "up", "t" .. a[1], levels[a[1]], a[2] }
            elseif fn == "SetOption" and a[1] and a[2] then
                st[#st + 1] = { wave, "option", "t" .. a[1], { { a[2], a[3] } } }
            elseif fn == "Ability" and a[1] and type(a[2]) == "string" then
                -- the recorded Data table (e.g. {pathDistance = 19.7, pathName = "1"}) is passed to the game as is
                local data = {}
                for k, v in tostring(a[3] or ""):gmatch("(%w+)%s*=%s*([^,}]+)") do
                    v = v:gsub("^%s+", ""):gsub("%s+$", "")
                    data[k] = tonumber(v) or v:match('^"(.*)"$') or (v == "true" and true) or (v == "false" and false) or v
                end
                st[#st + 1] = { wave, "ability", "t" .. a[1], a[2], data }
            elseif fn == "Sell" and a[1] then
                st[#st + 1] = { wave, "sell", "t" .. a[1] }
            elseif fn == "VoteSkip" and a[1] then
                -- the second number is not a wave range (recordings list the next wave again on its own)
                skipWaves[#skipWaves + 1] = a[1]
            end
        end
    end
    if #st == 0 or #towers == 0 then return nil, "no TDS:Place / TDS:Loadout lines" end
    return { key = key, goal = mode == "hardcore" and "Gems" or "Coins", imported = true,
        title = ("%s (%s%s)"):format(key, maps[1] or "any map", mode == "hardcore" and (difficulty == "Hard" and ", Voidcore" or ", Hardcore") or (", " .. difficulty)),
        mode = mode, difficulty = difficulty, maps = #maps > 0 and maps or nil, modifiers = mods, towers = towers,
        skipWaves = skipWaves, abilities = #abilities > 0 and abilities or nil, steps = st }
end
-- imported strategies go first: they carry their exact recorded spots
function P.addImported(s)
    for i, old in ipairs(P.strats) do if old.key == s.key then table.remove(P.strats, i) break end end
    table.insert(P.strats, 1, s)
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
            acts[#acts + 1] = { kind = "upto", wave = w, idx = idx[step[3]], level = step[4], path = step[5] }
        elseif kind == "ability" and idx[step[3]] then
            acts[#acts + 1] = { kind = "ability", wave = w, idx = idx[step[3]], name = step[4], data = step[5] }
        elseif kind == "sell" and idx[step[3]] then
            acts[#acts + 1] = { kind = "sell", wave = w, idx = idx[step[3]] }
        elseif kind == "target" and idx[step[3]] then
            acts[#acts + 1] = { kind = "target", wave = w, idx = idx[step[3]], mode = step[4] }
        elseif kind == "reverse" and idx[step[3]] then
            acts[#acts + 1] = { kind = "reverse", wave = w, idx = idx[step[3]], on = step[4] ~= false }
        elseif kind == "option" and idx[step[3]] then
            acts[#acts + 1] = { kind = "option", wave = w, idx = idx[step[3]], choices = step[4] }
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
