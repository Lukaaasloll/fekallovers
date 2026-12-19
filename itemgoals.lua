-- itemgoals.lua — Item Goals ("Auto Progression for items"): pick an item (Coconut Belt, Turpentine, ...),
-- Pollenix reads what it costs straight from the game - shop price via ItemPackages.GetCost, blender
-- recipes via BlenderRecipes.Get - breaks it down to base materials, subtracts what you already have and
-- then works on what's missing:
--   * base materials: farms the field that drops them (their tokens get top priority while farming),
--     switches on the dispensers / bosses / extras that give them (Coconut Crab, sprouts, ...)
--   * blender items: blends them (deepest first) as soon as the ingredients are there and the blender is free
--   * the goal itself: blends it or buys it once everything is together (honey + materials only)
-- It never spends Robux; Tickets only with the "Spend Tickets" switches (off by default). Everything it switched on is switched back off when you stop it
-- or the goal is done.
return function(req)
local SID = getgenv and getgenv().PollenixSID
local Cfg, A, Hive, Tok = req("config"), req("actions"), req("hive"), req("tokens")
local RS = game:GetService("ReplicatedStorage")
local G = { status = "off", lines = {} }

local function key(name) return (tostring(name):gsub("%s", "")) end
-- goal reached / bought -> a line in the live webhook message ("Send on Auto Progress Update")
local function hook(text)
    if not Cfg.flags["whs_Send on Auto Progress Update"] then return end
    pcall(function() req("webhook").event(text) end)
end

-- where base materials come from (inventory key -> sources). field = best field to farm for its tokens,
-- disp = dispensers to run, boss = boss to fight, flags = extras to switch on
local SOURCES = {
    Coconut       = { field = "Coconut Field", disp = { "Coconut Dispenser" }, boss = "Crab", flags = { "coconuts" } },
    Pineapple     = { field = "Pineapple Patch" },
    Strawberry    = { field = "Strawberry Field", disp = { "Strawberry Dispenser" } },
    Blueberry     = { field = "Blue Flower Field", disp = { "Blueberry Dispenser" } },
    SunflowerSeed = { field = "Sunflower Field" },
    Treat         = { disp = { "Treat Dispenser" } },
    RoyalJelly    = { disp = { "Free Royal Jelly Dispenser" } },
    Glue          = { disp = { "Glue Dispenser" } },
    MagicBean     = { flags = { "sprouts" } },
    Stinger       = { field = "Pepper Patch", flags = { "vicious" } },
    Gumdrops      = { field = "Clover Field" },
    MoonCharm     = { field = "Clover Field" },
    -- Spirit Petals come from Spirit Bear's quests (Petal Belt / Petal Wand / Petal Planter), Diamond Eggs from
    -- the Black / Brown Bear lines (5 make the Diamond Mask)
    SpiritPetal   = { flags = { "autoquests", "quest_Spirit Bear" } },
    Diamond       = { flags = { "autoquests", "quest_Black Bear", "quest_Brown Bear" }, hint = "Black / Brown Bear quests" },
    JellyBeans    = { flags = { "autoquests", "quest_Brown Bear" }, hint = "Brown Bear quests" },
    Bitterberry   = { field = "Pineapple Patch", flags = { "puffshrooms" } },
    Neonberry     = { flags = { "puffshrooms" }, hint = "Puffshrooms" },
    -- Honeysuckles: Puffshrooms and Ladybugs drop them
    Honeysuckle   = { flags = { "puffshrooms", "mob_Ladybug" } },
}
SOURCES.DiamondEgg = SOURCES.Diamond
for _, nectar in ipairs({ "Comforting", "Refreshing", "Motivating", "Satisfying", "Invigorating" }) do
    SOURCES[nectar .. "Vial"] = { nectar = nectar, hint = "Nectar Condenser (manual)" }
end
G.SOURCES = SOURCES

-- ---------- what does it cost? ----------
local IP
local function itemPackages()
    if not IP then pcall(function() IP = require(RS.ItemPackages) end) end
    return IP
