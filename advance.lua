-- advance.lua — the part of progression the gear route doesn't do: a better hive and Star Amulets.
-- Runs while Auto Progression or a route runs ("Improve hive & amulets", on by default):
--   * once you have the Petal Wand (a mixed hive is best before that) Royal Jelly you have rolls your weakest
--     non-gifted bees (Common / Rare / Epic only - never a Legendary, Mythic or Event bee) until they turn gifted: gifted bees farm more, and every new gifted TYPE counts for
--     the Star Amulets (Bronze 5 types, Silver 10, Gold 20, Diamond 30, Supreme 40).
--   * before that, extra Basic bees (more than one) get Royal Jelly so a new account has real bees.
--   * Treats you have beyond a reserve level your lowest bee.
--   * the Supreme Star Amulet once you qualify (40 gifted types + 10B honey, keeping a honey reserve) - the
--     guides say not to spend honey on the lower tiers; the Moon Amulet at 100 Moon Charms once you have the
--     Petal Belt, Diamond Mask and Bubble Mask.
--   * after the Supreme: Royal Jelly converts Common/Rare/Epic bees of the other colours to your hive colour.
-- Spends only Royal Jelly, Treats, Moon Charms and honey - never Tickets, Star Treats or Robux.
return function(req)
local SID = getgenv and getgenv().PollenixSID
local A, Cfg, Hive = req("actions"), req("config"), req("hive")
local Am = req("amulet")
local X = { status = "off" }

local TIERS = {
    { "Bronze Star Amulet", 5, 25e6 }, { "Silver Star Amulet", 10, 50e6 }, { "Gold Star Amulet", 20, 250e6 },
    { "Diamond Star Amulet", 30, 1e9 }, { "Supreme Star Amulet", 40, 10e9 },
}
local RARITY = Hive.RARITY or {}
local ROLLABLE = { Common = 1, Rare = 2, Epic = 3 }
local TREAT_RESERVE = 0           -- Treats are used normally (owner); feed quests buy what they lack
local FRUITS = { "Blueberry", "Strawberry", "Pineapple", "SunflowerSeed" }
local FRUIT_QUEST_KEEP = 30       -- per fruit, for "Feed 25 Strawberries ..." quests

local function on()
    local f = Cfg.flags
    return f.progHive ~= false and (f.autoprog or f.routeRun)
end
local function giftedTypes(st)
    local n = 0
    for _ in pairs(st.DiscGiftTypes or {}) do n = n + 1 end
    return n
