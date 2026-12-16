-- All optional Ticket purchases share one balance check and one in-flight request.
return function(req)
local Cfg = req("config")
local sid = getgenv and getgenv().PollenixSID
return function(A, statsNow, getCost, invoke)
A.ticketMaterials = table.freeze({ "MagicBean", "Stinger", "Gumdrops" })
function A.tickets(st)
    st = st or statsNow()
    return tonumber(st and st.Eggs and st.Eggs.Ticket) or 0
end
function A.ticketReserve()
    return math.max(0, math.ceil(tonumber(Cfg.flags.tkKeep) or 500))
end
function A.ticketPrice(t, n, st)
    if not table.find(A.ticketMaterials, t) then return nil end
    local ok, cost = pcall(getCost, { Type = t, Amount = n or 1, Category = "Eggs" }, st or statsNow())
    if not ok or type(cost) ~= "table" then return nil end
    local total = 0
    for _, part in pairs(cost.Category and {cost} or cost) do
        if type(part) ~= "table" or part.Category ~= "Eggs" or part.Type ~= "Ticket" then return nil end
        local amount = tonumber(part.Amount)
        if not amount or amount <= 0 or amount % 1 ~= 0 then return nil end
        total = total + amount
    end
    return total > 0 and total or nil
end

-- Bulk prices are not linear (three Gumdrops cost one Ticket).
function A.ticketBatch(t, missing, st)
    local budget = A.tickets(st) - A.ticketReserve()
    local lo, hi, price = 0, math.min(500, math.floor(missing)), 0
    while lo < hi and budget > 0 do
        local n = math.ceil((lo + hi) / 2)
        local cost = A.ticketPrice(t, n, st)
        if not cost then return 0, 0 end
        if cost <= budget then lo, price = n, cost else hi = n - 1 end
    end
    return lo, price
end

-- Use the same completed batches as the Blender's Speed Up button.
function A.blenderSpeedCost(st)
    st = st or statsNow()
    local b = st and st.BlenderState
    if not (b and b.Recipe) then return nil end
    local r = A.recipe(b.Recipe)
    local count, start = tonumber(b.Count), tonumber(b.StartTime)
    local time, apt = r and tonumber(r.Time), r and tonumber(r.AutoCompletePerTicket)
    local play, loaded = tonumber(st.PlaytimeAtLoad), tonumber(st.LoadTime)
    if not (play and loaded and start and count and count > 0 and time and time > 0 and apt and apt > 0) then return nil end
    local elapsed = play + os.time() - loaded - start
    if elapsed < 0 then return nil end
    local left = time * count - elapsed
    if left <= 0 then return 0, 0 end
    return math.ceil(count / apt) - math.floor(math.floor(elapsed / time) / apt), left
end

local busy, spedOrder
local function enabled(flag)
    return Cfg.flags[flag] == true and (not getgenv or getgenv().PollenixSID == sid)
end
local function transact(flag, run)
    if busy or not enabled(flag) then return end
    busy = true
    local ok, result = pcall(function()
        local st = A.getStats()
        if not (st and st.Eggs and enabled(flag)) then return end
        return run(st, A.tickets(st))
    end)
    busy = false
    if not ok then A.ticketStatus = "Ticket request failed. Check your balance." end
    return ok and result or nil
end

function A.buyWithTickets(t, missing, goal, qty, plannedHave)
    if not table.find(A.ticketMaterials, t) or not enabled("tkItems") then return 0 end
    return transact("tkItems", function(st, have)
        local f = Cfg.flags
        local stock = tonumber(st.Eggs[t]) or 0
        local n, price = A.ticketBatch(t, missing - math.max(0, stock - plannedHave), st)
        if not f.itemGoalOn or f.itemGoal ~= goal or (f.itemGoalQty or 1) ~= qty or not enabled("tkItems") then return end
        if n == 0 or have - price < A.ticketReserve() then
            A.ticketStatus = "Waiting for Tickets to buy " .. t
            return
        end
        local accepted = invoke("ItemPackageEvent", "Purchase", { Type = t, Amount = n, Category = "Eggs" })
        local after = A.getStats()
        if accepted == false or not (after and after.Eggs and (tonumber(after.Eggs[t]) or 0) >= stock + n
            and A.tickets(after) == have - price) then
            A.ticketStatus = "Purchase not confirmed: " .. t
            return
        end
        A.ticketStatus = ("Bought %dx %s for %d Tickets"):format(n, t, price)
        return n
    end) or 0
end

function A.blendSpeedUp()
    return transact("tkBlender", function(st, have)
        local cost, left = A.blenderSpeedCost(st)
        if not cost or cost <= 0 or left <= 20 then return end
        local b = st.BlenderState
        local key = table.concat({b.Recipe, b.Count, b.StartTime}, "/")
        if spedOrder == key or not enabled("tkBlender") then return end
        local cap = math.floor(tonumber(Cfg.flags.tkBlendMax) or 50)
        if cost > cap or have - cost < A.ticketReserve() then
            A.ticketStatus = ("Blender waiting: %d Tickets required (limit %d, reserve %d)"):format(cost, cap, A.ticketReserve())
            return
        end
        spedOrder = key
        local accepted = invoke("BlenderCommand", "SpeedUpOrder")
        local after = A.getStats()
        if accepted == false or not (after and after.Eggs and A.tickets(after) == have - cost) then
            A.ticketStatus = "Blender speed-up not confirmed"
            return
        end
        A.ticketStatus = ("Sped up %s for %d Tickets"):format(b.Recipe, cost)
        return true
    end)
end
end
end
