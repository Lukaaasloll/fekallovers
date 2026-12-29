local Q=require("../questtrack")()
local tracked={manual=true};local writes,refreshes=0,0
local data={IsTracked=function(id) return tracked[id]==true end,SetTracked=function(id,on) tracked[id]=on;writes+=1 end}
local T=Q.new(data,function(id,on) assert(tracked[id]==on,"refresh the actual native checkbox state");refreshes+=1 end)
T.sync("manual");T.sync("manual");T.clear()
assert(tracked.manual and writes==0,"never take ownership of an already checked quest")
T.sync("astra");assert(tracked.astra and tracked.manual and writes==1)
for _=1,10 do T.sync("astra") end
assert(writes==1,"no repeated writes / refresh flicker")
tracked.astra=false;T.sync("astra");T.sync("astra")
assert(not tracked.astra and writes==1,"respect the player's manual uncheck")
tracked.astra=true;T.clear();assert(tracked.astra,"a later manual recheck belongs to the player")
T.sync("next");assert(tracked.next)
T.sync("third");assert(not tracked.next and tracked.third and tracked.manual and tracked.astra)
T.clear();T.clear();assert(not tracked.third and tracked.manual and tracked.astra)
assert(refreshes==writes)
print("Native quest tracking passed: real checkbox API, one update per selection, manual tracks, manual uncheck, quest switch and unload")
