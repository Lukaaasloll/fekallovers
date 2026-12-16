-- Run with luau tests/tickets.luau. No game or live purchases.
local f = {itemGoalOn = true, itemGoal = "Glitter", itemGoalQty = 1}
local st = {Eggs = {Ticket = 520}, LoadTime = os.time(), PlaytimeAtLoad = 600}
local A = {}
local requests, rejected, mixed = 0, false, false
local function price(pack)
    local n = pack.Amount
    local amount = if pack.Type == "Gumdrops" then math.ceil(n / 3)
        elseif pack.Type == "Stinger" then n * 10 else n * 20
    return {Category = "Eggs", Type = mixed and "Robux" or "Ticket", Amount = amount}
end
function A.getStats() return st end
function A.recipe() return {Time = 300, AutoCompletePerTicket = 1} end
local function invoke(remote, command, pack)
    requests += 1
    if rejected then return false end
    if command == "Purchase" then
        assert(remote == "ItemPackageEvent")
        -- A simultaneous Blender tick may not use the same balance.
        assert(not A.blendSpeedUp())
        st.Eggs.Ticket -= price(pack).Amount
        st.Eggs[pack.Type] = (st.Eggs[pack.Type] or 0) + pack.Amount
    else
        assert(command == "SpeedUpOrder" and remote == "BlenderCommand")
        st.Eggs.Ticket -= A.blenderSpeedCost(st)
    end
    return true
end
require("../tickets")(function() return {flags = f} end)(A, A.getStats, price, invoke)
local function buy(t, n)
    return A.buyWithTickets(t, n, "Glitter", 1, st.Eggs[t] or 0)
end
assert(buy("MagicBean", 2) == 0 and requests == 0)
f.tkItems = true
assert(A.ticketReserve() == 500)
for _, item in ipairs({"StarTreat", "Ticket", "Robux", "TabbyBee", "RoyalJelly"}) do
    assert(buy(item, 1) == 0)
end
mixed = true
assert(buy("MagicBean", 1) == 0 and requests == 0)
mixed = false
st.Eggs.Ticket = 519
assert(buy("MagicBean", 1) == 0 and requests == 0)
st.Eggs.Ticket = 520
st.BlenderState = {Recipe = "Glue", StartTime = 300, Count = 5}
assert(not A.blendSpeedUp() and requests == 0)
f.tkBlender = true
assert(buy("MagicBean", 2) == 1 and requests == 1 and st.Eggs.Ticket == 500)
assert(not A.blendSpeedUp() and requests == 1)
f.tkKeep = 496
f.tkBlendMax = 3
assert(not A.blendSpeedUp() and requests == 1)
f.tkBlendMax = 4
assert(A.blendSpeedUp() and st.Eggs.Ticket == 496)
f.tkKeep = 0
assert(not A.blendSpeedUp() and requests == 2)
st.Eggs.Ticket = 1
assert(buy("Gumdrops", 8) == 3 and st.Eggs.Ticket == 0)
st.Eggs.Ticket = 30
rejected = true
assert(buy("Stinger", 2) == 0 and st.Eggs.Ticket == 30)
rejected = false
st.Eggs.Stinger = 2
assert(A.buyWithTickets("Stinger", 3, "Glitter", 1, 0) == 1 and st.Eggs.Ticket == 20)
f.itemGoalOn = false
assert(buy("Stinger", 1) == 0 and st.Eggs.Ticket == 20)
print("Ticket tests passed: opt-in, reserve, batches, job limits, concurrency, refusal, stock changes")
