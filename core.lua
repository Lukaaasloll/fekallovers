-- core.lua — farm loop (field roam + token collect + convert), built on our map + captured protocol
return function(req)
local SID = getgenv and getgenv().AstraSID  -- a newer inject stops this copy's loops
local Map, Move, A, S, Cfg, Pat = req("map"), req("movement"), req("actions"), req("state"), req("config"), req("patterns")
local Core = { running = false, lastDispenser = 0, questStatus = "None", _activeAt = {} }
local function live() return Core.running and (not getgenv or getgenv().AstraSID == SID) end
local Combat = req("combat")
local Motion = req("fieldmotion")
local Sprinklers = req("sprinklers")
Core.fieldMotion = Motion
-- fields the bee count has unlocked (zones at 5 / 10 / 15 / 25 / 35 bees); bee count re-read every 30 s
local beesAt, beesN = -1e9, 0
local function bees()
    if os.clock() - beesAt > 30 then
        beesAt = os.clock()
        pcall(function() beesN = req("progression").beeCount() end)
    end
    return beesN
end
function Core.fieldOpen(name)
    local ok, need = pcall(function() return req("progression").fieldNeeds(name) end)
    return not (ok and need and need > bees())
end
function Core.bestOpenField()
    local ok, best = pcall(function() return (req("progression").best()) end)
    return ok and best or nil
end
-- ordinary trips wait while a boss fight owns the character (see Move.blocker)
Move.blocker = function() return Combat.busy == true end
Core.Combat = Combat           -- console / bridge diagnostics: Astra.Combat.busy, .hazards

-- background loops: an error restarts the loop after 3 s instead of silently killing the feature
local function loop(body)
    task.spawn(function()
        while (not getgenv or getgenv().AstraSID == SID) do
            local ok, err = pcall(body)
            if ok then break end
            Core.lastError = os.date("%H:%M ") .. "loop: " .. tostring(err)
            warn("[Astra] " .. Core.lastError)
            task.wait(3)
        end
    end)
end
local Hive = req("hive")
local Tok = req("tokens")
local Pickup,Speed = req("pickup"),req("walkspeed")
local Priorities = req("priorities")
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
-- where the sprinkler goes and the pattern starts: the field's center ("Sprinkler In Field Center", on by
-- default, like Macroware), or the per-field preset spot (SprinklerLoc/SprinklerDist) when that is off
local function sprinklerSpot(cfg)
    if Cfg.flags.sprcenter ~= false then return Vector3.zero end
    return Pat.sprinklerOffset and Pat.sprinklerOffset(cfg) or Vector3.zero
end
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

-- Leave quest and route selections intact so they resume once the boss leaves.
local function safeField(name)
    if not name or not Core.fieldOpen(name) then return false end
    return not Motion.threat(name) and not (Combat.farmBoss and Combat.farmBoss(name,nil,true))
end

function Core.requestedField()
    if Core.roboRound then return nil end
    local f,turn=Cfg.flags,Core.fieldTurn
    local goal=f.itemGoalOn and Core.goalField
    if f.itemGoalByRoute and turn and turn.route and turn.goal==f.itemGoal and goal and Core.fieldOpen(goal) then return goal end
    for _,name in ipairs({Core.questField or false,goal or false,Core._boostField or false,Cfg.field or false}) do
        if name and Core.fieldOpen(name) then return name end
    end
end
function Core.farmField()
    if Core.roboRound and Core.questField then return Core.questField, " (Robo round)" end
    local requested=Core.requestedField()
    if requested and Combat.farmBoss and Combat.farmBoss(requested) then return requested," (boss first)" end
    if safeField(Combat.fieldOverride) then return Combat.fieldOverride, " (monsters)" end
    local f,turn=Cfg.flags,Core.fieldTurn
    local goal=f.itemGoalOn and Core.goalField
    if f.itemGoalByRoute and turn and turn.route and turn.goal==f.itemGoal and safeField(goal) then
        return goal, " (route)"
    end
    if safeField(Core.questField) then return Core.questField, " (quest)" end
    if safeField(goal) then return goal, f.itemGoalByRoute and " (route)" or " (item goal)" end
    if safeField(Core._boostField) then return Core._boostField, " (boosted)" end
    if safeField(Cfg.field) then return Cfg.field, "" end
    local ranked = req("progression").rank(Core.hiveColor(), bees())
    for _, row in ipairs(ranked) do
        if safeField(row[1]) then return row[1], " (fallback)" end
    end
    return nil, ""
end

local function randPoint(center, size)
    return Vector3.new(center.X - size.X / 2 + math.random() * size.X, center.Y, center.Z - size.Z / 2 + math.random() * size.Z)
