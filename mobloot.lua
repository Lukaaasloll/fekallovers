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

return function(center, size)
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
        if time == -math.huge or not token.Parent or token.Transparency >= 0.95 then return false end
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
        local deadline, tries = os.clock() + 12, {}
        while active() and os.clock() < deadline do
            local here = S.position()
            if not here then break end
            scan(os.clock())
            local best, nearest
            for token, time in pairs(born) do
                if (tries[token] or 0) < 2 and matches(token, time) then
                    local d = distance(here, token.Position)
                    if not nearest or d < nearest then
                        local hit = motion and motion.blocked(here, token.Position)
                        if hit then
                            tries[token] = 2
                            motion.skip(token.Position, hit)
                        else
                            best, nearest = token, d
                        end
                    end
                end
            end
            if best then
                tries[best] = (tries[best] or 0) + 1
                if motion then motion.mark("drop " .. tostring(Tok.name(best) or "item"), best.Position) end
                moveTo(best.Position)
                local progress, closest = os.clock(), nearest
                local stop = math.min(deadline, os.clock() + 2.5)
                while best.Parent and active() and os.clock() < stop do
                    if os.clock() - deaths[#deaths].time < 2.5 then scan(os.clock()) end
                    local pos = S.position()
                    if not pos then break end
                    local remaining = distance(pos, best.Position)
                    if remaining <= 3 then tries[best] = 2; break end
                    if remaining < closest - 0.5 then
                        progress, closest = os.clock(), remaining
                    elseif os.clock() - progress > 0.8 then
                        tries[best] = 2
                        if motion then motion.skip(best.Position, "no progress") end
                        moveTo(pos)
                        break
                    end
                    task.wait(0.06)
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
