-- progression.lua — Auto Progression: farm the best field you have unlocked for your hive colour and
-- keep the story quests going. Nothing here buys anything.
-- Field value = the game's own field data (FlowerZones attributes): GeneralMultiplier x the share of
-- flowers in your hive colour. Zones unlock by bee count (5 / 10 / 15 / 25 / 35 bee gates).
return function(req)
local SID = getgenv and getgenv().PollenixSID
local Cfg = req("config")
local P = { status = "off" }

local ZONES = {
    { 0,  { "Sunflower Field", "Dandelion Field", "Mushroom Field", "Blue Flower Field", "Clover Field" } },
    { 5,  { "Spider Field", "Strawberry Field", "Bamboo Field" } },
    { 10, { "Pineapple Patch", "Stump Field" } },
    { 15, { "Cactus Field", "Pumpkin Patch", "Pine Tree Forest", "Rose Field" } },
    { 25, { "Mountain Top Field" } },
    { 35, { "Coconut Field", "Pepper Patch" } },
}
-- stages by bee count: which quest givers and quest tasks are worth doing there, and the goal
-- (repeatable givers - Polar, Bucko, Riley, Honey Bee - run through "Auto Repeatable Quests")
local STAGES = {
    { bees = 0,  name = "Starter",     goal = "story quests, first bees",
      quests = { "Black Bear", "Brown Bear", "Mother Bear" }, tasks = { "Collect Pollen", "Defeat Monsters", "Feed Bees" } },
    { bees = 5,  name = "5 Bee Zone",  goal = "Panda and Science Bear quests",
      quests = { "Panda Bear", "Science Bear" }, tasks = { "Collect Goo", "Use Toys" } },
    { bees = 15, name = "15 Bee Zone", goal = "Polar Bear quests (honey, Royal Jelly)",
      quests = { "Polar Bear" }, repeatable = true },
    { bees = 25, name = "25 Bee Zone", goal = "Honey Bee and your colour's Bucko / Riley quests",
      quests = { "Honey Bee" }, colour = true, repeatable = true },
    { bees = 35, name = "35 Bee Zone", goal = "Spirit Petals from Spirit Bear quests, blooms",
      quests = { "Spirit Bear" }, tasks = { "Farm Blooms" } },
}
P.STAGES = STAGES
-- nectars that boost each hive colour, { priority, plant under % } (same as the Planters preset in the menu)
local NECTAR_PRESETS = {
    red   = { Invigorating = { 1, 80 }, Refreshing = { 2, 80 }, Satisfying = { 3, 60 } },
    blue  = { Comforting = { 1, 80 }, Motivating = { 2, 80 }, Satisfying = { 3, 70 }, Refreshing = { 4, 60 } },
    white = { Satisfying = { 1, 80 }, Comforting = { 2, 60 }, Motivating = { 3, 50 } },
}
-- level = fallback only: the boss's real level is its spawner's MonsterLevel (King Beetle Cave: 7, verified) -
-- bees under a monster's level miss it, so a boss goes on once the median bee level reaches its level
local BOSS_STAGES = {
    { name = "King Beetle", bees = 20, level = 7, spawner = "King Beetle Cave" },
    { name = "Commando Chick", bees = 25, level = 7, spawner = "Commando Chick" },
    { name = "Tunnel Bear", bees = 35, level = 9, spawner = "TunnelBear" },
    { name = "Crab", bees = 40, level = 11, spawner = "CoconutCrab" },
    { name = "Stump Snail", bees = 45, level = 12, supreme = true, spawner = "StumpSnail" },
}
function P.bossLevel(b)
    local lv
    pcall(function()
        local sp = workspace.MonsterSpawners:FindFirstChild(b.spawner)
        local v = sp and sp:FindFirstChild("MonsterLevel")
        lv = v and tonumber(v.Value)
    end)
    return lv or b.level
end
P.BOSS_STAGES = BOSS_STAGES
local Hive
pcall(function() Hive = req("hive") end)
-- average bee level (the number on each hive cell)
function P.avgLevel()
    local sum, n = 0, 0
    pcall(function()
        for x = 1, 5 do for y = 1, 10 do
            local i = Hive and Hive.cellInfo(x, y)
            if i and i.name ~= "Empty" and i.level then sum = sum + i.level; n = n + 1 end
        end end
    end)
    return n > 0 and sum / n or 0
