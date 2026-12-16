-- Horizontal spacing for ordinary field mobs. Keep jumping and let the bees attack.
return function()
local MIN, IDEAL, MAX = 14, 19, 24
local function distance(x, z, m)
    local dx, dz = x - m.X, z - m.Z
    return math.sqrt(dx*dx + dz*dz)
end

return function(p, mobs, center, size, approach)
    local nearest, gap
    for _, m in ipairs(mobs) do
        local d = distance(p.X, p.Z, m)
        if not gap or d < gap then gap, nearest = d, m end
    end
    if not nearest or (gap >= MIN and (not approach or gap <= MAX)) then return end
    local mx, mz = size.X / 2 - 5, size.Z / 2 - 5
    local function clamp(x, z)
        return math.clamp(x, center.X - mx, center.X + mx), math.clamp(z, center.Z - mz, center.Z + mz)
    end
    if gap > MAX then
        local x, z = clamp(nearest.X + (p.X - nearest.X)*IDEAL/gap, nearest.Z + (p.Z - nearest.Z)*IDEAL/gap)
        return Vector3.new(x, p.Y, z)
    end

    -- At an edge a straight retreat may be impossible. Check side steps too,
    -- scoring the whole path so we don't run through a second mob.
    local best, score
    local away = math.atan2(p.Z - nearest.Z, p.X - nearest.X)
    for i = 0, 15 do
        local angle = away + i * math.pi / 8
        local x, z = clamp(p.X + math.cos(angle)*(IDEAL-gap), p.Z + math.sin(angle)*(IDEAL-gap))
        local dx, dz = x - p.X, z - p.Z
        local len2 = dx*dx + dz*dz
        if len2 > 1 then
            local clearance, path = math.huge, gap
            for _, m in ipairs(mobs) do
                local t = math.clamp(((m.X-p.X)*dx + (m.Z-p.Z)*dz) / len2, 0, 1)
                path = math.min(path, distance(p.X + dx*t, p.Z + dz*t, m))
                clearance = math.min(clearance, distance(x, z, m))
            end
            local value = clearance - 3 * (gap - path)
            if not score or value > score then
                best, score = Vector3.new(x, p.Y, z), value
            end
        end
    end
    return best
end
end
