-- hive.lua — hive cells (Bee Selector), inventory, Auto Royal Jelly, Auto Gifted Basic
-- Bee, Auto Mutations and Auto Feed, all on the bee picked in the Bee Selector.
-- From the in-game scan: workspace.Honeycombs.HiveN.Cells["Cx,y"] holds CellType
-- (e.g. "MusicBee"), CellX/CellY, LevelPart.SurfaceGui.TextLabel (level), GiftedCell.
-- Items: ConstructHiveCellFromEgg(x, y, itemKey, count, false); inventory = stats.Eggs.
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local A, Cfg = req("actions"), req("config")
local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local H = { status = "Idle" }

-- inventory keys have no spaces ("Sunflower Seed" -> "SunflowerSeed")
function H.key(item) return (tostring(item):gsub("%s", "")) end

-- cached player stats (RetrievePlayerStats is a server call, so not every frame)
local statsCache, statsAt = nil, 0
function H.stats(maxAge)
    if not statsCache or os.clock() - statsAt > (maxAge or 10) then
        local ok, st = pcall(A.getStats)
        if ok and type(st) == "table" then statsCache, statsAt = st, os.clock() end
    end
    return statsCache
end
-- Since the Beesmas 2026 update Royal Jelly works only at your own hive (the game refuses it anywhere else)
function H.nearHive(radius)
    local ok, near = pcall(function()
        local S = req("state")
        local hp, p = S.hivePosition(), S.position()
        return hp and p and (p - hp).Magnitude <= (radius or 40)
    end)
    return ok and near == true
end
function H.count(item)
    local st = H.stats(5)
    local eggs = st and st.Eggs
    return eggs and tonumber(eggs[H.key(item)]) or nil
end

local function myHive()
    local hc = workspace:FindFirstChild("Honeycombs"); if not hc then return end
    for _, h in ipairs(hc:GetChildren()) do
        local o = h:FindFirstChild("Owner")
        if o and o.Value == plr then return h end
    end
end

function H.cell(x, y)
    local h = myHive(); local cells = h and h:FindFirstChild("Cells")
    return cells and cells:FindFirstChild(("C%d,%d"):format(x, y))
end

local function pretty(t) return (tostring(t):gsub("(%l)(%u)", "%1 %2")) end

-- { type = "MusicBee", name = "Music Bee", level = 17, gifted = true } or nil if empty
-- the saved hive (stats.Honeycomb.x<col>.y<row> = { Type = "Riley", Lvl = 6, Traits = { "Gifted" } }): used when
-- the hive model isn't there / has no level shown (far from the hive the cells stream out: a 5-Basic hive was
-- counted as 2 Basic, a new bee had no level)
local function savedCell(x, y)
    local st = H.stats(10)
    local col = st and st.Honeycomb and st.Honeycomb["x" .. x]
    local c = col and col["y" .. y]
    if type(c) ~= "table" then return nil end
    if not c.Type then return { type = "", name = "Empty", level = 0, gifted = false } end
    local gifted = false
    for _, tr in pairs(c.Traits or {}) do if tr == "Gifted" then gifted = true end end
    local t = tostring(c.Type) .. "Bee"
    return { type = t, name = pretty(t), level = tonumber(c.Lvl), gifted = gifted }
end
function H.cellInfo(x, y)
    local c = H.cell(x, y); if not c then return savedCell(x, y) end
    local ct = c:FindFirstChild("CellType")
    local t = ct and ct.Value or ""
    if t == "" or t == "Empty" then
        local sv = savedCell(x, y)
        if sv and sv.type ~= "" then return sv end
        return { type = "", name = "Empty", level = 0, gifted = false }
    end
    local lv
    pcall(function() lv = tonumber(c.LevelPart.SurfaceGui.TextLabel.Text) end)
    if not lv then local sv = savedCell(x, y); lv = sv and sv.type == t and sv.level or nil end
    local g = c:FindFirstChild("GiftedCell")
    local gifted = false
    pcall(function() gifted = g ~= nil and g.Transparency < 1 end)
    return { type = t, name = pretty(t), level = lv, gifted = gifted }
end

function H.selected()
    return tonumber(Cfg.flags.beeCol) or 1, tonumber(Cfg.flags.beeRow) or 1
