-- Boss travel uses exact root coordinates. Keep the two high approaches
-- inside their encounter volumes so the game does not reset the fight.
return function()
local F = {}

function F.corner(shrine, target)
    -- The outer Stage is rotated and shares its name with the small inner one.
    local stage
    for _, part in ipairs(shrine and shrine:GetChildren() or {}) do
        if part.Name == "Stage" and part:IsA("BasePart")
            and (not stage or part.Size.X * part.Size.Z > stage.Size.X * stage.Size.Z) then
            stage = part
        end
    end
    if not stage then return nil end
    local offset = stage.CFrame:PointToObjectSpace(target)
    local half = stage.Size / 2
    return stage.CFrame:PointToWorldSpace(Vector3.new(
        math.sign(offset.X) * (half.X - 3), half.Y + 3, math.sign(offset.Z) * (half.Z - 3)))
end

function F.crab(field, territory, shrine, from, crab)
    local c, half = field.Position, field.Size / 2
    local height = territory and territory.Position.Y + territory.Size.Y / 2 - 7 or c.Y + 41
    local p = crab or c
    local goal = Vector3.new(math.clamp(p.X, c.X-half.X+9, c.X+half.X-9), height,
        math.clamp(p.Z, c.Z-half.Z+9, c.Z+half.Z-9))
    if math.abs(from.X-c.X) <= half.X and math.abs(from.Z-c.Z) <= half.Z then
        -- Already fighting: climb in place first if knocked down.
        if from.Y < height - 5 then return goal, Vector3.new(from.X, height, from.Z) end
        return goal
    end
    local via = F.corner(shrine, c) or Vector3.new(-441, 138, 458)
    return goal, via
end

function F.tunnel(territory, bear, radius)
    local c, half = territory.Position, territory.Size / 2
    -- The physical ceiling slopes from Y=29.3 to 28.4, below the territory top.
    local y = math.min(25, c.Y + half.Y - 5)
    local lo, hi = c.X-half.X+8, c.X+half.X-8
    if not bear then return Vector3.new(lo+55, y, c.Z) end
    -- Stay clear of its vertical spawn path until it has fallen past us.
    local gap = (radius or 15) + 6
    local rise = math.max(0, y - bear.Y)
    local ahead = math.sqrt(math.max(0, gap*gap - rise*rise))
    local x = bear.X + ahead
    if x > hi then x = bear.X - ahead end
    return Vector3.new(math.clamp(x, lo, hi), y, c.Z)
end

return F
end
