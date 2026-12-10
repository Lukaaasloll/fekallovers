-- core.lua — farm loop (field roam + token collect + convert), built on our map + captured protocol
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local Map, Move, A, S, Cfg, Pat = req("map"), req("movement"), req("actions"), req("state"), req("config"), req("patterns")
local Core = { running = false, lastDispenser = 0, questStatus = "None", _activeAt = {} }
local function live() return Core.running and (not getgenv or getgenv().PollenixSID == SID) end
local Combat = req("combat")
Core.Combat = Combat           -- console / bridge diagnostics: Pollenix.Combat.busy, .hazards

-- background loops: an error restarts the loop after 3 s instead of silently killing the feature
local function loop(body)
    task.spawn(function()
        while (not getgenv or getgenv().PollenixSID == SID) do
            local ok, err = pcall(body)
            if ok then break end
            Core.lastError = os.date("%H:%M ") .. "loop: " .. tostring(err)
            warn("[Pollenix] " .. Core.lastError)
            task.wait(3)
        end
    end)
end
local Hive = req("hive")
local Tok = req("tokens")
local Ev = req("events")
local Robo = req("robobear")
local Hook do local ok, w = pcall(req, "webhook"); Hook = ok and w or nil end
local function hookEvent(flag, text)
    if Hook and Hook.event and Cfg.flags["whs_" .. flag] then pcall(Hook.event, text) end
end
req("amulet")  -- starts the Auto Star Amulet worker

