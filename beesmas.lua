-- beesmas.lua — Beesmas 2026: catch falling Snowflakes, use the Beesmas machines once their quest unlocks them,
-- open the Gift Boxes once enough characters are decorated. A short diversion owned by the farm loop (like
-- fireflies.lua): no second movement worker. Spends nothing - the machines and boxes are free.
-- Game facts (scanned 26.12.2026): a Snowflake is a normal token (workspace.Collectibles "C", FrontDecal id
-- 6087969886) that falls into a field. Every machine is workspace.Toys[name] with QuestName (the Xmas26 quest
-- that unlocks it), Cooldown / CooldownReal (s) and a Platform you stand on; the last use is stats.ToyTimes[name].
-- Gift Boxes need stats.Eggs.Xmas2026Tracker >= N ("Help N Characters Decorate for Beesmas") and open once.
return function(req)
local S, Move, Tok, A, Hive, Cfg = req("state"), req("movement"), req("tokens"), req("actions"), req("hive"), req("config")
local B = { status = "idle" }

local SNOW = "6087969886"
-- free machines that are worth a trip (they drop tokens or items around the platform). Honey Wreath is used while
-- converting (core.lua). Left out on purpose: Snowbear (summons a boss), Gummy Beacon / Robo Party Cake / Festive
-- Nymphs (start an event), Galentines Shrine (Spirit Bear's shrine, not checked yet).
B.MACHINES = { "Gingerbread House", "Stockings", "Beesmas Feast", "Samovar", "Onett's Lid Art", "Honeyday Candles",
    "Snow Machine" }
-- machines that scatter tokens around themselves (worth the walk after using them); the others put their
-- reward straight into the inventory or are a buff
local SWEEP = { ["Beesmas Feast"] = true, ["Samovar"] = true, ["Onett's Lid Art"] = true, ["Honeyday Candles"] = true,
    ["Stockings"] = true }
local GINGER_RETRY = 900          -- the Gingerbread House bakes by play time: just look every 15 min
local LOOT_RADIUS, LOOT_TIME = 45, 12
-- Snowflakes fall all the time (4-8 on the map at once). Chasing them across the map (26.12: 9 trips in 2 min,
-- +4 Snowflakes, no honey) and then "within 160 studs" (walked field to field) were both bad. Owner, 26.12: only in
-- the field you are farming right now (B.home, set by the farm loop), and only while you are in it - travelling,
-- converting or anything else: ignore them.

local ignore = setmetatable({}, { __mode = "k" })
local tried = {}                  -- toy -> os.time() of the last attempt
local nextScan = 0

local function inside(p, zone)
    local d = p - zone.Position
    return math.abs(d.Y) <= 14 and math.abs(d.X) <= zone.Size.X / 2 + 2 and math.abs(d.Z) <= zone.Size.Z / 2 + 2
end
local function zoneAt(p)
    local zones = workspace:FindFirstChild("FlowerZones")
    for _, z in ipairs(zones and zones:GetChildren() or {}) do
        if z:IsA("BasePart") and inside(p, z) then return z end
    end
end
local function done(st)
    local d = {}
    for _, q in pairs(st.Quests and st.Quests.Completed or {}) do d[tostring(q)] = true end
    return d
end
local function cooldown(t)
    for _, n in ipairs({ "CooldownReal", "Cooldown" }) do
        local v = t:FindFirstChild(n)
        if v and tonumber(v.Value) and v.Value > 0 then return v.Value end
    end
    return tonumber(t:GetAttribute("Cooldown")) or 3600
end
local function platformPos(t)
    local p = t:FindFirstChild("Platform")
    if p and p:IsA("BasePart") then return p.Position + Vector3.new(0, p.Size.Y / 2 + 3, 0) end
    local ok, cf = pcall(function() return t:GetPivot() end)
    return ok and cf.Position + Vector3.new(0, 4, 0) or nil
end
-- Gift Box: "Help N Characters Decorate" count, nil if it isn't a gift box
local function boxNeed(t)
    local need
    pcall(function()
        for _, r in ipairs(require(t.Requirements)) do
            if r.Type == "Have Items" then
                for _, it in ipairs(r.Items or {}) do
                    if it.Type == "Xmas2026Tracker" then need = tonumber(it.Amount) end
                end
            end
        end
    end)
    return need
end

-- the next machine or gift box that can be used now
local function readyToy(st)
    local toys = workspace:FindFirstChild("Toys")
    if not toys then return end
    local now, d, times = os.time(), done(st), st.ToyTimes or {}
    if Cfg.flags.beesmasToys ~= false then
        for _, name in ipairs(B.MACHINES) do
            local t = toys:FindFirstChild(name)
            local qn = t and t:FindFirstChild("QuestName")
            if t and (not qn or d[tostring(qn.Value)]) and now - (tried[name] or 0) >= 600 then
                if name == "Gingerbread House" then
                    if now - (tried[name] or 0) >= GINGER_RETRY then return t end
                elseif now >= (tonumber(times[name]) or 0) + cooldown(t) + 5 then
                    return t
                end
            end
        end
    end
    if Cfg.flags.beesmasBoxes ~= false then
        local have = tonumber(st.Eggs and st.Eggs.Xmas2026Tracker) or 0
        for _, t in ipairs(toys:GetChildren()) do
            if t.Name:find("Gift Box", 1, true) and not times[t.Name] and now - (tried[t.Name] or 0) >= 1800 then
                local need = boxNeed(t)
                if need and have >= need then return t end
            end
        end
    end
end

-- nearest Snowflake in the field you are farming, only while you stand in it
local function snowflake()
    local here = S.position()
    local drops = workspace:FindFirstChild("Collectibles")
    local zones = workspace:FindFirstChild("FlowerZones")
    local home = B.home and zones and zones:FindFirstChild(B.home)
    if not here or not drops or not home or not inside(here, home) then return end
    local now, best, bestD = os.clock()
    for _, c in ipairs(drops:GetChildren()) do
        if c.Name == "C" and c:IsA("BasePart") and Tok.id(c) == SNOW and Tok.available(c) and now >= (ignore[c] or 0)
            and inside(c.Position, home) then
            local dist = (c.Position - here).Magnitude
            if not bestD or dist < bestD then best, bestD = { part = c, zone = home }, dist end
        end
    end
    return best
end

function B.next(canRun, safeField)
    if not canRun() then return end
    local now = os.clock()
    if now < nextScan then return end
    nextScan = now + 1
    local st = Hive.stats(15)
    if st and (Cfg.flags.beesmasToys ~= false or Cfg.flags.beesmasBoxes ~= false) then
        local t = readyToy(st)
        if t then return { toy = t } end
    end
    if st and B.snowStart == nil then B.snowStart = tonumber(st.Eggs and st.Eggs.Snowflake) or 0 end
    if st then B.snowGained = (tonumber(st.Eggs and st.Eggs.Snowflake) or 0) - (B.snowStart or 0) end
    if Cfg.flags.snowflakes ~= false then return snowflake() end
end

local function sweep(center, canRun)
    local drops = workspace:FindFirstChild("Collectibles")
    local deadline = os.clock() + LOOT_TIME
    while canRun() and os.clock() < deadline do
        local here = S.position()
        if not here then return end
        local best, bestD
        for _, c in ipairs(drops and drops:GetChildren() or {}) do
            if c.Name == "C" and c:IsA("BasePart") and Tok.available(c) and (ignore[c] or 0) <= os.clock()
                and (c.Position - center).Magnitude <= LOOT_RADIUS then
                local dd = (c.Position - here).Magnitude
                if not bestD or dd < bestD then best, bestD = c, dd end
            end
        end
        if not best then return end
        local _, _, hum = S.char()
        local until_ = os.clock() + 2.5
        while canRun() and best.Parent and Tok.available(best) and os.clock() < until_ do
            if hum then hum:MoveTo(best.Position) end
            task.wait(0.1)
        end
        ignore[best] = os.clock() + 3
    end
end

function B.step(job, canRun)
    if job.toy then
        local t, name = job.toy, job.toy.Name
        tried[name] = os.time()
        local pos = platformPos(t)
        local function used(before)
            local after = ((Hive.stats(0) or {}).ToyTimes or {})[name]
            return after ~= nil and after ~= before
        end
        -- from where we stand first: toys usually work from anywhere (the dispensers do). On HONZE2222 the walk to
        -- the Gingerbread House platform got stuck under it every time (26.12), so the house was never used.
        local before = ((Hive.stats(0) or {}).ToyTimes or {})[name]
        pcall(A.useToy, name)
        task.wait(1.5)
        -- the Gingerbread House bakes by play time (cooldown not readable): a refused use there just means "not
        -- baked yet" - never walk for it (HONZE2222 walked there every 15 min and got stuck under the platform)
        if not used(before) and pos and name ~= "Gingerbread House" then
            B.status = os.date("%H:%M ") .. "going to " .. name
            Move.tweenTo(pos)          -- even a stuck walk usually ends next to it
            if not canRun() then return end
            task.wait(0.4)
            before = ((Hive.stats(0) or {}).ToyTimes or {})[name]
            pcall(A.useToy, name)
            task.wait(1.5)
        end
        local ok = used(before)
        B.status = os.date("%H:%M ") .. name .. (ok and " used"
            or (name == "Gingerbread House" and " - nothing baked yet" or " - didn't work (locked or too far)"))
        -- the machines drop their tokens around the platform: go and pick them up
        if ok and pos and SWEEP[name] then
            if (S.position() and (S.position() - pos).Magnitude > 30) then Move.tweenTo(pos) end
            if canRun() then sweep(pos, canRun) end
        end
        return
    end
    local part, zone = job.part, job.zone
    local here = S.position()
    if not here or not part.Parent or not inside(here, zone) then return end
    B.status = os.date("%H:%M ") .. "Snowflake in " .. zone.Name
    local _, _, hum = S.char()
    local deadline = os.clock() + 3
    while canRun() and part.Parent and Tok.available(part) and os.clock() < deadline do
        if hum then hum:MoveTo(part.Position) end
        task.wait(0.08)
    end
    ignore[part] = os.clock() + 5
end

return B
end
