-- core_planters.lua — nectar planter cycle (Natro Planters+ style) and auto-collect of ready planters
-- (split out of core.lua; shares the core's state and helpers through ctx, see the end of core.lua)
return function(req) return function(ctx)
local Core, NECTAR_FIELDS, Cfg, Hive, A, fieldInfo, Move, loop, SID, Combat, S = ctx.Core, ctx.NECTAR_FIELDS, ctx.Cfg, ctx.Hive, ctx.A, ctx.fieldInfo, ctx.Move, ctx.loop, ctx.SID, ctx.Combat, ctx.S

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
-- nectar bonus of each planter (wiki / Natro planter tables); ties go to the stronger planter (later in BASE)
local NECTAR_BONUS = {
    ["Planter Of Plenty"] = { Comforting = 1.5, Motivating = 1.5, Satisfying = 1.5, Refreshing = 1.5, Invigorating = 1.5 },
    ["Petal Planter"] = { Satisfying = 1.5, Comforting = 1.5 },
    ["Heat-Treated Planter"] = { Invigorating = 1.4, Motivating = 1.4 },
    ["Hydroponic Planter"] = { Refreshing = 1.4, Comforting = 1.4 },
    ["Pesticide Planter"] = { Motivating = 1.3, Satisfying = 1.3 },
    ["Tacky Planter"] = { Satisfying = 1.25, Comforting = 1.25 },
    ["Red Clay Planter"] = { Invigorating = 1.2, Satisfying = 1.2 },
    ["Blue Clay Planter"] = { Refreshing = 1.2, Comforting = 1.2 },
    ["Candy Planter"] = { Motivating = 1.2 },
}
local BASE = { "Plastic Planter", "Candy Planter", "Red Clay Planter", "Blue Clay Planter", "Tacky Planter",
    "Pesticide Planter", "Heat-Treated Planter", "Hydroponic Planter", "Petal Planter", "Planter Of Plenty" }
local function planterScore(n, nectar)
    local b = NECTAR_BONUS[n] and NECTAR_BONUS[n][nectar] or 1
    local r = 0
    for i, x in ipairs(BASE) do if x == n then r = i end end
    return b * 100 + r
end
Core.planterScore = planterScore
local function plantFor(nectar, mine)
    local f = Cfg.flags
    local allowedF = setOf(f.allowedFields)
    local taken = {}
    for _, pl in ipairs(mine) do local z = zoneAt(pl.pos); if z then taken[z] = true end end
    local field, bestDist
    local pos = S.position()
    for _, fn in ipairs(NECTAR_FIELDS[nectar]) do
        -- only fields your bee count has unlocked (a 17-bee alt was sent towards Coconut / Pepper)
        if (not allowedF or allowedF[fn]) and not taken[fn] and Core.fieldOpen(fn) then
            local center = fieldInfo(fn)
            if center then
                local dist = pos and (center-pos).Magnitude or 0
                if not bestDist or dist < bestDist then field, bestDist = fn, dist end
            end
        end
    end
    if not field then return false, "no allowed free field for " .. nectar end
    local allowedP = setOf(f.allowedPlanters)
    local st = Hive.stats(30)
    local eggs = (st and st.Eggs) or {}
    local out = {}
    for _, pl in ipairs(mine) do out[tostring(pl.type) .. " Planter"] = true end
    -- the best planter you own for this nectar (was: the first in the list = the weakest, e.g. Plastic)
    local pick, best
    for _, n in ipairs(A.PLANTERS) do
        local ok = (allowedP and allowedP[n]) or (not allowedP and not (A.CONSUMABLE_PLANTERS or {})[n])
        if ok and not out[n] and (tonumber(eggs[A.planterKey(n)]) or 0) > 0 then
            local sc = planterScore(n, nectar)
            if not best or sc > best then pick, best = n, sc end
        end
    end
    if not pick then return false, "no allowed planter left" end
    local center = fieldInfo(field)
    if not center then return false, "unknown field " .. field end
    Core.paused, Core.pauseWhat = true, "Planting " .. pick .. " in " .. field
    local okRun = pcall(function()
        if zoneAt(S.position()) ~= field and not Move.tweenTo(center) then return end
        task.wait(0.6)
        if Combat.busy or not f.autoplanters or zoneAt(S.position()) ~= field then return end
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
            table.sort(want, function(a, b)
                local x, y = tonumber(Cfg.flags["prio_" .. a]) or 5, tonumber(Cfg.flags["prio_" .. b]) or 5
                if x ~= y then return x < y end
                local da = (tonumber(Cfg.flags["min_" .. a]) or 80) - (lv[a] or 0)
                local db = (tonumber(Cfg.flags["min_" .. b]) or 80) - (lv[b] or 0)
                if da ~= db then return da > db end
                return a < b
            end)
            if #mine < 3 and not Move.travelGen then
                for _, nectar in ipairs(want) do
                    local ok, why = plantFor(nectar, mine)
                    if ok or not why then break end
                    Core.planterStatus = os.date("%H:%M ") .. why
                end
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

end end