end
function H.selectedText()
    local x, y = H.selected()
    local i = H.cellInfo(x, y)
    if not i then return "Selected Bee: \u{2014}" end
    if i.name == "Empty" then return "Selected Bee: (empty cell)" end
    return ("Selected Bee: %s%s (Lvl %s)"):format(i.gifted and "gifted " or "", i.name, tostring(i.level or "?"))
end

-- bee rarities (for "Selected Rarities")
local RARITY = {}
for r, list in pairs({
    Common = { "Basic" },
    Rare = { "Bomber", "Brave", "Bumble", "Cool", "Hasty", "Looker", "Rad", "Rascal", "Stubborn" },
    Epic = { "Bubble", "Bucko", "Commander", "Demo", "Exhausted", "Fire", "Frosty", "Honey", "Rage", "Riley", "Shocked" },
    Legendary = { "Baby", "Carpenter", "Demon", "Diamond", "Lion", "Music", "Ninja", "Shy" },
    Mythic = { "Buoyant", "Fuzzy", "Precise", "Spicy", "Tadpole", "Vector" },
    Event = { "Bear", "Cobalt", "Crimson", "Digital", "Festive", "Gummy", "Photon", "Puppy", "Tabby", "Vicious", "Windy" },
}) do for _, b in ipairs(list) do RARITY[b:lower() .. "bee"] = r end end
H.RARITY = RARITY

-- does the bee in the cell satisfy the Royal Jelly targets?
local function rjHit(info)
    local f = Cfg.flags
    local t = info.type:lower()
    local any = false
    if f.rjBee and f.rjBee ~= "Any" then
        any = true
        if t == (f.rjBee:lower():gsub("%s", "") .. "bee") then return true end
    end
    if f.rjRarity then
        any = true
        if f.rjRarity == "Gifted" then if info.gifted then return true end
        elseif RARITY[t] == f.rjRarity then return true end
    end
    if f.rjstopgifted then any = true; if info.gifted then return true end end
    return not any -- nothing configured: one jelly, then stop
end

-- roll the selected cell with an item until a stop condition is met
local function roll(flagName, item, stop, label)
    local x, y = H.selected()
    -- safety: only roll a cell you picked yourself, and never reroll a bee that already
    -- matches what you're rolling for
    if not (Cfg.flags.beeCol or Cfg.flags.beeRow) then
        H.status = label .. ": pick a bee in the Bee Selector first"; Cfg.flags[flagName] = false; return
    end
    local first = H.cellInfo(x, y)
    if first and first.name ~= "Empty" and stop(first) then
        H.status = label .. ": already " .. (first.gifted and "gifted " or "") .. first.name; Cfg.flags[flagName] = false; return
    end
    while Cfg.flags[flagName] do
        local have = H.count(item)
        if have ~= nil and have <= 0 then H.status = "Out of " .. item; break end
        if item == "RoyalJelly" and not H.nearHive() then
            H.status = label .. ": waiting until you are at your hive (Royal Jelly works only there)"
            task.wait(2)
            continue
        end
        pcall(A.feedBee, x, y, H.key(item), 1, false)
        task.wait(1.6)
        local info = H.cellInfo(x, y)
        H.status = label .. ": " .. (info and (info.gifted and "gifted " or "") .. info.name or "?")
        if info and stop(info) then H.status = label .. " done: " .. (info.gifted and "gifted " or "") .. info.name; break end
    end
    Cfg.flags[flagName] = false
end

-- Auto Royal Jelly
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.rj then roll("rj", "RoyalJelly", rjHit, "Royal Jelly") end
        task.wait(1)
    end
end)

-- Auto Gifted Basic Bee: basic eggs on the selected cell until it's gifted
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.giftedbasic then roll("giftedbasic", "Basic", function(i) return i.gifted end, "Gifted Basic") end
        task.wait(1)
    end
end)

