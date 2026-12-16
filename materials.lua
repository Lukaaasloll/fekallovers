-- Spendable inventory for shop purchases, gear routes and both blender workers.
return function(req)
local cfg = req("config")
local M = {}
function M.keep(name)
    local limits = cfg.flags.materialReserves or {}
    return math.max(0, math.floor(tonumber(limits[(name:gsub("%s",""))]) or 0))
end
function M.free(eggs, name)
    return math.max(0, (tonumber(eggs and eggs[name]) or 0) - M.keep(name))
end
function M.permits(parts, count, eggs)
    local totals = {}
    for _, part in pairs(parts) do
        if part.Category == "Eggs" and part.Type and M.keep(part.Type) > 0 then
            local n = tonumber(part.Amount)
            if not n or n <= 0 then return false end
            totals[part.Type] = (totals[part.Type] or 0) + n * count
            if totals[part.Type] > M.free(eggs, part.Type) then return false end
        end
    end
    return true
end
return M
end