end
-- items worth making in the blender on the way to a goal (Star Jelly too - you craft it). Moon Charms, Gumdrops, Royal Jelly
-- have recipes too, but you collect those (blending 387 Star Jelly out of Glitter / Moon Charms was the
-- first plan for 5 Turpentine - nonsense); they count as materials to collect unless they ARE the goal
local BLENDABLE = { RedExtract = true, BlueExtract = true, Oil = true, Enzymes = true, Glue = true, TropicalDrink = true,
    PurplePotion = true, SuperSmoothie = true, SoftWax = true, HardWax = true, CausticWax = true, SwirledWax = true,
    Turpentine = true, Glitter = true, StarJelly = true }
G.BLENDABLE = BLENDABLE
-- blender recipe of an inventory item: list of { type, amount } or nil
local function recipeOf(k)
    local r = A.recipe(k)
    if not (r and type(r.Ingredients) == "table") then return nil end
    local out = {}
    for _, ing in ipairs(r.Ingredients) do out[#out + 1] = { type = key(ing.Type), amount = tonumber(ing.Amount) or 1 } end
    return #out > 0 and out or nil
end
-- shop items: Workspace.Shops.<shop>.Items.<item> carry ItemType + ItemCategory values (the part's own
-- name isn't always the item, e.g. Demon Mask is "Part")
local function shopItems()
    local out = {}
    pcall(function()
        for _, shop in ipairs(workspace.Shops:GetChildren()) do
            local items = shop:FindFirstChild("Items")
            for _, it in ipairs(items and items:GetChildren() or {}) do
                local t, c = it:FindFirstChild("ItemType"), it:FindFirstChild("ItemCategory")
                if t and c and t.Value ~= "" then out[#out + 1] = { type = tostring(t.Value), cat = tostring(c.Value), shop = shop.Name } end
            end
        end
    end)
    return out
end
G.shopItems = shopItems
local function categoryOf(name)
    for _, it in ipairs(shopItems()) do if it.type == name then return it.cat end end
end
-- shop price: ItemPackages.GetCost({Category, Type, Amount}, stats) (verified: the plain name gives nil)
-- -> honey + list of { type, amount } + anything we won't spend
local function shopCost(name, qty)
    local ip = itemPackages(); if not ip then return nil end
    local cat = categoryOf(name); if not cat then return nil end
    local st = Hive.stats(5)
    local ok, c = pcall(ip.GetCost, { Category = cat, Type = name, Amount = qty or 1 }, st)
    if not ok or type(c) ~= "table" then return nil end
    if c.Category then c = { c } end
    local honey, items, other = 0, {}, {}
    for _, e in ipairs(c) do
        local cc = tostring(e.Category)
        if cc == "Honey" then honey = honey + (tonumber(e.Amount) or 0)
        elseif cc == "Eggs" and e.Type and A.allowedCost(e) then items[#items + 1] = { type = key(e.Type), amount = tonumber(e.Amount) or 1 }
        else other[#other + 1] = cc .. (e.Type and (" " .. tostring(e.Type)) or "") .. " x" .. tostring(e.Amount) end
    end
    return { honey = honey, items = items, other = other, cat = cat }
end
G.shopCost, G.recipeOf, G.categoryOf = shopCost, recipeOf, categoryOf

-- ---------- the plan ----------
-- expand(k, qty): reserve what you have, the rest is blended (recipe) or a base material to collect
local function expand(k, qty, inv, plan, depth)
    local have = inv[k] or 0
    local use = math.min(have, qty)
    inv[k] = have - use
    local missing = qty - use
    if missing <= 0 then return end
    local r = depth < 7 and BLENDABLE[k] and recipeOf(k)
    if r then
        plan.blend[#plan.blend + 1] = { recipe = k, count = missing, depth = depth, ings = r }
        for _, ing in ipairs(r) do expand(ing.type, ing.amount * missing, inv, plan, depth + 1) end
    else
        plan.base[k] = (plan.base[k] or 0) + missing
    end
end
local function materialGoal(k)
    return k == "MoonCharm" or k == "MagicBean" or k == "Stinger" or (k == "Gumdrops" and Cfg.flags.tkItems == true)
end
function G.plan(goal, qty)
    qty = math.max(1, tonumber(qty) or 1)
    local st = Hive.stats(5) or {}
    local inv = {}
    for k, v in pairs(st.Eggs or {}) do if tonumber(v) then inv[key(k)] = tonumber(v) end end
    local honeyNow = tonumber(st.Honey) or 0
    pcall(function() honeyNow = req("state").honey() or honeyNow end)
    local plan = { goal = goal, qty = qty, base = {}, blend = {}, honey = 0, other = {}, how = nil }
    plan.stock = { MagicBean = inv.MagicBean, Stinger = inv.Stinger, Gumdrops = inv.Gumdrops }
    local gk = key(goal)
    -- Output goals count the entire stock. Ingredients count only the spendable part.
    for k, n in pairs(inv) do
        if k ~= gk then inv[k] = math.max(0, n - A.materials.keep(k)) end
    end
    if materialGoal(gk) then
        plan.how, plan.honeyNow = "material", honeyNow
        plan.goalHave = inv[gk] or 0
        if plan.goalHave < qty then plan.base[gk] = qty - plan.goalHave end
        return plan
    end
    local r = recipeOf(gk)
    if r then
        plan.how = "blend"
        local haveGoal = inv[gk] or 0
        plan.goalHave = haveGoal
        local need = math.max(0, qty - haveGoal)
        inv[gk] = 0
        for _, ing in ipairs(r) do expand(ing.type, ing.amount * need, inv, plan, 1) end
        plan.goalCount = need
    else
        local c = shopCost(goal, qty)
        if not c then plan.how = "unknown"; plan.honeyNow = honeyNow; return plan end
        plan.how = "buy"
        plan.cat = c.cat
        -- one-off items (accessories, collectors...): already yours = done
        if c.cat ~= "Eggs" and c.cat ~= "Bundle" then
            local ip = itemPackages()
            local okH, has = pcall(ip.PlayerHas, { Category = c.cat, Type = goal }, Hive.stats(5))
            plan.owned = okH and has == true
        end
        plan.honey = c.honey
        plan.other = c.other
        for _, it in ipairs(c.items) do expand(it.type, it.amount, inv, plan, 1) end
    end
    plan.honeyNow = honeyNow
    -- the same item needed in several places (Enzymes for Tropical Drinks AND Hard Wax...): one entry,
    -- at its deepest level, so it's blended before everything that needs it
    local merged, byName = {}, {}
    for _, b in ipairs(plan.blend) do
        local m = byName[b.recipe]
        if m then m.count = m.count + b.count; m.depth = math.max(m.depth, b.depth)
        else m = { recipe = b.recipe, count = b.count, depth = b.depth, ings = b.ings }; byName[b.recipe] = m; merged[#merged + 1] = m end
    end
    plan.blend = merged
    table.sort(plan.blend, function(a, b) return a.depth > b.depth end)   -- deepest first
    return plan
end

-- what the goal itself takes and what you have of it (read only - for the menu's Item goal card):
-- { items = { { name, have, need }, ... }, honey = n, honeyHave = n, how = "blend" / "buy" } or nil
function G.requirements(goal, qty)
    if not goal or goal == "" then return nil end
    qty = math.max(1, tonumber(qty) or 1)
    local st = Hive.stats(10) or {}
    local inv = st.Eggs or {}
    local out = { items = {}, honey = 0, honeyHave = tonumber(st.Honey) or 0 }
    pcall(function() out.honeyHave = req("state").honey() or out.honeyHave end)
    if materialGoal(key(goal)) then
        out.how = "material"
        out.items[1] = { name = key(goal), have = tonumber(inv[key(goal)]) or 0, need = qty }
        return out
    end
    local r = recipeOf(key(goal))
    local list
    if r then
        out.how = "blend"
        list = {}
        for _, ing in ipairs(r) do list[#list + 1] = { type = ing.type, amount = ing.amount * qty } end
    else
        local c = shopCost(goal, qty)
        if not c then return nil end
        out.how, out.honey, list = "buy", c.honey or 0, c.items
    end
    for _, it in ipairs(list or {}) do
        out.items[#out.items + 1] = { name = it.type, have = A.materials.free(inv, it.type), need = it.amount }
    end
    return out
end

-- Keep this separate from saved farm preferences and from read-only previews.
local moonPlan
function G.missingMoonCharms()
    local f = Cfg.flags
    if not (moonPlan and f.itemGoalOn and moonPlan.goal == f.itemGoal
        and moonPlan.qty == (tonumber(f.itemGoalQty) or 1)) then return 0 end
    return moonPlan.missing
end
local function rememberMoonGoal(plan)
    local missing = plan.base.MoonCharm or 0
    moonPlan = missing > 0 and not plan.owned and #plan.other == 0
        and { goal = plan.goal, qty = plan.qty, missing = missing } or nil
end

-- ---------- doing it ----------
local saved      -- flags we changed, to put back
local function setFlag(k, v)
    saved = saved or {}
    if saved[k] == nil then saved[k] = { v = Cfg.flags[k] } end
    Cfg.flags[k] = v
end
local function restore()
    moonPlan = nil
    if saved then for k, s in pairs(saved) do Cfg.flags[k] = s.v end end
    saved = nil
    Tok.boost = nil
    local core = getgenv and getgenv().Pollenix
    if core then core.goalField = nil end
end
G.restore = restore
function G.savedFlags(flags)
    -- Temporary switches belonging to a goal must not become permanent after a rejoin.
    for k, s in pairs(saved or {}) do flags[k] = s.v end
end
function G.queue()
    local f = Cfg.flags
    if type(f.goalQueue) ~= "table" then f.goalQueue = {} end
    return f.goalQueue
end
function G.enqueue(name, qty, priority)
    local q = G.queue()
    if not name or name == "" or #q >= 12 then return false end
    local entry = {name=name, qty=math.clamp(math.floor(tonumber(qty) or 1),1,1000000),
        priority=math.clamp(math.floor(tonumber(priority) or 5),1,9)}
    local i = #q+1
    while i > 1 and q[i-1].priority > entry.priority do i -= 1 end
    table.insert(q,i,entry)
    if G.checkpoint then pcall(G.checkpoint) end
    return true
end
function G.nextGoal()
    local f, q = Cfg.flags, G.queue()
    if f.itemGoalOn or not q[1] then return false end
    restore()
    local entry = table.remove(q,1)
    f.itemGoal, f.itemGoalQty = entry.name, entry.qty
    f.itemGoalByRoute, f.itemGoalOn = false, true
    G.status, G.lines = "starting " .. entry.name, {}
    if G.checkpoint then pcall(G.checkpoint) end
    return true
end
local function finish(plan)
    local f = Cfg.flags
    if f.itemGoal ~= plan.goal or not f.itemGoalOn or (tonumber(f.itemGoalQty) or 1) ~= plan.qty then return end
    f.itemGoalOn, f.itemGoalByRoute = false, false
    restore()
    if not G.nextGoal() and G.checkpoint then pcall(G.checkpoint) end
end

-- blender free? a finished order is collected first (StopOrder), like Auto Blender does
local function blenderIdle(st)
    local b = st and st.BlenderState
    if not (b and b.Recipe) then return true end
    local r = A.recipe(b.Recipe)
    local total = ((r and r.Time) or 0) * (tonumber(b.Count) or 1)
    local now = (tonumber(st.PlaytimeAtLoad) or 0) + (os.time() - (tonumber(st.LoadTime) or os.time()))
    local left = total - (now - (tonumber(b.StartTime) or now))
    if left <= 0 then pcall(A.blendStop); task.wait(1); Hive.stats(0); return false end
    G.blending = ("%sx %s, %d min left"):format(tostring(b.Count), tostring(b.Recipe), math.ceil(left / 60))
    return false
end

-- honey-only shop price of n of a material (nil if it isn't sold for honey alone)
local BUY_HONEY = { RoyalJelly = true, Treat = true }
G.BUY_HONEY = BUY_HONEY
local function honeyPrice(k, n)
    local ip = itemPackages(); if not ip then return nil end
    local ok, c = pcall(ip.GetCost, { Category = "Eggs", Type = k, Amount = n }, Hive.stats(5))
    if not ok or type(c) ~= "table" then return nil end
    if c.Category then c = { c } end
    local h = 0
    for _, e in ipairs(c) do
        if tostring(e.Category) ~= "Honey" then return nil end   -- tickets etc.: never
        h = h + (tonumber(e.Amount) or 0)
    end
    return h
end
G.honeyPrice = honeyPrice
local function fmtH(x)
    x = tonumber(x) or 0
    for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do if x >= u[1] then return ("%.2f%s"):format(x / u[1], u[2]) end end
    return tostring(math.floor(x))
end

local function missingMaterials(plan)
    -- base materials still missing
    local missing = {}
    for k, n in pairs(plan.base) do missing[#missing + 1] = { k = k, n = n } end
    -- Stable order across ticks. Work on fruit before incidental token drops.
    local function priority(k)
        if not SOURCES[k] then return 4 end
        if not SOURCES[k].field then return 3 end
        if k == "MoonCharm" or k == "Gumdrops" or k == "Stinger" then return 2 end
        return 1
    end
    table.sort(missing, function(a, b)
        local x, y = priority(a.k), priority(b.k)
        if x ~= y then return x < y end
        return a.k < b.k
    end)
    return missing
end

local function fieldTarget(missing, core)
    if not core then return end
    -- Keep gathering a needed fruit on this field instead of crossing the map.
    -- Incidental sources (e.g. Stingers) must not starve a farmable ingredient.
    local best, score
    for _, m in ipairs(missing) do
        local src = SOURCES[m.k]
        if m.n > 0 and src and src.field and core.fieldOpen(src.field) then
            local incidental = m.k == "Stinger" or m.k == "MoonCharm" or m.k == "Gumdrops"
            local value = (incidental and 0 or 8) + (core.questField == src.field and 4 or 0)
                + (core.targetField == src.field and 2 or 0)
                + (core.goalField == src.field and 1 or 0)
            if not best or value > score then best, score = m, value end
        end
    end
    return best
end

-- A saved goal can load before the new core is published. Resolve just the
-- destination for the first walk without running a second purchase cycle.
function G.initialField(core)
    local f = Cfg.flags
    if not f.itemGoalOn or not f.itemGoal or f.itemGoal == "" then return nil end
    local plan = G.plan(f.itemGoal, f.itemGoalQty)
    rememberMoonGoal(plan)
    if plan.owned or plan.how == "unknown" or #plan.other > 0 then return nil end
    local target = fieldTarget(missingMaterials(plan), core)
    return target and SOURCES[target.k].field
end

-- dry = only work out the plan and the status lines ("Check What's Missing"): no buying, blending or switching
local function step(dry)
    local f = Cfg.flags
    local goal = f.itemGoal
    if not goal or goal == "" then G.status = "pick an item"; return end
    local plan = G.plan(goal, f.itemGoalQty)
    local function valid()
        return f.itemGoalOn and f.itemGoal == goal and (tonumber(f.itemGoalQty) or 1) == plan.qty
            and (not getgenv or getgenv().PollenixSID == SID)
    end
    if not dry then
        if not valid() then return end
        rememberMoonGoal(plan)
    end
    local lines = {}
    G.lastPlan, G.blending = plan, nil
    if plan.owned then
        G.status = "done: you already have " .. goal
        G.lines = {}
        if not dry then finish(plan) end
        return
    end
    if plan.how == "unknown" then
        G.status = "can't find a price or recipe for " .. goal
        G.lines = {}
        return
    end
    if #plan.other > 0 then
        G.status = "blocked: " .. table.concat(plan.other, ", ") .. " is up to you"
        G.lines = { G.status }
        if not dry then restore() end
        return
    end
    local missing = missingMaterials(plan)
    local st = Hive.stats(5) or {}
    local routeFloor, routeItem = 0, nil
    if f.itemGoalByRoute and f.routeRun then
        routeFloor, routeItem = req("route").honeyReserve(st,goal)
        if routeFloor > 0 then
            lines[#lines+1] = ("Saving %s honey for %s first"):format(fmtH(routeFloor),routeItem)
        end
    end
    local reserve = math.max(routeFloor, (tonumber(f.itemGoalKeepHoney) or 0) * 1e9)
    -- materials the shops sell for HONEY (Royal Jelly at the Jelly Dispenser 1M each, Treats 10K): buy what's
    -- missing with spare honey ("Buy materials with honey", keeps "Keep honey" in reserve). Never Tickets.
    if f.itemGoalBuyMats ~= false and not dry then
        for _, m in ipairs(missing) do
            local unit = BUY_HONEY[m.k] and honeyPrice(m.k, 1)
            if unit and unit > 0 then
                local have = (tonumber(st.Honey) or 0) - reserve
                local n = math.min(m.n, math.floor(have / unit), 1000)
                if n >= 1 then
                    local total = honeyPrice(m.k, n)
                    if total and total <= have then
                        if not valid() then return end
                        local ok,result = pcall(A.buy, m.k, n, "Eggs", reserve)
                        if not ok or result == false then continue end
                        lines[#lines + 1] = ("bought %dx %s for %s honey"):format(n, m.k, fmtH(total))
                        task.wait(1); st = Hive.stats(0) or st
                        m.n = m.n - n
                    end
                end
            end
        end
    end
    -- Only buy the shortfall, including materials inside nested recipes.
    if not dry and f.tkItems then
        local purchases = {}
        for _, m in ipairs(missing) do purchases[m.k] = m end
        for _, material in ipairs(A.ticketMaterials) do
            local m = purchases[material]
            if m and m.n > 0 then
                local bought = A.buyWithTickets(m.k, m.n, goal, plan.qty, plan.stock[m.k] or 0)
                if bought > 0 then
                    lines[#lines + 1] = A.ticketStatus
                    st = Hive.stats(0) or st
                    m.n = m.n - bought
                end
            end
        end
    end
    if plan.how == "material" and (not missing[1] or missing[1].n <= 0) then
        G.status, G.lines = "done: " .. goal, lines
        if not dry then finish(plan) end
        return
    end
    -- blend whatever we can now (deepest first, the blender has to be free)
    local blended
    if not dry and not valid() then return end
    if not dry and blenderIdle(st) then
        local inv = st.Eggs or {}
        for _, b in ipairs(plan.blend) do
            local can = b.count
            for _, ing in ipairs(b.ings) do can = math.min(can, math.floor(A.materials.free(inv, ing.type) / ing.amount)) end
            if can > 0 then
                local ok,result = pcall(A.blend, b.recipe, can)
                if not ok or result == false then continue end
                blended = ("blending %dx %s"):format(can, b.recipe)
                break
            end
        end
    end
    -- the goal itself
    local honeyOk = (plan.honey or 0) == 0 or (plan.honeyNow or 0) >= (plan.honey or 0) + routeFloor
    if dry then
        -- nothing to do in a check
    elseif #missing == 0 and #plan.blend == 0 then
        if plan.how == "blend" then
            if (plan.goalCount or 0) <= 0 then
                G.status = "done: you have " .. tostring(plan.goalHave) .. "x " .. goal
                hook("Item Goal done: " .. tostring(plan.goalHave) .. "x " .. goal)
                finish(plan); return
            elseif blenderIdle(st) then
                if not valid() then return end
                local ok,result = pcall(A.blend, key(goal), plan.goalCount)
                if ok and result ~= false then blended = ("blending %dx %s (the goal)"):format(plan.goalCount, goal) end
            end
        elseif honeyOk then
            local cat = plan.cat or categoryOf(goal)
            if not valid() then return end
            local ok, res = pcall(A.buy, goal, plan.qty, cat, routeFloor)
            if ok and res ~= false then
                G.status = "bought " .. goal .. " (" .. tostring(cat) .. ")"
                hook("Item Goal: bought " .. goal)
                G.lines = {}
                finish(plan); return
            end
            lines[#lines + 1] = "buying failed: " .. tostring(res)
        end
    end
    if not dry and not valid() then return end
    -- go get the first base material that has a known source
    local core = getgenv and getgenv().Pollenix
    local boost = {}
    local focus
    local target = fieldTarget(missing, core)
    for _, m in ipairs(missing) do
        local src = SOURCES[m.k]
        boost[m.k] = true
        if src and m.n > 0 then
            focus = focus or m
        end
        if src and not dry then
            for _, d in ipairs(src.disp or {}) do
                local sel = type(f.dispensers) == "table" and table.clone(f.dispensers) or {}
                if not sel[d] then sel[d] = true; setFlag("dispensers", sel) end
                if not f.autoDispensers then setFlag("autoDispensers", true) end
            end
            if src.boss and not f["boss_" .. src.boss] then setFlag("boss_" .. src.boss, true) end
            if src.nectar and f.autoplanters and not f["nectar_" .. src.nectar] then
                setFlag("nectar_" .. src.nectar, true)
            end
            for _, fl in ipairs(src.flags or {}) do if not f[fl] then setFlag(fl, true) end end
        end
    end
    if core and not dry then core.goalField = target and SOURCES[target.k].field or nil end
    focus = target or focus
    -- their tokens first while farming
    local tb = {}
    for _, n in ipairs(Tok.names or {}) do if boost[key(n)] then tb[n] = 120 end end
    if not dry then Tok.boost = next(tb) and tb or nil end
    -- status
    for _, m in ipairs(missing) do
        local src = SOURCES[m.k]
        if m.n > 0 then
            lines[#lines + 1] = ("need %s x%d%s%s"):format(m.k, m.n, src and (src.field and ((target == m and " - target " or " - source ") .. src.field) or "")
                .. (src.hint and (" - " .. src.hint) or "")
                .. ((src.disp and (" + " .. table.concat(src.disp, ", "))) or "") .. (src.boss and (" + " .. src.boss) or "") or (BUY_HONEY[m.k] and "" or " - no known source, farm it yourself"),
                BUY_HONEY[m.k] and f.itemGoalBuyMats ~= false and (reserve>0 and " (surplus honey only)" or " (buying with honey)") or "")
        end
    end
    for _, b in ipairs(plan.blend) do lines[#lines + 1] = ("blend %s x%d"):format(b.recipe, b.count) end
    if (plan.honey or 0) > 0 then
        lines[#lines + 1] = ("honey %s / %s"):format(fmtH(plan.honeyNow), fmtH(plan.honey))
    end
    G.lines = lines
    G.status = blended or (G.blending and ("blender busy: " .. G.blending)) or (focus and ("collecting " .. focus.k) or (#missing > 0 and "missing items with no known source")
        or (not honeyOk and "waiting for honey") or "working")
end
local working = false
function G.step(dry)
    if working then return end
    working = true
    local ok,err = pcall(step,dry)
    working = false
    if not ok then error(err,0) end
end

task.spawn(function()
    local was = false
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.itemGoalOn then
            was = true
            local ok, err = pcall(G.step)
            if not ok then G.status = "error: " .. tostring(err) end
        elseif was or saved then          -- also when a route started / stopped it between two checks
            was = false
            restore()
            -- keep "done: ..." / "bought ..." visible after it switched itself off
            if not (tostring(G.status):find("^done") or tostring(G.status):find("^bought")) then G.status = "off" end
        end
        task.wait(20)
    end
end)

-- every item you can aim for: shop items + blender recipes
function G.targets()
    local out, seen = {}, {}
    local function add(n) if n and not seen[n] then seen[n] = true; out[#out + 1] = n end end
    for _, it in ipairs(shopItems()) do add(it.type) end
    for r in pairs(BLENDABLE) do add(r) end
    add("MoonCharm")
    add("MagicBean")
    add("Stinger")
    add("Gumdrops")
    for _, r in ipairs({ "Turpentine", "TropicalDrink", "SuperSmoothie", "PurplePotion" }) do if recipeOf(r) then add(r) end end
    table.sort(out)
    return out
end

return G
end
