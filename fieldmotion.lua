-- Local farm movement only. Never take control from a trip, combat or a hive visit.
return function(req)
local S, Move = req("state"), req("movement")
local Report = req("nightreport")
local D = { attempts = 0, skipped = 0, adjusted = 0 }
-- Shared by farming, firefly selection and pattern walking. Intentional
-- boss fights have their own movement owner and never consult this filter.
local hazards, nextScan = {}, 0
function D.threat(field)
    local now = os.clock()
    if now >= nextScan then
        nextScan = now + 1
        local monsters = workspace:FindFirstChild("Monsters")
        local zones = workspace:FindFirstChild("FlowerZones")
        for _,mob in ipairs(monsters and monsters:GetChildren() or {}) do
            local mondo = mob.Name:find("Mondo Chick",1,true)
            if not mondo and not mob.Name:find("Vicious Bee",1,true) then continue end
            local hum = mob:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health <= 0 then continue end
            local part = mob:FindFirstChild("HumanoidRootPart") or mob.PrimaryPart
            if not part then continue end
            if mondo then
                -- Mondo roams past the field edges. Never block the fields below it.
                hazards["Mountain Top Field"] = {name="Mondo Chick", untilT=now+8}
            else
                for _,zone in ipairs(zones and zones:GetChildren() or {}) do
                    if zone:IsA("BasePart") then
                        local p, c, size = part.Position, zone.Position, zone.Size
                        if math.abs(p.Y-c.Y) < 45 and math.abs(p.X-c.X) <= size.X/2+6
                            and math.abs(p.Z-c.Z) <= size.Z/2+6 then
                            hazards[zone.Name] = {name="Vicious Bee", untilT=now+8}
                        end
                    end
                end
            end
        end
    end
    local hazard = hazards[field]
    return hazard and now < hazard.untilT and hazard.name or nil
end
local samples, lastWrite, target, phase = {}, -math.huge, nil, nil
local function vec(p)
    return p and ("%.1f,%.1f,%.1f"):format(p.X,p.Y,p.Z) or "-"
end
local function cast(p, goal)
    if not p or not goal then return end
    local folders = {}
    for _, name in ipairs({"FieldDecos","Decorations"}) do
        local folder = workspace:FindFirstChild(name)
        if folder then folders[#folders+1] = folder end
    end
    if #folders == 0 then return end
    local delta = Vector3.new(goal.X-p.X, 0, goal.Z-p.Z)
    if delta.Magnitude < 0.1 or delta.Magnitude > 250 then return end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = folders
    params.RespectCanCollide = true
    local hit = workspace:Spherecast(p, 1.6, delta, params)
    return hit and hit.Instance.Name
end
function D.blocked(p, goal)
    local ok, hit = pcall(cast, p, goal)
    if ok then return hit end
end
function D.mark(kind, goal)
    phase, target = kind, goal
end
function D.sample(core, combat)
    local p = S.position()
    local mode = combat.busy and "combat" or core.converting and "convert" or core.paused and "paused"
        or Move.travelGen and "travel" or core.waitingForFireflies and "fireflies" or phase or "farm"
    local now = os.clock()
    while samples[1] and now - samples[1].at > 30 do table.remove(samples, 1) end
    local _,_,hum = S.char()
    samples[#samples+1] = {at=now, text=("%s %s %s pos=%s goal=%s walk=%s trip=%s"):format(
        os.date("%X"), tostring(core.targetField), mode, vec(p), vec(target), vec(hum and hum.WalkToPoint), tostring(Move._gen))}