end
-- median bee level: a freshly hatched level-1 bee pulled the average under the boss gate every time the
-- hive grew (6.0 -> 5.7 at 18 bees) although the hive was no weaker
function P.medianLevel()
    local lv = {}
    pcall(function()
        for x = 1, 5 do for y = 1, 10 do
            local i = Hive and Hive.cellInfo(x, y)
            if i and i.name ~= "Empty" then lv[#lv + 1] = tonumber(i.level) or 1 end
        end end
    end)
    if #lv == 0 then return 0 end
    table.sort(lv)
    local m = (#lv + 1) / 2
    return (lv[math.floor(m)] + lv[math.ceil(m)]) / 2
end
function P.stage(bees)
    local cur
    for _, st in ipairs(STAGES) do if bees >= st.bees then cur = st end end
    return cur
end

-- field data lives in Value objects under each FlowerZones part (GeneralMultiplier, Red, Blue, ...)
local function fval(f, name)
    local v = f:FindFirstChild(name)
    if v and v:IsA("ValueBase") then return v.Value end
    return f:GetAttribute(name)
end
P.fval = fval

function P.beeCount()
    local n = 0
    pcall(function()
        local st = require(game:GetService("ReplicatedStorage").ClientStatCache):Get()
        for _, col in pairs(st.Honeycomb or {}) do
            if type(col) == "table" then
                for _, cell in pairs(col) do if type(cell) == "table" and cell.Type then n = n + 1 end end
            end
        end
    end)
    return n
end

-- bees a field needs (nil = not one of the zone fields, e.g. Hive Hub / event fields)
function P.fieldNeeds(name)
    for _, zone in ipairs(ZONES) do for _, n in ipairs(zone[2]) do if n == name then return zone[1] end end end
end
function P.unlockedZone(bees)
    local z = 0
    for _, zone in ipairs(ZONES) do if bees >= zone[1] then z = zone[1] end end
    return z
end

-- { {field, score}, ... } best first, unlocked fields only
function P.rank(color, bees)
    local out = {}
    local fz = workspace:FindFirstChild("FlowerZones")
    if not fz then return out end
    local cap = color:sub(1, 1):upper() .. color:sub(2)
    for _, zone in ipairs(ZONES) do
        if bees >= zone[1] then
            for _, name in ipairs(zone[2]) do
                local f = fz:FindFirstChild(name)
                if f then
                    local mult = tonumber(fval(f, "GeneralMultiplier")) or 1
                    local share = tonumber(fval(f, cap)) or 0
                    local size = f.Size.X * f.Size.Z * (fval(f, "Circle") and 0.785 or 1)   -- round fields (Stump)
                    out[#out + 1] = { name, mult * share, size }
                end
            end
        end
    end
    table.sort(out, function(a, b) if math.abs(a[2] - b[2]) > 1e-6 then return a[2] > b[2] end return a[3] > b[3] end)
    return out
end

function P.best()
    local core = getgenv and getgenv().Pollenix
    local color = (core and core.hiveColor and core.hiveColor()) or "blue"
    local bees = P.beeCount()
    local r = P.rank(color, bees)
    return r[1] and r[1][1], color, bees, r
end

local turnedOn = {}
local lastRun = -1e9
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autoprog and os.clock() - lastRun < 60 then
            -- (checked every 5 s, acts once a minute) - but keep the farm running all the time
            local core = getgenv and getgenv().Pollenix
            if core and core.toggle and not core.farmOn then core.toggle(true); P.startedFarm = true end
        elseif Cfg.flags.autoprog then
            lastRun = os.clock()
            local ok, best, color, bees = pcall(P.best)
            if ok and best then
                local msg = ("%d bees (zone %d), %s hive -> best field %s"):format(bees, P.unlockedZone(bees), color, best)
                if Cfg.field ~= best and not Cfg.flags.routeRun then   -- a running route decides the field
                    Cfg.field = best
                    msg = msg .. " (switched)"
                end
                -- quests of every stage reached so far (no item use; feeding only the cheap treats the quest names)
                local function on(k) if not Cfg.flags[k] then Cfg.flags[k] = true; turnedOn[k] = true end end
                on("autoquests")
                -- the farm has to run for any of this to happen (reported: switched on, nothing moved)
                local core = getgenv and getgenv().Pollenix
                if core and core.toggle and not core.farmOn then core.toggle(true); P.startedFarm = true end
                local cur
                for _, st in ipairs(STAGES) do
                    if bees >= st.bees then
                        cur = st
                        for _, npc in ipairs(st.quests or {}) do on("quest_" .. npc) end
                        for _, t in ipairs(st.tasks or {}) do on("qtask_" .. t) end
                        if st.repeatable then on("repeatquests") end
                        if st.colour then
                            if color == "blue" then on("quest_Bucko Bee") elseif color == "red" then on("quest_Riley Bee") end
                        end
                    end
                end
                -- nectar planters once you own a reusable one (Plastic, Blue Clay, ...): the hive colour's nectars,
                -- best first (same as the Planters preset). Paper / Ticket / Sticker / Festive are never planted
                -- by the cycle. Left alone if you ticked nectars yourself.
                pcall(function()
                    local A = req("actions")
                    local eggs = (Hive and Hive.stats(60) or {}).Eggs or {}
                    local own = false
                    for _, n in ipairs(A.PLANTERS) do
                        if not A.CONSUMABLE_PLANTERS[n] and (tonumber(eggs[A.planterKey(n)]) or 0) > 0 then own = true end
                    end
                    local core2 = getgenv and getgenv().Pollenix
                    local mine = core2 and core2.nectarMode and core2.nectarMode()
                    if own and (not mine or turnedOn.nectarPreset) then
                        local pre = NECTAR_PRESETS[color] or NECTAR_PRESETS.blue
                        for _, n in ipairs({ "Comforting", "Motivating", "Satisfying", "Refreshing", "Invigorating" }) do
                            local e = pre[n]
                            if e then
                                on("nectar_" .. n)
                                Cfg.flags["prio_" .. n], Cfg.flags["min_" .. n] = e[1], e[2]
                            elseif turnedOn["nectar_" .. n] then
                                Cfg.flags["nectar_" .. n] = false; turnedOn["nectar_" .. n] = nil
                            end
                        end
                        turnedOn.nectarPreset = true
                        on("autoplanters")
                    end
                end)
                -- bosses once the hive can take them (combat still skips one it can't hurt fast enough):
                -- King Beetle and Commando Chick early (King Beetle Amulet, Mythic Egg at 50 Commando kills),
                -- Tunnel Bear mid, Coconut Crab late (guides: not before a strong hive / Vicious Lv12), Stump Snail
                -- only after the Supreme Star Amulet (its Shell Amulet - guides), Mondo Chick never on its own
                local lvl = P.medianLevel()
                local stats = Hive and Hive.stats(60)
                local supreme = false
                pcall(function()
                    local function scan(t, d) if d > 3 then return end for k, v in pairs(t) do
                        if v == "Supreme Star Amulet" or k == "Supreme Star Amulet" then supreme = true end
                        if type(v) == "table" then scan(v, d + 1) end end end
                    scan(stats.Amulets or {}, 1)
                end)
                local nextBoss
                for _, b in ipairs(BOSS_STAGES) do
                    local bl = P.bossLevel(b)
                    if bees >= b.bees and lvl >= bl and (not b.supreme or supreme) then on("boss_" .. b.name)
                    elseif not nextBoss and not Cfg.flags["boss_" .. b.name] then
                        nextBoss = ("next boss %s (Lv %d): bees %d/%d, bee level %.0f/%d%s"):format(b.name, bl, bees, b.bees,
                            lvl, bl, (b.supreme and not supreme) and ", needs the Supreme Star Amulet" or "")
                    end
                end
                P.goal = cur and (cur.name .. ": " .. cur.goal) or nil
                P.status = os.date("%H:%M ") .. msg .. (" | bee level median %.1f, avg %.1f"):format(lvl, P.avgLevel())
                    .. (nextBoss and (" | " .. nextBoss) or "")
            end
        elseif next(turnedOn) then
            -- switched off: undo only what progression turned on itself
            for k in pairs(turnedOn) do Cfg.flags[k] = false end
            turnedOn = {}
            local core = getgenv and getgenv().Pollenix
            if P.startedFarm and core and core.toggle then core.toggle(false) end
            P.startedFarm = nil
            P.status = "off"
        end
        if not Cfg.flags.autoprog then lastRun = -1e9 end
        task.wait(5)
    end
end)

return P
end
