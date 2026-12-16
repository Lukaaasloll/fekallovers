-- core_workers.lua — live toggled workers: dig, wind shrine, ant pass, items, dispensers & boosters, stickers, auto face, dapper, print, hive balloon, TP to rares, field dice, default mask, blender
-- (split out of core.lua; shares the core's state and helpers through ctx, see the end of core.lua)
return function(req) return function(ctx)
local loop, SID, Cfg, S, A, Core, Hive, fieldInfo, isInField, nearestNamed, Combat, Move, live, isToken, Tok, moveTo, hookEvent = ctx.loop, ctx.SID, ctx.Cfg, ctx.S, ctx.A, ctx.Core, ctx.Hive, ctx.fieldInfo, ctx.isInField, ctx.nearestNamed, ctx.Combat, ctx.Move, ctx.live, ctx.isToken, ctx.Tok, ctx.moveTo, ctx.hookEvent

-- ===== live toggled workers (independent of the main farm loop) =====

-- Auto Dig: constant ToolCollect (only while alive, to avoid collector errors off-field)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        -- clicking is off while something else needs the mouse (Memory Match board, menus of the game)
        A.digAnim = not Core.paused
        if Cfg.flags.autodig and S.alive() then pcall(A.collect) end
        task.wait(0.3)
    end
end)

-- Wind Shrine: trigger + donate the selected item (captured: WindShrineTrigger / WindShrineDonation)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        -- once an hour (the shrine's own cooldown); item keys have no spaces ("Sunflower Seed" -> "SunflowerSeed")
        if Cfg.flags.donatewind and A.allowedMaterial(Cfg.flags.donateItem) and os.clock() - (Core._lastDonate or -1e9) > 3600 then
            Core._lastDonate = os.clock()
            local key = tostring(Cfg.flags.donateItem):gsub("%s+", "")
            pcall(A.windShrineTrigger); task.wait(0.3)
            pcall(A.windShrineDonate, key, math.max(1, tonumber(Cfg.flags.donateQty) or 1))
        end
        task.wait(30)
    end
end)

-- Speed up Blender with Tickets (asked for 16.12): the game's own "Speed Up for N Tickets" button
-- (BlenderCommand SpeedUpOrder). Only with the switch on, never below "Keep Tickets", and never more than
-- "Max Tickets per Blender speed-up" for one order. The finished order is collected by Auto Blender /
-- Item Goals as before (StopOrder once it's done).
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.tkBlender then
            pcall(function()
                local st = Hive.stats(5)
                local cost, left = A.blenderSpeedCost(st)
                local b = st and st.BlenderState
                local key = b and (tostring(b.Recipe) .. "/" .. tostring(b.Count) .. "/" .. tostring(b.StartTime))
                -- one speed-up per order, whatever the stats say afterwards (no paying twice)
                if cost and cost > 0 and left and left > 20 and key ~= Core._spedOrder then
                    local keep = math.max(0, tonumber(Cfg.flags.tkKeep) or 500)
                    local maxPer = math.max(1, tonumber(Cfg.flags.tkBlendMax) or 50)
                    local have = A.tickets(st)
                    if cost > maxPer then
                        Core.ticketStatus = ("Blender speed-up costs %d Tickets (max %d) - waiting"):format(cost, maxPer)
                    elseif have - cost < keep then
                        Core.ticketStatus = ("Blender speed-up costs %d Tickets, you keep %d of %d - waiting"):format(cost, keep, have)
                    else
                        Core._spedOrder = key
                        A.blendSpeedUp()
                        task.wait(2)
                        local st2 = Hive.stats(0)
                        local spent = have - A.tickets(st2)
                        Core.ticketStatus = os.date("%H:%M ") .. ("sped up the blender (%s) for %d Tickets"):format(tostring(st.BlenderState.Recipe), spent)
                    end
                end
            end)
        end
        task.wait(15)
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
-- "Discover Bees" requirements (Field Boosters: 5 blue / 5 red / 20 bee types) checked before walking there
local function toyUnlocked(d)
    local ok, res = pcall(function()
        local st = Hive.stats(60) or {}
        for _, r in ipairs(require(workspace.Toys[d].Requirements)) do
            if r.Type == "Discover Bees" then
                local n = 0
                for _, b in pairs(st.DiscoveredBees or {}) do
                    if not r.Color or (Core.beeColour and Core.beeColour(tostring(b) .. "Bee") == tostring(r.Color):lower()) then n = n + 1 end
                end
                if n < (tonumber(r.Amount) or 0) then return false end
            end
        end
        return true
    end)
    return (not ok) or res ~= false
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        local pick = type(Cfg.flags.dispensers) == "table" and Cfg.flags.dispensers or nil
        local want = (Cfg.flags.autoDispensers and pick) or (Cfg.useDispensers and true) or nil
        -- fired from anywhere (no walking): the Treat / Honey / Berry / Coconut dispensers did nothing on the alt only
        -- because it wasn't in the Bee Swarm Simulator Club group (their Requirements). A toy whose use doesn't
        -- register is left alone for a while (why: below); Field Boosters' "Discover Bees" checked first.
        if want and S.alive() then
            local best
            for _, d in ipairs(A.DISPENSERS) do
                if not best and (want == true or want[d]) and os.time() - (toyTried[d] or 0) >= 300 and (Core.toyReadyIn(d) or 0) <= 0
                    and toyUnlocked(d) then best = d end
            end
            if best then
                toyTried[best] = os.time()
                local before = ((Hive.stats(0) or {}).ToyTimes or {})[best]
                pcall(A.useToy, best); task.wait(1.5)
                local after = ((Hive.stats(0) or {}).ToyTimes or {})[best]
                -- didn't take: locked. The toy says why (Requirements module): "Join Group" (Bee Swarm Simulator
                -- Club - the Treat / Honey / Berry / Coconut dispensers) can't change by farming -> left for 12 h;
                -- "Discover Bees" (boosters: 5 blue / 5 red / 20 types) -> tried again in an hour
                local why = "locked"
                if after == before then
                    local wait = 3300
                    pcall(function()
                        for _, r in ipairs(require(workspace.Toys[best].Requirements)) do
                            if r.Type == "Join Group" then wait = 43200; why = "needs the " .. tostring(r.Group) .. " group"
                            elseif r.Type == "Discover Bees" then why = ("needs %d %sbee types"):format(tonumber(r.Amount) or 0, r.Color and (r.Color .. " ") or "") end
                        end
                    end)
                    toyTried[best] = os.time() + wait
                end
                Core.dispenserStatus = os.date("%H:%M ") .. best .. (after ~= before and " used" or (" didn't work (" .. why .. ")"))
            end
        end
        task.wait(15)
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
        local center, size = fieldInfo(Core.targetField or Cfg.field)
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