end
function D.incident(reason, goal, obstacle)
    goal = goal or target
    D.last = os.date("%X") .. " " .. reason .. " goal=" .. vec(goal)
        .. " obstacle=" .. tostring(obstacle or D.blocked(S.position(), goal) or "unknown")
    if os.clock() - lastWrite < 5 or not writefile then return end
    lastWrite = os.clock()
    pcall(function()
        local lines = {D.last}
        for _, row in ipairs(samples) do
            if os.clock()-row.at <= 30 then lines[#lines+1] = row.text end
        end
        local tag = getgenv and getgenv().PollenixAcctTag or ""
        writefile("Pollenix_bridge/field_issue" .. tag .. ".txt", table.concat(lines, "\n"))
    end)
end
function D.event(field, metric, amount)
    Report.record("fields", field, metric, amount)
end
function D.skip(goal, hit, field)
    D.skipped += 1
    D.event(field, "skipped")
    D.incident("skipped drop", goal, hit)
end
-- Remember repeated stalls, including decorations not returned by the spherecast.
-- Limit the history and age it out so a transient obstruction can clear.
local stalls = {}
function D.stall(field, p)
    D.attempts += 1
    D.event(field, "attempts")
    local now = os.clock()
    for _,s in ipairs(stalls) do
        if s.field == field and s.untilT > now and (s.x-p.X)^2+(s.z-p.Z)^2 <= 25 then
            s.repeated, s.untilT = true, now + 120
            return
        end
    end
    if #stalls >= 20 then table.remove(stalls, 1) end
    stalls[#stalls+1] = {field=field,x=p.X,z=p.Z,untilT=now+120}
end
local function known(field, p, q)
    local dx,dz = q.X-p.X,q.Z-p.Z
    local length2 = dx*dx+dz*dz
    if length2 < 1 then return false end
    local now = os.clock()
    for _,s in ipairs(stalls) do
        if s.repeated and s.field == field and s.untilT > now then
            local t = ((s.x-p.X)*dx+(s.z-p.Z)*dz)/length2
            if t > 0 then
                t = math.min(t,1)
                if (p.X+t*dx-s.x)^2+(p.Z+t*dz-s.z)^2 < 25 then return true end
            end
        end
    end
    return false
end
-- Move only the obstructed step. A neighbouring stripe can be clear even when
-- a mushroom covers the original destination. Never shift a drop or a boss target.
function D.patternPoint(p, goal, box, field)
    if not p or not box or not (known(field,p,goal) or D.blocked(p,goal)) then return goal end
    local c, size = box[1], box[2]
    local dx,dz = goal.X-p.X,goal.Z-p.Z
    local dist = math.sqrt(dx*dx+dz*dz)
    if dist <= 4 then return goal end
    for _, offset in ipairs({8,-8,14,-14,20,-20}) do
        local q = Vector3.new(goal.X-dz*offset/dist,goal.Y,goal.Z+dx*offset/dist)
        if math.abs(q.X-c.X) <= size.X/2-6 and math.abs(q.Z-c.Z) <= size.Z/2-6
            and not known(field,p,q) and not D.blocked(p,q) then
            D.adjusted += 1
            D.event(field, "adjusted")
            return q
        end
    end
    return goal
end

-- A character can settle just outside the regular four-stud radius. Require
-- a short stationary period so nearby stripes are still walked at normal speed.
function D.arrived(distance, stationary)
    return distance <= 4 or (distance <= 6 and stationary >= 0.4)
end
-- Only sidestep on the current field, testing both legs against solid decorations.
function D.side(p, goal, box, allowClose)
    if not box then return end
    local c, size = box[1], box[2]
    local dx,dz = goal.X-p.X,goal.Z-p.Z
    local dist = math.sqrt(dx*dx+dz*dz)
    if dist < 1 then
        if not allowClose then return end
        -- Standing directly under a landing item: step off it, then cross back.
        dx,dz,dist = 1,0,1
    end
    for _, offset in ipairs({7,-7,13,-13}) do
        local q = Vector3.new(p.X-dz*offset/dist, p.Y, p.Z+dx*offset/dist)
        if math.abs(q.X-c.X) <= size.X/2-4 and math.abs(q.Z-c.Z) <= size.Z/2-4
            and not D.blocked(p,q) and not D.blocked(q,goal) then return q end
    end
end
return D
end
