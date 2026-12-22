-- games/tds_auto.lua — Pollenix automatic strategy for Tower Defense Simulator
-- Works with ANY equipped towers: everything is read from the game's own data.
--   tower roles   ReplicatedStorage.Content.TowerCategories (Offense / Defense / Support)
--   tower stats   ReplicatedStorage.Content.Tower.<Name>.Stats  (Price, Range, Upgrades[i].Cost, Income, Limit, Detections)
--   enemy path    workspace.Map.Paths.<n>.<i>                   (numbered waypoint parts)
--   build areas   workspace.Ground / workspace.Cliff            (the surfaces towers may stand on)
-- Economy plan (common farming advice): enough defense for the wave, the rest into farms early,
-- no new farms in the last waves, more defense whenever enemies reach the base.
--
-- local Auto = loadstring(game:HttpGet(BASE .. "games/tds_auto.lua"))()(Plans)
-- local bot = Auto.new({ invoke = invoke, difficulty = "Easy", log = function(text) end })
-- bot:start()  bot:stop()  bot.status

return function(Plans)
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local plr = Players.LocalPlayer

local Auto = {}
Auto.__index = Auto

local DIFFICULTY_FACTOR = { Easy = 0.75, Casual = 1.0, Intermediate = 1.4, Molten = 2.0, Fallen = 3.0, Hardcore = 4.5 }

---------------------------------------------------------------- game data
local function safeRequire(m) local ok, r = pcall(require, m) return ok and r or nil end
local GameState = safeRequire(RS.Shared.Modules.GameState)
local SGF = safeRequire(RS.Shared.Modules.SharedGameFunctions)   -- the game's own placement check
local Enum2 = safeRequire(RS.Shared.Modules.Enum)

local function categories()
    local c = safeRequire(RS.Content.TowerCategories) or {}
    local role = {}
    for cat, list in pairs(c) do for _, n in ipairs(list) do role[n] = cat end end
    return role
end

local function deepMerge(base, delta)
    local o = {}
    for k, v in pairs(base or {}) do o[k] = type(v) == "table" and deepMerge(v, nil) or v end
    for k, v in pairs(delta or {}) do
        if type(v) == "table" and type(o[k]) == "table" then o[k] = deepMerge(o[k], v) else o[k] = v end
    end
    return o
end

-- expected number of enemies hit per shot for a given explosion radius
local function splashFactor(radius)
    if not radius or radius <= 0 then return 1 end
    return 1 + radius / 2.5
end

local function levelInfo(st)
    local det = st.Detections or {}
    local attrs = st.Attributes or {}
    local dmg = tonumber(st.Damage) or 0
    local cd = math.max(0.05, tonumber(st.Cooldown) or 1)
    local splash = splashFactor(tonumber(attrs.ExplosionRadius) or tonumber(st.ExplosionRadius) or tonumber(attrs.SplashRadius))
    local shots = tonumber(attrs.ProjectileCount) or 1
    return {
        range = tonumber(st.Range) or 10,
        damage = dmg,
        dps = dmg / cd * splash * math.max(1, shots * 0.6),
        splash = splash,
        income = tonumber(st.Income) or 0,
        hidden = det.HiddenDetection == true,
        flying = det.FlyingDetection == true,
        lead = det.LeadDetection == true,
    }
end

-- levels/upgrades of one stat variant along one upgrade path (towers with Paths = 2 branch at some level: U[i][1] / U[i][2])
local function buildPath(s, path)
    local d = s.Defaults or {}
    local levels, upgrades = {}, {}
    local cur = deepMerge(d, nil)
    levels[0] = levelInfo(cur)
    local branchAt
    for i, u in ipairs(s.Upgrades or {}) do
        local uu = u
        if u.Cost == nil and type(u[1]) == "table" then
            branchAt = branchAt or i
            uu = u[path] or u[1]
        end
        cur = deepMerge(cur, uu.Stats or {})
        levels[i] = levelInfo(cur)
        upgrades[i] = { cost = uu.Cost or 0, title = uu.Title,
            hidden = levels[i].hidden and not levels[i - 1].hidden,
            flying = levels[i].flying and not levels[i - 1].flying }
    end
    return levels, upgrades, branchAt
end

local function buildVariant(s)
    local d = s.Defaults or {}
    local levels, upgrades, branchAt = buildPath(s, 1)
    local v = { price = d.Price or 0, limit = d.Limit, levels = levels, upgrades = upgrades, branchAt = branchAt,
        abilities = {}, defaults = d }
    if branchAt then
        local l2, u2 = buildPath(s, 2)
        v.byPath = { [1] = { levels = levels, upgrades = upgrades }, [2] = { levels = l2, upgrades = u2 } }
    end
    for _, ab in ipairs(d.Abilities or {}) do
        v.abilities[#v.abilities + 1] = { name = ab.Name, level = tonumber(ab.Level) or 0, cooldown = tonumber(ab.Debounce) or 30,
            price = tonumber(ab.Price) or 0 }
    end
    -- towers whose damage comes from units they send (Military Base, Mercenary Base...)
    local spawner = false
    for k in pairs(d.Attributes or {}) do
        if k == "UnitToSend" or tostring(k):find("SpawnTime$") or tostring(k):find("Cap$") then spawner = true end
    end
    v.spawner = spawner and levels[0].dps <= 0
    v.remote = v.spawner and (tonumber(d.Range) or 0) <= 0   -- range 0: units drive the path on their own
    return v
end

local VARIANT_FIELDS = { "price", "levels", "upgrades", "branchAt", "byPath", "abilities", "spawner", "remote" }
local function applyVariant(st, vname)
    local v = st.variants[vname]
    if not v then return end
    for _, f in ipairs(VARIANT_FIELDS) do st[f] = v[f] end
    st.limit = v.limit or 99
    st.range = v.levels[0].range
    st.income = v.levels[0].income
    st.hidden = v.levels[0].hidden
    st.flying = v.levels[0].flying
    st.variant = vname
end

local function towerStats(name)
    local folder = RS.Content.Tower:FindFirstChild(name)
    local m = folder and folder:FindFirstChild("Stats") and safeRequire(folder.Stats)
    if not (m and m.Stats and m.Stats.Default) then return nil end
    local class = m.Properties and m.Properties.Class
    local kinds = { "Ground" }
    pcall(function()
        local TT = Enum2.TowerType
        if class == TT.Cliff then kinds = { "Cliff" }
        elseif class == TT.Both then kinds = { "Ground", "Cliff" } end
    end)
    local st = { name = name, class = class, kinds = kinds, variants = {} }
    for vname, s in pairs(m.Stats) do
        if type(s) == "table" and type(s.Defaults) == "table" then st.variants[vname] = buildVariant(s) end
    end
    applyVariant(st, "Default")
    return st
end
Auto.applyVariant = applyVariant

local function equippedTowers(invoke, goal)
    local res = invoke("Session", "Search", "Equipped")
    local names, slots, index = Plans.bar(res)
    if not names then return {}, {} end
    local preset = Plans.get(goal)
    if preset then
        local picks = Plans.selectTowers(preset, index, Plans.activeGolden(res), slots)
        -- Keep spare towers on the player's bar without diverting money from
        -- a complete route. For incomplete lineups use all available defenses.
        if picks and #picks == #preset.roles and (goal ~= "Coins" or picks[1] == "Militant") then
            return picks, index
        end
    end
    return names, index
end

Auto.equipped = equippedTowers

