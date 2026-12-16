-- A short diversion owned by the farm loop. No second movement worker.
return function(req)
local S, Move, Tok = req("state"), req("movement"), req("tokens")
local lighting = game:GetService("Lighting")
local F = {}
local recent, ignore = {}, setmetatable({}, { __mode = "k" })
local nextScan, nextTrip, lastField = 0, 0, nil
local DROP_LIFETIME = 8

function F.reset()
    if not lastField and nextScan == 0 then return end
    nextScan, nextTrip, lastField = 0, 0, nil
    table.clear(recent)
    table.clear(ignore)
end

local function inside(p, zone)
    local d = p - zone.Position
    return math.abs(d.Y) <= 12 and math.abs(d.X) <= zone.Size.X / 2 + 2
        and math.abs(d.Z) <= zone.Size.Z / 2 + 2
end

-- Keep the last landing spots briefly. Drops appear after the swarm takes off.
function F.find(safeField, isToken)
    local hour = lighting.ClockTime
    if hour >= 5 and hour < 19 then
        F.reset()
        return
    end
    local now = os.clock()
    if now < nextScan then return end
    local here = S.position()
    local zones = workspace:FindFirstChild("FlowerZones")
    if not here or not zones then return end
    local best, score
    local function consider(part, zone, rank)
        local d = (part.Position - here).Magnitude + rank
        if zone == lastField then d = d - 35 end
        if (not score or d < score) and safeField(zone.Name) then
            best, score = {part = part, zone = zone, drop = rank < 0}, d
        end
    end

    local fields = zones:GetChildren()
    for _, folder in ipairs({"NPCBees", "FlyingEntities"}) do
        local group = workspace:FindFirstChild(folder)
        for _, obj in ipairs(group and group:GetChildren() or {}) do
            if obj.Name == "Firefly" then
                local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
                if part then
                    for _, zone in ipairs(fields) do
                        if zone:IsA("BasePart") and inside(part.Position, zone) then
                            if inside(here, zone) then
                                recent[part] = {pos = part.Position, zone = zone, untilT = now + DROP_LIFETIME}
                            end
                            if now >= (ignore[part] or 0) then consider(part, zone, 0) end
                            break
                        end
                    end
                end
            end
        end
    end
    for part, spot in pairs(recent) do
        if now > spot.untilT or not inside(here, spot.zone) then recent[part] = nil end
    end
    local drops = next(recent) and workspace:FindFirstChild("Collectibles")
    for _, token in ipairs(drops and drops:GetChildren() or {}) do
        if isToken(token) and now >= (ignore[token] or 0) then
            local name = Tok.name(token)
            for _, spot in pairs(recent) do
                if inside(token.Position, spot.zone) and (token.Position - spot.pos).Magnitude <= 17 then
                    if name == "Moon Charm" or not name or Tok.items[name] then
                        consider(token, spot.zone, name == "Moon Charm" and -300 or -45)
                    end
                    break
                end
            end
        end
    end
    -- Keep the field for the whole night, even if the swarm briefly despawns.
    -- A new landing takes priority. A hazardous or closed field is never held.
    if not best and lastField and lastField.Parent and safeField(lastField.Name) then
        return {zone = lastField}
    end
    if not best then lastField, nextScan = nil, now + 0.4 end
    return best
end

function F.step(target, canRun, moveTo)
    local zone, part = target.zone, target.part
    local here = S.position()
    if not here or (part and not part.Parent) or not canRun() then return end
    local pos = part and part.Position or zone.Position
    lastField = zone
    if not inside(here, zone) then
        if os.clock() < nextTrip then task.wait(0.2); return end
        nextTrip = os.clock() + 2
        -- Fly directly to the landing, without changing the saved Walk method.
        if not Move.fly(Vector3.new(pos.X, zone.Position.Y, pos.Z)) then
            nextTrip = os.clock() + 3
        end
        return
    end
    if not part then task.wait(0.2); return end
    local trip = Move._gen
    local deadline = os.clock() + 2
    moveTo(pos)
    while canRun() and trip == Move._gen and part.Parent and os.clock() < deadline do
        local p = S.position()
        if not p or not inside(p, zone) or (part.Position - pos).Magnitude > 5 then break end
        local dx, dz = p.X - pos.X, p.Z - pos.Z
        if dx*dx + dz*dz <= 4 then break end
        task.wait(0.07)
    end
    ignore[part] = os.clock() + (target.drop and 1 or 1.8)
end
return F
end