end
local S = req("state")
local function honey() return tonumber(S.honey()) or 0 end
-- the Star Amulet you wear: any tier name found in stats.Amulets (nil = can't tell -> generate nothing)
local function starTier(st)
    if type(st.Amulets) ~= "table" then return nil end
    local best = 0
    local function scan(t, d)
        if d > 4 then return end
        for k, v in pairs(t) do
            for _, s in ipairs({ k, v }) do
                if type(s) == "string" then
                    for i, tier in ipairs(TIERS) do if s == tier[1] and i > best then best = i end end
                end
            end
            if type(v) == "table" then scan(v, d + 1) end
        end
    end
    scan(st.Amulets, 1)
    return best
end

-- every bee: { x, y, type, gifted, level, rarity }
local function bees()
    local out = {}
    for x = 1, A.HIVE_COLS or 5 do
        for y = 1, A.HIVE_ROWS or 10 do
            local i = Hive.cellInfo(x, y)
            if i and i.name ~= "Empty" then
                out[#out + 1] = { x = x, y = y, type = i.type, gifted = i.gifted, level = i.level or 0, rarity = RARITY[tostring(i.type):lower()] }
            end
        end
    end
    return out
end

-- Royal Jelly: roll the weakest non-gifted bee (a few jellies per minute) - only once you have the Petal Wand:
-- until then a mixed hive is best and the jelly is kept (asked for: at 35 bees the Spirit Bear quests for the
-- Spirit Petals still need the mixed hive; Petal Wand = those are through)
local wearsSupreme   -- set each loop
local function rollJelly()
    local have = Hive.count("RoyalJelly") or 0
    if have <= 0 then return end
    -- Royal Jelly works only at your own hive since the Beesmas 2026 update: wait for the next convert
    if Hive.nearHive and not Hive.nearHive() then return end
    -- after the Supreme Star Amulet: convert to your colour - roll Common/Rare/Epic bees of the other colours
    -- (gifted ones too) until they are your colour; Legendary / Mythic / Event bees stay
    local core = getgenv and getgenv().Pollenix
    if wearsSupreme and core and core.beeColour and core.hiveColor then
        local want = core.hiveColor()
        local pick
        for _, b in ipairs(bees()) do
            local r = ROLLABLE[b.rarity or ""]
            if r and core.beeColour(b.type) ~= want and (not pick or r < pick.r) then pick = { x = b.x, y = b.y, r = r } end
        end
        if pick then
            for _ = 1, math.min(have, 5) do
                pcall(A.feedBee, pick.x, pick.y, "RoyalJelly", 1, false)
                task.wait(1.6)
                local i = Hive.cellInfo(pick.x, pick.y)
                X.status = os.date("%H:%M ") .. "converting to " .. want .. ": cell " .. pick.x .. "," .. pick.y .. " -> " .. (i and ((i.gifted and "gifted " or "") .. i.name) or "?")
                if not i or core.beeColour(i.type) == want or not ROLLABLE[RARITY[tostring(i.type):lower()] or ""] then return end
            end
            return
        end
    end
    -- before that: more than one Basic bee -> Royal Jelly turns the extra ones into something better (one Basic
    -- stays; the highest-level Basic first - the bee keeps its level). Asked for: a new account gets some real bees.
    local basics = {}
    for _, b in ipairs(bees()) do
        if b.rarity == "Common" and not b.gifted then basics[#basics + 1] = b end
    end
    if #basics > 1 then
        table.sort(basics, function(a, b) return a.level > b.level end)
        local b = basics[1]
        pcall(A.feedBee, b.x, b.y, "RoyalJelly", 1, false)
        task.wait(1.6)
        local i = Hive.cellInfo(b.x, b.y)
        X.status = os.date("%H:%M ") .. ("Royal Jelly on a Basic bee (%d Basic): cell %d,%d -> %s"):format(#basics, b.x, b.y,
            i and ((i.gifted and "gifted " or "") .. i.name) or "?")
        return
    end
    local okR, ready = pcall(function() return req("route").owned("Petal Wand") end)
    if not (okR and ready) then X.status = ("keeping %d Royal Jelly - mixed hive until you have the Petal Wand"):format(have); return end
    local pick
    for _, b in ipairs(bees()) do
        local r = ROLLABLE[b.rarity or ""]
        if not b.gifted and r and (not pick or r < pick.r or (r == pick.r and b.level < pick.level)) then
            pick = { x = b.x, y = b.y, r = r, level = b.level }
        end
    end
    if not pick then X.status = "hive: every bee is gifted or too good to reroll"; return end
    for _ = 1, math.min(have, 5) do
        pcall(A.feedBee, pick.x, pick.y, "RoyalJelly", 1, false)
        task.wait(1.6)
        local i = Hive.cellInfo(pick.x, pick.y)
        X.status = os.date("%H:%M ") .. "Royal Jelly on cell " .. pick.x .. "," .. pick.y .. ": " .. (i and ((i.gifted and "gifted " or "") .. i.name) or "?")
        if i and i.gifted then return end
        local r = i and ROLLABLE[RARITY[tostring(i.type):lower()] or ""]
        if not r then return end   -- rolled into something better than Epic: keep it
    end
end

-- Treats over the reserve: the lowest-level bee
-- how many of each material the coming purchases need (next 15 route steps, parked items, the item goal),
-- recipes followed down; nil = couldn't work it out (then nothing is fed)
local function reservedMaterials()
    local ok, need = pcall(function()
        local G, R = req("itemgoals"), req("route")
        local need = {}
        local function add(k, n, depth)
            need[k] = (need[k] or 0) + n
            local r = depth < 6 and G.recipeOf and G.recipeOf(k)
            if r then for _, ing in ipairs(r) do add(ing.type, ing.amount * n, depth + 1) end end
        end
        local items = R.upcoming(15)
        if Cfg.flags.itemGoalOn and Cfg.flags.itemGoal then items[#items + 1] = Cfg.flags.itemGoal end
        for _, it in ipairs(items) do
            local c = G.shopCost(it)
            for _, e in ipairs((c and c.items) or {}) do add(e.type, e.amount, 0) end
            local r = G.recipeOf(it)
            if r and not c then for _, ing in ipairs(r) do add(ing.type, ing.amount, 1) end end
        end
        return need
    end)
    return ok and need or nil
end
-- level the hive: Treats normally, and the fruit nobody needs, to the lowest-level bee (that is what holds the
-- median down - the boss gates use the median bee level: King Beetle 7)
local function feedTreats()
    local low
    for _, b in ipairs(bees()) do
        if not low or b.level < low.level then low = b end
    end
    if not low then return end
    local have = Hive.count("Treat") or 0
    if have > TREAT_RESERVE then
        local n = math.min(have - TREAT_RESERVE, 50)
        pcall(A.feedBee, low.x, low.y, "Treat", n, false)
        X.status = os.date("%H:%M ") .. ("fed %d Treats to the level %d bee"):format(n, low.level)
        return
    end
    local need = reservedMaterials()
    if not need then return end
    for _, f in ipairs(FRUITS) do
        local spare = (Hive.count(f) or 0) - (need[f] or 0) - FRUIT_QUEST_KEEP
        if spare > 0 then
            local n = math.min(spare, 25)
            pcall(A.feedBee, low.x, low.y, f, n, false)
            X.status = os.date("%H:%M ") .. ("fed %d spare %s to the level %d bee (kept %d for route / quests)"):format(
                n, f, low.level, (need[f] or 0) + FRUIT_QUEST_KEEP)
            return
        end
    end
end

-- Star Amulet: the Supreme, once
local tried = {}
local function starAmulet(st)
    local cur = starTier(st)
    if not cur then return end
    local gt, h = giftedTypes(st), honey()
    local keep = (tonumber(Cfg.flags.itemGoalKeepHoney) or 0) * 1e9
    -- only the Supreme: the guides say not to spend honey on Bronze..Diamond (the gifted types are what counts)
    local best
    local i, tier = #TIERS, TIERS[#TIERS]
    if i > cur and gt >= tier[2] and h - tier[3] >= keep and h >= tier[3] * 1.5 then best = i end
    if not best or (tried[best] and os.clock() - tried[best] < 1800) then return end
    tried[best] = os.clock()
    if Am.offer() then return end   -- an offer is already open (yours to decide or Auto Star Amulet's)
    local name = TIERS[best][1]
    X.status = os.date("%H:%M ") .. "generating a " .. name
    pcall(A.useToy, name .. " Generator")
    local t0 = os.clock()
    local o
    repeat task.wait(0.5); o = Am.offer() until o or os.clock() - t0 > 10
    if o and o.name ~= name then
        X.status = os.date("%H:%M ") .. "offer is a " .. tostring(o.name) .. ", not " .. name .. " - left it for you"
    elseif o then
        Am.accept(o)
        X.status = os.date("%H:%M ") .. "got a " .. name .. " (" .. table.concat(o.lines or {}, ", ") .. ")"
        pcall(function() req("webhook").event("New " .. name) end)
    else
        X.status = os.date("%H:%M ") .. name .. ": no offer (requirements?)"
    end
end

local function moonAmulet(st)
    local has = st.Amulets and (st.Amulets.Moon or st.Amulets["Moon Amulet"])
    if has or (Hive.count("MoonCharm") or 0) < 100 or tried.moon and os.clock() - tried.moon < 1800 then return end
    -- after Petal Belt, Diamond Mask and Bubble Mask (Moon Charms go to Glitter before that - early game guide)
    local okR, R = pcall(req, "route")
    if not okR then return end
    for _, item in ipairs({ "Petal Belt", "Diamond Mask", "Bubble Mask" }) do if not R.owned(item) then return end end
    tried.moon = os.clock()
    if Am.offer() then return end
    pcall(A.useToy, "Moon Amulet Generator")
    local t0, o = os.clock(), nil
    repeat task.wait(0.5); o = Am.offer() until o or os.clock() - t0 > 10
    if o then Am.accept(o); X.status = os.date("%H:%M ") .. "got a Moon Amulet" end
end

-- amulets the game offers after a boss / challenge (King Beetle, Ant Challenge, Stump Snail, Robo Bear, Stick
-- Bug...): taken when you don't wear that kind yet, the offer is a higher tier, or the same tier with clearly better
-- stats for that kind (guides: King Beetle Convert Rate, Ant Crit, Shell Pollen, ...); anything else is left for you
local RANK = { Bronze = 1, Silver = 2, Gold = 3, Diamond = 4, Supreme = 5 }
local function tierOf(name)
    for w, r in pairs(RANK) do if tostring(name):find(w, 1, true) then return r end end
    return 0
end
local function wearing(st, kind)
    if type(st.Amulets) ~= "table" then return nil end
    local found
    local function scan(t, d)
        if d > 3 or found then return end
        for k, v in pairs(t) do
            if type(v) == "table" then
                local n = v.Type or v.Name
                if (tostring(k) == kind or tostring(n or ""):find(kind, 1, true)) and n then found = n; return end
                scan(v, d + 1)
            elseif type(v) == "string" and v:find(kind, 1, true) then found = v; return end
        end
    end
    scan(st.Amulets, 1)
    return found or false   -- false = readable, none of that kind
end
-- same tier: compare the stats the guides want for each kind (blue hive guide; the colour's pollen for red / white)
local WANT = {
    ["King Beetle"] = { ["Convert Rate"] = 3, ["%C Flower Field Pollen"] = 1, ["Bamboo Field Pollen"] = 1, ["Pine Tree Forest Pollen"] = 1 },
    Ant = { ["Critical Chance"] = 3, ["Critical Power"] = 2, ["%C Pollen"] = 1, Pollen = 1,
        ["Convert Rate"] = 0.25, ["Bee Attack"] = 5 },
    Shell = { Pollen = 3 },
    ["Stick Bug"] = { ["%C Pollen"] = 2, Pollen = 1 },
    Cog = { ["%C Pollen"] = 2, ["Bubble Pollen"] = 1, Pollen = 1 },
}
local function score(kind, ls)
    local w
    for k, t in pairs(WANT) do if tostring(kind):find(k, 1, true) then w = t end end
    if not w then return nil end
    local core = getgenv and getgenv().Pollenix
    local col = core and core.hiveColor and core.hiveColor() or "blue"
    local C = col:sub(1, 1):upper() .. col:sub(2)
    local passives, buffs = Am.parse(ls)
    local sc = 0
    for name, weight in pairs(w) do
        local n = name:gsub("%%C", C)
        if n == "Blue Flower Field Pollen" and C ~= "Blue" then n = "" end
        sc = sc + (buffs[n] or 0) * weight
    end
    return sc, #passives
end
local seenOffer
local antPending
local function confirmAnt(o,st)
    if not Cfg.flags.antAmulet or Cfg.flags.amuletRun or type(st.Amulets)~="table" then return false end
    local cur=wearing(st,"Ant")
    if not o then
        if antPending and st.IncomingAmulets and not st.IncomingAmulets.Ant then
            if cur==antPending.name then X.status="Equipped "..cur end
            antPending=nil
        end
        return false
    end
    if o.kind~="Ant" or #o.lines==0 or not o.name:find("Ant Amulet",1,true) then return false end
    if not st.IncomingAmulets or not st.IncomingAmulets.Ant or st.IncomingAmulets.Ant.Type~=o.name then return false end
    if (cur and #o.old==0) or (not cur and #o.old>0) then return false end
    local ns,np=score("Ant",o.lines)
    local old,op=score("Ant",o.old)
    if not ns or ns<=0 or (cur and (not old or old<=0)) then return false end
    local better=not cur or tierOf(o.name)>tierOf(cur) or (tierOf(o.name)==tierOf(cur) and ns>old)
    if not better or np<op then X.status="Ant Amulet left for review"; return true end
    local key=o.name.."|"..table.concat(o.lines,"|").."|"..table.concat(o.old,"|")
    if not antPending or antPending.key~=key then
        antPending={key=key,name=o.name,attempts=0,nextTry=0}
    end
    if os.clock()<antPending.nextTry then return false end
    if antPending.attempts>=3 then X.status="Ant Amulet unconfirmed - check the offer"; return true end
    antPending.attempts+=1
    antPending.nextTry=os.clock()+1.5
    X.status="Waiting for Ant Amulet confirmation"
    Am.accept(o)
    return false
end
local function bossOffers(st, offer)
    local o = offer or Am.offer()
    if not o or o.kind=="Ant" then return confirmAnt(o,st) end
    if not o or o.kind == "Star" or o.kind == "Moon" then return end   -- those two are handled above / by you
    local key = tostring(o.kind) .. "|" .. tostring(o.name) .. "|" .. table.concat(o.lines or {}, ",")
    if seenOffer == key then return end
    seenOffer = key
    local cur = wearing(st, tostring(o.kind))
    local take = (cur == false and #(o.old or {}) == 0) or (cur and tierOf(o.name) > tierOf(cur))
    -- same tier: better on the stats that matter for this kind, and no passive lost
    if not take and cur and tierOf(o.name) == tierOf(cur) and #(o.old or {}) > 0 then
        local ns, np = score(o.kind, o.lines)
        local os_, op = score(o.kind, o.old)
        if ns and os_ and np >= op and ns > os_ * 1.05 + 0.5 then take = true end
    end
    if take then
        Am.accept(o)
        X.status = os.date("%H:%M ") .. "took " .. tostring(o.name) .. (cur and (" (was " .. cur .. ")") or "")
        pcall(function() req("webhook").event("New " .. tostring(o.name)) end)
    else
        X.status = os.date("%H:%M ") .. tostring(o.name) .. " offered - same or lower tier than yours, left for you"
    end
end

function X.checkAnt()
    if not Cfg.flags.antAmulet or Cfg.flags.amuletRun then return false end
    local offer = Am.offer()
    if offer and offer.kind~="Ant" then return false end
    local st = Hive.stats(0)
    if not st then return false end
    return confirmAnt(offer,st)
end

-- Royal Jelly only works at the hive: check every 5 s while we're there (converting), not once a minute
task.spawn(function()
    task.wait(25)
    while not getgenv or getgenv().PollenixSID == SID do
        if on() and not Cfg.flags.amuletRun and Hive.nearHive() then pcall(rollJelly) end
        task.wait(5)
    end
end)

task.spawn(function()
    task.wait(20)
    while not getgenv or getgenv().PollenixSID == SID do
        if on() and not Cfg.flags.amuletRun then
            local st = Hive.stats(0)
            if X.status == "off" then X.status = "running" end
            if st then
                wearsSupreme = (starTier(st) or 0) >= #TIERS
                pcall(feedTreats)
                pcall(starAmulet, st)
                pcall(moonAmulet, st)
                pcall(bossOffers, st)
                local gt = giftedTypes(st)
                local nxt
                for _, tier in ipairs(TIERS) do if gt < tier[2] then nxt = tier; break end end
                X.summary = ("gifted types %d%s | Star Amulet: %s"):format(gt,
                    nxt and (" (next: " .. nxt[1]:gsub(" Star Amulet", "") .. " at " .. nxt[2] .. ")") or "",
                    (starTier(st) or 0) > 0 and TIERS[starTier(st)][1] or "none")
            end
        else
            X.status = "off"
        end
        task.wait(60)
    end
end)

return X
end
