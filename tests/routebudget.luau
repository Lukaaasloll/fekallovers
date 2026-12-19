-- A parked Bubble Mask must not drain the balance while the route saves for Blue Clay.
local flags = {routeRun=true, routeName="Auto (hive colour)", itemGoalOn=true,
    itemGoalByRoute=true, itemGoal="Bubble Mask", itemGoalQty=1}
local progress = {["Blue Hive"]=47, parked={["Blue Hive"]={"Bubble Mask"}}}
local st = {Honey=1e6, Eggs={}, Accessories={}}
local function stats() return st end
local function honey(amount) return {Category="Honey", Amount=amount} end
local costs = {
    ["Blue ClayPlanter"]=honey(10e6), ["Bubble Mask"]=honey(100e6),
    ["Hive Slot"]=honey(20e6), Basic=honey(5e6),
    Treat={honey(500),honey(100)}, Forbidden={Category="Eggs",Type="Tickets",Amount=1},
}
local function cost(pack)
    assert(pack.Amount)
    if pack.Type=="RoyalJelly" then return honey(1e6*pack.Amount) end
    return costs[pack.Type]
end
local orders = {}
local remote = {InvokeServer=function(_, action, pack)
    if action=="Equip" then return end
    assert(action=="Purchase")
    table.insert(orders,pack.Type)
    st.Honey -= cost(pack).Amount
    assert(st.Honey>=0)
    if pack.Category=="Eggs" then st.Eggs[pack.Type]=(st.Eggs[pack.Type] or 0)+pack.Amount
    else table.insert(st.Accessories,pack.Type) end
    return true
end}
local services = {
    Players={LocalPlayer={UserId=1}},
    HttpService={JSONDecode=function() return progress end, JSONEncode=function() return "{}" end},
    ReplicatedStorage={
        ItemPackages={GetCost=cost,CanPurchase=function() return true end},
        ClientStatCache={Get=stats},
        WaitForChild=function() return {FindFirstChild=function() return remote end} end,
    },
}
local function noop() end
local env = setmetatable({
    game={GetService=function(_,k) return services[k] end},
    task={wait=noop,spawn=noop}, require=function(m) return m end,
    readfile=function() return "{}" end, writefile=noop,
},{__index=getfenv()})
local mods = {config={flags=flags}, tokens={}, hive={stats=stats}, dig=noop, tickets=noop}
local function req(k) return assert(mods[k],k) end
mods.materials=require("../materials")(req)
mods.actions=setfenv(require("../actions"),env)(req)
local R=setfenv(require("../route"),env)(req)
mods.route=R
local G=setfenv(require("../itemgoals"),env)(req)
mods.itemgoals=G
local steps=table.create(47,{Type="Codes"})
steps[47]={Type="Purchase", Item="Blue Clay"}
R.load=function(name) assert(name=="Blue Hive"); return steps end
R.resolve=function(item)
    if item=="Blue Clay" then return {Category="Eggs",Type="Blue ClayPlanter"} end
    return {Category="Accessory",Type=item}
end
local base={RoyalJelly=237, Blueberry=1413}
G.plan=function()
    return {goal=flags.itemGoal, qty=1, how="buy", cat="Accessory", base=base,
        blend={}, other={}, honey=100e6, honeyNow=st.Honey, stock={}}
end

-- A reload has no in-memory step yet. Read the correct account's saved step.
assert(R.step==0 and R.honeyReserve(st,flags.itemGoal)==10e6)
assert(R.honeyReserve(st,"Blue ClayPlanter")==0)
flags.routeRun=false
assert(R.honeyReserve(st)==0)
flags.routeRun=true
G.step()
assert(#orders==0 and G.lines[1]:find("Blue Clay"))
st.Honey=10e6
G.step()
assert(#orders==0)
st.Honey=12.5e6
flags.itemGoalKeepHoney=0.012
G.step()
assert(#orders==0)
flags.itemGoalKeepHoney=0
G.step()
assert(st.Honey==10.5e6 and st.Eggs.RoyalJelly==2)
-- A stale plan cannot spend the reserved balance at the purchase boundary.
assert(mods.actions.buy("RoyalJelly",1,"Eggs",10e6)==false)
assert(mods.actions.buy("Treat",1,"Eggs",st.Honey-599)==false)
assert(mods.actions.buy("Forbidden",1,"Eggs",0)==false)
R.tick()
assert(orders[2]=="Blue ClayPlanter" and progress["Blue Hive"]==48, R.status)
assert(flags.itemGoalOn and flags.itemGoalByRoute and R.honeyReserve(st)==0)
st.Honey=1e6
G.step()
assert(st.Eggs.RoyalJelly==3)

-- Both the goal worker and the parked queue must defer an otherwise affordable mask.
progress["Blue Hive"]=47
st.Eggs["Blue ClayPlanter"]=nil
base={}
st.Honey=105e6
G.step()
assert(#orders==3)
R.tick()
assert(#orders==4 and orders[4]=="Blue ClayPlanter")
st.Honey=100e6
R.tick()
assert(orders[5]=="Bubble Mask" and not flags.itemGoalOn)
progress["Blue Hive"]=47
assert(R.honeyReserve(st)==0)
st.Eggs["Blue ClayPlanter"]=nil
costs["Blue ClayPlanter"]={honey(10e6),{Category="Eggs",Type="Blueberry",Amount=2}}
assert(R.honeyReserve(st)==0)
st.Eggs.Blueberry=2
assert(R.honeyReserve(st)==10e6)
steps[47]={Type="Bees",Total=1}
assert(R.honeyReserve(st)==20e6)
st.UnlockedCells=1
assert(R.honeyReserve(st)==5e6)
st.Eggs.Basic=1
assert(R.honeyReserve(st)==0)
print("Route honey reserve tests passed")
