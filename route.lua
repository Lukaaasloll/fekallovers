-- route.lua — play a Macroware-style progression route (JSON list of steps):
--   {Type="Codes", Codes={...}}           redeem the codes
--   {Type="Farming Field", Field="..."}   farm that field from now on
--   {Type="Purchase", Item="..."}         buy it (when the game says you can afford it), then equip it
--   {Type="Bees", Total=N}                hatch eggs into empty hive cells / buy a hive slot / buy a
--                                         Basic Egg until you have N bees
-- Routes: the bundled ones (routes/*.json in the repo) or your own files in workspace/Pollenix_routes.
-- Progress is saved per account (Pollenix_routes/progress_<UserId>.json), so a restart carries on.
return function(req)
local SID = getgenv and getgenv().PollenixSID
local Cfg, A = req("config"), req("actions")
local HttpService = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local plr = game:GetService("Players").LocalPlayer
local R = { status = "off", step = 0, total = 0,
    BUNDLED = { "Auto (hive colour)", "Blue Hive", "Red Hive", "White Hive", "Tad", "Fuzzy" } }
-- "Auto (hive colour)" plays the Blue / Red / White Hive route that matches your hive (Hive tab colour, or
-- what most of your bees are). The three routes follow the usual community gear order (Noob -> Pro shop ->
-- Mountain Top at 25 bees -> Porcelain gear at 33-35 -> macro path Bubble Mask + guard -> Diamond Mask /
-- Petal Belt -> Coconut gear at 45) and then each colour's endgame: Blue Tide Popper / Petal Planter, Red
-- Dark Scythe / Demon Mask / Heat-Treated & Hydroponic planters, White Gummyballer / Gummy Mask / Boots.
-- Their "Farming Field: Best" steps farm the best field you have unlocked for your colour (game field data).
-- route milestones into the live webhook message ("Send on Auto Progress Update")
local function hook(text)
    if not Cfg.flags["whs_Send on Auto Progress Update"] then return end
    pcall(function() req("webhook").event(text) end)
end
local function realName(name)
    if name == "Auto (hive colour)" then
        local core = getgenv and getgenv().Pollenix
        local c = core and core.hiveColor and core.hiveColor() or "blue"
        return (c == "red" and "Red Hive") or (c == "white" and "White Hive") or "Blue Hive"
    end
    -- the old "Blue" route (Macroware import) was replaced by "Blue Hive"; saved settings still say "Blue"
    if name == "Blue" then return "Blue Hive" end
    return name
end
R.realName = realName
local function live() return not getgenv or getgenv().PollenixSID == SID end

local DIR = "Pollenix_routes"
pcall(function() if makefolder and not isfolder(DIR) then makefolder(DIR) end end)

-- ===== route files =====
function R.list()
    local out = {}
    for _, n in ipairs(R.BUNDLED) do out[#out + 1] = n end
    pcall(function()
        for _, f in ipairs(listfiles(DIR)) do
            local n = tostring(f):match("([^/\\]+)%.json$")
            if n and not n:find("^progress_") then out[#out + 1] = "file: " .. n end
        end
    end)
    return out
end
local cache = {}
function R.load(name)
    if cache[name] then return cache[name] end
    local body
    local file = name:match("^file: (.+)$")
    if file then
        pcall(function() body = readfile(DIR .. "/" .. file .. ".json") end)
    else
        local base = (getgenv and getgenv().PollenixBase) or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
        pcall(function() body = game:HttpGet(base .. "routes/" .. name:gsub(" ", "%%20") .. ".json") end)
    end
    local ok, steps = pcall(function() return HttpService:JSONDecode(body) end)
    if ok and type(steps) == "table" then cache[name] = steps; return steps end
    return nil
end

local function progFile() return DIR .. "/progress_" .. tostring(plr.UserId) .. ".json" end
local function loadProgress()
    local ok, t = pcall(function() return HttpService:JSONDecode(readfile(progFile())) end)
    return ok and type(t) == "table" and t or {}
end
local function saveProgress(t) pcall(function() writefile(progFile(), HttpService:JSONEncode(t)) end) end
function R.reset(name)
    local t = loadProgress(); t[name or ""] = 1
    if t.parked then t.parked[name or ""] = nil end
    saveProgress(t)
end

-- ===== game data =====
local function stats() return require(RS.ClientStatCache):Get() end
-- every item sold in the world: shop item models carry ItemType + ItemCategory values
local shopMap
local function shop()
    if shopMap then return shopMap end
    shopMap = {}
    for _, d in ipairs(workspace:GetDescendants()) do
        if d.Name == "ItemType" and d:IsA("StringValue") and d.Parent and d.Parent:FindFirstChild("ItemCategory") then
            shopMap[d.Value] = shopMap[d.Value] or d.Parent.ItemCategory.Value
        end
    end
    return shopMap
end
-- a route item name -> {Type, Category}; planters are sold as Eggs "<Name>Planter"
function R.resolve(item)
    local m = shop()
    if m[item] then return { Type = item, Category = m[item] } end
    local p = item .. "Planter"
    if m[p] then return { Type = p, Category = m[p] } end
    p = item:gsub(" Planter$", "") .. "Planter"
    if m[p] then return { Type = p, Category = m[p] } end
    return nil
end
local function has(list, v) if type(list) ~= "table" then return false end for _, x in pairs(list) do if x == v then return true end end return false end
function R.owned(item, st)
    st = st or stats()
    local it = R.resolve(item)
    if has(st.Accessories, item) or has(st.Collectors, item) or has(st.Sprinklers, item) or has(st.Backpacks, item) or has(st.Parachutes, item) then return true end
    if it and it.Category == "Eggs" and it.Type:find("Planter$") then
        -- planters are counted in Eggs while in the bag; one that's planted is out - any time owned counts
        if (tonumber(st.Eggs and st.Eggs[it.Type]) or 0) > 0 then return true end
        local times = st.PlayerActiveTimes
        if times and times[(it.Type:gsub("Planter$", " Planter"))] then return true end
    end
    return false
end
-- the game's own price list: ItemPackages.GetCost(pack, stats) -> one {Category, Amount, Type} or a list
-- of them (honey + items, e.g. Belt Bag = 440K honey + 50 Pineapple + 50 Sunflower Seed + 3 Stinger).
-- CanPurchase only checks requirements, not the price (it said yes to a 150M item with 30M honey)
local function costParts(pack, st)
    local ok, c = pcall(function() return require(RS.ItemPackages).GetCost(pack, st or stats()) end)
    if not ok or type(c) ~= "table" then return nil end
    if c.Category then return { c } end
    return c
end
function R.cost(pack, st)
    for _, part in ipairs(costParts(pack, st) or {}) do if part.Category == "Honey" then return tonumber(part.Amount) end end
end
-- Return readiness, what's missing, and the honey to protect once all materials are ready.
local function afford(pack, st)
    st = st or stats()
    local okReq, req = pcall(function() return require(RS.ItemPackages).CanPurchase(pack, st) end)
    if okReq and req == false then return false, "requirements not met" end
    local parts = costParts(pack, st)
    if not parts or #parts == 0 then return false, "unknown price" end
    local missing, honey, needsItems = {}, 0, false
    for _, part in ipairs(parts) do
        if not A.allowedCost(part) then return false, "restricted cost" end
        local need = tonumber(part.Amount) or 0
        if part.Category == "Honey" then
            honey += need
        elseif part.Category == "Eggs" and part.Type then
            local have = A.materials.free(st.Eggs, part.Type)
            if have < need then
                needsItems = true
                missing[#missing + 1] = (need - have) .. " " .. part.Type
            end
        end
    end
    local balance = tonumber(st.Honey) or 0
    if honey > balance then table.insert(missing, 1, "honey " .. (honey - balance)) end
    if #missing > 0 then return false, table.concat(missing, ", "), needsItems and 0 or honey end
    return true, nil, honey
end
local function canBuy(pack, st) return (afford(pack, st)) end
R.afford = afford

-- ===== hive =====
-- cells are Honeycomb["x<col>"]["y<row>"]; a hive is 5 wide, slots fill row by row
function R.bees(st)
    local n = 0
    for _, col in pairs((st or stats()).Honeycomb or {}) do
        if type(col) == "table" then for _, c in pairs(col) do if type(c) == "table" and c.Type then n = n + 1 end end end
    end
    return n
end
local function emptyCell(st)
    local hc = st.Honeycomb or {}
    -- an unlocked cell already listed without a bee
    for kx, col in pairs(hc) do
        if type(col) == "table" then
            for ky, cell in pairs(col) do
                if type(cell) == "table" and not cell.Type then
                    local x = tonumber(tostring(kx):match("%d+")); local y = tonumber(tostring(ky):match("%d+"))
                    if x and y then return x, y end
                end
            end
        end
    end
    local unlocked = tonumber(st.UnlockedCells) or (type(st.UnlockedCells) == "table" and #st.UnlockedCells) or 0
    for i = 1, unlocked do
        local x, y = (i - 1) % 5 + 1, math.floor((i - 1) / 5) + 1
        local col = hc["x" .. x] or hc[x]
        local cell = col and (col["y" .. y] or col[y])
        if not (type(cell) == "table" and cell.Type) then return x, y end
    end
end
-- hatch the cheapest you hold first; never Diamond Eggs (5 of them buy the Diamond Mask - early game guide) or
-- Star Eggs (only when they're sure to give a gifted mythic)
local EGGS = { "Basic", "Silver", "Gold", "Mythic" }
local function ownedEgg(st)
    for _, e in ipairs(EGGS) do if (tonumber(st.Eggs and st.Eggs[e]) or 0) > 0 then return e end end
end

-- A parked recipe can buy jelly every time the balance reaches 1M.
-- Protect the full price of the next ready purchase, including the short
-- interval between earning enough honey and the route's next tick.
local function stepReserve(step, st, goal)
    if not step then return 0 end
    local pack, label
    if step.Type == "Purchase" then
        label = step.Item
        pack = R.resolve(label)
        if not pack or pack.Type == goal or R.owned(label,st) then return 0 end
    elseif step.Type == "Bees" and R.bees(st) < (tonumber(step.Total) or 0) then
        if not emptyCell(st) then
            pack, label = {Category="HiveSlot",Type="Hive Slot"}, "Hive Slot"
        elseif not ownedEgg(st) then
            pack, label = {Category="Eggs",Type="Basic"}, "Basic Egg"
        end
    end
    if not pack then return 0 end
    local _,_,cost = afford({Category=pack.Category,Type=pack.Type,Amount=1},st)
    return cost or 0, label
end
function R.honeyReserve(st, goal)
    local f = Cfg.flags
    if not f.routeRun or not f.routeName or f.routeName == "" then return 0 end
    local name = realName(f.routeName)
    local steps = R.load(name)
    if not steps then return 0 end
    -- R.step may still be zero during a reload or refer to a different route.
    return stepReserve(steps[tonumber(loadProgress()[name]) or 1], st, goal)
end

local function fmt(n)
    n = tonumber(n); if not n then return "?" end
    local u = { "", "K", "M", "B", "T" }; local i = 1
    while n >= 1000 and i < #u do n = n / 1000; i = i + 1 end
    return string.format(i == 1 and "%d" or "%.1f%s", n, u[i])
end

-- ===== one step; returns true when the step is finished =====
local function doStep(s, st)
    if s.Type == "Codes" then
        for _, c in ipairs(s.Codes or {}) do pcall(A.redeem, c); task.wait(0.6) end
        return true, "redeemed " .. #(s.Codes or {}) .. " codes"
    elseif s.Type == "Farming Field" then
        if s.Field == "Best" then
            -- the best field unlocked for your hive colour, kept up to date while the route runs
            Cfg.flags.routeAutoField = true
            local ok, best = pcall(function() return req("progression").best() end)
            if ok and best then Cfg.field = best end
            return true, "farming the best field (" .. tostring(Cfg.field) .. ")"
        end
        Cfg.flags.routeAutoField = false
        if s.Field then Cfg.field = s.Field end
        return true, "farming " .. tostring(s.Field)
    elseif s.Type == "Purchase" then
        local item = s.Item
        if R.owned(item, st) then
            if Cfg.flags.itemGoalByRoute and Cfg.flags.itemGoal == (R.resolve(item) or {}).Type then
                Cfg.flags.itemGoalOn, Cfg.flags.itemGoalByRoute = false, false; pcall(function() req("itemgoals").restore() end)
            end
            return true, "have " .. item
        end
        local pack = R.resolve(item)
        if not pack then return true, "skipped " .. item .. " (not sold anywhere)" end
        local buy = { Category = pack.Category, Type = pack.Type, Amount = 1 }
        local ok, missing = afford(buy, st)
        if missing == "restricted cost" then return true, "skipped " .. item .. " (restricted cost)" end
        if ok then
            pcall(A.buy, pack.Type, 1, pack.Category); task.wait(1.5)
            st = stats()
            if R.owned(item, st) then
                if pack.Category == "Accessory" or pack.Category == "Collector" then pcall(A.equip, pack.Type, pack.Category) end
                if Cfg.flags.itemGoalByRoute and Cfg.flags.itemGoal == pack.Type then
                    Cfg.flags.itemGoalOn, Cfg.flags.itemGoalByRoute = false, false
                    pcall(function() req("itemgoals").restore() end)
                end
                hook("Route: bought " .. item)
                return true, "bought " .. item
            end
            return false, "tried to buy " .. item
        end
        -- short of honey: the farm keeps earning it; short of items: say which (quests / farming bring them)
        local txt = (tostring(missing):gsub("honey (%d+)", function(n) return "honey " .. fmt(n) end))
        -- items missing: hand the item to Item Goals, which works out the materials (recipes, blender) and
        -- goes for them - fields with their tokens, dispensers, Coconut Crab, sprouts... - and buys it
        local G
        if Cfg.flags.routeUseGoals ~= false and not tostring(missing):find("^requirements") then
            local okG, g = pcall(req, "itemgoals"); G = okG and g or nil
        end
        local goalStuck = false
        if G and not tostring(missing):match("^honey [%d]+$") then
            -- Item Goals already collects for an earlier (parked) purchase: park this one too, its turn comes
            if Cfg.flags.itemGoalOn and Cfg.flags.itemGoal ~= pack.Type then
                return true, ("parked %s (missing %s; Item Goals is busy with %s)"):format(item, txt, tostring(Cfg.flags.itemGoal)), item
            end
            if Cfg.flags.itemGoal ~= pack.Type or not Cfg.flags.itemGoalOn then
                Cfg.flags.itemGoal, Cfg.flags.itemGoalQty, Cfg.flags.itemGoalOn = pack.Type, 1, true
                Cfg.flags.itemGoalByRoute = true
                pcall(G.step)
            end
            local gs = tostring(G.status)
            for _, l in ipairs(G.lines or {}) do if tostring(l):find("no known source") then goalStuck = true end end
            if gs:find("up to you") or gs:find("can't find") then goalStuck = true end
            txt = txt .. " | Item Goal: " .. gs
            -- Item Goals collects the materials in the background; the route goes on with the next steps
            -- meanwhile (it stood 20+ min on 5 Sunflower Seeds for the Belt Pocket) and buys this one as soon
            -- as it can (parked purchases are retried every tick)
            if not goalStuck then
                return true, ("parked %s - Item Goals collects: %s"):format(item, txt), item
            end
        end
        -- "Skip Stuck Purchases": only items missing (not honey) for 10 min -> park it and go on; parked
        -- purchases are retried in the background and bought as soon as the items are there
        if Cfg.flags.routeSkipStuck ~= false and not tostring(missing):find("honey") then
            R._stuckSince = R._stuckSince or {}
            R._stuckSince[item] = R._stuckSince[item] or os.clock()
            if os.clock() - R._stuckSince[item] > 600 then
                R._stuckSince[item] = nil
                if Cfg.flags.itemGoalByRoute then Cfg.flags.itemGoalOn, Cfg.flags.itemGoalByRoute = false, false; pcall(function() req("itemgoals").restore() end) end
                return true, "parked " .. item .. " (missing " .. txt .. ")", item
            end
            return false, ("saving for %s - missing %s (parks it in %d min)"):format(item, txt, math.ceil((600 - (os.clock() - R._stuckSince[item])) / 60))
        end
        return false, ("saving for %s - missing %s"):format(item, txt)
    elseif s.Type == "Bees" then
        local want = tonumber(s.Total) or 0
        local bees = R.bees(st)
        if bees >= want then return true, bees .. " bees" end
        local x, y = emptyCell(st)
        local egg = ownedEgg(st)
        if x and egg then
            pcall(function() RS.Events.ConstructHiveCellFromEgg:InvokeServer(x, y, egg) end)
            task.wait(1.5)
            return false, ("hatched a %s egg in %d,%d (%d/%d bees)"):format(egg, x, y, R.bees(), want)
        end
        if not x then
            local slot = { Category = "HiveSlot", Type = "Hive Slot", Amount = 1 }
            if canBuy(slot, st) then pcall(A.buy, "Hive Slot", 1, "HiveSlot"); task.wait(1.5); return false, "bought a hive slot" end
            return false, ("saving for a hive slot (%s) - %d/%d bees"):format(fmt(R.cost(slot, st)), bees, want)
        end
        local eggPack = { Category = "Eggs", Type = "Basic", Amount = 1 }
        if canBuy(eggPack, st) then pcall(A.buy, "Basic", 1, "Eggs"); task.wait(1.5); return false, "bought a Basic Egg" end
        return false, ("saving for a Basic Egg (%s) - %d/%d bees"):format(fmt(R.cost(eggPack, st)), bees, want)
    end
    return true, "skipped unknown step " .. tostring(s.Type)
end

-- the items still to buy: the next n steps of the current route + parked purchases (for material reserves)
function R.upcoming(n)
    local out = {}
    pcall(function()
        local name = realName(Cfg.flags.routeName or "")
        local steps = R.load(name); if not steps then return end
        local prog = loadProgress()
        local i = tonumber(prog[name]) or 1
        for j = i, math.min(#steps, i + (n or 15)) do
            local s = steps[j]
            if s and s.Item then out[#out + 1] = s.Item end
        end
        for _, it in ipairs((prog.parked and prog.parked[name]) or {}) do out[#out + 1] = it end
    end)
    return out
end

function R.tick()
    local name = Cfg.flags.routeName
    if not name or name == "" then R.status = "pick a route"; return end
    local picked = name
    name = realName(name)
    if Cfg.flags.routeAutoField and os.clock() - (R._bestAt or 0) > 60 then
        R._bestAt = os.clock()
        local ok, best = pcall(function() return req("progression").best() end)
        if ok and best and Cfg.field ~= best then Cfg.field = best end
    end
    local steps = R.load(name)
    if not steps then R.status = "can't load route " .. name; return end
    local prog = loadProgress()
    local i = tonumber(prog[name]) or 1
    R.total = #steps
    -- parked purchases: buy any that became affordable
    local pk = prog.parked and prog.parked[name]
    if pk and #pk > 0 then
        local st = stats()
        for j = #pk, 1, -1 do
            local item = pk[j]
            local pack = R.resolve(item)
            local function done()
                table.remove(pk, j)
                -- its Item Goal is finished: free Item Goals for the next parked purchase
                if pack and Cfg.flags.itemGoalByRoute and Cfg.flags.itemGoal == pack.Type then
                    Cfg.flags.itemGoalOn, Cfg.flags.itemGoalByRoute = false, false
                    pcall(function() req("itemgoals").restore() end)
                end
            end
            if R.owned(item, st) then done()
            elseif pack then
                local ready, _, price = afford({ Category = pack.Category, Type = pack.Type, Amount = 1 }, st)
                if not ready then continue end
                local reserve = stepReserve(steps[i], st, pack.Type)
                if price > 0 and (tonumber(st.Honey) or 0) < reserve + price then continue end
                pcall(A.buy, pack.Type, 1, pack.Category, reserve); task.wait(1.5)
                if R.owned(item) then
                    if pack.Category == "Accessory" or pack.Category == "Collector" then pcall(A.equip, pack.Type, pack.Category) end
                    hook("Route: bought " .. item)
                    done()
                end
                st = stats()
            end
        end
        -- nothing being collected: Item Goals takes the oldest parked purchase that's short of items
        if Cfg.flags.routeUseGoals ~= false and not Cfg.flags.itemGoalOn then
            for _, item in ipairs(pk) do
                local pack = R.resolve(item)
                local ok, missing = false, nil
                if pack then ok, missing = afford({ Category = pack.Category, Type = pack.Type, Amount = 1 }, st) end
                if pack and not ok and missing ~= "restricted cost" and not tostring(missing):match("^honey [%d]+$") and not tostring(missing):find("^requirements") then
                    Cfg.flags.itemGoal, Cfg.flags.itemGoalQty, Cfg.flags.itemGoalOn, Cfg.flags.itemGoalByRoute = pack.Type, 1, true, true
                    pcall(function() req("itemgoals").step() end)
                    break
                end
            end
        end
        saveProgress(prog)
        R.parked = pk
    else
        R.parked = nil
    end
    -- run quick steps back to back; stop at the first one that has to wait
    for _ = 1, 20 do
        if i > #steps then
            if R.status ~= "route finished" then hook("Route " .. name .. " finished") end
            R.step = #steps; R.status = "route finished"; return
        end
        local s = steps[i]
        local ok, done, msg, parked = pcall(doStep, s, stats())
        if ok and parked then
            prog.parked = prog.parked or {}
            prog.parked[name] = prog.parked[name] or {}
            table.insert(prog.parked[name], parked)
        end
        R.step = i
        R.status = ((picked ~= name) and (name .. " - ") or "") .. ("step %d/%d %s: %s"):format(i, #steps, tostring(s.Type), ok and tostring(msg) or ("error " .. tostring(done)))
        if not (ok and done) then break end
        i = i + 1
        prog[name] = i; saveProgress(prog)
        task.wait(0.3)
    end
end

task.spawn(function()
    while live() do
        if Cfg.flags.routeRun then
            local core = getgenv and getgenv().Pollenix
            if core and core.toggle and not core.farmOn then core.toggle(true) end   -- honey comes from farming
            pcall(R.tick)
        end
        task.wait(5)
    end
end)

return R
end