-- ===== autofarm (ported from beecon's logic, rebuilt cleanly) =====
local MAXDIST = 120   -- collect collectibles within this range (beecon uses ~100)

-- field position+size LIVE from workspace.FlowerZones (fallback to our map coords)
local function fieldInfo(name)
    local fz = workspace:FindFirstChild("FlowerZones")
    local part = fz and fz:FindFirstChild(name)
    if part then return part.Position, part.Size end
    local f = Map.fields[name]
    if f then return f.pos, f.size end
end

local function isInField(pos, center, size, pad)
    pad = pad or 8
    return math.abs(pos.X - center.X) <= size.X / 2 + pad
       and math.abs(pos.Z - center.Z) <= size.Z / 2 + pad
end

local function randPoint(center, size)
    return Vector3.new(center.X - size.X / 2 + math.random() * size.X, center.Y, center.Z - size.Z / 2 + math.random() * size.Z)
end

-- beecon IsToken: Orientation.Z==0, Sparkles, Name "C", BasePart
local function isToken(o)
    return o ~= nil and o.Parent ~= nil and o:IsA("BasePart") and o.Name == "C"
        and o.Orientation.Z == 0 and o:FindFirstChild("Sparkles") ~= nil
end

local MAXDIST = 100   -- beecon collect range

local function moveTo(pt)
    local _, _, hum = S.char()
    if hum then hum:MoveTo(pt) end
end

-- beecon farm(): walk to a collectible until collected (within ~4 studs or it's gone)
local function farm(o, loose)
    moveTo(o.Position)
    local t0 = os.clock()
    while live() do
        if not (o and o.Parent and (loose or isToken(o))) then break end
        local p = S.position(); if not p then break end
        pcall(A.collect)
        if (o.Position - p).Magnitude <= 4 then break end
        if os.clock() - t0 > 6 then break end
        task.wait()
    end
end

-- automatic token logic: the Natro pattern picks up ordinary tokens by walking over them,
-- so mid-pattern we only detour for valuable tokens close by (Tok.worth); when the bag is full
-- (Farm In Field When Full) everything nearby is fair game
local DETOUR = 30

local function sortedTokens(list, p, all)
    local out = {}
    for _, o in ipairs(list) do
        local n = Tok.name(o)
        local d = (o.Position - p).Magnitude
        if not (n == "Honey" and Cfg.flags.ignorehoney) then
            local w = n and Tok.worth[n] or 0
            if o.Name ~= "C" then w = math.max(w, 50) end  -- duped token (already filtered)
            if all and d <= MAXDIST then
                out[#out + 1] = { o = o, w = w, d = d }
            elseif w > 0 and d <= DETOUR then
                out[#out + 1] = { o = o, w = w, d = d }
            end
        end
    end
    table.sort(out, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.d < b.d end)
    return out
end

-- Camera.DupedTokens: copies of Token Link / Smile tokens; "Allow All" takes every duped token
local function dupedTokens()
    if not Cfg.flags.duped then return {} end
    local cam = workspace.CurrentCamera
    local f = cam and cam:FindFirstChild("DupedTokens")
    if not f then return {} end
    local out = {}
    for _, o in ipairs(f:GetChildren()) do
        if o:IsA("BasePart") then
            local n = Tok.name(o)
            if Cfg.flags.allduped or n == "Token Link" or n == "Smile" then out[#out + 1] = o end
        end
    end
    return out
end

-- collect all nearby tokens in the field (beecon collectToken)
local function collectNearby(all)
    local col = workspace:FindFirstChild("Collectibles"); if not col then return end
    local p = S.position(); if not p then return end
    local list = {}
    for _, o in ipairs(col:GetChildren()) do if isToken(o) then list[#list + 1] = o end end
    for _, o in ipairs(dupedTokens()) do list[#list + 1] = o end
    for _, t in ipairs(sortedTokens(list, p, all)) do
        if not live() then return end
        if t.o.Parent then
            farm(t.o, t.o.Name ~= "C")
            if S.bagFull(Cfg.convertAt) then return "full" end
        end
    end
end

-- collect bubbles in range (beecon collectBubble: workspace.Particles children named "Bubble")
local function collectBubbles(center, size)
    if not Cfg.flags.farmbubbles then return end
    local par = workspace:FindFirstChild("Particles"); if not par then return end
    if not par:FindFirstChild("Bubble") then return end
    local p = S.position(); if not p then return end
    for _, o in ipairs(par:GetChildren()) do
        if not live() then return end
        if o:IsA("BasePart") and o.Name:find("Bubble") and (o.Position - p).Magnitude <= MAXDIST and S.alive()
            and (not center or isInField(o.Position, center, size, 0)) then
            farm(o, true)
        end
    end
end

-- nearest BasePart in a folder whose name contains a substring (for Auto Face)
local function nearestNamed(folderName, sub)
    local f = workspace:FindFirstChild(folderName); if not f then return end
    local p = S.position(); if not p then return end
    local best, bd
    for _, d in ipairs(f:GetDescendants()) do
        if d:IsA("BasePart") and d.Name:lower():find(sub, 1, true) then
            local dist = (d.Position - p).Magnitude
            if not bd or dist < bd then bd = dist; best = d.Position end
        end
    end
    return best
end

-- a field balloon / cloud hanging over the current field: farm right under it
local function overhead(center, size, kind)
    local root
    if kind == "balloons" then
        local b = workspace:FindFirstChild("Balloons"); root = b and b:FindFirstChild("FieldBalloons")
    else
        root = workspace:FindFirstChild("Clouds")
    end
    if not root then return end
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("BasePart") and math.abs(d.Position.X - center.X) <= size.X / 2
            and math.abs(d.Position.Z - center.Z) <= size.Z / 2 then
            return Vector3.new(d.Position.X, center.Y, d.Position.Z)
        end
    end
end

-- best Puffshroom within the Minimum/Maximum Level range, by Level Priority (Highest/Lowest)
local function bestPuff()
    local f = workspace:FindFirstChild("Puffshrooms"); if not f then return end
    local lo, hi = tonumber(Cfg.flags.puffMin) or 1, tonumber(Cfg.flags.puffMax) or 999
    local wantHigh = (Cfg.flags.puffLevelPrio or "Highest") == "Highest"
    local rarHigh = (Cfg.flags.puffRarityPrio or "Highest") == "Highest"
    local RANK = { common = 1, rare = 2, epic = 3, legendary = 4, mythic = 5 }
    local function rarity(m)   -- from the model's / its parts' names (e.g. "...Legendary...")
        for _, o in ipairs({ m, unpack(m:GetChildren()) }) do
            local n = tostring(o.Name):lower()
            for r, v in pairs(RANK) do if n:find(r, 1, true) then return v end end
        end
        return 0
    end
    local best, bestLv, bestR
    for _, m in ipairs(f:GetChildren()) do
        local part = (m:IsA("BasePart") and m) or m:FindFirstChildWhichIsA("BasePart", true)
        local lv = tonumber(tostring(m.Name):match("(%d+)"))
        if not lv then pcall(function() lv = tonumber(m:GetAttribute("Level")) end) end
        if part and (not lv or (lv >= lo and lv <= hi)) then
            local score, r = lv or 0, rarity(m)
            local better = not best
                or (score ~= bestLv and ((wantHigh and score > bestLv) or (not wantHigh and score < bestLv)))
                or (score == bestLv and r ~= bestR and ((rarHigh and r > bestR) or (not rarHigh and r < bestR)))
            if better then best, bestLv, bestR = part.Position, score, r end
        end
    end
    return best
end

-- nearest active object (Sprouts / Puffshrooms) to center the pattern on when enabled
local function nearestActive(folderName)
    local f = workspace:FindFirstChild(folderName); if not f then return end
    local best, bd
    for _, m in ipairs(f:GetChildren()) do
        local part = (m:IsA("BasePart") and m) or m:FindFirstChildWhichIsA("BasePart")
        if part then
            local d = part.Position
            if not bd or d.Magnitude < bd then bd = d.Magnitude; best = d end
        end
    end
    return best
end

-- ===== farm paths = Natro patterns (patterns.lua), per-field presets or manual override =====
local V = Vector3.new

-- resolve the pattern config for a field: manual pattern (Auto Farm tab) overrides the preset
local function fieldCfg(name)
    local base = Pat.presets[name]
    if Cfg.pattern and Cfg.pattern ~= "Auto" then
        return {
            pattern = Cfg.pattern,
            size    = Cfg.patternSize or (base and base.size) or "M",
            reps    = (Cfg.pattern == "Pineshift Redux") and 1 or (base and base.reps) or 4,   -- one loop is the whole field
            iLR     = base and base.iLR, iFB = base and base.iFB,
            sprLoc  = (base and base.sprLoc) or "Center",
            sprDist = (base and base.sprDist) or 0,
        }
    end
    return base or { pattern = "Snake", size = "M", reps = 4, sprLoc = "Center", sprDist = 0 }
end

-- nectar -> fields that produce it (for planter routing)
-- which nectar each field's planters give (BSS wiki / Natro Planters+; one nectar per field - the old
-- table listed several per field)
local NECTAR_FIELDS = {
    Comforting   = { "Dandelion Field", "Bamboo Field", "Pine Tree Forest" },
    Motivating   = { "Mushroom Field", "Spider Field", "Stump Field", "Rose Field" },
    Satisfying   = { "Sunflower Field", "Pineapple Patch", "Pumpkin Patch" },
    Refreshing   = { "Blue Flower Field", "Strawberry Field", "Coconut Field" },
    Invigorating = { "Clover Field", "Cactus Field", "Mountain Top Field", "Pepper Patch" },
}
Core.NECTAR_FIELDS = NECTAR_FIELDS
-- active field boosts: each field has a "<field> Boost" buff with its own icon; an active boost shows
-- as a buff tile (top left) with "xN" stacks. Returns { [field] = stacks } (verified icon ids from the
-- game's Buffs module; the tiles are what's really active, the stat cache keeps expired stacks)
local function fval(f, name)
    local v = f:FindFirstChild(name)
    if v and v:IsA("ValueBase") then return v.Value end
    return f:GetAttribute(name)
end
local boostIcons
function Core.fieldBoosts()
    if not boostIcons then
        boostIcons = {}
        pcall(function()
            local B = require(game:GetService("ReplicatedStorage").Buffs)
            local st = require(game:GetService("ReplicatedStorage").ClientStatCache):Get()
            for _, f in ipairs(workspace.FlowerZones:GetChildren()) do
                local planterless = fval(f, "Planterless") or fval(f, "PlaceType")
                if f:IsA("BasePart") and not planterless and not fval(f, "Challenge") then
                    local ok, t = pcall(B.Get, f.Name .. " Boost", st)
                    local id = ok and type(t) == "table" and tostring(t.Icon or ""):match("%d+$")
                    if id and not boostIcons[id] then boostIcons[id] = f.Name end
                end
            end
        end)
    end
    local out = {}
    local sg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
    for _, tg in ipairs(sg and sg:GetChildren() or {}) do
        if tg.Name == "TileGrid" then
            for _, t in ipairs(tg:GetChildren()) do
                local icon = t:FindFirstChild("Icon", true)
                local field = icon and boostIcons[tostring(icon.Image):match("%d+$") or ""]
                if field then
                    local n = 1
                    for _, d in ipairs(t:GetDescendants()) do
                        if d:IsA("TextLabel") then n = tonumber((d.Text or ""):match("^x(%d+)")) or n end
                    end
                    out[field] = math.max(out[field] or 0, n)
                end
            end
        end
    end
    return out
end
-- the boosted field to farm (most stacks), or nil
-- hive colour from the bees in your hive (stats.Honeycomb cell Types): whichever colour has the most
-- bees, colourless bees count as white. "Hive Colour" in Settings overrides it. (Guessing it from the
-- lifetime pollen totals said "white" for a 36-blue-bee hive - verified)
local BLUE_BEES = { Blue=1, Bumble=1, Cool=1, Frosty=1, Bubble=1, Diamond=1, Ninja=1, Buoyant=1, Tadpole=1,
    Bucko=1, Vicious=1, Cobalt=1 }
local RED_BEES = { Red=1, Rad=1, Rage=1, Fire=1, Demon=1, Riley=1, Crimson=1, Spicy=1, Precise=1, Shy=1,
    Festive=1, Rascal=1 }
function Core.hiveColor()
    local set = Cfg.flags.hiveColorSet
    if set and set ~= "Auto" then return tostring(set):lower() end
    local r, b, w = 0, 0, 0
    pcall(function()
        local st = require(game:GetService("ReplicatedStorage").ClientStatCache):Get()
        for _, col in pairs(st.Honeycomb or {}) do
            if type(col) == "table" then
                for _, cell in pairs(col) do
                    local t = type(cell) == "table" and cell.Type
                    if t then
                        if BLUE_BEES[t] then b = b + 1 elseif RED_BEES[t] then r = r + 1 else w = w + 1 end
                    end
                end
            end
        end
    end)
    if r + b + w == 0 then return tostring(Cfg.hiveColor or "blue"):lower() end
    if b >= r and b >= w then return "blue" elseif r >= w then return "red" end
    return "white"
end

-- a field's main colour from the game's own flower mix (FlowerZones attributes Red / Blue / White)
local function fieldColor(name)
    local f = workspace:FindFirstChild("FlowerZones") and workspace.FlowerZones:FindFirstChild(name)
    if not f then return nil end
    local best, bv = nil, -1
    for _, c in ipairs({ "Red", "Blue", "White" }) do
        local v = tonumber(fval(f, c)) or 0
        if v > bv then best, bv = c, v end
    end
    return best and best:lower()
end
function Core.boostedField()
    if not Cfg.flags.boostedfields then return nil end
    -- "Only My Hive Colour" (default on): a red boost doesn't beat your own field for a blue hive
    local hive
    if Cfg.flags.boostAnyColor ~= true then
        hive = Core.hiveColor()
    end
    local best, bn
    for field, n in pairs(Core.fieldBoosts()) do
        if (not hive or fieldColor(field) == hive) and (not bn or n > bn) then best, bn = field, n end
    end
    return best
end

-- current nectar level 0..100: the buff tile (top left) of that nectar, its Bar height = time left
-- out of 24 h (verified: Comforting tile bar 0.94 while active, no tile = 0 %)
local NECTAR_ICON = { Comforting = "8137322789", Motivating = "8137317537", Satisfying = "8137320184",
    Refreshing = "8137318809", Invigorating = "8137321630" }
function Core.nectarLevels()
    local out = { Comforting = 0, Motivating = 0, Satisfying = 0, Refreshing = 0, Invigorating = 0 }
    local sg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
    for _, tg in ipairs(sg and sg:GetChildren() or {}) do
        if tg.Name == "TileGrid" then
            for _, t in ipairs(tg:GetChildren()) do
                local icon = t:FindFirstChild("Icon", true)
                local id = icon and tostring(icon.Image):match("%d+$")
                for n, nid in pairs(NECTAR_ICON) do
                    if id == nid then
                        local bar = t:FindFirstChild("Bar", true)
                        out[n] = bar and math.floor(bar.Size.Y.Scale * 100 + 0.5) or 100
                    end
                end
            end
        end
    end
    return out
end
local function nectarWanted(field)
    local any = false
    for n in pairs(NECTAR_FIELDS) do if Cfg.flags["nectar_" .. n] then any = true end end
    if not any then return true end   -- no nectar picked: plant wherever we farm
    for n, fields in pairs(NECTAR_FIELDS) do
        if Cfg.flags["nectar_" .. n] then
            for _, fn in ipairs(fields) do if fn == field then return true end end
        end
    end
    return false
end

-- walk to a path point while auto-digging (collects tokens we pass)
-- Robo Bear Challenge: dodge the robot enemies (Mechsquitos, ...) while farming the round —
-- step away + sideways from the closest one in reach, staying inside the field
local function threatNear(p)
    local best, bd
    for _, folderName in ipairs({ "FEMonsters", "Monsters" }) do   -- Robo enemies live in FEMonsters
    local mons = workspace:FindFirstChild(folderName)
    for _, m in ipairs(mons and mons:GetChildren() or {}) do
        local part = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
        if part then
            local r = 14
            pcall(function() r = m.Config.AttackRadius.Value + 8 end)
            local d = (V(part.Position.X, 0, part.Position.Z) - V(p.X, 0, p.Z)).Magnitude
            if d < r and (not bd or d < bd) then best, bd = part, d end
        end
    end
    end
    return best
end
local function dodge(p, mon)
    Core.mobDodges = (Core.mobDodges or 0) + 1
    local away = V(p.X - mon.Position.X, 0, p.Z - mon.Position.Z)
    if away.Magnitude < 0.1 then away = V(1, 0, 0) end
    local side = V(-away.Z, 0, away.X).Unit * ((math.random() < 0.5) and -1 or 1)
    local tgt = p + (away.Unit * 0.8 + side * 0.6).Unit * 16
    local box = Core._fieldBox
    if box then
        local c, sz = box[1], box[2]
        tgt = V(math.clamp(tgt.X, c.X - sz.X / 2 + 4, c.X + sz.X / 2 - 4), p.Y, math.clamp(tgt.Z, c.Z - sz.Z / 2 + 4, c.Z + sz.Z / 2 - 4))
    end
    moveTo(tgt)
    local t0 = os.clock()
    while live() and os.clock() - t0 < 1.2 do
        local q = S.position(); if not q then break end
        if (V(tgt.X, 0, tgt.Z) - V(q.X, 0, q.Z)).Magnitude <= 3 then break end
        if Cfg.flags.autodig then pcall(A.collect) end
        task.wait(0.08)
    end
end
-- Robo rounds: projectile dodge. Track moving parts (enemy shots/lasers/divers) by position
-- delta; if one is closing in fast and its path passes near us within ~1.2 s, side-step
-- perpendicular to its flight. Bee abilities, tokens and our own stuff are ignored.
local PROJ_SKIP = { Orb = true, Star = true, PetalShuriken = true, Bloom = true, Ripple = true,
    ["Smoke Puff"] = true, Gem = true, MeshPart = true, Spotlight = true }
local projLast, projDodge = {}, nil
local aimState = {}
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Core.roboRound then
            local me = S.position()
            local char = game:GetService("Players").LocalPlayer.Character
            local now = os.clock()
            local seen = {}
            local function check(p)
                if not (p:IsA("BasePart")) or PROJ_SKIP[p.Name] or (char and p:IsDescendantOf(char)) then return end
                seen[p] = true
                local last = projLast[p]
                projLast[p] = { p.Position, now }
                if not (last and me) then return end
                local dt = now - last[2]; if dt <= 0 then return end
                local vel = (p.Position - last[1]) / dt
                local spd = vel.Magnitude
                if spd < 15 or spd > 400 then return end
                local rel = me - p.Position
                local dist = rel.Magnitude
                if dist > 45 or dist < 5 then return end
                -- closest approach of its straight path to us
                local tc = rel:Dot(vel) / (spd * spd)
                if tc < 0 or tc > 1.2 then return end
                local miss = (p.Position + vel * tc - me).Magnitude
                if miss < math.max(7, p.Size.Magnitude / 2 + 4) then
                    projDodge = { vel = vel, untilT = now + 0.6 }
                end
            end
            local fe = workspace:FindFirstChild("FEMonsters")
            for _, m in ipairs(fe and fe:GetChildren() or {}) do
                for _, d in ipairs(m:GetChildren()) do check(d) end
                -- Mechsquitos stop, aim at where you stand (AimingPeriod ~2.9 s) and then fire an
                -- exploding shot (damage + Mechsquito Toxin = less pollen & speed, stacks x10).
                -- They aim at your CURRENT spot, so side-step just before the shot leaves.
                local r = m:FindFirstChild("HumanoidRootPart")
                if r and me and tostring(m.Name):find("Mechsquito") then
                    local a = aimState[m]
                    if not a then a = { pos = r.Position, still = now, fired = false }; aimState[m] = a end
                    if (r.Position - a.pos).Magnitude > 0.6 then
                        a.pos, a.still, a.fired = r.Position, now, false
                    else
                        local aimT = 2.9
                        pcall(function() aimT = m.Config.AimingPeriod.Value end)
                        local d = (me - r.Position).Magnitude
                        if not a.fired and d < 70 and now - a.still >= math.max(0.5, aimT - 0.45) then
                            a.fired = true
                            projDodge = { vel = me - r.Position, untilT = now + 0.8 }
                            Core.aimDodges = (Core.aimDodges or 0) + 1
                        end
                    end
                end
            end
            for m in pairs(aimState) do if not m.Parent then aimState[m] = nil end end
            for _, d in ipairs(workspace:GetChildren()) do
                if d:IsA("BasePart") then check(d)
                elseif d:IsA("Model") and not d:FindFirstChildOfClass("Humanoid") and d.Name ~= "Collectibles" then
                    local pp = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart"); if pp then check(pp) end
                end
            end
            local pf = workspace:FindFirstChild("Particles")
            for _, d in ipairs(pf and pf:GetChildren() or {}) do check(d) end
            for p in pairs(projLast) do if not seen[p] then projLast[p] = nil end end
            task.wait(0.05)
        else
            if next(projLast) then projLast = {} end
            task.wait(0.5)
        end
    end
end)
local function dodgeProjectile(p)
    local v = projDodge and projDodge.vel; projDodge = nil
    if not v then return end
    Core.projDodges = (Core.projDodges or 0) + 1
    local flat = V(v.X, 0, v.Z); if flat.Magnitude < 0.1 then flat = V(1, 0, 0) end
    local side = V(-flat.Z, 0, flat.X).Unit
    local box = Core._fieldBox
    local a, b = p + side * 14, p - side * 14
    local function inside(t) if not box then return true end
        return math.abs(t.X - box[1].X) < box[2].X / 2 - 4 and math.abs(t.Z - box[1].Z) < box[2].Z / 2 - 4 end
    local tgt = inside(a) and a or b
    moveTo(tgt)
    local t0 = os.clock()
    while live() and os.clock() - t0 < 0.7 do
        local q = S.position(); if not q or (V(tgt.X, 0, tgt.Z) - V(q.X, 0, q.Z)).Magnitude <= 3 then break end
        task.wait(0.05)
    end
end
local function walkStep(pt)
    moveTo(pt)
    local t0 = os.clock()
    local lastThreat = 0
    while live() do
        local p = S.position(); if not p then break end
        if Core.roboRound and projDodge and os.clock() < projDodge.untilT then
            dodgeProjectile(p); moveTo(pt); t0 = os.clock()
        end
        if Core.roboRound and os.clock() - lastThreat > 0.15 then
            lastThreat = os.clock()
            local mon = threatNear(p)
            if mon then dodge(p, mon); moveTo(pt); t0 = os.clock() end
        end
        if Cfg.flags.autodig then pcall(A.collect) end
        if Core.paused or Combat.busy then break end
        if (V(pt.X, 0, pt.Z) - V(p.X, 0, p.Z)).Magnitude <= 4 then break end
        if os.clock() - t0 > 8 then break end
        task.wait(0.08)
    end
end

-- convert: Hive (ToggleHoneyMaking, wait until empty) or Converter fallback
local function convert()
    local hrp = S.position(); if not hrp then return end
    -- Auto Honey Mask: wear the Honey Mask while converting, then put the default mask back
    if Cfg.flags.honeymask then pcall(A.equip, "Honey Mask", "Accessory") end
    -- Honey Wreath (Beesmas toy): use it as conversion starts, if the toy exists this season
    if Cfg.flags.honeywreath then
        local toys = workspace:FindFirstChild("Toys")
        if toys and toys:FindFirstChild("Honey Wreath") then pcall(A.useToy, "Honey Wreath") end
    end
    local function restoreMask()
        local m = Cfg.flags.defaultMask
        if Cfg.flags.honeymask and m and m ~= "" and m ~= "None" then pcall(A.equip, m, "Accessory") end
    end
    if Cfg.convertMode == "Converter" then
        Move.tweenTo(Map.nearestConverter(hrp)); task.wait(2); return
    end
    local hive = S.hivePosition()
    if hive then
        Core.converting = true
        Move.tweenTo(hive); task.wait(0.4)
        if not S.isMakingHoney() then A.toggleHoney() end
        local t0, last, lastDrop = os.clock(), nil, os.clock()
        local savedBox = Core._fieldBox
        Core._fieldBox = nil
        local lastCheck = 0
        while live() and S.alive() do
            -- Robo round: enemies follow you to the hive - dodge, hop back on the pad, keep making honey
            if Core.roboRound then
                local tEnd = os.clock() + 1
                while os.clock() < tEnd and live() do
                    local p = S.position()
                    local threat = p and ((projDodge and os.clock() < projDodge.untilT and "proj") or threatNear(p))
                    if threat then
                        if threat == "proj" then dodgeProjectile(p) else dodge(p, threat) end
                        Move.tweenTo(hive); task.wait(0.2)
                        if not S.isMakingHoney() then pcall(A.toggleHoney) end
                    end
                    task.wait(0.12)
                end
            else
                task.wait(1)
            end
            local cur = select(1, S.pollen())
            if (not cur) or cur == 0 then break end
            if not last or cur < last then lastDrop = os.clock() end
            last = cur
            if os.clock() - lastDrop > 20 then  -- not converting (moved off the pad?) - re-toggle once
                if not S.isMakingHoney() then pcall(A.toggleHoney) end
                if os.clock() - lastDrop > 40 then break end
            end
            if os.clock() - t0 > 900 then break end
        end
        Core._fieldBox = savedBox
        Core.converting = false
    else
        Move.tweenTo(Map.nearestConverter(hrp)); task.wait(2)
    end
    restoreMask()
end

function Core.run()
    Core.running = true
    if Cfg.redeemOnStart then pcall(A.redeemAll) end
    local wasDead = false
    while live() do
      if Combat.busy or Core.paused then
        task.wait(0.5)  -- combat / Ant Challenge has the character right now
      elseif not S.alive() then
        wasDead = true
        task.wait(1)  -- dead: wait for respawn, then resume automatically (never stops)
      else
        if wasDead then
            wasDead = false
            task.wait(Cfg.respawnWait or 6)  -- let the player + bees respawn, then fly back to the field
        end
        -- Robo round > fight / mob field > quest field > boosted field (if on) > your field
        local function wantField() return (Core.roboRound and Core.questField) or Combat.fieldOverride or Core.questField or Core._boostField or Cfg.field end
        local fld = wantField()
        local center, size = fieldInfo(fld)
        if not center then
            warn("[Pollenix] unknown field: " .. tostring(fld)); task.wait(2)
        else
            local cfg = fieldCfg(fld)
            local p = S.position()
            if p and isInField(p, center, size, 10) then
                -- center the pattern on an active Sprout/Puffshroom if that farm is enabled
                local base = center
                local follow = Ev.followBase(center, size)
                if follow then base = follow
                elseif Cfg.flags.sprouts then base = nearestActive("Sprouts") or base
                elseif Cfg.flags.puffshrooms then base = bestPuff() or base
                elseif Cfg.flags.underballoons then base = overhead(center, size, "balloons") or base
                elseif Cfg.flags.underclouds then base = overhead(center, size, "clouds") or base end
                -- plant a planter here if this field yields a wanted nectar (throttled)
                if Cfg.flags.autoplanters and not Core.roboRound and not Core.nectarMode() and nectarWanted(fld)
                    and os.clock() - (Core._lastPlant or -1e9) > 60 then
                    Core._lastPlant = os.clock()
                    pcall(function()
                        local mine = A.myPlanters()
                        if #mine >= 3 then return end
                        local here = false
                        for _, pl in ipairs(mine) do
                            if pl.pos and isInField(pl.pos, center, size, 0) then here = true end
                        end
                        if here then return end
                        -- the chosen planter if you have one that isn't already out, else any other
                        local st = Hive.stats and Hive.stats(60)
                        local eggs = (st and st.Eggs) or {}
                        local used = {}
                        for _, pl in ipairs(mine) do used[tostring(pl.type) .. " Planter"] = true end
                        local function ok(n) return n and not used[n] and (tonumber(eggs[A.planterKey(n)]) or 0) > 0 end
                        local pick = ok(Cfg.flags.planterType) and Cfg.flags.planterType
                        if not pick then for _, n in ipairs(A.PLANTERS) do if ok(n) then pick = n break end end end
                        if pick then
                            A.placePlanter(pick)
                            if Cfg.flags.glitter then task.wait(1); pcall(A.useActive, "Glitter") end
                        end
                    end)
                end
                -- in field: walk the Natro pattern (compact footprint), auto-digging as we go
                Core._fieldBox = { center, size }
                -- pattern exactly like the macro: original size and shape, started from the
                -- sprinkler spot (SprinklerLoc/SprinklerDist). If the run would leave the field it's
                -- only shifted back inside (never stretched), so it doesn't bounce along the edge.
                local pts = Pat.build(cfg)
                local start = Pat.sprinklerOffset and Pat.sprinklerOffset(cfg) or V(0, 0, 0)
                local minX, maxX, minZ, maxZ = 0, 0, 0, 0
                for _, o in ipairs(pts) do
                    minX, maxX = math.min(minX, o.X), math.max(maxX, o.X)
                    minZ, maxZ = math.min(minZ, o.Z), math.max(maxZ, o.Z)
                end
                local function fitAxis(s0, lo, hi, half)
                    local m = half - 6
                    if hi - lo > 2 * m then return -(lo + hi) / 2 end   -- bigger than the field: center it
                    local a, b = s0 + lo, s0 + hi
                    if a < -m then return s0 + (-m - a) end
                    if b > m then return s0 - (b - m) end
                    return s0
                end
                local sx = fitAxis(start.X, minX, maxX, size.X / 2)
                local sz = fitAxis(start.Z, minZ, maxZ, size.Z / 2)
                for i, o in ipairs(pts) do pts[i] = V(o.X + sx, 0, o.Z + sz) end
                table.insert(pts, 1, V(sx, 0, sz))  -- begin at the start spot, like the macro
                for _, off in ipairs(pts) do
                    if not live() then break end
                    -- the target field changed (next quest task / Robo round): go there now,
                    -- don't finish the whole pattern in the old field first
                    if wantField() ~= fld then break end
                    -- something else took the character (Memory Match, a boss fight, sticker / rare
                    -- pickup): stop walking right away (before, the pattern kept walking and even flew
                    -- off to convert in the middle of a Memory Match - verified)
                    if Core.paused or Combat.busy then break end
                    -- keep every pattern point inside the field (sprinkler-offset presets and
                    -- bigger sizes could push the path past the edge)
                    local pt = base + off
                    local mx, mz = size.X / 2 - 6, size.Z / 2 - 6
                    pt = V(math.clamp(pt.X, center.X - mx, center.X + mx), pt.Y, math.clamp(pt.Z, center.Z - mz, center.Z + mz))
                    walkStep(pt)
                    -- no token chasing mid-pattern: the pattern itself picks tokens up
                    collectBubbles(center, size) -- bubbles inside this field only
                    Ev.step(center, size) -- coconuts / crosshairs / fuzzy bombs
                    if S.bagFull(Cfg.convertAt) then break end
                end
                -- during Stump Snail: only leave to convert if "Convert Honey (When killing Snail)" is on
                local snailHold = Combat.snail and not Cfg.flags.convertsnail
                if Cfg.autoConvert and not snailHold and not Core.paused and not Combat.busy and S.bagFull(Cfg.convertAt) then
                    -- Farm In Field When Full: keep grabbing tokens a few more seconds
                    local extra = tonumber(Cfg.flags.farmWhenFull) or 0
                    local tf = os.clock()
                    while live() and os.clock() - tf < extra do
                        collectNearby(true); collectBubbles(); task.wait(0.3)
                    end
                    convert()
                end
            else
                -- not in field: fly cleanly to the center, then drop a sprinkler at its spot
                Move.tweenTo(center)
                -- sprinklers stay on a field until you place them somewhere else: drop them once per
                -- field (again only after 30 min, e.g. after a rejoin), not every time you come back
                if Cfg.useSprinkler and (Core._sprField ~= fld or os.clock() - (Core._sprAt or -1e9) > 1800) then
                    local off = Pat.sprinklerOffset(cfg)
                    if off.Magnitude > 1 then Move.tweenTo(center + off) end
                    pcall(A.placeSprinkler)
                    Core._sprField, Core._sprAt = fld, os.clock()
                end
            end
            -- extra actives from config (the sprinkler is handled above): at most once a minute each.
            -- Before: every 0.2 s farm tick fired "Sprinkler Builder" again = the sprinkler spam.
            for _, a in ipairs(Cfg.actives or {}) do
                if a ~= "Sprinkler Builder" and os.clock() - (Core._activeAt[a] or -1e9) > 60 then
                    Core._activeAt[a] = os.clock(); pcall(A.useActive, a)
                end
            end
        end
      end
      task.wait(0.2)
    end
end

-- the farm loop survives its own errors: log it (status line shows Core.lastError), wait, run again
local function noteError(where, err)
    Core.lastError = os.date("%H:%M ") .. where .. ": " .. tostring(err)
    warn("[Pollenix] " .. Core.lastError)
end
function Core.start()
    if live() then return end
    task.spawn(function()
        while true do
            local ok, err = pcall(Core.run)
            if ok or not Core.running or (getgenv and getgenv().PollenixSID ~= SID) then break end
            noteError("farm", err)
            pcall(function() local _, root = S.char(); local bv = root and root:FindFirstChild("KSMove"); if bv then bv:Destroy() end end)
            task.wait(2)
            if not Core.running then break end
        end
    end)
end
function Core.stop() Core.running = false end
function Core.toggle(on) Core.farmOn = on; if on then Core.start() else Core.stop() end end
-- Robo Bear rounds are played by the farm loop even with Auto Farm OFF: start it for the
-- round, stop it again afterwards (unless you have Auto Farm on yourself)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Core.roboRound and not live() then
            Core._roboStarted = true; Core.start()
        elseif not Core.roboRound and Core._roboStarted then
            Core._roboStarted = false
            if not Core.farmOn then Core.stop() end
        end
        task.wait(1)
    end
end)

-- best fields for the player's hive color (from the map's per-field colors)
local COLOR = { Blue = "blue", Red = "red", White = "white" }
function Core.bestFields()
    local want = COLOR[Cfg.hiveColor] or "blue"
    local out = {}
    for name, f in pairs(Map.fields) do if f.color == want then out[#out + 1] = name end end
    table.sort(out)
    return out
end

local NPCS = { "Black Bear", "Brown Bear", "Mother Bear", "Panda Bear", "Science Bear", "Polar Bear",
    "Spirit Bear", "Bucko Bee", "Riley Bee", "Honey Bee", "Dapper Bear", "Gummy Bear", "Onett" }

-- ===== resilience (keep the farm alive through hours of AFK) =====

-- Anti-AFK: defeat the 20-minute idle kick
task.spawn(function()
    local ok, VU = pcall(function() return game:GetService("VirtualUser") end)
    if not ok or not VU then return end
    game:GetService("Players").LocalPlayer.Idled:Connect(function()
        pcall(function() VU:CaptureController(); VU:ClickButton2(Vector2.new()) end)
    end)
end)

-- Void / stuck watchdog: if we fall through the map (or get stuck), return to the hive
task.spawn(function()
    local lastPos, stuckT = nil, 0
    while (not getgenv or getgenv().PollenixSID == SID) do
        task.wait(2)
        if Core.running and S.alive() and not Combat.busy and not Core.converting and not Core.paused then
            local p = S.position()
            if p then
                if p.Y < -50 then
                    local hive = S.hivePosition()
                    if hive then pcall(function() Move.tweenTo(hive) end) end
                elseif lastPos and (p - lastPos).Magnitude < 1 then
                    stuckT = stuckT + 2
                    if stuckT >= 12 then  -- no movement for 12s while farming
                        local c = fieldInfo(Combat.fieldOverride or Core.questField or Cfg.field)
                        if c then pcall(function() Move.tweenTo(c) end) end
                        stuckT = 0
                    end
                else
                    stuckT = 0
                end
                lastPos = p
            end
        else
            stuckT = 0
        end
    end
end)

-- Performance: hide FX / save CPU (token Sparkles instances stay, just disabled — safe)
local function hidePart(p) pcall(function() p.LocalTransparencyModifier = 1 end) end
local function hideTree(root)
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then hidePart(d) end
    end
    if root:IsA("BasePart") then hidePart(root) end
end
local function fxOff(d)
    local f = Cfg.flags
    if (f.hidefx or f.savecpu) and (d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam")
        or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles")) then
        pcall(function() d.Enabled = false end)
    end
end
task.spawn(function()
    -- full workspace sweep only when the toggle turns on (100k+ objects), afterwards just new ones
    local swept, qualitySet = false, false
    workspace.DescendantAdded:Connect(function(d)
        if getgenv and getgenv().PollenixSID ~= SID then return end
        if swept and (Cfg.flags.hidefx or Cfg.flags.savecpu) then fxOff(d) end
    end)
    while (not getgenv or getgenv().PollenixSID == SID) do
        local f = Cfg.flags
        if (f.hidefx or f.savecpu) and not swept then
            for i, d in ipairs(workspace:GetDescendants()) do
                fxOff(d)
                if i % 5000 == 0 then task.wait() end
            end
            swept = true
        elseif not (f.hidefx or f.savecpu) then
            swept = false
        end
        if f.savecpu and not qualitySet then
            pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
            qualitySet = true
        end
        if f.hidefrogs then
            local fr = workspace:FindFirstChild("Frogs")
            if fr then hideTree(fr) end
        end
        if f.hidedeco then
            local deco = workspace:FindFirstChild("Decorations")
            if deco then hideTree(deco) end
        end
        task.wait(10)
    end
end)
-- Hide Tokens: tokens spawn constantly, so this runs every second (collection uses
-- positions, not visibility, so farming is unaffected)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.hidetokens then
            local c = workspace:FindFirstChild("Collectibles")
            if c then hideTree(c) end
        end
        task.wait(1)
    end
end)

-- Anonymous name: hide the character's name (blank, or a custom anonname).
-- "Hide name on Hive" also rewrites the two hive signs (client side only, only you see it):
--   Honeycombs.<hive>.Display.Gui.Frame.OwnerName and HivePlatforms.<platform>.Circle.SurfaceGui.TextLabel
local anonOrig, anonHooked = {}, {}
local function anonLabels()
    local me = game:GetService("Players").LocalPlayer
    local out = {}
    local hc = workspace:FindFirstChild("Honeycombs")
    for _, h in ipairs(hc and hc:GetChildren() or {}) do
        local o = h:FindFirstChild("Owner")
        if o and o.Value == me then
            local d = h:FindFirstChild("Display")
            local l = d and d:FindFirstChild("OwnerName", true)
            if l and l:IsA("TextLabel") then out[#out + 1] = l end
            local pv = h:FindFirstChild("Platform")
            local plat = pv and pv.Value
            local c = plat and plat:FindFirstChild("Circle")
            local t = c and c:FindFirstChildWhichIsA("SurfaceGui", true)
            t = t and t:FindFirstChildWhichIsA("TextLabel", true)
            if t then out[#out + 1] = t end
        end
    end
    -- fallback: any sign that still shows our name on a hive platform
    local hp = workspace:FindFirstChild("HivePlatforms")
    for _, d in ipairs(hp and hp:GetDescendants() or {}) do
        if d:IsA("TextLabel") and (d.Text == me.Name or d.Text == me.DisplayName) then out[#out + 1] = d end
    end
    return out
end
local function anonText()
    local nm = Cfg.flags.anonname
    return (nm and nm ~= "") and nm or ""
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        local on = Cfg.flags.anonmode or Cfg.flags.hidename
        if on then
            local _, _, h = S.char()
            if h then pcall(function() h.DisplayName = anonText() ~= "" and anonText() or " " end) end
        end
        pcall(function()
            for _, l in ipairs(anonLabels()) do
                if anonOrig[l] == nil then anonOrig[l] = l.Text end
                if not anonHooked[l] then
                    anonHooked[l] = true
                    -- the game rewrites the sign on hive/level updates: put ours back at once
                    l:GetPropertyChangedSignal("Text"):Connect(function()
                        if getgenv and getgenv().PollenixSID ~= SID then return end
                        local want = (Cfg.flags.anonmode or Cfg.flags.hidename) and anonText() or nil
                        if want and l.Text ~= want then anonOrig[l] = l.Text; l.Text = want end
                    end)
                end
                local want = on and anonText() or anonOrig[l]
                if want and l.Text ~= want then l.Text = want end
            end
        end)
        task.wait(1)
    end
end)

-- Auto-reconnect: on a disconnect error, rejoin the same server
task.spawn(function()
    local GuiService = game:GetService("GuiService")
    local TPS = game:GetService("TeleportService")
    local me = game:GetService("Players").LocalPlayer
    pcall(function()
        local trying = false
        GuiService.ErrorMessageChanged:Connect(function(msg)
        if getgenv and getgenv().PollenixSID ~= SID then return end
            if not (Cfg.flags.reconnect and msg and #tostring(msg) > 0) or trying then return end
            trying = true
            task.spawn(function()
                -- only ever try to get back into THIS server: the client can't tell a private server apart
                -- (PrivateServerId/OwnerId read empty on the client - verified), so falling back to a public
                -- server could throw you out of your own. "Reconnect: Allow Public Server" turns the fallback on.
                local private = not Cfg.flags.reconnectPublic
                for i = 1, 30 do
                    if private or i <= 3 then pcall(function() TPS:TeleportToPlaceInstance(game.PlaceId, game.JobId, me) end)
                    else pcall(function() TPS:Teleport(game.PlaceId, me) end) end
                    task.wait(10)
                end
                trying = false
            end)
        end)
    end)
end)

-- ===== live toggled workers (independent of the main farm loop) =====

-- Auto Dig: constant ToolCollect (only while alive, to avoid collector errors off-field)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autodig and S.alive() then pcall(A.collect) end
        task.wait(0.3)
    end
end)

-- Wind Shrine: trigger + donate the selected item (captured: WindShrineTrigger / WindShrineDonation)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        -- once an hour (the shrine's own cooldown); item keys have no spaces ("Sunflower Seed" -> "SunflowerSeed")
        if Cfg.flags.donatewind and Cfg.flags.donateItem and os.clock() - (Core._lastDonate or -1e9) > 3600 then
            Core._lastDonate = os.clock()
            local key = tostring(Cfg.flags.donateItem):gsub("%s+", "")
            pcall(A.windShrineTrigger); task.wait(0.3)
            pcall(A.windShrineDonate, key, math.max(1, tonumber(Cfg.flags.donateQty) or 1))
        end
        task.wait(30)
    end
end)

-- Ant Pass: grab a free pass from the dispenser (captured: ToyEvent "Ant Pass Dispenser")
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.buyantpass then pcall(A.antPassDispenser) end
        task.wait(300)
    end
end)

-- Items (actives): use each enabled item on a cooldown
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        for k, v in pairs(Cfg.flags) do
            if v and type(k) == "string" and k:sub(1, 5) == "item_" then pcall(A.useActive, k:sub(6)); task.wait(0.3) end
        end
        task.wait(45)
    end
end)

-- Dispensers / field boosters / Wealth Clock: use each one the moment its cooldown is over.
-- The game keeps the last use per toy in ClientStatCache.ToyTimes (os.time); the cooldown comes
-- from the toy itself when it carries one, else from this table (seconds).
local TOY_CD = {
    ["Blueberry Dispenser"] = 14400, ["Strawberry Dispenser"] = 14400, ["Coconut Dispenser"] = 14400,
    ["Treat Dispenser"] = 3600, ["Honey Dispenser"] = 3600, ["Wealth Clock"] = 3600,
    ["Blue Field Booster"] = 2700, ["Red Field Booster"] = 2700, ["Field Booster"] = 2700,
    ["Free Royal Jelly Dispenser"] = 79200, ["Glue Dispenser"] = 79200, ["Ant Pass Dispenser"] = 7200,
}
local toyTried = {}
local function toyCooldown(name)
    local toys = workspace:FindFirstChild("Toys")
    local toy = toys and toys:FindFirstChild(name)
    if toy then
        local a = tonumber(toy:GetAttribute("Cooldown"))
        if a and a > 0 then return a end
        local v = toy:FindFirstChild("Cooldown")
        if v and tonumber(v.Value) and v.Value > 0 then return v.Value end
    end
    return TOY_CD[name] or 3600
end
function Core.toyReadyIn(name)
    local st = Hive.stats(10)
    local last = st and st.ToyTimes and tonumber(st.ToyTimes[name])
    if not last then return 0 end
    return math.max(0, last + toyCooldown(name) - os.time())
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        local pick = type(Cfg.flags.dispensers) == "table" and Cfg.flags.dispensers or nil
        local want = (Cfg.flags.autoDispensers and pick) or (Cfg.useDispensers and true) or nil
        if want then
            for _, d in ipairs(A.DISPENSERS) do
                if (want == true or want[d]) and os.time() - (toyTried[d] or 0) >= 300
                   and (Core.toyReadyIn(d) or 0) <= 0 then
                    toyTried[d] = os.time()      -- a locked / missing toy is retried every 5 min at most
                    pcall(A.useToy, d); task.wait(1.5)
                end
            end
        end
        task.wait(15)
    end
end)

-- Stickers: auto stack
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autostack then
            pcall(A.useToy, "Sticker Stack"); task.wait(1)
            pcall(A.stickerStack, Cfg.flags.stackMethod or "Tickets")
        end
        task.wait(120)
    end
end)

-- Auto Face: face the field center / nearest bubble / golden balloon / flame while in-field
-- (only in-field, so it never fights the field-to-field tween)
task.spawn(function()
    local RS = game:GetService("RunService")
    RS.Heartbeat:Connect(function()
        if getgenv and getgenv().PollenixSID ~= SID then return end
        if not (Cfg.flags.facecenter or Cfg.flags.facebubbles or Cfg.flags.facegolden or Cfg.flags.faceflames) then return end
        local _, hrp = S.char(); if not hrp then return end
        local center, size = fieldInfo(Core.questField or Cfg.field)
        if not (center and isInField(hrp.Position, center, size, 12)) then return end
        local target
        if Cfg.flags.facecenter then target = center
        elseif Cfg.flags.facebubbles then target = nearestNamed("Particles", "bubble")
        elseif Cfg.flags.facegolden then target = nearestNamed("Balloons", "golden")
        elseif Cfg.flags.faceflames then target = nearestNamed("Particles", "flame") end
        if target then
            local p = hrp.Position
            pcall(function() hrp.CFrame = CFrame.lookAt(p, Vector3.new(target.X, p.Y, target.Z)) end)
        end
    end)
end)

-- Buy Dapper: buy the selected bundle ONCE each time the toggle is switched on (no honey drain)
task.spawn(function()
    local prev = false
    while (not getgenv or getgenv().PollenixSID == SID) do
        local on = Cfg.flags.buydapper and true or false
        if on and not prev then pcall(A.buy, Cfg.flags.dapperBundle or "Dapper Bundle 1", 1, "Bundle") end
        prev = on
        task.wait(1)
    end
end)

-- Auto Print: print stickers from the selected egg on a cooldown
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autoprint then pcall(A.stickerPrint, Cfg.flags.printEgg or "Basic Egg") end
        task.wait(60)
    end
end)

-- boosted field, refreshed every 5 s for the farm loop's field choice
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        Core._boostField = Core.boostedField()
        task.wait(5)
    end
end)

