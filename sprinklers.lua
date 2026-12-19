-- Place one missing sprinkler per farm step. Confirm the result from the field,
-- since using the builder does not return a placement result.
return function(req)
local Plan, S, A, Cfg = req("challengeplan"), req("state"), req("actions"), req("config")
local D = {count = 0, capacity = 0}
local slots, nextCheck, nextUse = {}, 0, 0
local function distance(a,b)
    return math.sqrt((a.X-b.X)^2 + (a.Z-b.Z)^2)
end

-- Preserve the selected start, then spread the others around the farm pattern.
-- Leave room for the walking tolerance and the server's flower grid.
local function layout(zone, start, capacity)
    local c, size = zone.Position, zone.Size
    local x, z = math.max(0,size.X/2-11), math.max(0,size.Z/2-11)
    local function point(dx,dz)
        return Vector3.new(c.X+math.clamp(dx,-x,x), c.Y, c.Z+math.clamp(dz,-z,z))
    end
    local result = {{goal=point(start.X,start.Z)}}
    local offsets = {0, 18, -18, 36, -36}
    while #result < capacity do
        local best, score
        for _, dx in ipairs(offsets) do
            for _, dz in ipairs(offsets) do
                local p = point(dx,dz)
                local gap = 40
                for _, slot in ipairs(result) do gap = math.min(gap,distance(p,slot.goal)) end
                local value = gap - distance(p,c)*0.25
                if gap >= 32 and (not best or value > score) then best,score = p,value end
            end
        end
        if not best then break end
        table.insert(result,{goal=best})
    end
    return result
end

local function equipped()
    local ok, st = pcall(function() return require(game.ReplicatedStorage.ClientStatCache):Get() end)
    if not ok or not st or not st.EquippedSprinkler then st = req("hive").stats(30) end
    local name = st and st.EquippedSprinkler
    return name == "Supreme Saturator" and "The Supreme Saturator" or name
end

local function nearby(folder, slot, skip)
    for _, model in ipairs(folder:GetChildren()) do
        if model ~= skip and model.Name == D.equipment and model:IsA("Model") then
            local p = model:GetPivot().Position
            if math.abs(p.Y-slot.goal.Y) < 8 and distance(p,slot.goal) <= 8 then return model end
        end
    end
end

function D.step(field, center, size, start, walk, ready)
    local now = os.clock()
    if now < nextCheck or not Cfg.useSprinkler then return end
    nextCheck = now + 4
    local folder = workspace:FindFirstChild("Gadgets")
    local name = equipped()
    local capacity = Plan.sprinklerCapacity(name)
    if not folder or capacity == 0 then return end
    local zone = {Position=center, Size=size}
    if D.field ~= field or D.equipment ~= name or D.start ~= start then
        D.field, D.equipment, D.start, D.capacity = field, name, start, capacity
        slots = layout(zone,start,capacity)
    end
    local missing, placed = nil, {}
    for _, slot in ipairs(slots) do
        -- Gadgets have no owner tag. Prefer a new model after our request.
        -- On reload the old sprinkler can still occupy the exact same spot.
        if slot.pending then
            slot.model = nearby(folder,slot,slot.before) or slot.before
            slot.pending, slot.before = nil, nil
        end
        if slot.model and slot.model.Parent == folder then
            table.insert(placed,slot.model:GetPivot().Position)
            slot.failures, slot.retry = 0, nil
        elseif not missing and now >= (slot.retry or 0) then
            missing = slot
        end
    end
    D.count = #placed
    if not missing or now < nextUse then return end
    if not ready() then return true end
    local here = S.position()
    if not here or math.abs(here.Y-center.Y) >= 18 then return end
    if distance(here,missing.goal) > 4 then walk(missing.goal) end
    task.wait(0.2)
    if not Cfg.useSprinkler or not ready() or equipped() ~= name then return true end
    local _,_,hum = S.char()
    here = S.position()
    if not hum or hum.FloorMaterial == Enum.Material.Air then return true end
    missing.failures = (missing.failures or 0) + 1
    missing.retry = os.clock() + (missing.failures >= 2 and 60 or 8)
    if here and distance(here,missing.goal) <= 6
        and Plan.canPlace(zone,here,name,placed) then
        missing.before = nearby(folder,missing)
        nextUse = os.clock() + 4
        missing.pending = pcall(A.placeSprinkler)
    end
    return true
end
return D
end
