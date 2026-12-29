local build=require("../actions")
local calls=0
local stats={Honeycomb={x1={y1={Type="A"},y2={Type="B"}}},UnlockedCells=50,Eggs={["Slot-Swapper"]=5},Totals={EggUses={}}}
local serverHive={x1={y1={Type="B"},y2={Type="A"}}}
local valid,near,challenge,accepted=true,true,false,true
local cache={Get=function() return stats end}
function cache:Set(path,value)
    if type(path)=="string" then stats[path]=value;return end
    local node=stats
    for i=1,#path-1 do node[path[i]]=node[path[i]] or {};node=node[path[i]] end
    node[path[#path]]=value
end
local swapper={Enabled=true,EventName="SwapHiveSlots",ItemName="Slot-Swapper",Check=function(hive,unlocked,x,y,u,v)
    assert(hive==stats.Honeycomb and unlocked==50 and x==1 and y==1 and u==1 and v==2);return valid,"invalid"
end}
local events={ClientCall=function(name,x,y,u,v)
    calls+=1;assert(name=="SwapHiveSlots" and x==1 and y==1 and u==1 and v==2)
    if not accepted then return false,"server refused" end
    return true,4,serverHive,{["Slot-Swapper"]=1}
end}
local RS={ClientStatCache=cache,SlotSwapper=swapper,Events=events,HiveReach={ClientCheck=function() return near end},
    StatTools={CheckIfRoboBearChallengeIsActive=function() return challenge end},WaitForChild=function() return events end}
setfenv(build,setmetatable({game={GetService=function() return RS end},require=function(module) return module end},{__index=getfenv()}))
local A=build(function(name)
    if name=="materials" then return {} end
    if name=="dig" then return function() return function() end,function() end end end
    if name=="tickets" then return function() end end
    error(name)
end)
assert(A.swapHiveSlots(1,1,1,2))
assert(calls==1 and stats.Eggs["Slot-Swapper"]==4 and stats.Honeycomb==serverHive and stats.Totals.EggUses["Slot-Swapper"]==1)
valid=false;assert(not A.swapHiveSlots(1,1,1,2) and calls==1);valid=true
near=false;assert(not A.swapHiveSlots(1,1,1,2) and calls==1);near=true
challenge=true;assert(not A.swapHiveSlots(1,1,1,2) and calls==1);challenge=false
swapper.Enabled=false;assert(not A.swapHiveSlots(1,1,1,2) and calls==1);swapper.Enabled=true
accepted=false;assert(not A.swapHiveSlots(1,1,1,2) and calls==2)
assert(stats.Honeycomb==serverHive and stats.Eggs["Slot-Swapper"]==4,"rejected swaps cannot overwrite the local cache")
A.hiveSwapBusy={};assert(A.feedBee(1,1,"RoyalJelly",1)==false)
print("Slot swap protocol passed: game validation, reach, challenge restrictions, server acknowledgements, cache synchronization and feeding interlock")