-- ===== Nectar planter cycle (like Natro Planters+) =====
-- For every nectar you tick, lowest Priority number first: if its level is under its "Min %" and
-- no planter of yours already grows it, fly to an allowed field that gives it, plant an allowed
-- planter you own and aren't using, then let the farm carry on. At most 3 planters out.
local function setOf(v) return type(v) == "table" and next(v) ~= nil and v or nil end
function Core.nectarMode()
    for n in pairs(NECTAR_FIELDS) do if Cfg.flags["nectar_" .. n] then return true end end
    return false
end
local function zoneAt(pos)
    local z = workspace:FindFirstChild("FlowerZones"); if not (z and pos) then return nil end
    for _, f in ipairs(z:GetChildren()) do
        if f:IsA("BasePart") and math.abs(pos.X - f.Position.X) <= f.Size.X / 2 and math.abs(pos.Z - f.Position.Z) <= f.Size.Z / 2 then return f.Name end
    end
end
local function plantFor(nectar, mine)
    local f = Cfg.flags
    local allowedF = setOf(f.allowedFields)
    local taken = {}
    for _, pl in ipairs(mine) do local z = zoneAt(pl.pos); if z then taken[z] = true end end
    local field
    for _, fn in ipairs(NECTAR_FIELDS[nectar]) do
        if (not allowedF or allowedF[fn]) and not taken[fn] then field = fn; break end
    end
    if not field then return false, "no allowed free field for " .. nectar end
    local allowedP = setOf(f.allowedPlanters)
    local st = Hive.stats(30)
    local eggs = (st and st.Eggs) or {}
    local out = {}
    for _, pl in ipairs(mine) do out[tostring(pl.type) .. " Planter"] = true end
    local pick
    for _, n in ipairs(A.PLANTERS) do
        local ok = (allowedP and allowedP[n]) or (not allowedP and not (A.CONSUMABLE_PLANTERS or {})[n])
        if ok and not out[n] and (tonumber(eggs[A.planterKey(n)]) or 0) > 0 then pick = n; break end
    end
    if not pick then return false, "no allowed planter left" end
    local center = fieldInfo(field)
    if not center then return false, "unknown field " .. field end
    Core.paused = true
    local okRun = pcall(function()
        Move.tweenTo(center); task.wait(0.6)
        A.placePlanter(pick); task.wait(2)
        if f.glitter then pcall(A.useActive, "Glitter") end
    end)
    Core.paused = false
    local placed = #A.myPlanters() > #mine
    Core.planterStatus = os.date("%H:%M ") .. (placed and ("planted " .. pick .. " in " .. field .. " for " .. nectar)
        or ("could not plant " .. pick .. " in " .. field))
    return placed and okRun
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autoplanters and Core.nectarMode() and not Core.roboRound and not Combat.busy
            and not Core.converting and not Core.paused and S.alive() then
            local lv = Core.nectarLevels()
            local mine = A.myPlanters()
            local growing = {}
            for _, pl in ipairs(mine) do
                local z = zoneAt(pl.pos)
                for n, fields in pairs(NECTAR_FIELDS) do for _, fn in ipairs(fields) do if fn == z then growing[n] = true end end end
            end
            local want = {}
            for n in pairs(NECTAR_FIELDS) do
                local minp = tonumber(Cfg.flags["min_" .. n]) or 80
                if Cfg.flags["nectar_" .. n] and not growing[n] and (lv[n] or 0) < minp then want[#want + 1] = n end
            end
            table.sort(want, function(a, b) return (tonumber(Cfg.flags["prio_" .. a]) or 5) < (tonumber(Cfg.flags["prio_" .. b]) or 5) end)
            if want[1] and #mine < 3 then
                local ok, why = plantFor(want[1], mine)
                if not ok and why then Core.planterStatus = os.date("%H:%M ") .. why end
            end
        end
        task.wait(45)
    end
end)

