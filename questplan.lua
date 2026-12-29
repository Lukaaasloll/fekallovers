-- Event quests from earlier seasons can remain in Quests.Active. Use the
-- game's deadlines instead of guessing this season's dates from quest names.
return function()
local Q = {}
-- Carry the per-client timers forward on a hot reload. Older versions kept
-- them private, so allow one full purchase interval during that migration.
function Q.cooldowns(previous)
    if not previous then return {} end
    return previous.questUsed or {buytreat=os.clock()}
end

function Q.reserve(used,name)
    local key = name:find("^buytreat:") and "buytreat" or name
    local interval = key=="buytreat" and 900 or key:find("^feed:") and 300 or 60
    local now = os.clock()
    if used[key] and now-used[key] < interval then return false end
    used[key] = now
    return true
end

function Q.publishField(core, field, goo, ready)
    core.questField, core.gooField, core.questFieldReady = field, goo, ready
    if not field or not ready then core.fieldTurn=nil end
end

-- Only score reachable, named candidates. A colour task can share a field
-- with a location task when that field actually grows the requested colour.
function Q.choose(goals, current, itemField, inspect)
    local best, seen = nil, {}
    -- The ingredient field may satisfy a colour task even when no task
    -- names it. Never count the ingredient alone as a quest.
    for i=1,#goals+1 do
        local field = i<=#goals and goals[i].field or itemField
        if not field or seen[field] then continue end
        seen[field] = true
        local distance, colours = inspect(field)
        if not distance then continue end
        local row = {field=field, distance=distance, count=0, preferred=false}
        for _,goal in ipairs(goals) do
            if goal.field==field or (goal.colour and colours[goal.colour]) then
                row.count+=1
                if goal.cost and (not row.cost or goal.cost < row.cost) then row.cost = goal.cost; row.easiest = goal.desc;row.easiestSource=goal.source end
                if goal.goo then row.goo=field end
                if goal.source and goal.source.pinned then row.pinned=true;row.task=goal.desc;row.source=goal.source
                elseif not row.pinned and (not row.task or (goal.preferred and not row.preferred)) then row.task=goal.desc;row.source=goal.source end
                if goal.preferred then row.preferred=true end
            end
        end
        if row.count==0 then continue end
        -- Respect the selected NPC. Prefer a shared destination over a
        -- separate trip when at least as many quests progress there.
        local function better()
            if not best then return true end
            if (row.pinned and true or false)~=(best.pinned and true or false) then return row.pinned end
            if row.preferred~=best.preferred then return row.preferred end
            -- easiest first (asked 26.12): the field whose closest-to-done task is smallest
            if row.cost and best.cost and row.cost~=best.cost then return row.cost<best.cost end
            if itemField and row.count~=best.count then return row.count>best.count end
            if field==itemField or best.field==itemField then return field==itemField end
            if field==current or best.field==current then return field==current end
            if row.count~=best.count then return row.count>best.count end
            if distance~=best.distance then return distance<best.distance end
            return field<best.field
        end
        if row.easiest and not row.pinned and (not row.preferred or row.task==nil) then row.task = row.easiest;row.source=row.easiestSource end
        if better() then best=row end
    end
    if best then return best.field,best.goo,best.task,best.source end
end

-- A route can spend hours collecting a single ingredient. Give a conflicting
-- quest ten minutes of gathering, then the route five. Sample only time
-- actually spent farming the selected field, excluding trips and combat.
function Q.balance(core, flags, gathering, now)
    local q, g = core.questField, core.goalField
    if not flags.itemGoalByRoute or not flags.itemGoalOn or not q or not g or q==g then
        core.fieldTurn=nil
        return
    end
    local t=core.fieldTurn
    if not t or t.goal~=flags.itemGoal then
        t={goal=flags.itemGoal, seconds=0, route=false}
        core.fieldTurn=t
    end
    local target=t.route and g or q
    if gathering==target and t.lastField==target then
        t.seconds+=math.clamp(now-t.last,0,6)
    end
    t.last,t.lastField=now,gathering
    if t.seconds >= (t.route and 300 or 600) then
        t.route,t.seconds,t.lastField=not t.route,0,nil
    end
end

-- On resume, let the existing reader choose a field before walking to the
-- default one. A completed scan with no field is a valid result too.
function Q.awaitField(core, flags, live)
    local deadline = os.clock() + 6
    while live() and not core.questFieldReady and not core.questField and not core.roboRound
        and (flags.autoquests or flags.repeatquests or flags.autoprog or flags.beesmasquests ~= false)
        and (flags.autoprog or flags["qtask_Collect Pollen"] or flags["qtask_Collect Goo"] or flags["qtask_Farm Blooms"])
        and os.clock() < deadline do
        task.wait(0.1)
    end
end

function Q.available(def, now)
    if type(def) ~= "table" then return false end
    local expires = tonumber(def.Expiration)
    if expires and expires <= now then return false end
    for _,rule in ipairs(type(def.Requirements) == "table" and def.Requirements or {}) do
        if type(rule) == "table" and rule.Type == "Before Deadline" then
            local deadline = tonumber(rule.Deadline)
            if deadline and deadline <= now then return false end
        end
    end
    return true
end

function Q.tasks(def, stats)
    local tasks = def.Tasks
    if type(tasks) == "function" then
        local ok, result = pcall(tasks, stats)
        if not ok or type(result) ~= "table" then return nil end
        tasks = result
    end
    if type(tasks) == "table" then return tasks end
end

-- how much is left of a task, in "pollen" units, so tasks can be done easiest first. A token / petal / monster
-- counts like 50,000 pollen (a main gathers millions of pollen a minute and a few dozen tokens).
local PER_THING = 50000
function Q.cost(desc, task, progress)
    local need = progress and tonumber(progress[3]) or tonumber(task and task.Amount)
    local have = progress and tonumber(progress[2]) or 0
    if not need then return nil end
    local left = math.max(0, need - (have or 0))
    local d = tostring(desc):lower()
    if d:find("pollen", 1, true) or d:find("goo", 1, true) or d:find("honey", 1, true) then return left end
    return left * PER_THING
end

function Q.description(mod, task, stats, progress)
    local function text(value)
        if type(value) == "string" and value ~= "" then return value end
        if type(value) ~= "function" then return end
        local ok, result = pcall(value, stats)
        if ok and type(result) == "string" and result ~= "" then return result end
        ok, result = pcall(value, task, stats)
        if ok and type(result) == "string" and result ~= "" then return result end
    end
    local desc = text(task.Description) or text(task.OverrideDesc)
    if not desc then
        local ok, value = pcall(mod.GetTaskDescription, mod, task)
        if ok then desc = text(value) end
    end
    if desc then
        local amount = progress and progress[3] or task.Amount
        if tonumber(amount) then desc = desc:gsub("%%amount",tostring(amount)) end
        return desc
    end
end
return Q
end