end

-- Item drops can lack Sparkles. Reject the pickup animation instead.
local function isToken(o)
    return o ~= nil and o.Name == "C" and o:IsA("BasePart") and Tok.available(o)
        and (o:FindFirstChild("Sparkles") ~= nil or Tok.items[Tok.name(o)] == true)
end

local MAXDIST = 100   -- beecon collect range

local function moveTo(pt)
    local _, _, hum = S.char()
    if hum then hum:MoveTo(pt) end
end

-- Keep the detour until the game acknowledges pickup, rather than leaving four studs early.
local function farm(o, loose, timeout)
    local gen = Move._gen
    return Pickup.walk(o,{char=S.char,dig=A.collect,timeout=timeout or 6,active=function()
        return live() and not Core.paused and not Core.converting and not Combat.busy and not Move.travelGen and Move._gen==gen
    end})
end

-- automatic token logic: the Natro pattern picks up ordinary tokens by walking over them,
-- so mid-pattern we only detour for valuable tokens close by (Tok.worth); when the bag is full
-- (Farm In Field When Full) everything nearby is fair game
local DETOUR = 30
local cooldown = setmetatable({}, {__mode="k"})
local nextDetour = {}

local function sortedTokens(list, p, all, folder)
    local out = {}
    for _, o in ipairs(list) do
        local n = Tok.name(o)
        local duplicate = folder and o.Parent==folder
        local delta = o.Position-p
        local d = duplicate and math.sqrt(delta.X^2+delta.Z^2) or delta.Magnitude
        if not (n == "Honey" and Cfg.flags.ignorehoney) then
            local w = Tok.priority(n, Cfg.flags.priorityTokensEnabled and Cfg.flags.priorityTokens)
            if duplicate then w=math.max(w,(n=="Token Link" or n=="Smile") and 110 or 101) end
            if (all and d<=MAXDIST or not all and w>100 and d<=DETOUR)
                and (all and not duplicate or os.clock()>=(cooldown[o] or 0)) then
                out[#out + 1] = { o = o, w = w, d = d, duplicate=duplicate }
            end
        end
    end
    table.sort(out, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.d < b.d end)
    return out
end

-- Camera.DupedTokens: copies of Token Link / Smile tokens; "Allow All" takes every duped token
local function wantedDupe(o)
    if not Cfg.flags.duped then return false end
    local n=Tok.name(o)
    return Cfg.flags.allduped or n=="Token Link" or n=="Smile"
end

-- collect all nearby tokens in the field (beecon collectToken)
local function collectNearby(all, kind)
    if not all then
        local key=kind or "all"
        if os.clock()<(nextDetour[key] or 0) or not Core._fieldBox then return end
        nextDetour[key] = os.clock() + (Cfg.flags.savecpu and 1.5 or 0.8)
    end
    local col = workspace:FindFirstChild("Collectibles")
    local p = S.position(); if not p then return end
    local list = {}
    -- only tokens in this field (and not up on a ledge above it): "Farm In Field When Full" walked to tokens
    -- behind the wall next to Bamboo / Blue Flower Field and stood there pushing against it (14.12.)
    local box = Core._fieldBox
    local function inBox(o)
        if not box then return true end
        local c, sz = box[1], box[2]
        return math.abs(o.Position.X - c.X) <= sz.X / 2 + 2 and math.abs(o.Position.Z - c.Z) <= sz.Z / 2 + 2
            and math.abs(o.Position.Y - c.Y) < 12
    end
    for _, o in ipairs(kind~="duped" and col and col:GetChildren() or {}) do
        if o:IsA("BasePart") and inBox(o) and (all or (o.Position-p).Magnitude<=DETOUR) and isToken(o) then
            list[#list + 1] = o
        end
    end
    local cam=kind~="normal" and Cfg.flags.duped and workspace.CurrentCamera
    local folder=cam and cam:FindFirstChild("DupedTokens")
    if folder and box then
        for _,o in ipairs(folder:GetChildren()) do
            if o:IsA("BasePart") and isInField(o.Position,box[1],box[2],0)
                and math.abs(o.Position.Y-box[1].Y)<24 and wantedDupe(o) then
                list[#list+1]=o
            end
        end
    end
    local gen = Move._gen
    for _, t in ipairs(sortedTokens(list, p, all, folder)) do
        if not live() or Core.paused or Combat.busy or Core.converting or Move.travelGen or gen~=Move._gen then return end
        if t.duplicate and t.o.Parent==folder then
            local field,nextCheck=Core.targetField,0
            local function active()
                if not live() or Core.paused or Combat.busy or Core.converting or Move.travelGen
                    or Move._gen~=gen or workspace.CurrentCamera~=cam or folder.Parent~=cam
                    or not Cfg.flags.duped then return false end
                if os.clock()>=nextCheck and t.o.Parent==folder then
                    nextCheck=os.clock()+0.25
                    if not wantedDupe(t.o) or Core.farmField()~=field then return false end
                end
                return true
            end
            local _,_,hum=S.char()
            local release=Speed.limit(hum,16)
            local ok,result,seconds=pcall(Tok.holdDuplicate,t.o,folder,S,active,A.collect)
            release()
            if not ok then error(result,0) end
            Core.lastDuplicate={result=result,seconds=seconds,at=os.clock()}
            cooldown[t.o]=os.clock()+3
            return
        elseif not t.duplicate and t.o.Parent and Tok.available(t.o) then
            farm(t.o, false, not all and 1.6 or nil)
            if not all then cooldown[t.o] = os.clock()+3; return end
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
local function nearestActive(folderName, center, size, pos)
    local f = workspace:FindFirstChild(folderName); if not f then return end
    local best, bd
    for _, m in ipairs(f:GetChildren()) do
        local part = (m:IsA("BasePart") and m) or m:FindFirstChildWhichIsA("BasePart")
        if part then
            local d = part.Position
            local dist = (d - pos).Magnitude
            if isInField(d,center,size,0) and math.abs(d.Y-center.Y) < 20 and (not bd or dist < bd) then
                bd, best = dist, d
            end
        end
    end
    return best
end

-- ===== farm paths = Natro patterns (patterns.lua), per-field presets or manual override =====
local V = Vector3.new

-- resolve the pattern config for a field: manual pattern (Auto Farm tab) overrides the preset
local function fieldCfg(name)
    return Pat.forField(name, Cfg.pattern, Cfg.patternSize)
end

-- Preview the selected field while idle, and follow active quest and goal overrides.
function Core.patternField()
    if Core.running and Core.targetReason and Core.targetReason ~= "" then
        return Core.targetField or Cfg.field
    end
    return Cfg.field
end

-- what the farm walks right now (for the menu): field, pattern, size and its real footprint in studs
function Core.patternInfo()
    local fld = Core.patternField()
    local cfg = fieldCfg(fld)
    local ok, pts = pcall(Pat.build, cfg)
    local w, d = 0, 0
    if ok and type(pts) == "table" and #pts > 0 then
        local x0, x1, z0, z1 = 0, 0, 0, 0
        for _, o in ipairs(pts) do x0, x1 = math.min(x0, o.X), math.max(x1, o.X); z0, z1 = math.min(z0, o.Z), math.max(z1, o.Z) end
        w, d = x1 - x0, z1 - z0
    end
    local name = cfg == Pat.presets[fld] and Pat.label(fld, cfg.pattern) or cfg.pattern
    return ("%s: %s %s, %d x %d studs"):format(tostring(fld), name, cfg.size,
        math.floor(w + 0.5), math.floor(d + 0.5))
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
-- a bee type's colour ("BuckoBee" / "Bucko" -> "blue"; everything not blue or red is white/colourless)
function Core.beeColour(t)
    local b = tostring(t or ""):gsub("Bee$", "")
    return (BLUE_BEES[b] and "blue") or (RED_BEES[b] and "red") or "white"
end
function Core.hiveColor()
    local set = Cfg.flags.hiveColorSet
    if set and set ~= "Auto" then return tostring(set):lower() end
    -- a running Blue / Red / White Hive route says which colour you're going for (a new mixed hive counted as
    -- "white" and Auto Progression farmed white fields and took the white quests)
    if Cfg.flags.routeRun then
        local rn = tostring(Cfg.flags.routeName or "")
        for _, c in ipairs({ "Blue", "Red", "White" }) do if rn:find(c, 1, true) then return c:lower() end end
    end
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
    while (not getgenv or getgenv().AstraSID == SID) do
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
-- mobs in the field you farm (Ladybug, Rhino Beetle, Spider, ...): stop and let the bees kill them first,
-- jumping and stepping away if any of them get too close.
local spacing = req("mobspacing")
local FIELD_MOBS = { "Ladybug", "Rhino Beetle", "Spider", "Mantis", "Scorpion", "Werewolf" }
local trackDrops = req("mobloot")
local function mobsIn(center, size, encounter)
    local positions
    local mons = workspace:FindFirstChild("Monsters")
    for _, m in ipairs(mons and mons:GetChildren() or {}) do
        local hum = m:FindFirstChildOfClass("Humanoid")
        local part = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
        if part and (not hum or hum.Health > 0) then
            for _, n in ipairs(FIELD_MOBS) do
                if m.Name:sub(1, #n) == n and isInField(part.Position, center, size, 4)
                    and math.abs(part.Position.Y - center.Y) < 20 and S.mobTarget(m) ~= false then
                    positions = positions or {}
                    positions[#positions + 1] = part.Position
                    if encounter then encounter.watch(m, part, hum) end
                    break
                end
            end
        end
    end
    return positions
end
-- Walk into bee range for distant mobs, then retreat as they approach.
local function clearMobs(center, size)
    local t0, jumpAt, moveAt = os.clock(), 0, 0
    if Move.rec then pcall(Move.rec, "farm: mob in the field, waiting for the bees") end
    Motion.mark("field combat")
    local field = Core.targetField
    local encounter = trackDrops(center, size, field)
    local trip = Move._gen
    local function active()
        return live() and S.alive() and not Core.paused and not Core.converting
            and not Combat.busy and Move._gen == trip and Core.farmField() == field
    end
    while active() and os.clock() - t0 < 25 do
        local mobs = mobsIn(center, size, encounter)
        encounter.sample()
        if not mobs then
            encounter.collect(function()
                return active() and not Core.roboRound and not mobsIn(center, size)
            end, moveTo, Motion)
            break
        end
        local p = S.position()
        if p and os.clock() - moveAt > 0.25 then
            moveAt = os.clock()
            local goal = spacing(p, mobs, center, size, true)
            if goal then moveTo(goal) end
        end
        if os.clock() - jumpAt > 1.5 then
            local _, _, hum = S.char()
            if hum and hum.FloorMaterial ~= Enum.Material.Air then hum.Jump = true; jumpAt = os.clock() end
        end
        pcall(A.collect)
        task.wait(0.15)
    end
    Motion.mark(nil)
    -- gave up: farm on for a minute before waiting for that mob again (else every pattern step waits 25 s)
    if os.clock() - t0 >= 25 then Core._mobWaitAt = os.clock() end
end
local function walkStep(pt)
    local trip = Move._gen
    if Move.travelGen or Core.converting then return end
    local field, outcome = Core.targetField, "interrupted"
    if not Core.roboRound then pt = Motion.patternPoint(S.position(), pt, Core._fieldBox, field) end
    Motion.mark("pattern", pt)
    moveTo(pt)
    local t0 = os.clock()
    local lastThreat = 0
    local anchor, moved, stage, sideUntil = nil, t0, 0, nil
    local stalledAt
    while live() and Move._gen == trip and not Core.converting and not Move.travelGen do
        local p = S.position(); if not p then break end
        if Core.roboRound and projDodge and os.clock() < projDodge.untilT then
            dodgeProjectile(p); moveTo(pt); t0 = os.clock()
        end
        if not Core.roboRound and Combat.farmBoss and Combat.farmBoss(field) then
            local _,_,hum=S.char()
            if hum and not Combat.busy then hum:Move(Vector3.zero,false) end
            break
        end
        if Core.roboRound and os.clock() - lastThreat > 0.15 then
            lastThreat = os.clock()
            local mon = threatNear(p)
            if mon then dodge(p, mon); moveTo(pt); t0 = os.clock() end
        end
        if Cfg.flags.autodig then pcall(A.collect) end
        if Core.paused or Combat.busy or (not Core.roboRound and Motion.threat(field)) then break end
        local fb = Core._fieldBox   -- knocked / teleported out of the field: stop walking right away
        if fb and not isInField(p, fb[1], fb[2], 20) then break end
        local now = os.clock()
        local displacement = anchor and (V(p.X,0,p.Z)-V(anchor.X,0,anchor.Z)).Magnitude
        local stationary = displacement and displacement < 1 and not sideUntil and now - moved or 0
        if Motion.arrived((V(pt.X, 0, pt.Z) - V(p.X, 0, p.Z)).Magnitude, stationary) then
            outcome = "recovered"
            break
        end
        if now - t0 > 8 then outcome = "abandoned"; Motion.incident("pattern timeout", pt); break end
        if not Core.roboRound then
            if sideUntil and now >= sideUntil then
                moveTo(pt)
                sideUntil, moved, anchor = nil, now, p
            end
            if not displacement or displacement >= 1 then
                anchor, moved = p, now
            elseif not sideUntil and now - moved > 1.2 then
                moved, stage = now, stage + 1
                if stage == 1 then
                    stalledAt = now-stationary
                    Motion.stall(field, p)
                    Motion.incident("pattern stalled", pt)
                    local side = Motion.side(p, pt, Core._fieldBox)
                    if side then moveTo(side); sideUntil = now + 0.45 else stage = 2 end
                end
                if stage == 2 then
                    local _,_,hum = S.char()
                    if hum and hum.FloorMaterial ~= Enum.Material.Air then hum.Jump = true end
                    moveTo(pt)
                elseif stage > 2 then
                    outcome = "abandoned"
                    Motion.incident("abandoned pattern point", pt)
                    break
                end
            end
        end
        task.wait(0.08)
    end
    if stalledAt then
        Motion.event(field, outcome)
        Motion.event(field, "recoverySeconds", os.clock()-stalledAt)
    end
    Motion.mark(nil)
end

-- Crossing the centre at speed isn't arrival. Wait for the character to
-- settle on the pad and correct any overshoot without starting another trip.
local function centerOnPad(hive, trip)
    local flat = V(1, 0, 1)
    local deadline, stillSince = os.clock() + 3, nil
    while live() and not Core.paused and not Combat.busy and not Move.stopped and Move._gen == trip do
        local _, root, hum = S.char()
        if not root or not hum or hum.Health <= 0 or root.Anchored then return false end
        local offset = root.Position - hive
        local distance = (offset * flat).Magnitude
        if distance > 16 or math.abs(offset.Y) > 10 then return false end
        if distance > 1 then
            hum:MoveTo(V(hive.X, root.Position.Y, hive.Z))
        else
            hum:Move(Vector3.zero, false)
        end
        local now = os.clock()
        if distance <= 1 and hum.FloorMaterial ~= Enum.Material.Air and (root.AssemblyLinearVelocity * flat).Magnitude < 1 then
            stillSince = stillSince or now
            if now - stillSince >= 0.3 then return true end
        else
            stillSince = nil
        end
        if now >= deadline then
            hum:Move(Vector3.zero, false)
            return distance <= 8
        end
        task.wait(0.05)
    end
    return false
end

-- convert: Hive (ToggleHoneyMaking, wait until empty) or Converter fallback
local Balloon, nextBalloonCheck = req("balloon"), 0
local function balloonDue(grace)
    return not Core.roboRound and not Combat.snail and not Combat.fieldOverride and Balloon.due(grace)
end
local function checkBalloon()
    if os.clock() < nextBalloonCheck or Move.travelGen then return false end
    nextBalloonCheck = os.clock() + 10
    return balloonDue(0)
end
local function convert(balloonOnly)
    if Core.converting or Core.paused or Combat.busy or Move.travelGen or not live() then return end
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
    if not balloonOnly and Cfg.convertMode == "Converter" then
        Move.tweenTo(Map.nearestConverter(hrp)); task.wait(2); restoreMask(); return
    end
    local hive = S.hivePosition()
    if hive then
        local visitBalloon = balloonOnly or balloonDue(60)
        Core.converting = true
        if not Move.tweenTo(hive) or not centerOnPad(hive, Move._gen) then
            if balloonOnly then Balloon.finish("pad unavailable") end
            Core.converting = false
            restoreMask()
            return
        end
        local trip, corrected = Move._gen, false
        if not S.isMakingHoney() then A.toggleHoney() end
        local t0, last, lastDrop = os.clock(), nil, os.clock()
        local savedBox = Core._fieldBox
        Core._fieldBox = nil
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
            if not Core.roboRound then
                if Combat.busy or Core.paused or Move._gen ~= trip then break end
                local pos = S.position()
                if not corrected and pos and ((pos - hive) * V(1, 0, 1)).Magnitude > 1.5 then
                    corrected = true
                    if not centerOnPad(hive, trip) then break end
                end
            end
            if not last or cur < last then lastDrop = os.clock() end
            last = cur
            if os.clock() - lastDrop > 20 then  -- not converting (moved off the pad?) - re-toggle once
                if not S.isMakingHoney() then pcall(A.toggleHoney) end
                if os.clock() - lastDrop > 40 then break end
            end
            if os.clock() - t0 > 900 then break end
        end
        -- Finish a due balloon on the same visit, without a second trip across the map.
        if visitBalloon or balloonDue(60) then
            Balloon.drain(function()
                if not live() or not S.alive() or Core.paused or Combat.busy or Core.roboRound
                    or Move._gen ~= trip or Combat.snail or Combat.fieldOverride then return false end
                local pos = S.position()
                return pos and (pos - hive).Magnitude <= 9
            end)
            if Move.rec then Move.rec("hive balloon: " .. Balloon.status) end
        end
        Core._fieldBox = savedBox
        Core.converting = false
    else
        Move.tweenTo(Map.nearestConverter(hrp)); task.wait(2)
    end
    restoreMask()
end

local Fireflies, Goals = req("fireflies"), req("itemgoals")
local function canChase()
    return (Cfg.flags.fireflies or Goals.missingMoonCharms() > 0)
        and live() and S.alive() and not Core.paused and not Core.roboRound
        and not Core.converting and not Combat.busy and not Combat.fieldOverride and not Combat.snail
        and not (Cfg.autoConvert and S.bagFull(Cfg.convertAt))
end
local function fireflyTarget()
    if canChase() then return Fireflies.find(safeField, isToken) end
    if not Cfg.flags.fireflies and Goals.missingMoonCharms() == 0 then Fireflies.reset() end
end
-- Beesmas (beesmas.lua): Snowflakes, machines, Gift Boxes - same rules as the firefly chase, minus its flag
local Beesmas = req("beesmas")
Core.beesmas = Beesmas
local function canDivert()
    return live() and S.alive() and not Core.paused and not Core.roboRound
        and not Core.converting and not Combat.busy and not Combat.fieldOverride and not Combat.snail
        and not (Cfg.autoConvert and S.bagFull(Cfg.convertAt))
end

Core._id = tostring(SID) .. "/" .. tostring(math.random(1, 1e6))
function Core.run()
    Core.running = true
    if Cfg.redeemOnStart then pcall(A.redeemAll) end
    if Cfg.flags.itemGoalOn and not Core.goalField then
        local goal = Cfg.flags.itemGoal
        local ok, field = pcall(function() return req("itemgoals").initialField(Core) end)
        if ok and Cfg.flags.itemGoalOn and Cfg.flags.itemGoal == goal and not Core.goalField then
            Core.goalField = field
        end
    end
    if Core.awaitQuestField then Core.awaitQuestField(Core, Cfg.flags, live) end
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
        if checkBalloon() then convert(true); continue end
        local chase = fireflyTarget()
        Core.waitingForFireflies = chase ~= nil and chase.part == nil
        if chase then
            Core.targetField, Core.targetReason = chase.zone.Name, " (fireflies)"
            Core._fieldBox = {chase.zone.Position, chase.zone.Size}
            Fireflies.step(chase, canChase, moveTo)
            task.wait(0.1)
            continue
        end
        local bjob = Beesmas.next(canDivert, safeField)
        if bjob then
            Core.targetReason = bjob.toy and (" (" .. bjob.toy.Name .. ")") or " (Snowflake)"
            if bjob.zone then Core.targetField = bjob.zone.Name end
            Beesmas.step(bjob, canDivert)
            task.wait(0.1)
            continue
        end
        if Core.targetReason == " (fireflies)" and Cfg.autoConvert and S.bagFull(Cfg.convertAt)
            and not Combat.fieldOverride and not Combat.snail and not Core.roboRound then
            Core.targetReason = nil
            convert()
            continue
        end
        Core.targetField, Core.targetReason = Core.farmField()
        if Core.targetReason==" (boss first)" then
            Combat.start()
            local _,_,hum=S.char()
            if hum and not Combat.busy then hum:Move(Vector3.zero,false) end
            task.wait(.1)
            continue
        end
        Beesmas.home = Core.targetField
        local fld = Core.targetField
        if not fld then task.wait(2); continue end
        local center, size = fieldInfo(fld)
        if not center then
            warn("[Astra] unknown field: " .. tostring(fld)); task.wait(2)
        else
            local pattern, patternSize = Cfg.pattern, Cfg.patternSize
            local cfg = fieldCfg(fld)
            local p = S.position()
            if p and isInField(p, center, size, 10) then
                -- center the pattern on an active Sprout/Puffshroom if that farm is enabled
                local base = center
                local follow = Ev.followBase(center, size)
                if follow then base = follow
                elseif Cfg.flags.sprouts then base = nearestActive("Sprouts", center, size, p) or base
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
                        -- else the best reusable one for this field's nectar (never Ticket / Sticker / Paper /
                        -- Festive: those are used up, Ticket and Sticker ones cost Robux)
                        if not pick then
                            local nectar
                            for n, fl in pairs(NECTAR_FIELDS) do for _, x in ipairs(fl) do if x == fld then nectar = n end end end
                            local best
                            for _, n in ipairs(A.PLANTERS) do
                                if ok(n) and not (A.CONSUMABLE_PLANTERS or {})[n] then
                                    local sc = Core.planterScore and Core.planterScore(n, nectar) or 0
                                    if not best or sc > best then pick, best = n, sc end
                                end
                            end
                        end
                        if pick then
                            A.placePlanter(pick)
                            if Cfg.flags.glitter then task.wait(1); pcall(A.useActive, "Glitter") end
                        end
                    end)
                end
                -- in field: walk the Natro pattern (compact footprint), auto-digging as we go
                Core._fieldBox = { center, size }
                -- Center the whole sweep around a central sprinkler. Wall-aligned and
                -- manually offset paths keep their original starting point.
                local pts = Pat.build(cfg)
                local start = sprinklerSpot(cfg)
                local minX, maxX, minZ, maxZ = 0, 0, 0, 0
                for _, o in ipairs(pts) do
                    minX, maxX = math.min(minX, o.X), math.max(maxX, o.X)
                    minZ, maxZ = math.min(minZ, o.Z), math.max(maxZ, o.Z)
                end
                local function fitAxis(s0, lo, hi, half)
                    local m = half - 6
                    if (cfg.centered and Cfg.flags.sprcenter ~= false) or hi - lo > 2 * m then
                        return -(lo + hi) / 2
                    end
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
                    if Cfg.pattern ~= pattern or Cfg.patternSize ~= patternSize then break end
                    -- the target field changed (next quest task / Robo round): go there now,
                    -- don't finish the whole pattern in the old field first
                    if Core.farmField() ~= fld or fireflyTarget() then break end
                    -- something else took the character (Memory Match, a boss fight, sticker / rare
                    -- pickup): stop walking right away (before, the pattern kept walking and even flew
                    -- off to convert in the middle of a Memory Match - verified)
                    if Core.paused or Combat.busy or Core.converting or Move.travelGen then break end
                    if checkBalloon() then convert(true); break end
                    -- knocked / teleported out of the field: fly back instead of walking the pattern
                    -- from wherever we are (it walked into the cliff under Pine Tree for 12 s - verified)
                    local pp = S.position()
                    if pp and not isInField(pp, center, size, 20) then break end
                    -- keep every pattern point inside the field (sprinkler-offset presets and
                    -- bigger sizes could push the path past the edge)
                    local pt = base + off
                    local mx, mz = size.X / 2 - 6, size.Z / 2 - 6
                    pt = V(math.clamp(pt.X, center.X - mx, center.X + mx), pt.Y, math.clamp(pt.Z, center.Z - mz, center.Z + mz))
                    if os.clock() - (Core._mobWaitAt or -1e9) > 60 and mobsIn(center, size) then
                        clearMobs(center, size)
                        if not live() or Core.paused or Combat.busy or Core.farmField() ~= fld
                            or (Cfg.autoConvert and S.bagFull(Cfg.convertAt)) then break end
                    end
                    local trip = Move._gen
                    if Cfg.useSprinkler and not Combat.antPlaying then
                        local function ready()
                            return live() and not Core.paused and not Combat.busy and not Combat.antPlaying
                                and not Core.converting and not Move.travelGen and Move._gen == trip
                                and Core.farmField() == fld and not fireflyTarget() and S.alive()
                                and not (Cfg.autoConvert and S.bagFull(Cfg.convertAt))
                        end
                        if Sprinklers.step(fld, center, size, start, walkStep, ready) and not ready() then break end
                    end
                    walkStep(pt)
                    if not live() or Core.paused or Combat.busy or Core.converting or Move.travelGen or Move._gen ~= trip then break end
                    if not Core.roboRound and Motion.threat(fld) then break end
                    local customOrder=Cfg.flags.farmCustomOrder and not Core.roboRound and not Combat.antPlaying
                    if customOrder then
                        local function ready()
                            return live() and not Core.paused and not Combat.busy and not Core.converting
                                and not Move.travelGen and Move._gen==trip and S.alive()
                                and Core.farmField()==fld and not S.bagFull(Cfg.convertAt)
                                and not Combat.antPlaying and not Core.roboRound
                        end
                        local function event(fn) return function() fn(center,size) end end
                        local completed,err=Priorities.run(Cfg.flags.farmOrder,{
                            Tokens=function() collectNearby(false,"normal") end,
                            ["Duped Tokens"]=function() collectNearby(false,"duped") end,
                            Bubbles=function() collectBubbles(center,size) end,
                            Coconuts=event(Ev.coconuts),Crosshairs=event(Ev.crosshairs),
                            ["Fuzzy Bombs"]=event(Ev.fuzzy),Showers=event(Ev.showers),["Puppy Ball"]=event(Ev.puppyball),
                        },ready)
                        if err then Core.lastError=err; warn("[Astra] "..err) end
                        if not completed then break end
                    elseif not Core.roboRound and not Combat.antPlaying and not S.bagFull(Cfg.convertAt) then
                        collectNearby(false)
                        if not live() or Core.paused or Combat.busy or Core.converting or Move.travelGen or Move._gen~=trip then break end
                    end
                    if not customOrder then
                        collectBubbles(center, size) -- bubbles inside this field only
                        Ev.step(center, size) -- coconuts / crosshairs / fuzzy bombs
                    end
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
                -- Enter at the first sprinkler spot. Placement runs inside the field loop
                -- so it also works on resume and after an equipment change.
                local off = sprinklerSpot(cfg)
                if not live() then break end   -- farm turned off meanwhile: don't fly anywhere any more
                -- something took the character since the top of this loop (planting, Memory Match, a fight):
                -- a flight from here cancelled theirs, so the planter flew towards Spider Field every 45 s
                -- and got pulled back to the farm field halfway (verified: "could not plant" over and over)
                if Core.paused or Combat.busy or Core.converting then task.wait(0.2); continue end
                if Move.travelGen then task.wait(0.25); continue end
                if Cfg.autoConvert and Cfg.convertMode ~= "Converter" and S.bagFull(Cfg.convertAt)
                    and not Core.roboRound and not Combat.fieldOverride and not Combat.snail and S.hivePosition() then
                    convert()
                    task.wait(0.5)
                    continue
                end
                if Move.rec then pcall(Move.rec, ("farm -> field %s"):format(tostring(fld))) end
                if not Move.tweenTo(center + off) then
                    -- Let other tasks take over instead of restarting a failed trip every frame.
                    task.wait(2)
                    continue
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
    warn("[Astra] " .. Core.lastError)
end
function Core.start()
    if Core.stopped then return end
    if live() then return end
    task.spawn(function()
        while true do
            local ok, err = pcall(Core.run)
            if ok or not Core.running or (getgenv and getgenv().AstraSID ~= SID) then break end
            Core.converting = false
            noteError("farm", err)
            pcall(function() local _, root = S.char(); local bv = root and root:FindFirstChild("KSMove"); if bv then bv:Destroy() end end)
            task.wait(2)
            if not Core.running then break end
        end
    end)
end
function Core.stop()
    Core.running, Core.waitingForFireflies = false, false
    Fireflies.reset()
end
function Core.unload()
    Core.stopped,Core.farmOn=true,false
    Core.running=false
    pcall(Core.stop)
    pcall(Combat.stop)
    pcall(Move.halt,true)
    pcall(Speed.stop)
    if Core.anomalyScope then pcall(Core.anomalyScope.close) end
    if Core.guardScope then pcall(Core.guardScope.close) end
    if getgenv and getgenv().AstraSID==SID then
        local env=getgenv();local ended={};env.AstraSID,env.PollenixSID=ended,ended
    end
end
function Core.toggle(on)
    if on and Core.stopped then return end
    Core.farmOn, Cfg.flags._farmWasOn = on, on == true
    if on then Core.start() else Core.stop() end
    if Core.checkpoint then pcall(Core.checkpoint) end
end
-- Robo Bear rounds are played by the farm loop even with Auto Farm OFF: start it for the
-- round, stop it again afterwards (unless you have Auto Farm on yourself)
loop(function()
    while (not getgenv or getgenv().AstraSID == SID) do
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



-- boosted field, refreshed every 5 s for the farm loop's field choice
loop(function()
    while (not getgenv or getgenv().AstraSID == SID) do
        Core._boostField = Core.boostedField()
        task.wait(5)
    end
end)

-- ===== the rest of the core lives in its own files (same behaviour, just smaller files) =====
-- they get the core's state and helpers through ctx
local ctx = {
    SID = SID, Core = Core, Cfg = Cfg, S = S, A = A, Move = Move, Combat = Combat, Hive = Hive, Tok = Tok,
    Robo = Robo, loop = loop, live = live, hookEvent = hookEvent, fieldInfo = fieldInfo, isInField = isInField,
    nearestNamed = nearestNamed, isToken = isToken, moveTo = moveTo, NPCS = NPCS, NECTAR_FIELDS = NECTAR_FIELDS,
}
for _, part in ipairs({ "core_guard", "core_workers", "core_planters", "core_memorymatch", "core_quests", "core_anomalies" }) do
    local ok, err = pcall(function() req(part)(ctx) end)
    if not ok then
        Core.lastError = os.date("%H:%M ") .. part .. ": " .. tostring(err)
        warn("[Astra] " .. Core.lastError)
    end
end

return Core
end
