local build=require("../tokens")
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local zero=vec(0,0,0)
local now,tick=0,nil
setfenv(build,setmetatable({
    Vector3={new=vec,zero=zero},os={clock=function() return now end},
    task={wait=function(dt) now+=dt; tick(now) end},
},{__index=getfenv()}))
local tokens=build()
local folder={}
local part={Position=vec(10,18,0),Name="C"}
local root,hum={},{Health=100}
local walking,stops,moves,live
function hum:MoveTo(dest)
    assert(dest.Y==root.Position.Y and dest.X==part.Position.X and dest.Z==part.Position.Z)
    moves+=1
    walking=true
end
function hum:Move(v)
    assert(v==zero)
    stops+=1
    walking=false
end
local state={char=function() return nil,root,hum end}
local function run(update)
    part.Parent,root.Position=folder,vec(0,4,0)
    now,tick,walking,stops,moves,live=0,update,false,0,0,true
    return tokens.holdDuplicate(part,folder,state,function() return live end,function() end)
end
local result,held=run(function(t)
    if walking then root.Position=vec(10,4,0) end
    if t>1.12 then part.Parent=nil end
end)
assert(result=="gone" and held>=1 and stops==1 and moves==1)
result,held=run(function(t)
    root.Position=vec(t>=0.5 and t<0.7 and 14 or 10,4,0)
    if t>1.85 then part.Parent=nil end
end)
assert(result=="gone" and stops==2 and held>=1 and held<1.3,"hold restarts after drift")
assert(run(function() part.Parent=nil end)=="expired" and stops==0)
assert(run(function() live=false end)=="interrupted" and moves==1)
assert(run(function() end)=="unreachable" and now<3.6)
assert(run(function() root.Position=vec(10,4,0) end)=="timeout" and now<2)
print("Duped tokens passed: ground projection, stop, continuous hold, drift, timeout and cancellation")
