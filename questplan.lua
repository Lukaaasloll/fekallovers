-- Event quests from earlier seasons can remain in Quests.Active. Use the
-- game's deadlines instead of guessing this season's dates from quest names.
return function()
local Q = {}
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
