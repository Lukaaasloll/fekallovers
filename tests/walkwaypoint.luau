local RouteRetry=require("../route_retry")()
local Mountain=require("../mountainroute")()
-- Positions and waypoint sequences from the two Pine Tree return routes.
local build = require("../movement")
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local now, tick = 0, nil
local hum={Health=100,FloorMaterial="Air"}
local character={FindFirstChild=function() return {} end,FindFirstChildOfClass=function() return hum end}
local players={LocalPlayer={Character=character}}
setfenv(build,setmetatable({
    Vector3={new=vec}, RaycastParams={new=function() return {} end},
    game={GetService=function(_,k) return k=="Players" and players or {} end},
    Enum={Material={Air="Air"},RaycastFilterType={Exclude=1},PathWaypointAction={Jump="Jump",Custom="Custom"}},
    os={clock=function() return now end},
    task={wait=function(dt) now+=dt; if tick then tick() end end},
},{__index=getfenv()}))
local move=build(function(key)
    if key=="route_retry" then return RouteRetry end
    if key=="mountainroute" then return Mountain end
    return {}
end)
assert(move.method=="Tween","Default movement when no method is saved")
move.method="Walk"
tick=function() if now>=0.85 then hum.FloorMaterial="Ground" end end
assert(move.waitForLanding(0) and now>=0.85 and now<1)
hum.FloorMaterial="Air"
tick=function() move._gen=1 end
assert(not move.waitForLanding(0) and now<1.1,"cancelled while falling")
tick=nil
local began=now
assert(not move.waitForLanding(1) and now-began<2.6,"bounded fall")
hum.FloorMaterial="Ground"
move.blocker=function() return true end
assert(not move.waitForLanding(1),"combat owns the landing")
print("Glider passed: wait for ground, cancellation, timeout and combat")
local pine=vec(-328.67,65.5,-187.35)
assert(move.roseApproach(vec(-113,6,331),pine))
assert(move.roseApproach(vec(-210,4,176),pine))
assert(not move.roseApproach(vec(-43,20,-14),pine),"Spider to Pine must not backtrack to the Rose wall")
assert(not move.roseApproach(vec(-325,20,129),pine),"already on Rose")
assert(not move.roseApproach(vec(-161,22,116),pine))
assert(not move.roseApproach(vec(-100,4,20),pine))
assert(not move.roseApproach(vec(-113,6,331),vec(58,173,-185)))
local function wp(x,y,z,action)
    return {Position=vec(x,y,z),Action=action or "Walk"}
end
local rose={
    wp(-256,17,240.5),wp(-252.5,1,240.5,"Jump"),wp(-246.8,1,243.4),
    wp(-240.9,1,248.8),wp(-235,1,254.2),wp(-229.2,1,259.7),
    wp(-223.3,1,265.1),wp(-217.4,1.3,270.5),wp(-211.5,1.7,275.9),
    wp(-205.7,2,281.3),
}
local function replay(path,start,p,jump,expected)
    local old,d=move.walkWaypoint(path,start,p,nil)
    assert(old==start and d>14,"recorded arc must reproduce the original replan")
    local best,flat=move.walkWaypoint(path,start,p,jump)
    assert(best==expected and flat<5,"advance along the landing segment")
end
replay(rose,1,vec(-244.4,37.4,249.5),2,4)
replay({
    wp(-187.5,2.4,312.5,"Jump"),wp(-192.8,2,306.5),wp(-198.1,2,300.5),
    wp(-203.4,2,294.6),
},1,vec(-195.6,23,299.6),1,3)
replay({
    wp(-267,19.2,153.5,"Jump"),wp(-264.7,17.9,161.2),wp(-262.4,17.6,168.8),
    wp(-260.2,17.4,176.5),
},1,vec(-259.7,36.3,167.2),1,3)

-- Follow the entire drop at 60 studs/s, including the return to ground scoring.
local idx=1
for step=0,22 do
    local t=step*.05
    local p=vec(-256+44*t,math.max(5,20+87*t-96.25*t*t),240.5+39*t)
    local nextIdx,d=move.walkWaypoint(rose,idx,p,p.Y>5 and 2 or nil)
    assert(nextIdx>=idx and d<14)
    idx=nextIdx
end
assert(idx==#rose)
local stacked={wp(207,28,15),wp(216,48,17)}
local mountain={wp(-77.3,115,-88.5),wp(-69.3,115,-88),wp(-61.3,115,-87.6),wp(-53.3,115,-87.2)}
for _,pos in ipairs({vec(-62.27,133.52,-87.8),vec(-62.74,133.03,-87.92),vec(-61.3,132.57,-87.6)}) do
    assert(move.walkWaypoint(mountain,1,pos,nil,false)==1)
    assert(move.walkWaypoint(mountain,1,pos,nil,true)==3,"automatic jump over the Mountain Top lip")
end
assert(move.walkWaypoint(stacked,1,vec(216,48,17),nil,true)==2)
assert(move.walkWaypoint(stacked,1,vec(216,35,17),nil,true)==1)
assert(move.walkWaypoint(mountain,1,vec(-61.3,133,-75),nil,true)==1)
for _,obstacle in ipairs({wp(6,0,0,"Custom"),wp(6,0,0,"Jump"),wp(6,14,0)}) do
    local path, pos = {wp(0,0,0),obstacle,wp(12,0,0)},vec(12,19,0)
    local baseline = move.walkWaypoint(path,1,pos)
    assert(move.walkWaypoint(path,1,pos,nil,true)==baseline and baseline<3)
end
assert(move.walkWaypoint(stacked,1,vec(216,31,17))==1,"stay on the lower ramp")
for _,obstacle in ipairs({wp(6,0,0,"Custom"),wp(6,0,0,"Jump"),wp(6,14,0)}) do
    local path={wp(0,0,0,"Jump"),obstacle,wp(12,0,0)}
    assert(move.walkWaypoint(path,1,vec(12,19,0),1)==1,"respect the next transition")
end
local _,outside=move.walkWaypoint(rose,1,vec(-280,37,240),2)
assert(outside>14,"real displacement still triggers a replan")
print("Walk passed: three logged arcs, drop, stacked ramps, transitions and off-route recovery")