-- mutations as the game stores them: ClientStatCache.Honeycomb["x<col>"]["y<row>"].Mutas = { ConvRateMul = 1.18 }
-- (verified in game; the types come from ReplicatedStorage.BeeStats.BeeMutations:GetMutationTypes())
local MUT_KEYS = {
    ["Movespeed"] = { Movespeed = true },
    ["Convert Rate"] = { ConvRateMul = true, ConvRateAdd = true },
    ["Gather"] = { GatherMul = true, GatherAdd = true },
    ["Attack"] = { AttackMul = true, AttackAdd = true },
    ["Ability Rate"] = { AbilityRate = true },
    ["Critical Chance"] = { CriticalChance = true },
    ["Instant Conversion"] = { InstantConversion = true },
    ["Energy"] = { Energy = true },
}
function H.mutations(x, y)
    local ok, st = pcall(function() return require(game:GetService("ReplicatedStorage").ClientStatCache):Get() end)
    local b = ok and st and st.Honeycomb and st.Honeycomb["x" .. x] and st.Honeycomb["x" .. x]["y" .. y]
    return type(b) == "table" and type(b.Mutas) == "table" and b.Mutas or nil
end
function H.mutSig(m)
    if not m then return "" end
    local t = {}
    for k, v in pairs(m) do t[#t + 1] = tostring(k) .. "=" .. tostring(v) end
    table.sort(t)
    return table.concat(t, ",")
end
-- Auto Mutations: Bitterberry (Feed Amount at a time) on the selected bee
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.mutations then
            -- a mutated bee's level number turns colored: feed until that happens, then stop
            local x, y = H.selected()
            local function levelColor()
                local c, col = H.cell(x, y), nil
                pcall(function() col = c.LevelPart.SurfaceGui.TextLabel.TextColor3 end)
                return col
            end
            if not (Cfg.flags.beeCol or Cfg.flags.beeRow) then
                H.status = "Mutations: pick a bee in the Bee Selector first"; Cfg.flags.mutations = false
            else
                H._mutStart = H._mutStart or levelColor()
                local now = levelColor()
                local have = H.count("Bitterberry")
                local want = Cfg.flags.mutType or "Any"
                local muts = H.mutations(x, y)          -- the game's own record of the bee's mutation
                local sig = H.mutSig(muts)
                H._mutSigStart = H._mutSigStart or sig
                local hit
                if want ~= "Any" and muts then
                    for k in pairs(muts) do if (MUT_KEYS[want] or {})[k] then hit = k end end
                elseif want == "Any" then
                    hit = (sig ~= H._mutSigStart and sig ~= "") or (now and H._mutStart and now ~= H._mutStart)
                end
                if hit then
                    H.status = "Mutations: got " .. (type(hit) == "string" and hit or "a mutation") .. "!"; Cfg.flags.mutations = false
                elseif have ~= nil and have <= 0 then
                    H.status = "Out of Bitterberry"; Cfg.flags.mutations = false
                else
                    local amt = math.max(1, tonumber(Cfg.flags.bitterFeed) or 1)
                    pcall(A.feedBee, x, y, "Bitterberry", amt, false)
                    H.status = "Mutations: fed " .. amt .. " Bitterberry"
                end
            end
            if not Cfg.flags.mutations then H._mutStart = nil; H._mutSigStart = nil end
            task.wait(2)
        else
            task.wait(1)
        end
    end
end)

-- Auto Feed: the selected treat to the selected bee, "Fruits To Feed" per round,
-- stopping after "Fruits Limit" in total or when you run out
task.spawn(function()
    local fed = 0
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.feed then
            local x, y = H.selected()
            local item = Cfg.flags.treatType or "Treat"
            local chunk = math.max(1, tonumber(Cfg.flags.fruitsFeed) or 1)
            local limit = tonumber(Cfg.flags.fruitsLimit) or math.huge
            local have = H.count(item)
            if have ~= nil then chunk = math.min(chunk, have) end
            chunk = math.min(chunk, limit - fed)
            if not A.allowedMaterial(item) then
                H.status = "Protected item: " .. tostring(item); Cfg.flags.feed = false; fed = 0
            elseif chunk <= 0 then
                H.status = "Feed done (" .. fed .. ")"; Cfg.flags.feed = false; fed = 0
            else
                pcall(A.feedBee, x, y, H.key(item), chunk, false)
                fed = fed + chunk
                H.status = ("Fed %d %s"):format(fed, item)
                task.wait(2)
            end
        else
            fed = 0
            task.wait(1)
        end
    end
end)

return H
end
