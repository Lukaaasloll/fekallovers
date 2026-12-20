-- Lobby only. The match planner still reads the actual equipped towers.
return function(Plans)
local L = {}

local function readBar(data)
    local names, slots = Plans.bar(data)
    if names then table.sort(names) end
    return names, slots
end

local function inventory(data, equipped)
    local owned, golden = {}, {}
    if type(data) == "table" and type(data.Troops) == "table" then
        for key,item in pairs(data.Troops) do
            local record = type(item) == "table" and item or nil
            local name = record and (record.Name or record.Troop)
                or (type(key) == "string" and key or item)
            if type(name) == "string" and (item == true or type(item) == "string"
                or (record and record.Owned ~= false and record.Locked ~= true and record.Unlocked ~= false)) then
                owned[name] = true
                if record and (record.GoldenPerk == true or record.GoldenPerkEnabled == true) then
                    golden[name] = true
                end
            end
        end
    end
    for _,name in pairs(equipped.Troops) do
        if type(name) == "string" then owned[name] = true end
    end
    return owned, Plans.activeGolden(equipped,golden)
end

local function same(a,b)
    if not a or #a ~= #b then return false end
    for i,name in ipairs(a) do if b[i] ~= name then return false end end
    return true
end

function L.prepare(p, io, current)
    local data = io.read("Inventory")
    if not current() then return end
    local equipped = io.read("Equipped")
    if not current() then return end
    local bar, slots = readBar(equipped)
    if not bar then return nil, "Tower slots unavailable." end
    local owned, golden = inventory(data, equipped)
    local ready = type(data) == "table" and type(data.Troops) == "table" and next(data.Troops) ~= nil
    if not ready then
        -- A complete primary lineup needs no inventory changes.
        for i,role in ipairs(p.roles) do
            if i <= slots and not owned[role[1]] then return nil, "Tower inventory unavailable." end
        end
    end
    -- a scripted strategy for this goal whose towers are all owned replaces the preset's roles
    local strat = (ready and Plans.pickStrat) and Plans.pickStrat(p.key, owned) or nil
    if strat then p = Plans.stratPreset(p, strat) end
    if io.strat then io.strat(strat) end
    local target, err = Plans.selectTowers(p, owned, golden, slots)
    if not target then return nil, err end

    -- Confirm the entire bar after each operation. Never trust a return code,
    -- repeat a write, or overwrite a concurrent manual edit.
    local function change(action,name)
        if not current() then return false end
        local expected = table.clone(bar)
        if action == "Equip" then
            table.insert(expected,name)
            table.sort(expected)
        else
            table.remove(expected,table.find(expected,name))
        end
        io.change(action,name)
        for attempt=1,3 do
            if not current() then return false end
            local observed, count = readBar(io.read("Equipped"))
            if not current() or count ~= slots then return false end
            if same(observed, expected) then bar = observed return true end
            if not same(observed, bar) then return false end
            if attempt < 3 then io.wait(0.35) end
        end
        return false, true
    end

    for _,name in ipairs(target) do
        if table.find(bar,name) then continue end
        local outgoing
        if #bar >= slots then
            for _,old in ipairs(bar) do
                if not table.find(target,old) then outgoing = old break end
            end
            if not outgoing or not change("Unequip",outgoing) then
                return nil, "Could not free a tower slot."
            end
        end
        local ok, unchanged = change("Equip",name)
        if not ok then
            if outgoing and unchanged and current() then change("Equip",outgoing) end
            return nil, "Could not confirm " .. name .. "."
        end
    end
    if not current() then return end
    local labels = {}
    for _,name in ipairs(target) do
        table.insert(labels, (golden[name] and "G. " or "") .. (name == "DJ Booth" and "DJ" or name))
    end
    return (strat and (strat.title .. ": ") or "") .. table.concat(labels," / ")
end

return L
end