-- Planters: auto-collect ready planters (slots 1..8)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autoplanters and not Core.roboRound then  -- planters are locked during Robo rounds
            -- harvest only grown planters (growth 0..1; "Harvest At" % if set, default 100 %)
            -- or once it's been out "Harvest Every" hours (placed time = stats.PlayerActiveTimes)
            local want = (tonumber(Cfg.flags.harvestAt) or 100) / 100
            local every = (tonumber(Cfg.flags.harvestEvery) or 0) * 3600
            local st = Hive.stats(60)
            local times = st and st.PlayerActiveTimes
            for _, pl in ipairs(A.myPlanters()) do
                local placed = times and tonumber(times[tostring(pl.type) .. " Planter"])
                local old = every > 0 and placed and (os.time() - placed) >= every
                if pl.id and (pl.growth >= want or old) then pcall(A.collectPlanter, pl.id); task.wait(0.5) end
            end
        end
        task.wait(30)
    end
end)

-- Auto-claim an empty hive (on load, and whenever "Auto Claim Hive" is on and we have none).
-- Honeycombs children are "Hive1".."Hive6" with a HiveID value; claim from the RIGHT
-- (slot 6, ticket-shop side) toward the left, skipping hives that already have an owner.
local function hiveSlot(m)
    local id = m:FindFirstChild("HiveID")
    return (id and tonumber(id.Value)) or tonumber(m.Name:match("(%d+)$"))
