-- Reproduce the two adjacent hives measured on 17 Dec. No player movement.
local state = require("../state")
local function node(t)
    t.FindFirstChild = function(self,k) return self[k] end
    t.GetChildren = function(self) return self.children or {} end
    t.GetDescendants = t.GetDescendants or t.GetChildren
    t.IsA = function(self,k) return self.class == k end
    return t
end
local function pos(x,y,z) return {X=x,Y=y,Z=z} end
local me, other = {}, {}
local function hive(user,x)
    local model = node({Owner={Value=user}})
    local pad = node({Hive={Value=model},PlayerRef={Value=user},Circle={Position=pos(x,2.9,331.2)}})
    return model,pad
end
local mine,p5=hive(me,-149.8)
local theirs,p6=hive(other,-186.4)
mine.Platform={Value=p6}
local balloons=node({})
local world=node({
    Balloons=node({HiveBalloons=balloons}),
    Honeycombs=node({children={theirs,mine}}),
    HivePlatforms=node({children={p6,p5}}),
})
local function balloon(x,amount)
    local label=node({class="TextLabel",Parent={Name="Bar"},Text=amount})
    local body=node({class="BasePart",Position=pos(x,102,316.1),GetDescendants=function() return {label} end})
    return node({BalloonRoot=node({class="BasePart",Position=pos(x,4.8,316.1)}), BalloonBody=body})
end
setfenv(state,setmetatable({workspace=world,game={GetService=function() return {LocalPlayer=me} end}},{__index=getfenv()}))
local S=state()
local a,b=balloon(-149.9,"31,512"),balloon(-186.6,"9,927")
balloons.children={b}
assert(S.balloon()==nil,"adjacent hive must not trigger conversion")
balloons.children={b,a}
local pol,part=S.balloon()
assert(pol==31512 and part==a.BalloonBody)
world.HivePlatforms.children={p6}
assert(S.balloon()==nil,"no guessing from a stale Platform reference")
world.HivePlatforms.children={p5,p6}
mine.Owner.Value=nil
assert(S.balloon()==nil,"unclaimed hive")
local tile=node({Icon={Image="rbxassetid://8083443467"},Bar={Size={Y={Scale=0.25}}}})
me.PlayerGui=node({ScreenGui=node({children={node({Name="TileGrid",children={tile}})}})})
assert(S.blessingAge()==2700)
tile.Icon.Image="rbxassetid://80834434670"
assert(S.blessingAge()==nil)

local build=require("../balloon")
local now,requests,amount=0,0,100
local tick
local session = {}
setfenv(build,setmetatable({
    getgenv=function() return session end,
    os={clock=function() return now end},
    task={wait=function(dt) now+=dt; if tick then tick() end end},
},{__index=getfenv()}))
local flags={convballoon=true,balloonAt=30}
local making=false
local outcomes={}
local mods={
    nightreport={record=function(_,reason) outcomes[reason]=true end},
    config={flags=flags},
    actions={toggleHoney=function() requests+=1 end},
    state={balloon=function() return amount,part end,isMakingHoney=function() return making end,honey=function() return 1 end},
}
local B=build(function(k) return mods[k] end)
local function active() return true end
now=1740
assert(B.due(60) and not B.due(0))
now=1800
assert(B.due(0))
B.drain(active)
assert(now==1815 and B.status=="no progress" and requests==1)
making=true
local stalled=now
tick=function() if (now-stalled)%10==0 then amount-=1 end end
B.drain(active)
assert(now==stalled+15 and B.status=="no progress","slow passive decay cannot keep the player at the hive")
now+=30
assert(not B.due(60) and not B.due(0),"stall must not start a trip every 30 seconds")
now+=1770
assert(B.due(0))
local started=now
amount=100
tick=function() amount-=1 end
B.drain(active)
assert(B.status=="empty" and now==started+100 and requests==1)
amount=250
B.drain(active)
assert(B.status=="empty","productive conversions can outlast the old three-minute limit")
amount=1000
B.drain(active)
assert(B.status=="time limit" and not B.due(60))
started=now
B.drain(function() return now-started<2 end)
assert(B.status=="interrupted" and now-started==2)
assert(outcomes.empty and outcomes["time limit"] and outcomes["no progress"] and outcomes.interrupted)
flags.convballoon=false
now+=3600
assert(not B.due(0))
flags.convballoon=true
local function reload() return build(function(k) return mods[k] end) end
session={}
mods.state.blessingAge=function() return 3600-141 end
B=reload()
assert(B.due(0),"near-expiry blessing must not wait 30 more minutes after load")
B.finish("pad unavailable")
now+=120
B=reload()
assert(not B.due(0),"reload must preserve a failed visit cooldown")
now+=1680
assert(B.due(0))
session={}
mods.state.blessingAge=function() return 600 end
B=reload()
assert(not B.due(0))
now+=1199
assert(not B.due(0))
now+=1
assert(B.due(0),"use elapsed blessing time on cold start")
amount=0
assert(not B.due(0))
print("Balloon passed: adjacent hives, missing ownership, cooldown, stall, progress, timeout and interruption")
session={}
amount=250
flags.balloonAt=120
local expires=now+190
local reads=0
mods.state.blessingAge=function() reads+=1; return 3600-(expires-now) end
B=reload()
assert(not B.due(0) and B.remaining()==190)
now+=3
assert(B.remaining()==187 and reads==1)
now+=7
assert(B.due(0) and B.remaining()==180,"leave three minutes for the return trip")
B.finish("empty")
now+=10
assert(not reload().due(0),"do not revisit the same expiring blessing")
expires=now+3600
now+=10
assert(not B.due(0) and B.remaining()==3590,"track a refreshed blessing")
now+=3420
assert(B.due(0),"the new blessing has its own deadline")
mods.state.blessingAge=function() return nil end
now+=10
assert(B.remaining()==nil and not B.due(0),"missing tile uses the configured interval")
print("Balloon deadline passed: refresh, cache, emergency visit, missing tile")
