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
end

-- On resume, let the existing reader choose a field before walking to the
-- default one. A completed scan with no field is a valid result too.
function Q.awaitField(core, flags, live)
    local deadline = os.clock() + 6
    while live() and not core.questFieldReady and not core.questField and not core.roboRound
        and (flags.autoquests or flags.repeatquests or flags.autoprog)
        and (flags.autoprog or flags["qtask_Collect Pollen"] or flags["qtask_Collect Goo"] or flags["qtask_Farm Blooms"])
        and not (flags.itemGoalByRoute and core.goalField)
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