end
local function claimFreeHive()
    if S.hivePosition() then return true end
    local hc = workspace:FindFirstChild("Honeycombs"); if not hc then return false end
    local combs = hc:GetChildren()
    table.sort(combs, function(a, b) return (hiveSlot(a) or 0) > (hiveSlot(b) or 0) end)
    for _, m in ipairs(combs) do
        local owner = m:FindFirstChild("Owner", true)
        local slot = hiveSlot(m)
        if slot and ((not owner) or owner.Value == nil) then
            local part = m:FindFirstChildWhichIsA("BasePart", true)
            if part then pcall(function() Move.tweenTo(part.Position) end); task.wait(0.5) end
            pcall(A.claimHive, slot)
            task.wait(1.5)
            if S.hivePosition() then return true end
        end
    end
    return false
end
task.spawn(function()
    task.wait(3)
    if Cfg.autoClaimHive then pcall(claimFreeHive) end
    while (not getgenv or getgenv().PollenixSID == SID) do
        task.wait(10)
        if Cfg.flags.autohive and S.alive() and not S.hivePosition() then pcall(claimFreeHive) end
    end
end)

-- Convert Hive Balloon: every N minutes (setting), while farming, go to YOUR hive and make honey until the
-- balloon is converted (it disappears). Before: it read the balloon's pollen number as "minutes", so it
-- fired every 5 s, flew up to the balloon itself and straight back - the jumping at the balloon.
local lastBalloon = os.time()
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.convballoon and Core.running and not Core.converting and not Core.paused
            and not Combat.busy and not Core.roboRound and S.alive() then
            local pol, part = S.balloon()
            local every = math.max(1, tonumber(Cfg.flags.balloonAt) or 30) * 60
            local hive = S.hivePosition()
            if part and hive and (pol or 0) > 0 and os.time() - lastBalloon >= every then
                lastBalloon = os.time()
                Core.converting = true
                pcall(function()
                    Move.tweenTo(hive); task.wait(0.4)
                    if not S.isMakingHoney() then A.toggleHoney() end
                    local t0 = os.clock()
                    while live() and S.alive() and os.clock() - t0 < 180 do
                        task.wait(1)
                        local _, still = S.balloon()
                        if not still then break end
                        if not S.isMakingHoney() then pcall(A.toggleHoney) end
                    end
                    if S.isMakingHoney() then pcall(A.toggleHoney) end
                end)
                Core.converting = false
            end
        end
        task.wait(5)
    end