-- Auto Claim Badges: a badge tier you have reached (Bamboo Badge - Junior, ...) is claimed like pressing its
-- button in the Badges menu (Badges.ClientCollect = BadgeEvent "Collect"; the game's GetSetData says when)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autobadges ~= false then
            pcall(function()
                local RS = game:GetService("ReplicatedStorage")
                local B = require(RS.Badges)
                local st = Hive.stats(0)
                for k, v in pairs(B.GetSets()) do
                    local name = type(k) == "string" and k or tostring(v)
                    local ok, d = pcall(B.GetSetData, name, st)
                    if ok and type(d) == "table" and d.Collectible then
                        B.ClientCollect(name)
                        Core.badgeStatus = os.date("%H:%M ") .. "claimed " .. tostring(d.TierName or name)
                        task.wait(1.5)
                    end
                end
            end)
        end
        task.wait(60)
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
                    Core.paused, Core.pauseWhat = true, "Fetching " .. n   -- pauses the farm loop while we fetch it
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
    local r = A.recipe(recipe); if not r then return fixed end
    -- how many you can afford: a Fixed order you can't pay was sent every 30 s and showed "blending"
    local eggs = (st and st.Eggs) or {}
    local n = math.huge
    for _, ing in ipairs(r.Ingredients or {}) do
        n = math.min(n, math.floor((tonumber(eggs[ing.Type]) or 0) / math.max(1, ing.Amount or 1)))
    end
    if n == math.huge then n = fixed end
    if method == "Fixed" then n = math.min(n, fixed) end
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
                    end
                else
                    -- queue: the ticked recipes in turn (skipping any you can't afford right now);
                    -- an old single-recipe setting still works
                    local q = {}
                    if type(Cfg.flags.blendQueueSet) == "table" then
                        for _, name in ipairs(A.RECIPES) do if Cfg.flags.blendQueueSet[name] then q[#q + 1] = name end end
                    end
                    -- nothing picked = nothing blended (it used to blend Red Extract, using up Strawberries and
                    -- Royal Jelly nobody asked for); finished orders are still collected above
                    if #q == 0 and Cfg.flags.blendQueue then q = { Cfg.flags.blendQueue } end
                    if #q == 0 then Core.blenderStatus = "nothing in the queue - tick recipes in Blender Queue" end
                    Core._blendIdx = Core._blendIdx or 0
                    local placed = false
                    for _ = 1, #q do
                        Core._blendIdx = Core._blendIdx % #q + 1
                        local recipe = q[Core._blendIdx]
                        local n = blendCount(recipe, st)
                        if n > 0 then
                            A.blend(recipe, n); Hive.stats(0)
                            Core.blenderStatus = os.date("%H:%M ") .. "blending " .. n .. "x " .. recipe
                            placed = true
                            break
                        end
                    end
                    if #q > 0 and not placed then Core.blenderStatus = "not enough materials for the queue" end
                end
            end)
        end
        task.wait(30)
    end
end)

end end
