-- Ordinary Auto Farm encounters. Tokens don't expose a source mob, so match
-- new item drops to a death by both time and position, not the whole field.
return function(req)
local S, Tok = req("state"), req("tokens")
local icons
local function item(token)
    local name, id = Tok.name(token)
    if name then return Tok.items[name] == true end
    if not id then return false end
    if not icons then
        icons = {}
        pcall(function()
            local types = require(game:GetService("ReplicatedStorage").EggTypes).GetTypes()
            for _, entry in pairs(types) do
                local icon = tostring(entry.Icon):match("(%d+)$")
                if icon then icons[icon] = true end
            end
        end)
    end
    return icons[id] == true
end

local function distance(a, b)
    return math.sqrt((a.X-b.X)^2 + (a.Z-b.Z)^2)
end

local common = {Honey=true,Treat=true,Blueberry=true,Strawberry=true,Pineapple=true,["Sunflower Seed"]=true}
return function(center, size, field)
    local folder = workspace:FindFirstChild("Collectibles")
    local born, watching, deaths = {}, {}, {}
    local encounter = {}
    local function scan(time)
        for _, token in ipairs(folder and folder:GetChildren() or {}) do
            if token.Name == "C" and token:IsA("BasePart") and not born[token] then
                born[token] = time
            end
        end
    end
    scan(-math.huge) -- never detour for a token that was here before this fight

    function encounter.watch(model, part, hum)
        watching[model] = {part = part, hum = hum, pos = part.Position}
    end

    function encounter.sample()
        local now = os.clock()
        for model, mob in pairs(watching) do
            if not model.Parent or not mob.part.Parent or (mob.hum and mob.hum.Health <= 0) then
                deaths[#deaths+1] = {pos = mob.pos, time = now}
                watching[model] = nil
            end
        end
        scan(now)
    end

    local function matches(token, time)
        if time == -math.huge or not Tok.available(token) then return false end
        local p = token.Position
        if math.abs(p.Y-center.Y) > 12 or math.abs(p.X-center.X) > size.X/2 + 3
            or math.abs(p.Z-center.Z) > size.Z/2 + 3 then return false end
        for _, death in ipairs(deaths) do
            if time >= death.time - 0.5 and time <= death.time + 2.5
                and distance(p, death.pos) <= 32 then return item(token) end
        end
        return false
    end

    function encounter.collect(active, moveTo, motion)
        if #deaths == 0 then return end
        local deadline, done = os.clock() + 12, {}
        local function event(key)
            if motion and motion.event then motion.event(field, key) end
        end
        local lastContact
        local function approach(token, waypoint)
            local limit = math.min(deadline, os.clock() + (waypoint and 0.85 or 2.5))
            local progress, closest, aim = os.clock(), math.huge, nil
            local passedAbove, corrected = false, false
            while active() and os.clock() < limit do
                if os.clock() - deaths[#deaths].time < 2.5 then scan(os.clock()) end
                local p = S.position()
                if not p or not matches(token,born[token]) then return false end
                local goal = waypoint or token.Position
                local remaining = distance(p,goal)
                if not waypoint then
                    if remaining <= 4 then
                        if p.Y-goal.Y > 5 then passedAbove=true
                        elseif math.abs(p.Y-goal.Y) <= 5 then lastContact=os.clock() end
                    elseif passedAbove and not corrected and remaining <= 12 and math.abs(p.Y-goal.Y) <= 4 then
                        -- A jump can carry us across the drop before we land.
                        -- Reissue the same destination once, even for common drops.
                        aim, closest, corrected = nil, math.huge, true
                    end
                end
                if waypoint and remaining < 2.5 then return true end
                if not aim or distance(goal,aim) > 0.75 or math.abs(goal.Y-aim.Y)>2 then
                    aim = goal
                    moveTo(goal)
                end
                if remaining < closest - 0.5 then
                    progress, closest = os.clock(), remaining
                elseif os.clock() - progress > 0.8 then
                    return false
                end
                task.wait(0.06)
            end
            return false
        end
        while active() and os.clock() < deadline do
            local here = S.position()
            if not here then break end
            scan(os.clock())
            local best, nearest
            for token, time in pairs(born) do
                if not done[token] and matches(token, time) then
                    local d = distance(here, token.Position)
                    local name = Tok.name(token)
                    local priority = Tok.priority(name)
                    if priority>100 then d -= priority*100
                    elseif not common[name] then d -= 40 end
                    if not nearest or d < nearest then best, nearest = token, d end
                end
            end
            if best then
                done[best] = true
                lastContact = nil
                local name = Tok.name(best)
                if motion then motion.mark("drop " .. tostring(name or "item"), best.Position) end
                local hit = motion and motion.blocked(here, best.Position)
                if not hit then approach(best) end
                if not active() then return end
                local p, retried = S.position(), false
                if not p then return end
                if Tok.available(best) and not common[name] and motion and motion.side and os.clock()<deadline then
                    local side = motion.side(p,best.Position,{center,size},true)
                    if side then
                        retried = true
                        event("retries")
                        if approach(best,side) and active() then approach(best) end
                    elseif not hit then
                        retried = true
                        event("retries")
                        approach(best)
                    end
                end
                if not active() then return end
                p = S.position()
                if not p then return end
                -- At 60 studs/s we may be past the token when its pickup
                -- animation starts. Still require recent contact or proximity.
                if Tok.available(best) then
                    if motion then motion.skip(best.Position,hit or "no progress",field) end
                    moveTo(p)
                elseif (distance(p,best.Position) <= 4 and math.abs(p.Y-best.Position.Y) <= 5)
                    or (lastContact and os.clock()-lastContact <= 0.3) then
                    event("cleared")
                    if retried then event("retryCleared") end
                end
                task.wait(0.1)
            elseif os.clock() - deaths[#deaths].time < 2.5 then
                task.wait(0.1)
            else
                break
            end
        end
    end
    return encounter
end
end