end)

-- TP To Rares: jump to a rare token anywhere on the map, grab it, come back (farm pauses)
local RARE = { ["Star Jelly"]=1, ["Diamond Egg"]=1, ["Gold Egg"]=1, ["Royal Jelly"]=1, ["Glitter"]=1, ["Glue"]=1,
    ["Loaded Dice"]=1, ["Smooth Dice"]=1, ["Ticket"]=1, ["Enzymes"]=1, ["Broken Drive"]=1, ["Cloud Vial"]=1,
    ["Micro-Converter"]=1, ["Soft Wax"]=1, ["Whirligig"]=1, ["Honeysuckle"]=1, ["Ant Pass"]=1, ["Robo Pass"]=1 }
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        task.wait(1)
        if Cfg.flags.tprares and S.alive() and not Combat.busy and not Core.converting and not Core.paused then
            local want = Cfg.flags.shopRares or "Any"
            local col = workspace:FindFirstChild("Collectibles")
            for _, o in ipairs(col and col:GetChildren() or {}) do
                local n = isToken(o) and Tok.name(o)
                if n and RARE[n] and (want == "Any" or want == n) then
                    local back = S.position()
                    Core.paused = true   -- pauses the farm loop while we fetch it
                    pcall(function()
                        Move.tweenTo(o.Position)
                        local t0 = os.clock()
                        while o.Parent and isToken(o) and os.clock() - t0 < 3 do moveTo(o.Position); task.wait(0.1) end
                        if back then Move.tweenTo(back) end
                    end)
                    Core.paused = false
                    break
                end
            end
        end
    end
end)

-- Field Dice: re-roll the current field's type on a long cooldown
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.fielddice then pcall(A.useActive, Cfg.flags.diceType or "Field Dice") end
        task.wait(600)
    end
end)

-- Memory Match: auto-solve the open board (GUI solver, read-all + flip-and-remember)
local Mem = req("memory")
-- Auto start like a player: fly onto the toy's platform (the game shows the "Spend X Honey to
-- Play" prompt only to someone standing there), start it, wait for the board, solve it.
-- Started from far away the game takes the honey but never opens the board, so: on the pad only.
local MM_ORDER = { "Memory Match", "Mega Memory Match", "Night Memory Match", "Extreme Memory Match" }
local MM_CD = { ["Memory Match"] = 7200, ["Mega Memory Match"] = 14400, ["Night Memory Match"] = 28800, ["Extreme Memory Match"] = 28800 }
local mmTried = {}
local function mmReady(name)
    local st = Hive.stats(30)
    local last = st and st.ToyTimes and tonumber(st.ToyTimes[name])
    if os.time() - (mmTried[name] or 0) < 600 then return false end      -- one attempt per 10 min
    return not last or os.time() - last >= (MM_CD[name] or 7200) + 30