---------------------------------------------------------------- map geometry
local function pathSamples()
    local samples = {}
    local map = workspace:FindFirstChild("Map")
    local paths = map and map:FindFirstChild("Paths")
    if not paths then return samples end
    for _, folder in ipairs(paths:GetChildren()) do
        local firstIndex = #samples + 1
        local pts = {}
        for _, p in ipairs(folder:GetChildren()) do
            local i = tonumber(p.Name)
            if i and p:IsA("BasePart") then pts[#pts + 1] = { i = i, pos = p.Position } end
        end
        table.sort(pts, function(a, b) return a.i < b.i end)
        local dist = 0
        for k = 1, #pts - 1 do
            local a, b = pts[k].pos, pts[k + 1].pos
            local len = (b - a).Magnitude
            local steps = math.max(1, math.floor(len / 2))
            for s = 0, steps - 1 do
                local p = a:Lerp(b, s / steps)
                samples[#samples + 1] = { pos = p, d = dist + len * s / steps, path = folder.Name }
            end
            dist = dist + len
        end
        if #pts > 0 then samples[#samples + 1] = { pos = pts[#pts].pos, d = dist, path = folder.Name } end
        -- enemies spawn at waypoint 1: path near the spawn is worth more (they die early, far from the base)
        for k = firstIndex, #samples do
            local progress = dist > 0 and samples[k].d / dist or 0
            samples[k].w = 0.6 + 1.4 * (1 - progress)
        end
    end
    return samples
end

local function flatDist(a, b) local dx, dz = a.X - b.X, a.Z - b.Z return math.sqrt(dx * dx + dz * dz) end

-- our towers as the server sees them (workspace.Towers, Owner = our UserId, TowerReplicator attributes)
local function ownedTowers()
    local list = {}
    local folder = workspace:FindFirstChild("Towers")
    if not folder then return list end
    for _, m in ipairs(folder:GetChildren()) do
        local o = m:FindFirstChild("Owner")
        if o and o.Value == plr.UserId then list[#list + 1] = m end
    end
    return list
end
local function repAttr(m, key)
    local r = m:FindFirstChild("TowerReplicator")
    return r and r:GetAttribute(key)
end
local function modelPos(m) local ok, cf = pcall(function() return m:GetPivot() end) return ok and cf.Position or nil end

-- candidate build spots on the Ground / Cliff surfaces
local function buildSpots(kind, samples)
    local root = workspace:FindFirstChild(kind)
    local spots = {}
    if not root then return spots end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { root }
    local seen = {}
    for _, part in ipairs(root:GetDescendants()) do
        if part:IsA("BasePart") then
            local cf, size = part.CFrame, part.Size
            local step = 2
            for x = -size.X / 2 + 1.5, size.X / 2 - 1.5, step do
                for z = -size.Z / 2 + 1.5, size.Z / 2 - 1.5, step do
                    local world = cf:PointToWorldSpace(Vector3.new(x, 0, z))
                    local key = math.floor(world.X / 2.5) .. "," .. math.floor(world.Z / 2.5)
                    if not seen[key] then
                        seen[key] = true
                        local hit = workspace:Raycast(Vector3.new(world.X, cf.Position.Y + size.Y + 30, world.Z), Vector3.new(0, -(size.Y + 80), 0), params)
                        if hit then
                            local ok = true
                            for _, s in ipairs(samples) do
                                if flatDist(s.pos, hit.Position) < 3.5 then ok = false break end
                            end
                            if ok then spots[#spots + 1] = { pos = hit.Position, kind = kind } end
                        end
                    end
                    if #spots > 2500 then return spots end
                end
            end
        end
    end
    return spots
end

---------------------------------------------------------------- bot
function Auto.new(ctx)
    local self = setmetatable({}, Auto)
    self.invoke = ctx.invoke
    self.goal = ctx.goal or "Custom"
    self.preset = Plans.get(self.goal)
    self.difficulty = ctx.difficulty or "Easy"
    self.opening = ctx.opening or 4          -- damage towers to place before upgrading / farming
    self.learnMode = ctx.learnMode or "Learn" -- "Learn" (best run + 20% exploring), "Best only", "Explore"
    self.log = ctx.log or function() end
    self.onResult = ctx.onResult
    self.strat, self.stratActions = ctx.strat, ctx.stratActions   -- scripted strategy (tds_plans P.strats)
    self.status = "Idle"
    self.running = false
    return self
end

function Auto:setStatus(t) self.status = t self.log(t) end

function Auto:prepare()
    self.role = categories()
    self.loadout, self.stats = {}, {}
    local equipped, indices = equippedTowers(self.invoke, self.goal)
    for _, n in ipairs(equipped) do
        local st = towerStats(n)
        if st then
            st.role = (n == "Farm" or st.income > 0) and "Farm" or (st.spawner and "Spawner") or (self.role[n] or "Offense")
            self.stats[n] = st
            self.loadout[#self.loadout + 1] = n
        end
    end
    self.team = nil
    pcall(function()
        for _, f in ipairs(RS.StateReplicators:GetChildren()) do
            if f:GetAttribute("UserId") == plr.UserId then self.team = f:GetAttribute("Team") end
        end
    end)
    -- golden towers: the hotbar shows the real price of each equipped tower
    pcall(function()
        local hb = plr.PlayerGui:FindFirstChild("ReactUniversalHotbar")
        local troops = hb and hb:FindFirstChild("troops", true)
        if troops then
            for _, n in ipairs(self.loadout) do
                local slot = troops:FindFirstChild(tostring(indices[n]))
                local lbl = slot and slot:FindFirstChild("Cost", true)
                local shown = lbl and tonumber((lbl.Text:gsub("[^%d]", "")))
                local st = self.stats[n]
                local g = st and st.variants.Golden
                local sc = Auto.priceScale and Auto.priceScale() or 1
                if shown and g and math.abs(shown - g.price * sc) < math.abs(shown - st.variants.Default.price * sc) then
                    applyVariant(st, "Golden")
                    st.variantChecked = true
                end
            end
        end
    end)
    self.seenHidden, self.seenFlying, self.farmsSold, self.firstLeakWave = nil, nil, false, nil
    self.samples = pathSamples()
    self.sorted, self.maxCov, self.cashHist, self.blocked = {}, {}, nil, nil
    self.spots = { Ground = buildSpots("Ground", self.samples), Cliff = buildSpots("Cliff", self.samples) }
    self.badSpot, self.unavailable = {}, {}
    self.kindFor = {}          -- tower name -> "Ground" / "Cliff" once known
    self.towers = {}           -- { model, name, level, spent, role }
    self.limitHit = {}
    self.counts = {}
    self.lastHealth = GameState and GameState.Health or 100
    self.lastWaveSeen = 0
    local names = {}
    for _, n in ipairs(self.loadout) do names[#names + 1] = n .. " (" .. self.stats[n].role .. ")" end
    self:setStatus(("Auto: %s | path %d pts | spots %d ground, %d cliff"):format(
        table.concat(names, ", "), #self.samples, #self.spots.Ground, #self.spots.Cliff))
    return #self.loadout > 0 and #self.samples > 0
end

local myRep
local function cash()
    if not (myRep and myRep.Parent) then
        myRep = nil
        local reps = game:GetService("ReplicatedStorage"):FindFirstChild("StateReplicators")
        if reps then
            for _, f in ipairs(reps:GetChildren()) do
                if f:GetAttribute("UserId") == game:GetService("Players").LocalPlayer.UserId then myRep = f break end
            end
        end
    end
    local v = myRep and myRep:GetAttribute("Cash")
    if type(v) == "number" then return v end
    local c = game:GetService("Players").LocalPlayer:FindFirstChild("Cash")
    return c and c.Value or 0
end
local function wave() return GameState and tonumber(GameState.Wave) or 0 end

-- path samples within a tower's range, cached per spot and range
---------------------------------------------------------------- learning (per map + difficulty)
local HttpService = game:GetService("HttpService")
local LEARN_DIR = "Pollenix_tds/learn"
pcall(function()
    if not isfolder("Pollenix_tds") then makefolder("Pollenix_tds") end
    if not isfolder(LEARN_DIR) then makefolder(LEARN_DIR) end
end)
-- learning is kept per map + difficulty + exact set of equipped towers (order does not matter)
function Auto.loadoutKey(names)
    local list = {}
    for _, n in ipairs(names or {}) do list[#list + 1] = n end
    table.sort(list)
    return table.concat(list, "+")
end
local function learnFile(map, diff, key)
    local name = (tostring(map) .. "_" .. tostring(diff) .. "_" .. tostring(key)):gsub("[^%w%-_+]", "_")
    if #name > 120 then
        local h = 0
        for i = 1, #name do h = (h * 31 + name:byte(i)) % 2147483647 end
        name = name:sub(1, 100) .. "_" .. h
    end
    return LEARN_DIR .. "/" .. name .. ".json"
end
function Auto.loadLearn(map, diff, loadout)
    local key = type(loadout) == "table" and Auto.loadoutKey(loadout) or tostring(loadout or "")
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(learnFile(map, diff, key))) end)
    if ok and type(data) == "table" and type(data.runs) == "table" then return data end
    return { map = map, difficulty = diff, loadout = key, runs = {} }
end
local function saveLearn(data)
    pcall(function() writefile(learnFile(data.map, data.difficulty, data.loadout), HttpService:JSONEncode(data)) end)
end
local function runScore(r, goal)
    return Plans.score(r, goal)
end
Auto.runScore = runScore

-- best winning run for this map/difficulty that our current towers can replay
function Auto.bestRun(data, loadoutSet, goal)
    local best, bestScore
    for _, r in ipairs(data.runs) do
        local usable = Plans.usable(r, goal) and type(r.actions) == "table" and #r.actions > 0
        if usable then
            for _, a in ipairs(r.actions) do
                if a.kind == "place" and not loadoutSet[a.name] then usable = false break end
            end
        end
        if usable then
            local sc = runScore(r, goal)
            if not bestScore or sc > bestScore then best, bestScore = r, sc end
        end
    end
    return best
end

local function balance(name)
    local c = plr:FindFirstChild(name)
    return c and tonumber(c.Value)
end
local function isGameOver()
    if not GameState then return false end
    if GameState.GameOver == true then return true end
    local ok, v = pcall(function() return GameState.Replicator:Get("GameOver") end)
    return ok and v == true
end

-- limits the server told us about (refused placements), remembered across games, per game mode
local LIMITS_FILE = "Pollenix_tds/limits.json"
local learnedLimits = {}
pcall(function() learnedLimits = HttpService:JSONDecode(readfile(LIMITS_FILE)) or {} end)
local function limitKey(name) return tostring(GameState and GameState.GameMode or "?") .. "|" .. name end
local function saveLimits() pcall(function() writefile(LIMITS_FILE, HttpService:JSONEncode(learnedLimits)) end) end
function Auto:rememberLimit(name, count)
    learnedLimits[limitKey(name)] = count
    saveLimits()
end
function Auto:forgetLimit(name)
    if learnedLimits[limitKey(name)] then learnedLimits[limitKey(name)] = nil saveLimits() end
end

-- how many of this tower may stand: mode/modifier limits from GameState, the tower's own Limit, and limits we hit before
function Auto:limitFor(name)
    local st = self.stats[name]
    local lim = st and st.limit or 99
    pcall(function()
        local t = GameState and GameState.TowerLimits
        if type(t) == "table" and tonumber(t[name]) then lim = tonumber(t[name]) end
    end)
    local learned = tonumber(learnedLimits[limitKey(name)])
    if learned and learned < lim then lim = learned end
    return lim
end
function Auto:globalLimit()
    local g = GameState and tonumber(GameState.TowerLimit)
    return g or 40
end
function Auto:totalTowers()
    local n = 0
    for _, t in ipairs(self.towers) do if t.model and t.model.Parent then n = n + 1 end end
    return n
end
function Auto:canPlace(name)
    if self.limitHit and self.limitHit[name] then return false end
    if self:totalTowers() >= self:globalLimit() then return false end
    return (self.counts[name] or 0) < self:limitFor(name)
end

function Auto:coverage(sp, range)
    sp.cov = sp.cov or {}
    local key = math.floor(range * 2)
    local c = sp.cov[key]
    if c then return c end
    c = 0
    for _, s in ipairs(self.samples) do
        if flatDist(s.pos, sp.pos) <= range * 0.95 then c = c + (s.w or 1) end
    end
    sp.cov[key] = c
    return c
end

-- the first bend of the first path (where the enemies turn the first time)
function Auto:firstCurve()
    if self.curve1 ~= nil then return self.curve1 or nil end
    self.curve1 = false
    local map = workspace:FindFirstChild("Map")
    local paths = map and map:FindFirstChild("Paths")
    local folder = paths and paths:GetChildren()[1]
    if not folder then return nil end
    local pts = {}
    for _, p in ipairs(folder:GetChildren()) do
        local i = tonumber(p.Name)
        if i and p:IsA("BasePart") then pts[#pts + 1] = { i = i, pos = p.Position } end
    end
    table.sort(pts, function(a, b) return a.i < b.i end)
    for k = 2, #pts - 1 do
        local d1 = (pts[k].pos - pts[k - 1].pos) * Vector3.new(1, 0, 1)
        local d2 = (pts[k + 1].pos - pts[k].pos) * Vector3.new(1, 0, 1)
        if d1.Magnitude > 1 and d2.Magnitude > 1 and d1.Unit:Dot(d2.Unit) < 0.75 then
            self.curve1 = pts[k].pos
            return self.curve1
        end
    end
    return nil
end

function Auto:freeSpot(pos)
    -- Let the native check decide tower-specific footprints, including tight fits.
    local spacing = SGF and SGF.CheckTowerCollisions and 0.1 or 4.5
    for _, t in ipairs(self.towers) do
        if t.pos and t.model and t.model.Parent and flatDist(t.pos, pos) < spacing then return false end
    end
    return true
end

-- the game's own validity test: returns ok and the exact position the game would use
function Auto:check(name, pos)
    if not SGF or not SGF.CheckTowerCollisions then return true, pos end
    local ok, valid, res = pcall(SGF.CheckTowerCollisions, name, pos, self.team)
    if not ok then return false end
    if not valid then return false end
    local exact = ((typeof(res) == "RaycastResult" or typeof(res) == "CFrame") and res.Position) or (typeof(res) == "Vector3" and res)
        or (type(res) == "table" and typeof(res.Position) == "Vector3" and res.Position) or pos
    return true, exact
end

-- Raycast only the chosen surface, then score the position accepted by TDS.
function Auto:refine(name, sp)
    local st = self.stats[name]
    local root = workspace:FindFirstChild(sp.kind)
    if not root then return nil end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { root }
    local away = st.role == "Farm" or st.remote
    local range = away and 12 or math.max(st.range, 4)
    return Plans.refine(function(dx, dz)
        local hit = workspace:Raycast(sp.pos + Vector3.new(dx, 6, dz), Vector3.new(0,-12,0), params)
        if not hit then return end
        local valid, pos = self:check(name, hit.Position)
        if not valid or not self:freeSpot(pos) then return end
        local value = 0
        -- Smooth the edge of the range circle so sub-stud changes affect the score.
        for _,s in ipairs(self.samples) do
            value += (s.w or 1) * math.clamp(range - flatDist(pos, s.pos) + 0.5, 0, 1)
        end
        if away then value = -value end
        if st.role == "Support" then
            for _,t in ipairs(self.towers) do
                if t.model and t.model.Parent and t.role ~= "Farm" and t.role ~= "Support"
                    and flatDist(t.pos, pos) <= range then value += 1000 end
            end
        end
        return pos, value
    end)
end

-- Keep the accepted surface height. A model's pivot can be above ground.
local function confirmedPosition(model, requested)
    local p = modelPos(model)
    if not p then return requested end
    return Vector3.new(p.X, requested.Y, p.Z)
end

local function spotKey(name, sp) return name .. "|" .. sp.kind .. "|" .. math.floor(sp.pos.X) .. "," .. math.floor(sp.pos.Z) end

-- spots sorted once per tower by their fixed score (coverage); filtered for free / known-bad spots when used
function Auto:sortedSpots(name)
    self.sorted = self.sorted or {}
    local kindKey = name .. "|" .. (self.kindFor[name] or "any")
    if self.sorted[kindKey] then return self.sorted[kindKey] end
    local st = self.stats[name]
    local kinds = st.kinds or { "Ground", "Cliff" }
    local list = {}
    for _, kind in ipairs(kinds) do
        for _, sp in ipairs(self.spots[kind] or {}) do
            local away = st.role == "Farm" or st.remote
            local score = away and -self:coverage(sp, 12) or self:coverage(sp, math.max(st.range, 4))
            list[#list + 1] = { sp = sp, score = score, key = spotKey(name, sp) }
        end
    end
    table.sort(list, function(a, b) return a.score > b.score end)
    self.sorted[kindKey] = list
    self.maxCov = self.maxCov or {}
    if st.role ~= "Farm" and not st.remote and list[1] then self.maxCov[name] = math.max(self.maxCov[name] or 0, list[1].score) end
    return list
end

-- best usable spots for a tower, best first (at most n)
function Auto:rankSpots(name, n)
    n = n or 8
    local now = os.clock()
    if (self.unavailable[name] or 0) > now then return {} end
    local st = self.stats[name]
    local out = {}
    if st.role == "Support" then
        -- supports go where they reach the most of our damage towers
        local list = {}
        for _, e in ipairs(self:sortedSpots(name)) do
            if not self.badSpot[e.key] and self:freeSpot(e.sp.pos) and self:check(name, e.sp.pos) then
                local near = 0
                for _, t in ipairs(self.towers) do
                    if t.role ~= "Farm" and t.role ~= "Support" and t.model and t.model.Parent and flatDist(t.pos, e.sp.pos) <= st.range then near = near + 1 end
                end
                list[#list + 1] = { sp = e.sp, key = e.key, score = near * 1000 + e.score }
            end
        end
        table.sort(list, function(a, b) return a.score > b.score end)
        for i = 1, math.min(n, #list) do out[i] = list[i] end
        return out
    end
    local edges = {}
    local cands = self:sortedSpots(name)
    if self.nearPos then
        -- scripted strategy "1:1": this tower goes as close as possible to its anchor (the first curve /
        -- an earlier tower of the strategy), among spots that still cover a fair part of the path
        local best = cands[1] and cands[1].score or 0
        local near = {}
        for _, e in ipairs(cands) do
            if best <= 0 or e.score >= best * 0.35 then near[#near + 1] = e end
        end
        local np = self.nearPos
        table.sort(near, function(a, b) return flatDist(a.sp.pos, np) < flatDist(b.sp.pos, np) end)
        cands = near
    end
    for _, e in ipairs(cands) do
        if self.badSpot[e.key] or (e.retryAt or 0) > now then continue end
        if self:freeSpot(e.sp.pos) and self:check(name, e.sp.pos) then
            out[#out + 1] = e
            if #out >= n then break end
        else
            e.retryAt = now + 2
            -- A blocked center can still have a legal spot just beside it.
            if #edges < math.min(n,2) then edges[#edges+1] = e end
        end
    end
    if #out == 0 then
        for _,e in ipairs(edges) do
            local exact = self:refine(name,e.sp)
            if exact then
                out[1] = {key=e.key,score=e.score,sp={pos=exact,kind=e.sp.kind}}
                break
            end
        end
    end
    if #out == 0 then self.unavailable[name] = now + 2 end
    return out
end

function Auto:isTracked(m)
    for _, t in ipairs(self.towers) do if t.model == m then return true end end
    return false
end

function Auto:place(name)
    if not self:canPlace(name) then return false end
    local st = self.stats[name]
    local ranked = self:rankSpots(name)
    for i = 1, math.min(8, #ranked) do
        local r = ranked[i]
        local pos = self:refine(name, r.sp)
        if not pos then self.badSpot[r.key] = true continue end
        local res = self.invoke("Troops", "Place", { Position = pos, Rotation = CFrame.new() }, name)
        if type(res) == "string" then
            self.lastError = res
            local msg = res:lower()
            -- "You need $37 more to place!" (20.12) is a money message too: it marked good spots as bad
            if msg:find("cash") or msg:find("money") or msg:find("afford") or msg:find("need %$") or msg:find("more to") then
                local digits = msg:match("%$([%d,]+)")
                self.shortBy = digits and tonumber((digits:gsub(",", ""))) or nil
                return false
            end
            if msg:find("limit") or msg:find("maximum") or msg:find("max ") or msg:find("too many") then
                self.limitHit = self.limitHit or {}
                self.limitHit[name] = true
                self:rememberLimit(name, self.counts[name] or 0)
                self:setStatus(("Limit for %s reached at %d — remembered"):format(name, self.counts[name] or 0))
                return false
            end
            self.badSpot[r.key] = true
        else
            -- success returns the model, but it may not have reached us yet: look for it in workspace.Towers
            local model = typeof(res) == "Instance" and res or nil
            local deadline = os.clock() + 2.5
            while not model and os.clock() < deadline do
                for _, m in ipairs(ownedTowers()) do
                    local p = modelPos(m)
                    if p and not self:isTracked(m) and flatDist(p, pos) < .5 then model = m break end
                end
                if not model then task.wait(0.15) end
            end
            -- the server can still take a placement back (Hardcore price above our estimate: a Pyromancer
            -- "placed" on the first curve was gone a moment later, 20.12) - only a model that stays counts
            if model then
                task.wait(0.5)
                if not model.Parent then
                    self.lastError = self.lastError or "placement was taken back"
                    return false
                end
            end
            if model then
                pos = confirmedPosition(model, pos)
                if not self.kindFor[name] then self.kindFor[name] = r.sp.kind end
                self.placedCount = (self.placedCount or 0) + 1
                self.towers[#self.towers + 1] = { model = model, name = name, level = 0, spent = st.price, role = st.role,
                    pos = pos, hidden = st.hidden, flying = st.flying, idx = self.placedCount }
                self.counts[name] = (self.counts[name] or 0) + 1
                local learned = tonumber(learnedLimits[limitKey(name)])
                if learned and self.counts[name] > learned then self:forgetLimit(name) end
                self:afterPlaced(self.towers[#self.towers])
                self.actionsLog = self.actionsLog or {}
                self.actionsLog[#self.actionsLog + 1] = { kind = "place", name = name, wave = wave(), idx = self.placedCount,
                    x = pos.X, y = pos.Y, z = pos.Z, surface = r.sp.kind }
                return true
            end
            -- A late model can still replicate. Let sync() adopt it before buying again.
            return false
        end
    end
    return false
end

-- levels / upgrades of the path this tower is on (towers with two paths branch at st.branchAt)
function Auto:pathData(t, path)
    local st = self.stats[t.name]
    path = path or t.path
    if st.byPath and path and st.byPath[path] then return st.byPath[path].levels, st.byPath[path].upgrades end
    return st.levels, st.upgrades
end

-- prices scale with the difficulty (ReplicatedStorage.State.PriceScale)
local function priceScale()
    local v = RS:FindFirstChild("State") and RS.State:FindFirstChild("PriceScale")
    return v and tonumber(v.Value) or 1
end
Auto.priceScale = priceScale

-- enemies on the map: hidden ones (enemy stats Hidden / HiddenModePerc) and how many there are
local enemyInfoCache = {}
local function enemyInfo(modelName)
    local c = enemyInfoCache[modelName]
    if c then return c end
    c = { hidden = false, flying = false }
    pcall(function()
        local e = RS.Content.NewEnemies:FindFirstChild(modelName) or RS.Content.Enemies:FindFirstChild(modelName)
        local m = e and e:FindFirstChild("Stats") and require(e.Stats)
        if type(m) == "table" then
            c.hidden = m.Hidden == true or tonumber(m.HiddenModePerc) ~= nil or tonumber(m.HiddenTriggerPerc) ~= nil
            local a = type(m.Attributes) == "table" and m.Attributes or {}
            c.flying = m.Flying == true or m.IsFlying == true or a.Flying == true or a.IsFlying == true
        end
    end)
    enemyInfoCache[modelName] = c
    return c
end
function Auto:scanEnemies()
    local count, hidden, flying = 0, false, false
    local reps = RS:FindFirstChild("StateReplicators")
    if reps then
        for _, f in ipairs(reps:GetChildren()) do
            if f.Name == "NPCReplicator" and f:GetAttribute("Type") == "Enemies" and f:GetAttribute("Team") ~= self.team then
                count = count + 1
                local info = enemyInfo(tostring(f:GetAttribute("ModelName") or f:GetAttribute("Name")))
                if info.hidden then hidden = true end
                if info.flying then flying = true end
            end
        end
    end
    local w = wave()
    if hidden and not self.seenHidden then self.seenHidden = w end
    if flying and not self.seenFlying then self.seenFlying = w end
    self.enemyCount = count
    return count
end

function Auto:upgrade(t, path)
    local st = self.stats[t.name]
    if path then t.path = path end
    local _, ups = self:pathData(t)
    local up = ups[t.level + 1]
    if not up then return false end
    local before = repAttr(t.model, "Upgrade") or t.level
    local ok = self.invoke("Troops", "Upgrade", "Set", { Troop = t.model, Path = t.path or 1 })
    if type(ok) == "string" then
        self.lastError = ok
        local digits = ok:lower():match("need %$([%d,]+)")
        self.shortBy = digits and tonumber((digits:gsub(",", ""))) or nil
    end
    local deadline = os.clock() + 1.5
    local now = repAttr(t.model, "Upgrade") or before
    while now <= before and os.clock() < deadline do task.wait(0.1) now = repAttr(t.model, "Upgrade") or before end
    if now > before or (ok and not repAttr(t.model, "Upgrade")) then
        t.level = math.max(t.level + 1, now)
        t.spent = repAttr(t.model, "TotalSpent") or (t.spent + up.cost)
        if up.hidden then t.hidden = true end
        if up.flying then t.flying = true end
        if t.idx then
            self.actionsLog = self.actionsLog or {}
            self.actionsLog[#self.actionsLog + 1] = { kind = "upgrade", idx = t.idx, wave = wave(), path = t.path }
        end
        return true
    end
    return false
end

-- after a tower is placed: confirm golden vs default stats from the live tower, set its targeting
function Auto:afterPlaced(t)
    local st = self.stats[t.name]
    task.spawn(function()
        task.wait(0.6)
        if not (t.model and t.model.Parent) then return end
        if st.variants and st.variants.Golden and not st.variantChecked then
            st.variantChecked = true
            local dmg, rng = tonumber(repAttr(t.model, "Damage")), tonumber(repAttr(t.model, "Range"))
            local g, d = st.variants.Golden.levels[0], st.variants.Default.levels[0]
            if dmg and rng and math.abs(dmg - g.damage) + math.abs(rng - g.range) < math.abs(dmg - d.damage) + math.abs(rng - d.range) then
                applyVariant(st, "Golden")
                self.sorted = nil
                self:setStatus(t.name .. ": golden stats detected")
            end
        end
        if not self.strat then self:setTargeting(t) end   -- a strategy sets targeting in its own steps
    end)
end

-- targeting by role: long range picks the strongest, splash and short range hit the first in line
function Auto:setTargeting(t)
    local st = self.stats[t.name]
    if t.role == "Farm" or t.role == "Support" or t.role == "Spawner" then return end
    local L = st.levels[t.level or 0] or st.levels[0]
    local mode = "First"
    if L.range >= 22 and L.splash <= 1.2 then mode = "Strongest" end
    if t.target == mode then return end
    local ok = self.invoke("Troops", "Target", "Set", { Troop = t.model, Target = mode })
    if ok ~= nil then t.target = mode end
end

-- DJ Booth track for strategies: djTrack = { [wave] = "Purple" / "Green" / "Red" }, the latest entry at or
-- before the current wave counts. The game's own upgrade panel sends
-- Troops:InvokeServer("Option", "Set", { Troop = model, Name = "Track", Value = "Red" }) (checked 20.12);
-- Red needs DJ level 2.
function Auto:djTrackStep()
    local w, best, want = wave(), -1, nil
    for wv, track in pairs(self.strat.djTrack) do
        if tonumber(wv) and tonumber(wv) <= w and tonumber(wv) > best then best, want = tonumber(wv), track end
    end
    if not want then return end
    for _, t in ipairs(self.towers) do
        if t.name == "DJ Booth" and t.model and t.model.Parent and t.track ~= want
            and (want ~= "Red" or (t.level or 0) >= 2) and os.clock() - (t.trackTry or -1e9) > 3 then
            t.trackTry = os.clock()
            local ok = self.invoke("Troops", "Option", "Set", { Troop = t.model, Name = "Track", Value = want })
            if ok ~= nil then t.track = want end
        end
    end
end

-- keep the strategy's Ace Pilots flying the way it says (Reversed attribute false = reverse flight)
function Auto:reverseStep()
    for idx, want in pairs(self.keepReversed) do
        local t = self.planMap[idx]
        local rep = t and t.model and t.model.Parent and t.model:FindFirstChild("TowerReplicator")
        if rep then
            local now = rep:GetAttribute("Reversed")
            local wrong = now ~= nil and (now == false) ~= want
            -- toggle only when it has been the wrong way for 3 s (an upgrade can flip the attribute for a moment)
            -- and at most 3 times per tower, so it can never keep pressing the button
            if not wrong then t.revWrongSince = nil
            else t.revWrongSince = t.revWrongSince or os.clock() end
            if wrong and os.clock() - t.revWrongSince > 3 and (t.revCount or 0) < 3 and os.clock() - (t.revAt or -1e9) > 6 then
                t.revAt, t.revCount, t.revWrongSince = os.clock(), (t.revCount or 0) + 1, nil
                task.spawn(function()
                    self.invoke("Troops", "Abilities", "Activate", { Name = "Toggle Reverse", Troop = t.model, Data = {} })
                end)
            end
        end
    end
end

-- use tower abilities that need no aiming, whenever enemies are on the map
local TowerReplicatorMod, loadingReplicator
local ABILITY_SKIP = { "toggle", "reposition", "fps", "equip", "patrol", "hologram" }
function Auto:useAbilities(only)
    if (self.enemyCount or 0) == 0 then return end
    -- The replicator waits for effect assets. Never stall the UI or the main
    -- strategy loop while loading it, and skip abilities until targeting is known.
    if not TowerReplicatorMod then
        if not loadingReplicator then
            loadingReplicator = true
            task.spawn(function()
                pcall(function() TowerReplicatorMod = require(RS.Client.Modules.Replicators.TowerReplicator) end)
            end)
        end
        return
    end
    local money, w = cash(), wave()
    local now = os.clock()
    for _, t in ipairs(self.towers) do
        local st = self.stats[t.name]
        if t.model and t.model.Parent and st.abilities and #st.abilities > 0 then
            t.abilityUsed = t.abilityUsed or {}
            for _, ab in ipairs(st.abilities) do
                local skip = false
                for _, word in ipairs(ABILITY_SKIP) do if tostring(ab.name):lower():find(word) then skip = true end end
                if only then
                    local listed = false
                    for _, word in ipairs(only) do if tostring(ab.name):lower():find(word, 1, true) then listed = true end end
                    skip = not listed
                end
                -- chained abilities (strategy "chain", e.g. Call To Arms): one tower at a time, spread over the cooldown
                local chained = false
                if self.strat and self.strat.chain then
                    for _, word in ipairs(self.strat.chain) do if tostring(ab.name):lower():find(word, 1, true) then chained = true end end
                end
                if chained and not skip then
                    self.chainAt = self.chainAt or {}
                    local n = 0
                    for _, o in ipairs(self.towers) do if o.name == t.name and (o.level or 0) >= ab.level then n += 1 end end
                    if now - (self.chainAt[ab.name] or -1e9) < (ab.cooldown + 1) / math.max(1, n) then skip = true end
                end
                if not skip and (t.level or 0) >= ab.level and now - (t.abilityUsed[ab.name] or -1e9) > ab.cooldown + 1 then
                    if chained then self.chainAt[ab.name] = now end
                    -- abilities that make the game ask for a target are left to the player
                    local needsAim = false
                    pcall(function()
                        local tw = TowerReplicatorMod and TowerReplicatorMod.getTowerByModel(t.model)
                        if tw and tw.AbilityCallbacks and tw.AbilityCallbacks[ab.name] then needsAim = true end
                    end)
                    local price = (ab.price or 0) * priceScale()
                    local affordable = price <= 0 or (w >= 5 and money >= price * 3)
                    if not needsAim and affordable then
                        t.abilityUsed[ab.name] = now
                        task.spawn(function()
                            self.invoke("Troops", "Abilities", "Activate", { Name = ab.name, Troop = t.model, Data = {} })
                        end)
                    elseif needsAim then
                        t.abilityUsed[ab.name] = now + 1e6   -- never retry
                    end
                end
            end
        end
    end
end

-- last wave: farms will not pay back any more, sell them and spend the money on defense
function Auto:sellFarms()
    local total = GameState and tonumber(GameState.TotalWaves)
    if not total or self.farmsSold then return end
    if not (wave() >= total or (GameState and GameState.FinalWave)) then return end
    self.farmsSold = true
    for _, t in ipairs(self.towers) do
        if t.role == "Farm" and t.model and t.model.Parent then
            self.invoke("Troops", "Sell", { Troop = t.model })
            self.actionsLog[#self.actionsLog + 1] = { kind = "sell", idx = t.idx, wave = wave() }
        end
    end
    self:setStatus("Final wave — farms sold for defense")
end

-- place a tower exactly here (validated with the game's check), track it; returns the tower record or nil
function Auto:placeAt(name, pos)
    local st = self.stats[name]
    local ok, exact = self:check(name, pos)
    if not ok or not self:freeSpot(exact) then return nil end
    local res = self.invoke("Troops", "Place", { Position = exact, Rotation = CFrame.new() }, name)
    if type(res) == "string" then
        self.lastError = res
        local digits = res:lower():match("need %$([%d,]+)")
        self.shortBy = digits and tonumber((digits:gsub(",", ""))) or nil
        return nil
    end
    local model = typeof(res) == "Instance" and res or nil
    local deadline = os.clock() + 2.5
    while not model and os.clock() < deadline do
        for _, m in ipairs(ownedTowers()) do
            local p = modelPos(m)
            if p and not self:isTracked(m) and flatDist(p, exact) < .5 then model = m break end
        end
        if not model then task.wait(0.15) end
    end
    if not model then return nil, true end
    task.wait(0.5)
    if not model.Parent then self.lastError = "placement was taken back" return nil end
    self.placedCount = (self.placedCount or 0) + 1
    local t = { model = model, name = name, level = 0, spent = st.price, role = st.role, pos = confirmedPosition(model, exact),
        hidden = st.hidden, flying = st.flying, idx = self.placedCount }
    self.towers[#self.towers + 1] = t
    self.counts[name] = (self.counts[name] or 0) + 1
    self:afterPlaced(t)
    return t
end

-- enemies on the map with their progress along the path
function Auto:enemyList()
    local list = {}
    local reps = RS:FindFirstChild("StateReplicators")
    if not reps then return list end
    for _, f in ipairs(reps:GetChildren()) do
        if f.Name == "NPCReplicator" and f:GetAttribute("Type") == "Enemies" and f:GetAttribute("Team") ~= self.team then
            local hp = tonumber(f:GetAttribute("Health")) or 0
            if hp > 0 then
                list[#list + 1] = { name = tostring(f:GetAttribute("ModelName") or f:GetAttribute("Name") or ""),
                    d = tonumber(f:GetAttribute("PathDistance")) or 0, path = tostring(f:GetAttribute("PathName") or "1"),
                    hp = hp, maxHp = tonumber(f:GetAttribute("MaxHealth")) or hp }
            end
        end
    end
    return list
end

-- boss (or the last enemies): towers that cannot reach the path ahead of it are sold and placed in front of it
function Auto:bossReposition()
    if (self.nextMove or 0) > os.clock() then return end
    -- never with a scripted strategy: its layout is the point, and moving = selling + placing again (the
    -- re-placement can fail on the Hardcore price, then the tower is just gone - sold Pyromancer, 20.12)
    if self.strat then return end
    local enemies = self:enemyList()
    if #enemies == 0 then return end
    local lead
    for _, e in ipairs(enemies) do
        if e.name:lower():find("boss") or e.maxHp >= 2000 then
            if not lead or e.d > lead.d then lead = e end
        end
    end
    if not lead and #enemies <= 2 and wave() >= 3 then
        for _, e in ipairs(enemies) do if not lead or e.d > lead.d then lead = e end end
    end
    if not lead then return end
    local ahead = {}
    for _, smp in ipairs(self.samples) do
        if (smp.path or "1") == lead.path and smp.d >= lead.d and smp.d <= lead.d + 45 then ahead[#ahead + 1] = smp end
    end
    if #ahead == 0 then return end
    local function cover(pos, range)
        local c = 0
        for _, smp in ipairs(ahead) do if flatDist(smp.pos, pos) <= range * 0.95 then c = c + 1 end end
        return c
    end
    for _, t in ipairs(self.towers) do
        local st = self.stats[t.name]
        if t.model and t.model.Parent and t.role ~= "Farm" and t.role ~= "Support" and not st.remote and t.pos
            and os.clock() - (t.movedAt or -1e9) > 15 then
            local lv = self:pathData(t)
            local L = lv[t.level or 0] or lv[0]
            if cover(t.pos, L.range) == 0 then
                local worth = tonumber(repAttr(t.model, "Worth")) or 0
                local price = st.price * priceScale()
                -- cheap towers always move; upgraded ones only when selling returns most of what they cost
                if (t.level or 0) <= 1 or worth >= (t.spent or 0) * 0.6 then
                    local base = lv[0]
                    local best, bestScore
                    for _, kind in ipairs(st.kinds or { "Ground" }) do
                        for _, sp in ipairs(self.spots[kind] or {}) do
                            if self:freeSpot(sp.pos) then
                                local sc = cover(sp.pos, base.range)
                                if sc > 0 and (not bestScore or sc > bestScore) then best, bestScore = sp, sc end
                            end
                        end
                    end
                    local dest = best and cash() + worth >= price and self:refine(t.name, best)
                    if dest and cover(dest, base.range) > 0 then
                        local level, path = t.level or 0, t.path
                        self.invoke("Troops", "Sell", { Troop = t.model })
                        task.wait(0.4)
                        self:sync()
                        local nt = self:placeAt(t.name, dest)
                        if nt then
                            nt.movedAt = os.clock()
                            for _ = 1, level do
                                local _, ups = self:pathData(nt, path)
                                local up = ups[nt.level + 1]
                                if not up or cash() < up.cost * priceScale() then break end
                                self:upgrade(nt, path)
                            end
                        end
                        self:setStatus(("Wave %d — %s: moved %s in front of %s %s"):format(wave(), lead.name ~= "" and "boss" or "last enemy",
                            t.name, lead.name, nt and "✓" or "(could not re-place)"))
                        self.nextMove = os.clock() + 3
                        return
                    end
                end
            end
        end
    end
    self.nextMove = os.clock() + 2
end

-- keep our list in sync with the server: drop sold/destroyed towers, adopt towers we lost track of
function Auto:sync()
    local alive = {}
    for _, t in ipairs(self.towers) do
        if t.model and t.model.Parent then
            t.level = repAttr(t.model, "Upgrade") or t.level
            t.spent = repAttr(t.model, "TotalSpent") or t.spent
            local rp = tonumber(repAttr(t.model, "Path"))
            if rp and rp > 0 then t.path = rp end
            alive[#alive + 1] = t
        end
    end
    self.towers = alive
    for _, m in ipairs(ownedTowers()) do
        if not self:isTracked(m) then
            -- unknown tower: guess its type by base range among our loadout
            local range = repAttr(m, "Range") or 0
            local best, bestD
            for _, n in ipairs(self.loadout) do
                local d = math.abs((self.stats[n].range or 0) - range)
                if not bestD or d < bestD then best, bestD = n, d end
            end
            if best then
                local st = self.stats[best]
                self.towers[#self.towers + 1] = { model = m, name = best, level = repAttr(m, "Upgrade") or 0,
                    spent = repAttr(m, "TotalSpent") or st.price, role = st.role, pos = modelPos(m), hidden = st.hidden, flying = st.flying }
            end
        end
    end
    -- counts always from what really stands on the map
    self.counts = {}
    for _, t in ipairs(self.towers) do self.counts[t.name] = (self.counts[t.name] or 0) + 1 end
end

function Auto:defenseValue()
    local v = 0
    for _, t in ipairs(self.towers) do
        if t.model and t.model.Parent and t.role ~= "Farm" then
            v = v + t.spent * (t.role == "Support" and 0.6 or 1)
        end
    end
    return v
end

function Auto:hasDetection(field)
    for _, t in ipairs(self.towers) do if t[field] and t.model and t.model.Parent then return true end end
    return false
end

-- damage value of a tower of this type at this level standing at this spot: DPS x how much path it covers
function Auto:power(name, level, sp, levels)
    local L = (levels or self.stats[name].levels)[level]
    if not L then return 0 end
    return L.dps * self:coverage(sp, L.range)
end

-- every possible purchase right now: cost, kind ("def" / "eco") and value per coin (ratio)
function Auto:actions()
    local list = {}
    local w = wave()
    local total = GameState and tonumber(GameState.TotalWaves) or 40
    local scale = priceScale()
    local lh = self.learn and tonumber(self.learn.firstHidden)
    local lf = self.learn and tonumber(self.learn.firstFlying)
    -- hidden: seen on the map now / learned for this map one wave early / late-game fallback
    local needHidden = not self:hasDetection("hidden") and (self.seenHidden ~= nil or (lh and w >= lh - 1) or w >= 10)
    local needFlying = not self:hasDetection("flying") and (self.seenFlying ~= nil or (lf and w >= lf - 1) or w >= 12)
    self.needHidden, self.needFlying = needHidden, needFlying
    local dpsCount, supportCount = 0, 0
    local bestRatio = 0.0001

    -- upgrades
    for _, t in ipairs(self.towers) do
        if t.model and t.model.Parent then
            local st = self.stats[t.name]
            if t.role == "Support" then supportCount = supportCount + 1 elseif t.role ~= "Farm" then dpsCount = dpsCount + 1 end
            -- towers with two paths: before the branch both choices are offered, after it the chosen one
            -- { t.path } is an EMPTY list when t.path is nil (every single-path tower), so no upgrade was ever
            -- offered and the planner only placed new towers up to the limit (40 level-0 Scouts, 20.12).
            -- false stands for "no path" here.
            local paths = { t.path or false }
            if st.byPath and not t.path and st.branchAt and t.level + 1 >= st.branchAt then paths = { 1, 2 } end
            for _, p in ipairs(paths) do
                local path = p or nil
                local lv, ups = self:pathData(t, path)
                local up = ups[t.level + 1]
                if up and up.cost > 0 then
                    t.sp = t.sp or { pos = t.pos }
                    local cost = math.floor(up.cost * scale + 0.5)
                    local a = { cost = cost, run = function() return self:upgrade(t, path) end,
                        label = ("upgrade %s to %d%s"):format(t.name, t.level + 1, path and (" (path " .. path .. ")") or "") }
                    if t.role == "Farm" then
                        local gain = (lv[t.level + 1].income - lv[t.level].income)
                        a.kind, a.ratio = "eco", math.max(gain, cost * 0.05) / cost
                    elseif t.role == "Support" then
                        a.kind, a.ratio = "def", nil       -- filled in below relative to damage towers
                        a.support = true
                    elseif t.role == "Spawner" then
                        a.kind, a.relative = "def", 0.8     -- more / stronger units: about as good as a solid damage upgrade
                    else
                        local gain = self:power(t.name, t.level + 1, t.sp, lv) - self:power(t.name, t.level, t.sp, lv)
                        a.kind, a.ratio = "def", math.max(0, gain) / cost
                    end
                    if (up.hidden and needHidden) or (up.flying and needFlying) then a.ratio = (a.ratio or 0) * 4 + 0.01 a.detect = true end
                    list[#list + 1] = a
                end
            end
        end
    end

    -- new towers
    for _, n in ipairs(self.loadout) do
        local st = self.stats[n]
        local count = self.counts[n] or 0
        if self:canPlace(n) and st.price > 0 then
            local price = math.floor(st.price * scale + 0.5)
            local a = { cost = price, run = function() return self:place(n) end, label = "place " .. n, tower = n }
            if st.role == "Farm" then
                if w <= total - 6 then
                    a.kind, a.ratio = "eco", math.max(st.income, price * 0.05) / price
                    list[#list + 1] = a
                end
            elseif st.role == "Support" then
                if dpsCount >= 2 and supportCount < 2 then
                    a.kind, a.support = "def", true
                    list[#list + 1] = a
                end
            elseif st.role == "Spawner" then
                local best = self:rankSpots(n, 1)[1]
                if best then
                    a.kind = "def"
                    a.relative = count == 0 and 1.5 or 0.7 / (1 + 0.3 * count)
                    if count == 0 then a.firstCopy = true end
                    list[#list + 1] = a
                end
            else
                local best = self:rankSpots(n, 1)[1]
                if best then
                    a.kind = "def"
                    a.ratio = self:power(n, 0, best.sp) / price
                    -- every equipped tower gets used: a type that is not on the map yet goes first
                    if count == 0 then a.ratio = a.ratio * 3 + 0.001 a.firstCopy = true end
                    if (st.hidden and needHidden) or (st.flying and needFlying) then a.ratio = a.ratio * 4 + 0.01 a.detect = true end
                    list[#list + 1] = a
                end
            end
        end
    end

    for _, a in ipairs(list) do
        if self.preset and a.tower and a.ratio and not a.detect and w <= 10 then
            a.ratio *= self.preset.priority[a.tower] or 1
        end
        if a.kind == "def" and a.ratio and a.ratio > bestRatio then bestRatio = a.ratio end
    end
    -- supports buff the damage towers: worth about as much as the best damage buy, more when many towers are in reach
    for _, a in ipairs(list) do
        if a.support then a.ratio = (a.ratio or 0) + bestRatio * (0.6 + 0.15 * dpsCount) end
        if a.relative then a.ratio = bestRatio * a.relative end
    end
    return list
end

-- replay a learned winning run: same towers on the same exact spots, same upgrades, by wave
function Auto:replayStep()
    local plan = self.plan
    local a = plan and plan.actions[self.planIndex]
    if not a then self.plan = nil return false end
    local w, money = wave(), cash()
    if w < (a.wave or 0) then return false end      -- not yet: let the normal logic spend nothing meanwhile
    if a.kind == "place" then
        local st = self.stats[a.name]
        if not st or not self:canPlace(a.name) then self.planIndex = self.planIndex + 1 return true end
        local price = math.max(math.floor(st.price * priceScale() + 0.5), a.needCash or 0)
        if money < price then
            self:setStatus(("Wave %d — %s (%d/%d): saving for %s ($%d / $%d)"):format(w, plan.strat and self.strat.title or "replaying best run", self.planIndex, #plan.actions, a.name, money, price))
            return true
        end
        if not a.x then
            -- scripted strategy: the planner's best spot for this tower (money / limit were checked above),
            -- next to its anchor when the step names one
            local anchor = a.near and self.planMap[a.near]
            self.nearPos = (anchor and anchor.pos) or (a.at == "curve1" and self:firstCurve()) or nil
            local okp, placed = pcall(self.place, self, a.name)
            self.nearPos = nil
            placed = okp and placed
            if not placed then
                local err = tostring(self.lastError or ""):lower()
                self.lastError = nil
                if err:find("cash") or err:find("money") or err:find("afford") or err:find("need %$") or err:find("more to") then
                    -- the real price is higher than our estimate (Hardcore etc.): save the difference, don't skip
                    local short = self.shortBy
                    self.shortBy = nil
                    a.needCash = short and (money + short + 1) or math.floor(math.max(a.needCash or 0, price) * 1.25 + 0.5)
                    return true
                end
                a.fails = (a.fails or 0) + 1
                -- unknown refusal: could be the price as well - save a bit more before the next try
                a.needCash = math.floor(math.max(a.needCash or 0, price) * 1.15 + 0.5)
                if a.fails < 6 then return true end    -- a failed spot / lag: try again (next spot)
            end
            if placed then self.planMap[a.idx] = self.towers[#self.towers] end
            self.planIndex = self.planIndex + 1
            self:setStatus(("Wave %d — %s (%d/%d): place %s %s"):format(w, plan.strat and self.strat.title or "replay",
                self.planIndex - 1, #plan.actions, a.name, placed and "✓" or "skipped"))
            return true
        end
        local pos = Vector3.new(a.x, a.y or 0, a.z)
        if a.fromDoc then
            -- a strategy's own x / z: put it on the ground / cliff surface at that spot (any map height)
            local surfaces = {}
            for _, n in ipairs({ "Ground", "Cliff" }) do local r = workspace:FindFirstChild(n) if r then surfaces[#surfaces + 1] = r end end
            if #surfaces > 0 then
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Include
                params.FilterDescendantsInstances = surfaces
                local hit = workspace:Raycast(Vector3.new(a.x, 300, a.z), Vector3.new(0, -600, 0), params)
                if hit then pos = hit.Position end
            end
        end
        self.shortBy = nil
        local t, pending = self:placeAt(a.name, pos)
        if not t and not pending and self.shortBy then
            -- the saved spot is fine, the money isn't (real price above the estimate): wait for it
            a.needCash = money + self.shortBy + 1
            self.shortBy = nil
            return true
        end
        if not t and not pending then
            -- Rescue a blocked recording on its original surface before trying elsewhere.
            for _,kind in ipairs(a.surface and {a.surface} or st.kinds or {"Ground","Cliff"}) do
                local nearby = self:refine(a.name, {pos=pos,kind=kind})
                if nearby then
                    t,pending = self:placeAt(a.name, nearby)
                    if t or pending then break end
                end
            end
        end
        local placed = t ~= nil
        if t then
            self.planMap[a.idx] = t
            self.actionsLog[#self.actionsLog + 1] = {kind="place", name=a.name, wave=w, idx=t.idx,
                x=t.pos.X, y=t.pos.Y, z=t.pos.Z, surface=a.surface}
        elseif not pending then
            -- last resort: the planner's spot - for a strategy as close as possible to its own position
            if plan.strat then self.nearPos = pos end
            local okp, res = pcall(self.place, self, a.name)
            self.nearPos = nil
            if okp and res then
                self.planMap[a.idx] = self.towers[#self.towers]
                placed = true
            end
        end
        self.planIndex = self.planIndex + 1
        self:setStatus(("Wave %d — %s (%d/%d): place %s %s"):format(w, plan.strat and self.strat.title or "replaying best run",
            self.planIndex - 1, #plan.actions, a.name, placed and "✓" or "skipped"))
        return true
    elseif a.kind == "upto" then
        -- scripted strategy: upgrade this tower until it is at a.level (99 = as far as it goes)
        local t = self.planMap[a.idx]
        if not (t and t.model and t.model.Parent) or t.level >= a.level then self.planIndex = self.planIndex + 1 return true end
        if a.path then t.path = a.path end
        local _, ups = self:pathData(t, t.path)
        local up = ups[t.level + 1]
        if not up or (up.cost or 0) <= 0 then self.planIndex = self.planIndex + 1 return true end
        local cost = math.max(math.floor(up.cost * priceScale() + 0.5), a.needCash or 0)
        if money < cost then
            self:setStatus(("Wave %d — %s (%d/%d): saving for %s level %d ($%d / $%d)"):format(w, self.strat and self.strat.title or "replay",
                self.planIndex, #plan.actions, t.name, t.level + 1, money, cost))
            return true
        end
        if not self:upgrade(t, t.path) then
            -- refused: most often the real price is above our estimate, so save more before trying again;
            -- give up on this step only when even with plenty of money it keeps failing
            a.fails = (a.fails or 0) + 1
            local short = self.shortBy
            self.shortBy = nil
            a.needCash = short and (money + short + 1) or math.floor(cost * 1.25 + 0.5)
            if a.fails >= 8 then self.planIndex = self.planIndex + 1 end
        else
            a.needCash = nil
        end
        return true
    elseif a.kind == "target" then
        local t = self.planMap[a.idx]
        if t and t.model and t.model.Parent and t.target ~= a.mode then
            local ok = self.invoke("Troops", "Target", "Set", { Troop = t.model, Target = a.mode })
            if ok ~= nil then t.target = a.mode end
        end
        self.planIndex = self.planIndex + 1
        return true
    elseif a.kind == "reverse" then
        -- Ace Pilot "reverse flying": the tower's own ability "Toggle Reverse" (key F, lv 0, 5 s cooldown).
        -- A new Ace has the attribute Reversed = true and flies the normal way; one toggle sets it false and the
        -- plane flies in reverse (checked 22.12 on AbsoluteLucky). The attribute can read false for a moment
        -- around an upgrade, so the tower is kept reversed for the rest of the match (reverseStep), not checked once.
        self.keepReversed = self.keepReversed or {}
        self.keepReversed[a.idx] = a.on ~= false
        self.planIndex = self.planIndex + 1
        return true
    elseif a.kind == "ability" then
        -- a recorded ability use (imported strategies): name + the recorded Data, once
        local t = self.planMap[a.idx]
        if t and t.model and t.model.Parent then
            task.spawn(function()
                self.invoke("Troops", "Abilities", "Activate", { Name = a.name, Troop = t.model, Data = a.data or {} })
            end)
        end
        self.planIndex = self.planIndex + 1
        return true
    elseif a.kind == "option" then
        -- a tower option from the upgrade panel (Troops "Option" "Set", like the DJ track). The option's exact
        -- name isn't known for every tower, so the step lists candidate { name, value } pairs and keeps the
        -- first one the server accepts; the answer is written to Pollenix_tds/options_log.txt
        local t = self.planMap[a.idx]
        if not (t and t.model and t.model.Parent) then return false end
        if (a.tries or 0) >= 3 then self.planIndex = self.planIndex + 1 return true end
        a.tries = (a.tries or 0) + 1
        local got
        for _, c in ipairs(a.choices or {}) do
            local ok, msg = self.invoke("Troops", "Option", "Set", { Troop = t.model, Name = c[1], Value = c[2] })
            pcall(function()
                appendfile("Pollenix_tds/options_log.txt", ("%s %s %s=%s -> %s %s\n"):format(os.date("%d.%m %H:%M"),
                    t.name, tostring(c[1]), tostring(c[2]), tostring(ok), tostring(msg)))
            end)
            if ok == true then got = c break end
            task.wait(0.05)
        end
        if got or a.tries >= 3 then self.planIndex = self.planIndex + 1 end
        return true
    elseif a.kind == "sellall" then
        -- the strategy ends the run here (gem grind: everything sold once wave 29 is skipped)
        for _, t in ipairs(self.towers) do
            if t.model and t.model.Parent then pcall(self.invoke, "Troops", "Sell", { Troop = t.model }) task.wait(0.05) end
        end
        self:setStatus(("Wave %d — %s: everything sold, the run ends here"):format(w, self.strat and self.strat.title or ""))
        self.planIndex = self.planIndex + 1
        return true
    elseif a.kind == "sell" then
        local t = self.planMap[a.idx]
        if t and t.model and t.model.Parent then self.invoke("Troops", "Sell", { Troop = t.model }) end
        self.planIndex = self.planIndex + 1
        return true
    elseif a.kind == "upgrade" then
        local t = self.planMap[a.idx]
        if not (t and t.model and t.model.Parent) then self.planIndex = self.planIndex + 1 return true end
        local _, ups = self:pathData(t, a.path)
        local up = ups[t.level + 1]
        if not up then self.planIndex = self.planIndex + 1 return true end
        local cost = math.floor(up.cost * priceScale() + 0.5)
        if money < cost then
            self:setStatus(("Wave %d — replaying best run (%d/%d): saving for upgrade %s to %d ($%d / $%d)"):format(w, self.planIndex, #plan.actions, t.name, t.level + 1, money, cost))
            return true
        end
        self:upgrade(t, a.path)
        self.planIndex = self.planIndex + 1
        return true
    end
    self.planIndex = self.planIndex + 1
    return true
end

function Auto:step()
    self:sync()
    self:scanEnemies()
    -- a scripted strategy plays only its own steps: no automatic abilities, farm selling, boss moves or
    -- take-overs by the planner (asked for 20.12: "jen at to jede podle te strategie")
    if not self.strat then
        pcall(function() self:useAbilities() end)
        pcall(function() self:sellFarms() end)
    elseif self.strat.abilities then
        -- only the abilities the strategy says to use (Frost Melter: chain Call To Arms, spam APCs)
        pcall(function() self:useAbilities(self.strat.abilities) end)
    end
    if self.strat and self.strat.djTrack then pcall(function() self:djTrackStep() end) end
    if self.keepReversed then pcall(function() self:reverseStep() end) end
    local okMove, errMove = pcall(function() self:bossReposition() end)
    if not okMove then self:setStatus("Boss move error: " .. tostring(errMove)) end
    if self.stratIdle then
        self:setStatus(("Wave %d — %s: all steps done%s"):format(wave(), self.strat.title,
            self.strat.goal == "Gems" and ", letting the run end (gems are paid per wave)" or ""))
        return
    end
    if self.plan then
        local hp = GameState and GameState.Health or self.lastHealth
        local w0 = wave()
        local need0 = (150 + 18 * w0 * w0) * self.mult
        local idleStrat = self.plan.strat and self.strat ~= nil
        -- a scripted strategy is judged only by leaks (its farms aren't "defense"); a suicide run never switches
        local failing
        if self.plan.strat then failing = false
        else failing = hp < self.lastHealth or (w0 >= 3 and self:defenseValue() < need0 * 0.7) end
        -- the learned run is not holding this time: stop replaying and play automatically
        if failing then
            self:setStatus(("Wave %d — learned run is not holding (%s), switching to automatic"):format(w0,
                hp < self.lastHealth and "enemies reached the base" or "defense too low"))
            self.plan = nil
            self.replayAborted = true
        else
            self.lastHealth = hp
            if w0 > self.lastWaveSeen then self.lastWaveSeen = w0 end
            if self:replayStep() then return end
            if not self.plan and idleStrat then self.stratIdle = true return end
            if self.plan then return end   -- waiting for the next recorded wave: save money for it
        end
    end
    local w, money = wave(), cash()
    -- adapt to leaks: base lost health -> more defense
    local hp = GameState and GameState.Health or self.lastHealth
    if hp < self.lastHealth then
        self.mult = self.mult * 1.25
        self.leakClock = os.clock()
        self.firstLeakWave = self.firstLeakWave or wave()
    end
    self.lastHealth = hp
    if w > self.lastWaveSeen then
        self.lastWaveSeen = w
        self.mult = math.max(0.5, self.mult * 0.98)
    end

    local need = (150 + 18 * w * w) * self.mult
    local def = self:defenseValue()
    local acts = self:actions()
    if #acts == 0 then self:setStatus(("Wave %d — everything bought"):format(w)) return end

    local now = os.clock()
    local filtered = {}
    for _, a in ipairs(acts) do
        if not (self.blocked and self.blocked[a.label] and self.blocked[a.label] > now) then filtered[#filtered + 1] = a end
    end
    acts = #filtered > 0 and filtered or acts
    -- opening: spread out several damage towers first so the early waves are safe
    local dmgTowers = 0
    for _, t in ipairs(self.towers) do
        if t.model and t.model.Parent and t.role ~= "Farm" and t.role ~= "Support" then dmgTowers = dmgTowers + 1 end
    end
    if dmgTowers < self.opening then
        local places, affordable = {}, {}
        for _, a in ipairs(acts) do
            if a.kind == "def" and not a.support and a.label:find("^place") then
                places[#places + 1] = a
                if a.cost <= money then affordable[#affordable + 1] = a end
            end
        end
        if #places > 0 then
            local pool = #affordable > 0 and affordable or places
            local pickOpen
            for _, a in ipairs(pool) do
                if not pickOpen
                    or (#affordable > 0 and (a.ratio or 0) > (pickOpen.ratio or 0))
                    or (#affordable == 0 and a.cost < pickOpen.cost) then pickOpen = a end
            end
            if money >= pickOpen.cost then
                local ok = pickOpen.run()
                self:setStatus(("Wave %d — opening %d/%d: %s %s"):format(w, dmgTowers + (ok and 1 or 0), self.opening, pickOpen.label, ok and "✓" or ("failed: " .. tostring(self.lastError))))
            else
                self:setStatus(("Wave %d — opening %d/%d: saving for %s ($%d / $%d)"):format(w, dmgTowers, self.opening, pickOpen.label, money, pickOpen.cost))
            end
            return
        end
    end

    local hasEco = false
    for _, a in ipairs(acts) do if a.kind == "eco" then hasEco = true break end end
    local wantKind = (def < need or not hasEco) and "def" or "eco"
    local pick
    for _, a in ipairs(acts) do
        if a.kind == wantKind and (not pick or (a.ratio or 0) > (pick.ratio or 0)) then pick = a end
    end
    pick = pick or acts[1]
    -- no damage tower yet: buy the cheapest damage tower first so wave 1 is covered
    if def == 0 then
        for _, a in ipairs(acts) do
            if a.kind == "def" and not a.support and a.label:find("^place") and (pick.kind ~= "def" or pick.support or a.cost < pick.cost) then pick = a end
        end
    end
    -- a type that is not on the map yet and costs at most what we earn in about a wave: get it now
    for _, a in ipairs(acts) do
        if a.firstCopy and a.kind == wantKind and a.cost <= math.max(money, pick.cost) and (a.ratio or 0) >= (pick.ratio or 0) * 0.5 then pick = a break end
    end
    -- income per second from the last ~30 s (only increases count, spending is ignored)
    self.cashHist = self.cashHist or {}
    local nowT = os.clock()
    local hist = self.cashHist
    hist[#hist + 1] = { nowT, money }
    while #hist > 2 and nowT - hist[1][1] > 30 do table.remove(hist, 1) end
    local gained = 0
    for i = 2, #hist do
        local d = hist[i][2] - hist[i - 1][2]
        if d > 0 then gained = gained + d end
    end
    local span = #hist > 1 and (hist[#hist][1] - hist[1][1]) or 0
    local income = span > 5 and gained / span or 0

    -- can't afford the best buy yet: decide between saving for it and buying something affordable now
    if money < pick.cost then
        local eta = income > 0 and (pick.cost - money) / income or math.huge
        local recentLeak = self.leakClock and (nowT - self.leakClock) < 45
        local underDefended = def < need
        -- a long wait only matters while defense is not comfortably ahead; otherwise keep saving for the better tower
        if underDefended or recentLeak or (eta > 40 and def < need * 1.5) then
            local alt
            for _, a in ipairs(acts) do
                if a.kind == "def" and a.cost <= money and (not alt or (a.ratio or 0) > (alt.ratio or 0)) then alt = a end
            end
            if alt then
                local ok = alt.run()
                self:setStatus(("Wave %d — %s %s while saving for %s ($%d / $%d, ~%ds)%s"):format(w, alt.label, ok and "✓" or "failed",
                    pick.label, money, pick.cost, eta == math.huge and 0 or math.floor(eta),
                    recentLeak and " · enemies reached the base" or (underDefended and " · defense low" or "")))
                return
            end
        end
    end

    if money >= pick.cost then
        local ok = pick.run()
        self:setStatus(("Wave %d — %s %s (defense %d / %d)"):format(w, pick.label, ok and "✓" or ("failed: " .. tostring(self.lastError)), def, need))
        if not ok then self.failStreak = (self.failStreak or 0) + 1 else self.failStreak = 0 end
        -- the same purchase keeps failing: block it for a while so the money goes elsewhere
        if (self.failStreak or 0) >= 3 then
            self.blocked = self.blocked or {}
            self.blocked[pick.label] = os.clock() + 60
            self.failStreak = 0
        end
    else
        self:setStatus(("Wave %d — saving for %s ($%d / $%d) · defense %d / %d"):format(w, pick.label, money, pick.cost, def, need))
    end
end

-- pick what to do this game: replay the best learned run, or explore with new settings
function Auto:choosePlan()
    self.map = GameState and GameState.MapName or "unknown"
    -- the difficulty that was really voted (the menu setting is only what we vote for)
    local real = GameState and (GameState.Difficulty or GameState.DifficultyDisplayName)
    if type(real) == "string" and real ~= "" then
        self.difficulty = real
        self.mult = (DIFFICULTY_FACTOR[real] or 1) * (self.multAdj or 1)
    end
    self.learn = Auto.loadLearn(self.map, self.difficulty, self.loadout)
    local set = {}
    for _, n in ipairs(self.loadout) do set[n] = true end
    local best = Auto.bestRun(self.learn, set, self.goal)
    self.plan, self.planIndex, self.planMap, self.keepReversed = nil, 1, {}, nil
    self.replayAborted = nil
    self.actionsLog, self.placedCount = {}, 0
    local explore = self.learnMode == "Explore" or (self.learnMode ~= "Best only" and math.random() < 0.2)
    self.stratIdle = nil
    if self.strat and self.stratActions then
        local acts = {}
        for i, a in ipairs(self.stratActions) do acts[i] = table.clone(a) end
        -- the same setup every game on this map: the positions of the best earlier run of this strategy
        local layout = Auto.loadLayout(self.strat.key, self.map)
        if layout and layout.spots then
            for _, a in ipairs(acts) do
                local sp = a.kind == "place" and layout.spots[tostring(a.idx)]
                if sp and sp.name == a.name and not a.x then a.x, a.y, a.z = sp.x, sp.y, sp.z end   -- the doc's own positions win
            end
        end
        self.plan = { actions = acts, strat = true, layout = layout and layout.waves }
        self.params = { opening = self.opening, mult = 1 }
        self:setStatus(("Strategy: %s (%d steps)"):format(self.strat.title, #acts))
    elseif best and not explore then
        self.plan = best
        self.params = best.params or { opening = self.opening, mult = 1 }
        self:setStatus(("Learned: replaying best run on %s with %s (%d runs stored)"):format(self.map, self.learn.loadout, #self.learn.runs))
    else
        -- exploration: vary the opening size and the defense margin
        local openings = { 3, 4, 5, 6 }
        local margins = { 0.7, 0.85, 1.0, 1.25 }
        if self.preset and self.learnMode == "Best only" then
            self.params = {opening=self.opening, mult=1}
        elseif best and best.params then
            self.params = { opening = math.clamp((best.params.opening or 4) + math.random(-1, 1), 2, 8),
                mult = math.clamp((best.params.mult or 1) * (0.85 + math.random() * 0.3), 0.5, 2) }
        else
            self.params = { opening = openings[math.random(#openings)], mult = margins[math.random(#margins)] }
        end
        self.opening = self.params.opening
        self.mult = self.mult * self.params.mult
        self:setStatus(("Learning on %s with %s: opening %d, defense x%.2f (%d runs stored)"):format(self.map, self.learn.loadout, self.params.opening, self.params.mult, #self.learn.runs))
    end
    self.coinsStart, self.gemsStart = balance("Coins"), balance("Gems")
    self.startClock = os.clock()
end

-- saved strategy layouts: strategy + map -> the positions its towers stood on (by step)
local function layoutFile(key, map)
    return LEARN_DIR .. "/strat_" .. tostring(key):gsub("[^%w]", "") .. "_" .. tostring(map):gsub("[^%w]", "") .. ".json"
end
function Auto.loadLayout(key, map)
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(layoutFile(key, map))) end)
    return ok and type(data) == "table" and data or nil
end
function Auto:saveLayout()
    if not (self.strat and self.planMap and self.map) then return end
    local old = Auto.loadLayout(self.strat.key, self.map)
    local waves = self.lastWaveSeen or 0
    if old and (old.waves or 0) > waves then return end      -- keep the layout that went further
    local spots, n = {}, 0
    for idx, t in pairs(self.planMap) do
        if t.pos then spots[tostring(idx)] = { name = t.name, x = t.pos.X, y = t.pos.Y, z = t.pos.Z } n += 1 end
    end
    if n == 0 then return end
    pcall(function()
        if not isfolder(LEARN_DIR) then makefolder(LEARN_DIR) end
        writefile(layoutFile(self.strat.key, self.map), HttpService:JSONEncode({ waves = waves, date = os.date("%Y-%m-%d %H:%M"), spots = spots }))
    end)
end

function Auto:finishRun(reason)
    if self.strat and not self.finished then pcall(function() self:saveLayout() end) end
    if not self.learn or self.finished then return end
    self.finished = true
    local total = GameState and tonumber(GameState.TotalWaves) or 0
    local hp = reason == "base destroyed" and 0 or self.lastHealth or 0
    local win = hp > 0 and total > 0 and self.lastWaveSeen >= total
    local minutes = (os.clock() - (self.startClock or os.clock())) / 60
    local run = {
        date = os.date("%Y-%m-%d %H:%M"), win = win, hp = hp, waves = self.lastWaveSeen, totalWaves = total,
        minutes = math.floor(minutes * 10) / 10, params = self.params, replayed = self.plan ~= nil or nil,
        replayAborted = self.replayAborted or nil,
        loadout = self.loadout, actions = self.actionsLog, coinsStart = self.coinsStart,
    }
    run.difficulty = self.difficulty
    if self.seenHidden and (not self.learn.firstHidden or self.seenHidden < self.learn.firstHidden) then self.learn.firstHidden = self.seenHidden end
    if self.firstLeakWave and not self:hasDetection("flying") then
        self.learn.leakWaves = self.learn.leakWaves or {}
        table.insert(self.learn.leakWaves, self.firstLeakWave)
    end
    table.insert(self.learn.runs, run)
    -- Capture this round before a rematch can replace self.learn and self.map.
    local learn, map, difficulty = self.learn, self.map, self.difficulty
    local goal, gemsStart = self.goal, self.gemsStart
    run.seconds = math.max(1, math.floor(minutes*60+0.5))
    self.lastRun = run
    self:setStatus(("%s on %s · wave %d"):format(win and "Victory" or "Defeat", map, self.lastWaveSeen))
    -- Wait for the reward, but finish before the after-match action can teleport us.
    self.settling = true
    task.spawn(function()
        for _=1,24 do
            task.wait(0.25)
            if not self.running then self.settling = false return end
            run.coins = Plans.delta(balance("Coins"), run.coinsStart)
            run.gems = Plans.delta(balance("Gems"), gemsStart)
            if (goal == "Gems" and (run.gems or 0)>0) or (goal ~= "Gems" and (run.coins or 0)>0) then break end
        end
        run.coinsPerMin = math.floor((run.coins or 0)*60/run.seconds)
        table.sort(learn.runs, function(a,b) return runScore(a,goal) > runScore(b,goal) end)
        while #learn.runs > 8 do table.remove(learn.runs) end
        saveLearn(learn)
        self.settling = false
        if self.onResult then pcall(self.onResult, run, map, difficulty) end
    end)
end

function Auto:start()
    if self.running then return end
    self.running = true
    task.spawn(function()
        while self.running do
            -- wait for a map
            while self.running and not (workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Paths") and GameState and GameState.MapName) do
                self:setStatus("Auto: waiting for the map...")
                task.wait(1)
            end
            if not self.running then return end
            if self.goal == "Event" and not Plans.eventMap(GameState.MapName) then
                self:setStatus("Waiting for Krampus Frosthold")
                task.wait(2)
                continue
            end
            self.finished = false
            self.mult = DIFFICULTY_FACTOR[self.difficulty] or 1
            if not self:prepare() then self:setStatus("Auto: no towers or no path found") task.wait(3)
            else
                self:choosePlan()
                local map = GameState.MapName
                while self.running do
                    local w = wave()
                    local reason
                    if isGameOver() then reason = "game over"
                    elseif GameState.MapName ~= map then reason = "map changed"
                    elseif self.lastWaveSeen >= 2 and w < self.lastWaveSeen - 1 then reason = "restarted" end
                    if GameState.Health and GameState.Health <= 0 then reason = "base destroyed" end
                    if reason then self:finishRun(reason) break end
                    local ok, err = pcall(function() self:step() end)
                    if not ok then self:setStatus("Auto error: " .. tostring(err)) end
                    task.wait(0.4)
                end
                -- wait until the next game really starts (wave back at the beginning)
                while self.running and (self.settling or ((isGameOver() or wave() > 1) and GameState.MapName == map)) do task.wait(1) end
                task.wait(2)
            end
        end
    end)
end

function Auto:stop() self.running = false self:setStatus("Auto: stopped") end

return Auto
end
