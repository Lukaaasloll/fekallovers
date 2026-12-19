local advance=require("../advance")
local amulet=require("../amulet")
local clock,calls=0,0
local flags={antAmulet=true}
local current={Type="Bronze Ant Amulet"}
local offer={Type="Silver Ant Amulet"}
local stats={Amulets={Ant=current},IncomingAmulets={Ant=offer}}
local frame={InfoNew={Text=""},InfoOld={Text="+1% Critical Chance | +1 Bee Attack"}}
function frame:FindFirstChild(k) return self[k] end
local player={PlayerGui={ScreenGui={RewardsPopUp={AmuletFrame=frame}}}}
local env=setmetatable({
    task={spawn=function() end},os={clock=function() return clock end},
    game={GetService=function() return {LocalPlayer=player} end},
},{__index=getfenv()})
local deps={config={flags=flags},hive={stats=function() return stats end},
    actions={acceptAmulet=function(kind,name,...)
        assert(kind=="Ant" and name==offer.Type and select("#",...)==2)
        calls+=1
        if calls==1 then error("transient failure") end
    end}}
local function req(k) return deps[k] end
setfenv(amulet,env)
setfenv(advance,env)
deps.amulet=amulet(req)
local X=advance(req)
assert(not X.checkAnt() and calls==0)
frame.InfoNew.Text="+2% Critical Chance\n+1 Bee Attack"
assert(not X.checkAnt() and calls==1)
assert(not X.checkAnt() and calls==1)
clock=2
assert(not X.checkAnt() and calls==2)
stats.IncomingAmulets.Ant=nil
stats.Amulets.Ant=offer
X.checkAnt()
assert(X.status=="Equipped Silver Ant Amulet")
stats.IncomingAmulets.Ant=offer
frame.InfoOld.Text="+3% Critical Chance | +1 Bee Attack"
assert(X.checkAnt() and calls==2)
frame.InfoNew.Text="+4% Critical Chance | +1 Bee Attack"
flags.antAmulet=false
assert(not X.checkAnt() and calls==2)
flags.antAmulet=true
for _=1,10 do clock+=2; X.checkAnt() end
assert(calls==5 and X.status:find("unconfirmed"))
print("Ant amulet passed: delayed offer, failed first attempt, confirmation, downgrade, opt-out and retry cap")