end
local function boardOpen() return Mem.isOpen() end  -- visible incl. all parents
local function playMemoryMatch(name)
    local toys = workspace:FindFirstChild("Toys")
    local toy = toys and toys:FindFirstChild(name)
    local pad = toy and (toy:FindFirstChild("Platform") or toy:FindFirstChildWhichIsA("BasePart", true))
    if not pad then return end
    mmTried[name] = os.time()
    Core.paused = true
    pcall(function()
        Move.tweenTo(pad.Position + Vector3.new(0, 1, 0)); task.wait(1.2)  -- stand on the pad
        -- press E like a player (the "Spend X Honey to Play ..." prompt): the game's client opens
        -- the board itself; firing ToyEvent directly only charges honey (verified)
        local sg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
        local btn = sg and sg:FindFirstChild("ActivateButton")
        local tw = os.clock()
        while btn and not btn.Visible and os.clock() - tw < 3 do task.wait(0.2) end
        if btn and btn.Visible then
            local vim = game:GetService("VirtualInputManager")
            pcall(function() vim:SendKeyEvent(true, Enum.KeyCode.E, false, game) end)
            task.wait(0.1)
            pcall(function() vim:SendKeyEvent(false, Enum.KeyCode.E, false, game) end)
        end
        local t0 = os.clock()
        while os.clock() - t0 < 8 and not boardOpen() do task.wait(0.25) end
        if boardOpen() then
            Core.mmPlayed = (Core.mmPlayed or 0) + 1
            -- our menu must not cover the board (the solver clicks the tiles with the mouse)
            local hidden = {}
            for _, root in ipairs({ gethui and gethui() or game:GetService("CoreGui"), game:GetService("Players").LocalPlayer.PlayerGui }) do
                for _, g in ipairs(root:GetChildren()) do
                    if (g.Name == "Pollenix" or g.Name == "KittySense") and g:IsA("ScreenGui") and g.Enabled then g.Enabled = false; hidden[#hidden + 1] = g end
                end
            end
            local t1 = os.clock()
            while boardOpen() and os.clock() - t1 < 240 do pcall(Mem.solve); task.wait(1) end
            for _, g in ipairs(hidden) do g.Enabled = true end
        end
    end)
    Core.paused = false
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.memorymatch then
            if boardOpen() then
                pcall(Mem.solve)
            elseif not Core.roboRound and not Combat.busy and not Core.converting and S.alive() then
                local want = Cfg.flags.mmType or "Memory Match"
                for _, name in ipairs(MM_ORDER) do
                    if (want == "All" or want == name) and mmReady(name) then playMemoryMatch(name); break end
                end
            end
        end
        task.wait(5)
    end
end)

-- Auto-equip the Default Mask / Default Tool on load (ItemPackageEvent Equip)
task.spawn(function()
    task.wait(4)
    local m = Cfg.flags.defaultMask
    if m and m ~= "" and m ~= "None" then pcall(A.equip, m, "Accessory") end
    local t = Cfg.flags.defaultTool
    if t and t ~= "" then pcall(A.equip, t, "Tool") end
end)

