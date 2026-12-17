-- Local farm movement only. Never take control from a trip, combat or a hive visit.
return function(req)
local S, Move = req("state"), req("movement")
local D = { attempts = 0, skipped = 0, adjusted = 0 }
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
function D.skip(goal, hit)
    D.skipped += 1
    D.incident("skipped drop", goal, hit)
end
-- Move only the obstructed step. A neighbouring stripe can be clear even when
-- a mushroom covers the original destination. Never shift a drop or a boss target.
function D.patternPoint(p, goal, box)
    if not p or not box or not D.blocked(p,goal) then return goal end
    local c, size = box[1], box[2]
    local dx,dz = goal.X-p.X,goal.Z-p.Z
    local dist = math.sqrt(dx*dx+dz*dz)
    if dist <= 4 then return goal end
    for _, offset in ipairs({8,-8,14,-14,20,-20}) do
        local q = Vector3.new(goal.X-dz*offset/dist,goal.Y,goal.Z+dx*offset/dist)
        if math.abs(q.X-c.X) <= size.X/2-6 and math.abs(q.Z-c.Z) <= size.Z/2-6
            and not D.blocked(p,q) then
            D.adjusted += 1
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
function D.side(p, goal, box)
    if not box then return end
    local c, size = box[1], box[2]
    local dx,dz = goal.X-p.X,goal.Z-p.Z
    local dist = math.sqrt(dx*dx+dz*dz)
    if dist < 1 then return end
    for _, offset in ipairs({7,-7,13,-13}) do
        local q = Vector3.new(p.X-dz*offset/dist, p.Y, p.Z+dx*offset/dist)
        if math.abs(q.X-c.X) <= size.X/2-4 and math.abs(q.Z-c.Z) <= size.Z/2-4
            and not D.blocked(p,q) and not D.blocked(q,goal) then return q end
    end
end
return D
end
