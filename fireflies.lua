-- A short diversion owned by the farm loop. No second movement worker.
return function(req)
local S, Move, Tok = req("state"), req("movement"), req("tokens")
local lighting = game:GetService("Lighting")
local F = {}
local recent, ignore = {}, setmetatable({}, { __mode = "k" })
local nextScan, nextTrip, lastField, waitUntil = 0, 0, nil, 0
local SWARM_GRACE = 8 -- the swarm takes off between landings in the same field

local function inside(p, zone)
    local d = p - zone.Position
    return math.abs(d.Y) <= 12 and math.abs(d.X) <= zone.Size.X / 2 + 2
        and math.abs(d.Z) <= zone.Size.Z / 2 + 2
end

-- Keep the last landing spots briefly. Drops appear after the swarm takes off.
function F.find(safeField, isToken)
    local hour = lighting.ClockTime
    if hour >= 5 and hour < 19 then
        lastField = nil
        table.clear(recent)
        return
    end
    local now = os.clock()
    if now < nextScan then return end
    local here = S.position()
    local zones = workspace:FindFirstChild("FlowerZones")
    if not here or not zones then return end
    local best, score, airborne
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
                airborne = true
                local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
                if part then
                    for _, zone in ipairs(fields) do
                        if zone:IsA("BasePart") and inside(part.Position, zone) then
                            if inside(here, zone) then
                                recent[part] = {pos = part.Position, zone = zone, untilT = now + SWARM_GRACE}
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
    if not best and lastField and (now < waitUntil or (airborne and next(recent)))
        and inside(here, lastField) and safeField(lastField.Name) then
        -- Avoid a round trip to the quest field while the swarm is overhead.
        return {zone = lastField}
    end
    if not best then
        nextScan = now + 0.4
        if not next(recent) then lastField = nil end
    end
    return best
end

function F.step(target, canRun, moveTo)
    local zone, part = target.zone, target.part
    local here = S.position()
    if not here or not part or not part.Parent or not canRun() then return end
    local pos = part.Position
    lastField = zone
    if not inside(here, zone) then
        if os.clock() < nextTrip then task.wait(0.2); return end
        nextTrip = os.clock() + 2
        if not Move.tweenTo(Vector3.new(pos.X, zone.Position.Y, pos.Z)) then
            nextTrip = os.clock() + 3
        end
        return
    end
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
    if not target.drop then waitUntil = os.clock() + 1.2 end
    ignore[part] = os.clock() + (target.drop and 1 or 1.8)
end
return F
end