-- Auto Blender (BlenderCommand is a RemoteFunction): stats.BlenderState = {Recipe, Count,
-- StartTime (in playtime)}; time now = PlaytimeAtLoad + (os.time() - LoadTime); an order takes
-- recipe.Time * Count. Finished -> StopOrder collects it -> place the next one.
local function blendCount(recipe, st)
    local method = Cfg.flags.blendQtyMethod or "Fixed"
    local fixed = math.max(1, tonumber(Cfg.flags.blendQty) or 1)
    if method == "Fixed" then return fixed end
    local r = A.recipe(recipe); if not r then return fixed end
    local eggs = (st and st.Eggs) or {}
    local n = math.huge
    for _, ing in ipairs(r.Ingredients or {}) do
        n = math.min(n, math.floor((tonumber(eggs[ing.Type]) or 0) / math.max(1, ing.Amount or 1)))
    end
    if n == math.huge then n = fixed end
    return math.clamp(n, 0, 1000)
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autoblender then
            pcall(function()
                local st = Hive.stats(5)
                local b = st and st.BlenderState
                if b and b.Recipe then
                    local r = A.recipe(b.Recipe)
                    local total = ((r and r.Time) or 0) * (tonumber(b.Count) or 1)
                    local now = (tonumber(st.PlaytimeAtLoad) or 0) + (os.time() - (tonumber(st.LoadTime) or os.time()))
                    local left = total - (now - (tonumber(b.StartTime) or now))
                    if left <= 0 then
                        A.blendStop(); Core.blenderDone = (Core.blenderDone or 0) + 1
                        hookEvent("Send on Auto Blender Complete", ("Blender finished: %sx %s"):format(tostring(b.Count), tostring(b.Recipe)))
                        Hive.stats(0)
                    elseif Cfg.flags.blendtickets then
                        A.blendSpeedUp()
                    end
                else
                    -- queue: the ticked recipes in turn (skipping any you can't afford right now);
                    -- an old single-recipe setting still works
                    local q = {}
                    if type(Cfg.flags.blendQueueSet) == "table" then
                        for _, name in ipairs(A.RECIPES) do if Cfg.flags.blendQueueSet[name] then q[#q + 1] = name end end
                    end
                    if #q == 0 then q = { Cfg.flags.blendQueue or Cfg.flags.blendMat or "RedExtract" } end
                    Core._blendIdx = Core._blendIdx or 0
                    for _ = 1, #q do
                        Core._blendIdx = Core._blendIdx % #q + 1
                        local recipe = q[Core._blendIdx]
                        local n = blendCount(recipe, st)
                        if n > 0 then
                            A.blend(recipe, n); Hive.stats(0)
                            Core.blenderStatus = os.date("%H:%M ") .. "blending " .. n .. "x " .. recipe
                            break
                        end
                    end
                end
            end)
        end
        task.wait(30)
    end
end)

-- (Royal Jelly / Gifted Basic / Mutations / Feed now live in hive.lua)

-- Quests: accept + claim (captured flow: npcState Start -> GiveQuestFromPool -> CompleteQuestFromPool)
local REPEAT_NPCS = { "Polar Bear", "Bucko Bee", "Riley Bee", "Honey Bee" } -- repeatable quest givers
local isRepeat = {} for _, n in ipairs(REPEAT_NPCS) do isRepeat[n] = true end
-- quests are turned in / taken per POOL, not per NPC: "Black Bear" (story) and "Black Bear 2"
-- (repeatable after the story), "Polar Bear", "Bucko Bee", ... (captured: CompleteQuestFromPool
-- ("Black Bear 2") / GiveQuestFromPool("Black Bear 2"); works from anywhere, no dialogue needed).
-- The pool names come from stats.Quests.PoolTimers / PoolLastQuests.
local function poolsFor(npc)
    local out, seen = {}, {}
    local st = Hive.stats(60)
    local q = st and st.Quests
    for _, t in ipairs({ q and q.PoolTimers, q and q.PoolLastQuests }) do
        if type(t) == "table" then
            for name in pairs(t) do
                name = tostring(name)
                if (name == npc or name:sub(1, #npc + 1) == npc .. " ") and not seen[name] then
                    seen[name] = true; out[#out + 1] = name
                end
            end
        end
    end
    if #out == 0 then out[1] = npc end
    table.sort(out, function(a, b) return #a > #b end)   -- "Black Bear 2" before "Black Bear"
    return out
end
local function doQuest(npc)
    for _, pool in ipairs(poolsFor(npc)) do
        pcall(A.completeQuest, pool)     -- turn in if the current one is done
        task.wait(0.3)
        pcall(A.getQuest, pool)          -- take the next one
        task.wait(0.3)
    end
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autoquests then
            for _, npc in ipairs(NPCS) do
                -- repeatable givers are handled ONLY by the Auto Repeatable Quests loop below
                if not isRepeat[npc] and (Cfg.flags.acceptall or Cfg.flags["quest_" .. npc]) then doQuest(npc) end
            end
            -- Dapper Bear quests usually need a beequip bought — do it with the Dapper quest
            -- (throttled, so enabling the quest doesn't drain honey every cycle)
            if (Cfg.flags.acceptall or Cfg.flags["quest_Dapper Bear"])
                and os.clock() - (Core._lastDapperBuy or 0) > 600 then
                pcall(A.buy, Cfg.flags.dapperBundle or "Dapper Bundle 2", 1, "Bundle")
                Core._lastDapperBuy = os.clock()
            end
        end
        if Cfg.flags.repeatquests then
            for _, npc in ipairs(REPEAT_NPCS) do doQuest(npc) end -- keep re-accepting repeatables
        end
        task.wait(15)
    end
end)

-- ===== Quest tasks: read the open quest's current task and do what it needs =====
-- (ported from beecon: PlayerGui.ScreenGui.Menus.Children.Quests.Content.Frame; a task
-- is finished when its TaskBar has a "BarColorChange"; text is in "Description")
-- the quest list only exists while the Quests menu is open: if it's closed, open it for a moment
-- (fire the "Quests Tab" button like a click), read it, close it again; cached for 20 s
local questCache, questCacheAt = nil, -1e9
local function questFrame()
    local sg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
    local ok, frame = pcall(function() return sg.Menus.Children.Quests.Content.Frame end)
    if ok and frame then return frame, false end
    local tab = sg and sg:FindFirstChild("Menus") and sg.Menus:FindFirstChild("ChildTabs") and sg.Menus.ChildTabs:FindFirstChild("Quests Tab")
    if not (tab and getconnections) then return nil end
    for _, c in ipairs(getconnections(tab.MouseButton1Click)) do pcall(function() c:Fire() end) end
    for _ = 1, 15 do
        task.wait(0.1)
        ok, frame = pcall(function() return sg.Menus.Children.Quests.Content.Frame end)
        if ok and frame then return frame, tab end
    end
    return nil
end
local questTasksRaw
-- PRIMARY source: the game's own quest module + player stats (no GUI needed, works right
-- after joining). ReplicatedStorage.Quests:Get(name) = quest definition (Tasks with
-- Description/Zone/Color/MonsterType), :Progress(name, stats) = {{fraction, have, need}, ...}
local QuestMod
local function questWantedName(title)
    local f = Cfg.flags
    if f.acceptall then return true end
    for _, npc in ipairs(NPCS) do
        if f["quest_" .. npc] and title:find(npc, 1, true) then return true end
    end
    for _, npc in ipairs({ "Polar Bear", "Bucko Bee", "Riley Bee", "Honey Bee" }) do
        if f.repeatquests and title:find(npc, 1, true) then return true end
    end
    return false
end
local function questTasksData()
    if not QuestMod then
        local ok, m = pcall(require, game:GetService("ReplicatedStorage"):WaitForChild("Quests", 5))
        if not ok or type(m) ~= "table" then return nil end
        QuestMod = m
    end
    local ok, st = pcall(A.getStats)
    if not ok or type(st) ~= "table" or type(st.Quests) ~= "table" then return nil end
    local out, prioOut = {}, {}
    local f_prio = Cfg.flags.questNPC
    -- quest turned in = it left the Active list (webhook "Send on quest complete")
    local nowActive = {}
    for _, act in ipairs(st.Quests.Active or {}) do nowActive[act.Name] = true end
    if Core._prevActive then
        for name in pairs(Core._prevActive) do
            if not nowActive[name] then hookEvent("Send on quest complete", "Quest completed: " .. tostring(name)) end
        end
    end
    Core._prevActive = nowActive
    for _, act in ipairs(st.Quests.Active or {}) do
        local name = act.Name
        local okd, def = pcall(QuestMod.Get, QuestMod, name)
        if okd and type(def) == "table" and type(def.Tasks) == "table" then
            local title = tostring(def.NPC or "") .. " " .. tostring(def.Pool or "") .. " " .. tostring(name)
            local prio = f_prio and title:find(f_prio, 1, true)
            if questWantedName(title) then
                local okp, prog = pcall(QuestMod.Progress, QuestMod, name, st)
                for i, t in ipairs(def.Tasks) do
                    local p = okp and type(prog) == "table" and prog[i]
                    local done = p and tonumber(p[1]) and p[1] >= 1
                    if not done then
                        -- Description / OverrideDesc can be a string or a function (seasonal quests,
                        -- verified in game: a function there crashed the quest loop)
                        local function text(x)
                            if type(x) == "string" then return x end
                            if type(x) == "function" then
                                local ok1, r1 = pcall(x, st); if ok1 and type(r1) == "string" then return r1 end
                                local ok2, r2 = pcall(x, t, st); if ok2 and type(r2) == "string" then return r2 end
                            end
                            return nil
                        end
                        local desc = text(t.Description)
                        if not desc and t.OverrideDesc then
                            local od = text(t.OverrideDesc)
                            desc = od and od:gsub("%%amount", tostring(p and p[3] or "")) or nil
                        end
                        if not desc then
                            local okt, d = pcall(QuestMod.GetTaskDescription, QuestMod, t)
                            desc = okt and text(d) or nil
                        end
                        if desc then
                            local into = prio and prioOut or out
                            into[#into + 1] = desc
                        end
                    end
                end
            end
        end
    end
    -- Auto Quest Priority: the chosen NPC's tasks come first (the farm picks the first task it can do)
    for i, d in ipairs(out) do prioOut[#prioOut + 1] = d end
    return prioOut
end
local function questTasks()
    if os.clock() - questCacheAt < 8 and questCache then return questCache end
    local out = questTasksData()
    if not out then
        -- fallback: read the Quests menu (opened for a moment if it's closed)
        local frame, openedBy = questFrame()
        out = frame and questTasksRaw(frame) or {}
        if openedBy then
            for _, c in ipairs(getconnections(openedBy.MouseButton1Click)) do pcall(function() c:Fire() end) end
        end
    end
    questCache, questCacheAt = out, os.clock()
    return out
end
function questTasksRaw(frame)
    local out = {}
    local questWanted = questWantedName
    for _, tb in ipairs(frame:GetDescendants()) do
        if tb.Name == "TitleBar" and questWanted(tostring(tb.Text)) then
            -- QuestBox > TitleBarBG > TitleBar, and QuestBox > TaskBar > FillBar / Description
            local box = tb:FindFirstAncestor("QuestBox") or tb.Parent.Parent
            for _, bar in ipairs(box:GetDescendants()) do
                if bar.Name == "TaskBar" then
                    local done, desc = false, nil
                    for _, x in ipairs(bar:GetDescendants()) do
                        if x.Name == "BarColorChange" then done = true end
                        if x.Name == "Description" and x:IsA("TextLabel") then desc = x.Text end
                    end
                    if desc and not done then out[#out + 1] = desc end
                end
            end
        end
    end
    return out
end

local BIG_HIVE = { blue = "Pine Tree Forest", red = "Pepper Patch", white = "Coconut Field" }
local function fieldForTask(desc)
    local zones = workspace:FindFirstChild("FlowerZones")
    if zones then
        for _, z in ipairs(zones:GetChildren()) do
            if desc:find(z.Name, 1, true) then
                -- Hive Hub fields (Red/Blue/White/Mixed Brick, Hub Field) sit ~47,000 studs away in
                -- the Hive Hub: not reachable by flying, so that task is skipped
                if z:IsA("BasePart") and (math.abs(z.Position.X) > 5000 or math.abs(z.Position.Z) > 5000) then
                    return nil, "unreachable"
                end
                return z.Name
            end
        end
    end
    local d = desc:lower()
    if d:find("goo") or d:find("blue") or d:find("blueberr") or d:find("bomb") then
        return Cfg.flags.bestBlue or BIG_HIVE.blue
    elseif d:find("red") or d:find("rage") or d:find("strawberr") then
        return Cfg.flags.bestRed or BIG_HIVE.red
    elseif d:find("white") then
        return Cfg.flags.bestWhite or BIG_HIVE.white
    end
    return nil
end

local QUEST_MOBS = { "Ladybug", "Rhino Beetle", "Spider", "Mantis", "Scorpion", "Werewolf" }
local questOn = {}   -- flags we switched on for a quest (switched back off when not needed)
Core.questOn = questOn  -- (auto-save leaves these out)
local questUsed = {} -- throttle for quest toy/item use
local function questUse(fn, name)
    if os.clock() - (questUsed[name] or -1e9) > 60 then questUsed[name] = os.clock(); pcall(fn, name) end
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        local f = Cfg.flags
        local want = {}
        local qField, gooField
        -- a Robo Bear Challenge round in progress takes priority over normal quests
        local robo = Robo.roundTasks and Robo.roundTasks()
        Core.roboRound = (robo and #robo > 0) or false
        if robo and #robo > 0 then
            Core.questStatus = "Robo: " .. robo[1]
            for _, desc in ipairs(robo) do
                local d = desc:lower()
                if not qField and (d:find("pollen") or d:find("goo")) then qField = fieldForTask(desc) end
                for _, m in ipairs(QUEST_MOBS) do if d:find(m:lower(), 1, true) then want["mob_" .. m] = true end end
            end
        elseif f.autoquests or f.repeatquests then
            local tasks = questTasks()
            -- show a task the macro can actually work on first (pollen, mobs, feed, ...)
            local shown
            for _, desc in ipairs(tasks) do
                local d = desc:lower()
                if d:find("pollen") or d:find("defeat") or d:find("feed") or d:find("goo")
                    or d:find("wind shrine") or d:find("memory match") or d:find("use ") then shown = desc break end
            end
            Core.questStatus = shown or tasks[1] or "None"
            for _, desc in ipairs(tasks) do
                local d = desc:lower()
                if not qField and (f["qtask_Collect Pollen"] or f["qtask_Collect Goo"] or f["qtask_Farm Blooms"])
                    and not d:find("planter", 1, true)
                    and (d:find("pollen") or d:find("goo") or d:find("bloom") or d:find("tokens")) then
                    qField = fieldForTask(desc)
                    if qField and d:find("goo", 1, true) then gooField = qField end
                end
                if f["qtask_Defeat Monsters"] then
                    for _, m in ipairs(QUEST_MOBS) do if d:find(m:lower(), 1, true) then want["mob_" .. m] = true end end
                end
                if f["qtask_Kill Ants"] and d:find("ant", 1, true) and d:find("defeat", 1, true) then want.antchallenge = true end
                if f["qtask_Feed Bees"] and d:find("feed", 1, true) then
                    local n = tonumber((desc:gsub(",", "")):match("(%d+)")) or 1
                    local x, y = Hive.selected()
                    questUse(function() A.feedBee(x, y, Hive.key(f.treatType or "Treat"), math.min(n, 100), false) end, "feed")
                end
                if f["qtask_Donate To Wind Shrine"] and d:find("wind shrine", 1, true) then want.donatewind = true end
                if f["qtask_Do Memory Match Quests"] and d:find("memory match", 1, true) then want.memorymatch = true end
                if f["qtask_Use Toys"] then
                    for _, t in ipairs(A.TOYS) do if d:find(t:lower(), 1, true) then questUse(A.useToy, t) end end
                end
                if f["qtask_Use Items"] then
                    for _, it in ipairs(A.ACTIVES) do if d:find(it:lower(), 1, true) then questUse(A.useActive, it) end end
                end
            end
        else
            Core.questStatus = "None"
        end
        Core.questField = qField
        Core.gooField = (gooField and gooField == qField) and gooField or nil
        -- switch quest-driven flags on, and off again once the quest no longer needs them
        for k in pairs(want) do
            if not f[k] then f[k] = true; questOn[k] = true end
        end
        for k in pairs(questOn) do
            if not want[k] then f[k] = false; questOn[k] = nil end
        end
        task.wait(Core.roboRound and 1 or 5)   -- Robo rounds are short: react within a second
    end
end)

-- Goo quests: goo comes only from gooed flowers. "Passive" = just farm the field (Gummy Bee makes the goo);
-- "Gumdrops" = also throw Gumdrops onto the field every few seconds while standing in it.
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        local fld = Core.gooField
        if fld and Cfg.flags["qtask_Collect Goo"] and Cfg.flags.gooMethod == "Gumdrops" then
            local zones = workspace:FindFirstChild("FlowerZones")
            local z = zones and zones:FindFirstChild(fld)
            local _, hrp = S.char()
            if z and hrp then
                local rel = z.CFrame:PointToObjectSpace(hrp.Position)
                if math.abs(rel.X) <= z.Size.X / 2 + 4 and math.abs(rel.Z) <= z.Size.Z / 2 + 4 then
                    pcall(A.useActive, "Gumdrops")
                end
            end
        end
        task.wait(4)
    end
end)

return Core
end
