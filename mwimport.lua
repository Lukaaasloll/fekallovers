-- mwimport.lua — import a Macroware (Macro V4) config into Pollenix
-- Reads workspace/macrov4/configs/<name>.json (the file Macro V4 itself saves) and copies every setting
-- that Pollenix has an equivalent for. Settings without an equivalent are listed, never guessed.
-- macrov4/<PlayerName> holds {"Config":"<name>.json"}: the config that account uses (picked by default).
return function(req)
local Cfg = req("config")
local HttpService = game:GetService("HttpService")
local M = {}
local DIR = "macrov4/configs/"

function M.list()
    local out = {}
    pcall(function()
        for _, f in ipairs(listfiles(DIR)) do
            local n = tostring(f):gsub("\\", "/"):match("([^/]+)%.json$")
            if n then out[#out + 1] = n end
        end
    end)
    table.sort(out)
    return out
end

-- the config this Roblox account uses in Macro V4
function M.mine()
    local name
    pcall(function()
        local me = game:GetService("Players").LocalPlayer.Name
        local p = "macrov4/" .. me
        if isfile(p) then
            local j = HttpService:JSONDecode(readfile(p))
            name = type(j) == "table" and tostring(j.Config or ""):gsub("%.json$", "") or nil
        end
    end)
    return (name and name ~= "") and name or nil
end

local function setOf(list, rename)
    local s = {}
    for _, v in ipairs(type(list) == "table" and list or {}) do s[rename and rename(v) or v] = true end
    return s
end
local function hiLo(v) return (tostring(v):find("Low to High") and "Lowest") or "Highest" end
local ITEM = { MagicBean = "Magic Bean", RedExtract = "Red Extract", BlueExtract = "Blue Extract",
    JellyBeans = "Jelly Beans", Glue = "Glue", Oil = "Oil", PurplePotion = "Purple Potion", Gumdrops = "Gumdrops",
    TropicalDrink = "Tropical Drink", FestiveBean = "Festive Bean", Stinger = "Stinger", Enzymes = "Enzymes",
    SuperSmoothie = "Super Smoothie" }
local BOSS = { crab = "Crab", command_chick = "Commando Chick", king_beetle = "King Beetle",
    tunnel_bear = "Tunnel Bear", mondo_chick = "Mondo Chick", stump_snail = "Stump Snail" }
local MOB = { ladybug = "Ladybug", rhino_beetle = "Rhino Beetle", spider = "Spider", mantis = "Mantis",
    scorpion = "Scorpion", werewolf = "Werewolf" }
local NECTARS = { "Comforting", "Motivating", "Satisfying", "Refreshing", "Invigorating" }
local WH = { onlyTruncated = "Shorten Numbers", showDailyHoney = "Show Daily Honey",
    showHoneyPerHour = "Show Honey Per Hour", showTotalHoney = "Show Total Honey", balloon = "Show Balloon",
    nectars = "Show Nectars", sendDailyLB = "Show Position on Leaderboards", planters = "Show Planters",
    quest = "Send on quest complete", item_changes = "Send Item Changes", graph = "Show Graph",
    auto_blender = "Send on Auto Blender Complete", autoprogression = "Send on Auto Progress Update" }
-- Macro V4 dispenser / toy names -> Pollenix's
local TOY = { ["Free Royal Jelly Dispenser"] = "Free Royal Jelly Dispenser", ["Blueberry Dispenser"] = "Blueberry Dispenser",
    ["Strawberry Dispenser"] = "Strawberry Dispenser", ["Treat Dispenser"] = "Treat Dispenser",
    ["Coconut Dispenser"] = "Coconut Dispenser", ["Honey Dispenser"] = "Honey Dispenser",
    ["Glue Dispenser"] = "Glue Dispenser", ["Wealth Clock"] = "Wealth Clock",
    ["Blue Field Booster"] = "Blue Field Booster", ["Red Field Booster"] = "Red Field Booster",
    ["Mountain Top Field Booster"] = "Field Booster", ["Field Booster"] = "Field Booster" }

-- returns applied count and a list of Macro V4 settings Pollenix has no equivalent for (only the ones turned on)
function M.apply(name)
    local ok, mw = pcall(function() return HttpService:JSONDecode(readfile(DIR .. name .. ".json")) end)
    if not ok or type(mw) ~= "table" then return nil, "can't read " .. DIR .. name .. ".json" end
    local F, n, skipped = Cfg.flags, 0, {}
    local function set(key, v) if v ~= nil then F[key] = v; n = n + 1 end end
    local function setc(key, v) if v ~= nil then Cfg[key] = v; n = n + 1 end end
    local function skip(what, v) if v and v ~= "" and v ~= 0 and not (type(v) == "table" and next(v) == nil) then skipped[#skipped + 1] = what end end

    local af = mw.autoFarm or {}
    setc("field", af.field)
    setc("useSprinkler", af.autoSprinkler)
    set("autodig", af.autoDig); set("ignorehoney", af.ignoreHoneyToken); set("farmbubbles", af.farmBubbles)
    set("fuzzybombs", af.farmFuzzyBombs); set("puppyball", af.farmPuppyBall); set("underclouds", af.farmUnderClouds)
    set("underballoons", af.farmUnderBalloons); set("showers", af.farmShowers); set("coconuts", af.farmCoconuts)
    set("coconutcombo", af.farmCoconutCombo); set("duped", af.farmdupedtokens); set("allduped", af.allowalldupedtokens)
    set("sprouts", af.sprouts); set("boostedfields", af.boosted_fields)
    if type(af.boosted_fields_allow) == "table" then set("boostAnyColor", #af.boosted_fields_allow >= 3) end
    set("facecenter", af.auto_face_center); set("facegolden", af.auto_face_golden_balloons)
    set("facebubbles", af.auto_face_bubbles); set("faceflames", af.auto_face_flames)
    set("smartcross", af.smart_precise_crosshair)
    if af.enabled ~= nil then set("_farmWasOn", af.enabled) end
    skip("Farm Badges", af.farm_badges); skip("Tidal Surge", af.tidal_surge); skip("Meteor Shower", af.meteorShower)
    skip("Fireflies", af.fireflies); skip("Leaves", af.leaves); skip("Farm Blooms (farm)", af.farmBlooms)

    local cb = mw.combat or {}
    for k, b in pairs(BOSS) do set("boss_" .. b, cb[k]) end
    for k, m in pairs(MOB) do set("mob_" .. m, cb[k]) end
    set("convertsnail", cb.snail_convert_honey); set("stingerboss", cb.boss_stingers)
    if type(cb.stinger_bosses) == "table" and cb.stinger_bosses[1] then set("stingerBoss", cb.stinger_bosses[1]) end
    set("killallavail", cb.waituntilavailable)
    set("vicious", cb.vicious); set("viciousMin", cb.viciousMinLevel); set("viciousMax", cb.viciousMaxLevel)
    set("windy", cb.wildwindy); set("windyMin", cb.wildwindy_min); set("windyMax", cb.wildwindy_max)
    set("windystinger", cb.wildwindy_stingers)
    set("stickbug", cb.stickbug); set("stickMin", cb.stickbug_min); set("stickMax", cb.stickbug_max)
    skip("Snow Bear", cb.snowbear); skip("Stick Bug Totems", cb.stickbug_totems)

    local q = mw.autoquest or {}
    set("autoquests", q.enabled); set("repeatquests", q.repeatable); set("acceptall", q.accept_all)
    for npc, on in pairs(type(q.NPCS) == "table" and q.NPCS or {}) do set("quest_" .. npc, on) end
    for t, on in pairs(type(q.questTasks) == "table" and q.questTasks or {}) do set("qtask_" .. t, on) end
    if q.gooMethod then set("gooMethod", tostring(q.gooMethod):lower():find("gum") and "Gumdrops" or "Passive") end
    set("bestBlue", q.bluefield); set("bestRed", q.redfield); set("bestWhite", q.whitefield)
    if type(q.priority) == "table" and q.priority[1] then set("questNPC", q.priority[1]) end

    local rbc = mw.autorbc or {}
    set("robobear", rbc.enabled)

    local mi = mw.miscellaneous or {}
    local disp = {}
    for _, d in ipairs(type(mi.dispensers) == "table" and mi.dispensers or {}) do
        if TOY[d] then disp[TOY[d]] = true
        elseif d == "Free Ant Pass Dispenser" then set("buyantpass", true)
        else skip(d, true) end
    end
    for _, d in ipairs(type(mi.otherAutomations) == "table" and mi.otherAutomations or {}) do
        if TOY[d] then disp[TOY[d]] = true else skip(d, true) end
    end
    if next(disp) then set("dispensers", disp); set("autoDispensers", true) end
    if mi.buy_ant_passes then set("buyantpass", true) end
    set("sparkstaff", mi.AntSparkStaff); set("antchallenge", mi.ant_challenge)
    set("honeywreath", mi.honey_wreath_convert)
    set("savecpu", mi.save_cpu); set("hidetokens", mi.hideTokens); set("hidefrogs", mi.hideFrogs)
    set("hidedeco", mi.hideDecoration); set("hidefx", mi.hide_fx)
    set("tprares", mi.tptorares)
    if type(mi.rareList) == "table" and mi.rareList[1] then set("shopRares", mi.rareList[1]) end
    set("donatewind", mi.donateWindshrine); set("donateQty", mi.windshrine_quantity)
    if mi.windshrine_item then set("donateItem", (tostring(mi.windshrine_item):gsub("(%l)(%u)", "%1 %2"))) end
    if type(mi.autoMemoryMatch) == "table" then
        local c = #mi.autoMemoryMatch
        set("mmType", c == 0 and "Off" or (c >= 4 and "All") or mi.autoMemoryMatch[1])
        set("memorymatch", c > 0)
    end
    set("buydapper", mi.buy_dapper_beequips)
    set("fielddice", mi.autoFieldDice); set("diceType", mi.fieldDiceType)
    set("reconnect", mi.autoReconnect)
    skip("Badge Claim", mi.badge_claim); skip("Beesmas Automations", mi.beesmasAutomations)

    local it = mw.items or {}
    for k, on in pairs(type(it.autoUse) == "table" and it.autoUse or {}) do
        if ITEM[k] then set("item_" .. ITEM[k], on) else skip(k, on) end
    end
    set("item_Gumdrops When Unlimited", it.unlimitedgumdrops)
    local uw = type(it.useWhenConverting) == "table" and it.useWhenConverting or {}
    set("item_Whirligig", uw.whirligig); set("item_Micro-Converter", uw.microconverter)
    skip("Maintain 4x", it.maintain4x)

    set("autoprog", (mw.auto_prog or {}).enabled)

    local st = mw.settings or {}
    set("defaultTool", st.default_tool); set("defaultMask", st.default_mask)
    if st.movement_method then set("moveMethod", st.movement_method == "Walk" and "Walk" or "Tween") end
    set("tweenspeed", st.tweenspeed)
    if tonumber(st.convert_at) then setc("convertAt", math.clamp(tonumber(st.convert_at) / 100, 0.5, 1)) end
    setc("autoConvert", st.convert_honey)
    set("balloonAt", st.ballon_mins); set("convballoon", st.convert_hive_balloon)
    set("anonmode", st.anonymous); set("hidename", st.anonymous_hive); set("anonname", st.anonymous_hive_name)
    set("farmWhenFull", st.fieldFarm_full); set("speedhack", st.speedhack); set("honeymask", st.auto_honey_mask)
    if tonumber(st.walkspeed) then setc("moveSpeed", tonumber(st.walkspeed)) end
    if type(st.ignore_token) == "table" then set("ignoredList", setOf(st.ignore_token)) end
    skip("Avoid Field Mobs", st.avoidfieldmobs); skip("Cool Breeze Convert", st.cool_breeze_convert)
    skip("Priority Tokens", st.priority_token)

    local am = mw.amulet or {}
    set("amuletAutoClaim", am.auto_claim); set("amuletTwoPassives", am.double_passive)
    skip("Auto Star Amulet (start it in Amulets)", am.auto_star)

    local pl = mw.autoPlanters or {}
    set("autoplanters", pl.enabled)
    for _, nec in ipairs(NECTARS) do
        local l = nec:lower()
        set("nectar_" .. nec, pl["farm_" .. l]); set("min_" .. nec, pl[l .. "_min"]); set("prio_" .. nec, pl[l .. "_priority"])
    end
    set("harvestEvery", pl.harvest_every); set("harvestAt", pl.harvest_at); set("glitter", pl.use_glitter)
    if type(pl.planters) == "table" then
        set("allowedPlanters", setOf(pl.planters, function(p) return p:find("Planter") and p or (p .. " Planter") end))
    end
    if type(pl.allowed_fields) == "table" then set("allowedFields", setOf(pl.allowed_fields)) end
    set("nectarPreset", pl.preset)

    local sk = mw.stickers or {}
    set("autoprint", sk.autoPrint); set("printEgg", sk.printEgg); set("hiddenstickers", sk.collectHidden)
    set("autostack", sk.autoStack); set("stackMethod", sk.stackMethod)

    local bl = mw.autoBlender or {}
    set("autoblender", bl.enabled); set("blendtickets", bl.useTickets)

    local pf = mw.puffshrooms or {}
    set("puffshrooms", pf.enabled); set("puffMin", pf.minLevel); set("puffMax", pf.maxLevel)
    if pf.priority then set("puffLevelPrio", hiLo(pf.priority)) end
    if pf.rarity_priority then set("puffRarityPrio", hiLo(pf.rarity_priority)) end

    local wh = mw.webhook or {}
    set("wh_send", wh.enabled); set("wh_url", wh.url); set("wh_userid", wh.id); set("wh_ping", wh.ping)
    set("wh_freq", wh.frequency)
    if type(wh.color) == "number" then set("wh_color", string.format("%06X", wh.color))
    elseif wh.color then set("wh_color", (tostring(wh.color):gsub("^0x", ""))) end
    for k, label in pairs(WH) do set("whs_" .. label, wh[k]) end

    return n, skipped
end

return M
end
