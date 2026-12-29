local RouteRetry=require("../route_retry")()
local Mountain=require("../mountainroute")()
-- Exercise the full Walk trip, including the floor-to-root conversion in the tween.
local build = require("../movement")
local mt = {}
local function vec(x,y,z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt)
end
function mt.__sub(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function mt.__add(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function mt.__mul(a,b)
    if type(b)=="number" then return vec(a.X*b,a.Y*b,a.Z*b) end
    return vec(a.X*b.X,a.Y*b.Y,a.Z*b.Z)
end
local zero = vec(0,0,0)
local root = {CFrame=setmetatable({Position=zero},{__sub=function() return vec(1,1,1) end})}
local hum = {Health=100,FloorMaterial="Ground"}
local character = {FindFirstChild=function() return root end, FindFirstChildOfClass=function() return hum end}
local now, path, plans, hops, stops, moves, scenario, move, metrics, sidesteps
function hum:Move(direction) assert(direction==zero); stops+=1 end
function hum:MoveTo(target)
    moves+=1
    if target.Z~=212.5 then
        sidesteps+=1
        if scenario=="cancelSide" then move._gen+=1 end
        root.Position=target
    elseif scenario=="stairs" or scenario=="miss" or (scenario=="stall" and sidesteps>0) then
        root.Position=target+vec(0,3,0)
    end
end
local services = {
    Players={LocalPlayer={Character=character}},
    PathfindingService={CreatePath=function()
        plans+=1
        return {ComputeAsync=function() end,Status="Success",GetWaypoints=function() return path end}
    end},
    TweenService={Create=function(_,_,_,goal)
        table.insert(hops,goal.CFrame)
        return {Play=function()
            if scenario~="miss" or #hops>1 then root.Position=goal.CFrame end
        end, Completed={Wait=function() return "Completed" end}}
    end},
}
local portal={inside=function() return false end,crosses=function() return false end,
    route=function(_,goal) return {goal} end}
setfenv(build,setmetatable({
    Vector3={new=vec,zero=zero}, RaycastParams={new=function() return {} end},
    typeof=function(v) return getmetatable(v)==mt and "Vector3" or type(v) end,
    CFrame={new=function(v) return v end}, TweenInfo={new=function() return {} end},
    Instance={new=function() return {Destroy=function() end} end},
    game={GetService=function(_,k) return services[k] or {} end},
    workspace={GetDescendants=function() return {} end,FindFirstChild=function() end,DescendantAdded={Connect=function() end},
        Raycast=function(_,p,delta)
            if delta.Y==-6 and scenario~="cliff" then return {Position=p-vec(0,3,0)} end
        end},
    Enum={Material={Air="Air"},RaycastFilterType={Exclude=1},PathWaypointAction={Jump="Jump",Custom="Custom"},
        PathStatus={Success="Success"},PlaybackState={Playing="Playing",Completed="Completed"},EasingStyle={Linear=1}},
    os={clock=function() return now end,date=function() return "" end},
    task={spawn=function(fn) fn() end,wait=function(dt)
        now+=dt
        if scenario=="interrupt" then move._gen+=1 end
        if scenario=="switch" then move.method="Tween" end
    end},
},{__index=getfenv()}))
local function wp(x,y,action) return {Position=vec(x,y,212.5),Action=action or "Walk"} end
local function run(name,points)
    now,path,plans,hops,stops,moves,scenario=0,points,0,{},0,0,name
    metrics,sidesteps={},0
    root.Position=points[1].Position+vec(0,3,0)
    move=build(function(k)
        if k=="route_retry" then return RouteRetry end
        if k=="mountainroute" then return Mountain end
        if k=="hubportal" then return portal end
        if k=="nightreport" then return {record=function(_,_,key,n) metrics[key]=(metrics[key] or 0)+(n or 1) end} end
        if k=="commando" then return {walkExit=function() end} end
        if k=="config" then return {flags={moveMethod="Walk",walkCannon=false,walkGlide=false}} end
    end)
    move.noclip=false
    assert(move.method=="Walk","Walk must be active before combat and UI start")
    local done=move.tweenTo(points[#points].Position)
    assert(not move.travelGen)
    return done
end
local stairs={wp(56,1),wp(60,7,"Jump"),wp(61,14),wp(73,14)}
assert(run("stairs",stairs) and plans==1 and stops==1 and #hops==1)
assert(hops[1].Y==17 and hops[1].X==61,"stand three studs above the final stair")
assert(run("miss",stairs) and plans==2 and #hops==2,"replan after a missed landing")
local blocked={wp(56,1),wp(61,2),wp(66,4),wp(71,6),wp(76,8)}
assert(run("stall",blocked))
assert(sidesteps==1 and #hops==0 and plans==2 and now<3 and metrics.recovered==1)
assert(metrics.seconds>=1.8 and metrics.seconds<2.1,"exclude the successful walk after replanning")
assert(not run("cliff",blocked))
assert(sidesteps==0 and #hops==0 and plans==3 and now<6 and metrics.failed==1)
assert(not run("blocked",blocked))
assert(sidesteps==2 and #hops==0 and metrics.failed==1 and metrics.seconds>0)
assert(not run("cancelSide",blocked))
assert(sidesteps==1 and plans==1 and not metrics.failed and #hops==0)
assert(not run("interrupt",{wp(56,1,"Custom"),wp(66,4),wp(76,8)}))
assert(now==0.05 and moves==1 and #hops==0,"a newer trip cancels the link immediately")
assert(not run("switch",{wp(56,1,"Custom"),wp(66,4),wp(76,8)}))
assert(now==0.05 and #hops==0,"changing method cannot resume the old route by flight")
print("Stairs passed: single height offset, missed landing, stall recovery, link cancellation")
