local RouteRetry=require("../route_retry")()
local Mountain=require("../mountainroute")()
-- Full walking trips with simulated body clearance, slow movement and transient blockers.
local build = require("../movement")
local mt = {}
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt) end
function mt.__add(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function mt.__sub(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function mt.__mul(a,b)
    if type(b)=="number" then return vec(a.X*b,a.Y*b,a.Z*b) end
    return vec(a.X*b.X,a.Y*b.Y,a.Z*b.Z)
end
function mt.__index(a,key)
    if key=="Unit" then return a*(1/a.Magnitude) end
    if key=="Lerp" then return function(_,b,t) return a+(b-a)*t end end
end
local zero=vec(0,0,0)
local now, scenario, move, destination, plans, commands, collisions, planDistance, totalDistance
local cancelledAt, frozen, wall, speed, points
local triedSides
local contested
local root={Position=vec(500,3,1000),CollisionGroup="Default"}
local hum={Health=100,FloorMaterial="Ground",WalkSpeed=16}
function hum:MoveTo(point)
    commands+=1; destination=point
    if (scenario=="sideFallback" or scenario=="approach") and plans==1 and math.abs(point.Z-1000)>1 then
        triedSides[point.Z>1000 and "left" or "right"]=true
    end
end
function hum:Move() destination=nil end
local character={FindFirstChild=function() return root end,FindFirstChildOfClass=function() return hum end}
local players={LocalPlayer={Character=character}}
-- Slab intersection with the obstacle rectangle, optionally expanded for the character's radius.
local function hits(a,b,radius)
    if not wall then return false end
    local lo,hi=0,1
    for _,axis in ipairs({"X","Z"}) do
        local minimum,maximum=wall[axis][1]-radius,wall[axis][2]+radius
        local delta=b[axis]-a[axis]
        if math.abs(delta)<1e-8 then
            if a[axis]<minimum or a[axis]>maximum then return false end
        else
            local x,y=(minimum-a[axis])/delta,(maximum-a[axis])/delta
            if x>y then x,y=y,x end
            lo,hi=math.max(lo,x),math.min(hi,y)
            if lo>hi then return false end
        end
    end
    return true
end
local function wp(x,z) return {Position=vec(x,0,z),Action="Walk"} end
local services={
    Players=players,
    PhysicsService={CollisionGroupsAreCollidable=function() return true end},
    PathfindingService={CreatePath=function()
        return {ComputeAsync=function()
            plans+=1; planDistance=0
            if scenario=="cancelCompute" then move._gen+=1 end
        end,Status="Success",GetWaypoints=function() return points end}
    end},
    TweenService={Create=function() error("flat walking must not recover by tweening") end},
}
local mockWorkspace={GetDescendants=function() return {} end,FindFirstChild=function() end,
    DescendantAdded={Connect=function() return {Disconnect=function() end} end},
    Raycast=function(_,p,delta)
        if delta.Y<0 and delta.X==0 and delta.Z==0 then return {Position=vec(p.X,0,p.Z)} end
        if hits(p,p+delta,0) then return {Position=p+delta*.5} end
    end}
setfenv(build,setmetatable({
    Vector3={new=vec,zero=zero},RaycastParams={new=function() return {} end},workspace=mockWorkspace,
    typeof=function(v) return getmetatable(v)==mt and "Vector3" or type(v) end,
    game={GetService=function(_,key) return services[key] or {} end},
    Enum={Material={Air="Air"},RaycastFilterType={Exclude=1},PathWaypointAction={Jump="Jump",Custom="Custom"},PathStatus={Success="Success"}},
    os={clock=function() return now end,date=function() return "" end},
    task={wait=function(dt)
        now+=dt
        assert(now<150,"unbounded walking retry")
        if scenario=="ownership" and not contested then
            contested=true
            local generation=move._gen
            local other=coroutine.create(function()
                assert(not move.tweenTo(points[#points].Position))
                assert(not move.fly(points[#points].Position))
            end)
            assert(coroutine.resume(other))
            assert(move._gen==generation and move.blocker(),"a combat walk retains its blocker")
        end
        if scenario=="cancel" and now>.3 then move._gen+=1; cancelledAt=commands; return end
        if scenario=="respawn" and now>.3 and not frozen then
            root={Position=vec(510,3,1000),CollisionGroup="Default"}; frozen=true; cancelledAt=commands; return
        end
        if not destination or scenario=="blocked" then return end
        if scenario=="sideFallback" and plans==1 and destination.Z>=1000 then return end
        if scenario=="approach" and plans==1 and destination.Z==1000 then return end
        if scenario=="detour" and plans<=3 and planDistance>=12 then return end
        local delta=(destination-root.Position)*vec(1,0,1)
        if delta.Magnitude<.01 then return end
        local step=delta*(math.min(delta.Magnitude,speed*dt)/delta.Magnitude)
        local q=root.Position+step
        if hits(root.Position,q,1.5) then collisions+=1; return end
        root.Position=q; planDistance+=step.Magnitude; totalDistance+=step.Magnitude
    end},
},{__index=getfenv()}))
local function run(name,path,obstacle,walkSpeed)
    scenario,points,wall,speed=name,path,obstacle,walkSpeed or 16
    now,plans,commands,collisions,planDistance,totalDistance=0,0,0,0,0,0
    destination,cancelledAt,frozen=nil,nil,nil
    triedSides={};contested=false
    root={Position=path[1].Position+vec(0,3,0),CollisionGroup="Default"}
    move=build(function(key)
        if key=="route_retry" then return RouteRetry end
        if key=="mountainroute" then return Mountain end
        if key=="zone35" and name=="approach" then return {route=function() return {path[#path]} end} end
        if key=="config" then return {flags={moveMethod="Walk",walkCannon=false,walkGlide=false}} end
        if key=="commando" then return {walkExit=function() end} end
        if key=="hubportal" then return {inside=function() return false end,crosses=function() return false end,
            route=function(_,goal) return {goal} end} end
        return {}
    end)
    move.noclip=false
    if name=="ownership" then move.blocker=function() return true end end
    local reached=(name=="ownership" and move.walkFor or move.tweenTo)(path[#path].Position)
    assert(not move.travelGen)
    return reached
end
local straight={wp(500,1000),wp(524,1000),wp(548,1000)}
local corner={wp(500,1000),wp(512,1000),wp(512,1014),wp(528,1014)}
local obstacle={X={480,509},Z={1003,1040}}
assert(run("corner",corner,obstacle),("must finish the route around the wall: pos %.1f,%.1f plans %d collisions %d time %.1f"):format(root.Position.X,root.Position.Z,plans,collisions,now))
assert(collisions==0 and plans==1,"must follow the corner without pushing into the wall or replanning")
assert(run("fastCorner",corner,obstacle,60) and collisions==0 and plans==1,"a fast walker can pass the corner between samples")
assert(run("rightCorner",{wp(500,1000),wp(512,1000),wp(512,986),wp(528,986)},
    {X={480,509},Z={960,997}},60) and collisions==0 and plans==1,"handle either turn direction")
assert(run("slow",straight,nil,2),"slow but continuous movement is progress")
assert(plans==1 and now>15,"must not label a long segment as stuck")
assert(run("ownership",straight) and contested,"boss walking owns only its coroutine, without a shared bypass")
local approach=run("approach",straight)
assert(approach and plans<=3 and next(triedSides) and totalDistance>48,("35 bee approach: done=%s plans=%s distance=%s pos=%s,%s"):format(tostring(approach),plans,totalDistance,root.Position.X,root.Position.Z))
local detour={}
for x=500,580,8 do detour[#detour+1]=wp(x,1000) end
for z=1008,1096,8 do detour[#detour+1]=wp(580,z) end
detour[#detour+1]=wp(580,1100)
for x=572,500,-8 do detour[#detour+1]=wp(x,1100) end
assert(run("detour",detour),"replans that advance along a detour must not be rejected for moving away from the destination")
assert(plans==4 and totalDistance>200)
assert(not run("blocked",straight) and plans<=6 and now<20,"real stalls remain bounded")
assert(not move.tweenTo(straight[#straight].Position))
assert(not move.tweenTo(straight[#straight].Position))
local generation,previousPlans=move._gen,plans
assert(move.routeStatus().seconds==15)
local done,reason=move.tweenTo(straight[#straight].Position)
assert(not done and reason=="route cooldown" and move._gen==generation and plans==previousPlans)
move.resetRoutes();assert(not move.routeStatus())
assert(not move.tweenTo(straight[#straight].Position) and plans>previousPlans,"manual retry clears the backoff")
assert(run("sideFallback",straight) and plans==2 and triedSides.left and triedSides.right,
    "try the other safe side when the first sidestep cannot actually move")
assert(not run("cancel",straight) and commands==cancelledAt,"cancelled trips must not issue another move")
assert(not run("cancelCompute",straight) and commands==0,"check ownership after path computation yields")
assert(not run("respawn",straight) and commands==cancelledAt,"an old trip must not steer a respawned character")
print("Navigation passed: corners, clearance, slow progress, detours, stalls, cancellation and respawn")
