local build=require("../fieldmotion")
local function v(x,y,z) return {X=x,Y=y,Z=z} end
local pos=v(0,0,0)
local clock=0
local path,body
local mobs, zones = {}, {}
local world = {
    Monsters={GetChildren=function() return mobs end},
    FlowerZones={GetChildren=function() return zones end},
    FindFirstChild=function(self,k) return self[k] end,
}
setfenv(build,setmetatable({
    workspace=world,
    Vector3={new=v}, os={clock=function() return clock end,date=function() return tostring(clock) end},
    getgenv=function() return {PollenixAcctTag="_Test"} end,
    writefile=function(name,s) path,body=name,s end,
},{__index=getfenv()}))
local events={}
local d=build(function() return {position=function() return pos end,char=function() return nil,nil,{} end,
    record=function(_,field,key) events[key]=(events[key] or 0)+1 end} end)
local box={pos,v(60,0,60)}
d.blocked=function(a,b) return b.Z>0 and "PineappleEgg" or nil end
assert(d.side(pos,v(20,0,0),box).Z==-7)
assert(not d.side(pos,v(20,0,0),{pos,v(10,0,10)}))
for i=0,36 do
    clock=i
    d.mark("point-"..i,v(i,0,i))
    d.sample({targetField="Pineapple Patch"},{})
end
d.skip(pos,"PineappleEgg")
assert(path=="Pollenix_bridge/field_issue_Test.txt" and body:find("PineappleEgg"))
assert(body:find("point%-6 ") and not body:find("point%-5 ") and body:find("point%-36 "))
print("Field motion passed: sidesteps, bounds, account isolation and 30-second trace")
local start=v(-81.4,4,110.1)
local endPt=v(-51.5,2,109.4)
local mushroom={v(-89.7,2,111.7),v(128.5,2,91.5)}
d.blocked=function(_,q) return q.Z<116.4 and "Mushroom" or nil end
local adjusted=d.patternPoint(start,endPt,mushroom)
assert(adjusted.Z>=116.4 and adjusted.Y==endPt.Y and d.adjusted==1)
assert(d.patternPoint(start,adjusted,mushroom)==adjusted)
assert(d.patternPoint(start,endPt,box)==endPt,"do not cross field edges")
d.blocked=function() return "solid" end
assert(d.patternPoint(start,endPt,mushroom)==endPt and d.adjusted==1)
assert(d.arrived(4,0) and not d.arrived(5.3,0.2) and d.arrived(5.3,0.5))
assert(not d.arrived(7,2),"still recover distant stalls")
print("Pattern passed: Mushroom clearance, original height, bounds, blocked paths and short stops")
d.blocked=function() end
assert(not d.side(pos,pos,box) and d.side(pos,pos,box,true).Z==7)
local goal=v(20,0,0)
d.stall("Test",v(12,0,0))
assert(d.patternPoint(pos,goal,box,"Test")==goal)
d.stall("Test",v(13,0,0))
assert(d.patternPoint(pos,goal,box,"Test")~=goal and events.attempts==2 and events.adjusted==2)
assert(d.patternPoint(pos,goal,box,"Other")==goal)
clock+=121
assert(d.patternPoint(pos,goal,box,"Test")==goal)

local mountain="Mountain Top Field"
local function mob(name,p)
    return {Name=name,PrimaryPart={Position=p},hum={Health=100},
        FindFirstChild=function() end,FindFirstChildOfClass=function(self) return self.hum end}
end
local mondo=mob("Mondo Chick (Lvl 8)",v(111.5,183,-205.8))
mobs={mondo}
assert(d.threat(mountain)=="Mondo Chick" and not d.threat("Pineapple Patch"))
mondo.PrimaryPart.Position=v(132,182,-210)
clock+=10
assert(d.threat(mountain)=="Mondo Chick","the field stays unsafe when Mondo approaches the edge")
mondo.hum.Health=0
clock+=2
assert(d.threat(mountain),"brief missing samples must not cause return trips")
clock+=7
assert(not d.threat(mountain),"return after the boss dies")
zones={{Name="Cactus Field",Position=v(10,65,20),Size=v(90,1,100),IsA=function() return true end}}
mobs={mob("Vicious Bee (Lvl 8)",v(8,69,20))}
clock+=1
assert(d.threat("Cactus Field")=="Vicious Bee" and not d.threat(mountain))
mobs={}
clock+=9
assert(not d.threat("Cactus Field"))
print("Field safety passed: Mondo, neighbouring fields, Vicious Bee, death and disappearance")
