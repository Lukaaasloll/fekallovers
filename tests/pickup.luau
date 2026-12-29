local build=require("../pickup")
local speedBuild=require("../walkspeed")
local flags={speedhack=true,walkspeed=60}
local Speed=speedBuild(function() return {flags=flags} end)
local now,tick=0,nil
local function v(x,y,z) return {X=x,Y=y,Z=z} end
setfenv(build,setmetatable({Vector3={new=v,zero=v(0,0,0)},task={wait=function(dt) now+=dt;tick(dt) end}},{__index=getfenv()}))
local P=build(function(name)
    if name=="walkspeed" then return Speed end
    if name=="tokens" then return {available=function(part) return part.Parent and not part.picked end} end
    error(name)
end)
local function run(mode)
    now=0
    local part={Parent={},Position=v(30,2,0)}
    local root={Position=v(0,3,0)}
    local original=root
    local target,stopped,held=nil,0,0
    local h={WalkSpeed=30,Health=100,GetPropertyChangedSignal=function() return {Connect=function() return {Disconnect=function() end} end} end}
    function h:MoveTo(p) target=p;assert(p.Y==3) end
    function h:Move() stopped+=1;target=nil end
    Speed.sync(h)
    tick=function(dt)
        Speed.sync(h)
        if mode=="respawn" and now>.1 then root={Position=v(0,3,0)} end
        if mode=="error" and now>.1 then error("injected failure") end
        if target and mode~="stuck" then
            local dx=target.X-root.Position.X
            root.Position=v(root.Position.X+math.sign(dx)*math.min(math.abs(dx),h.WalkSpeed*dt),3,0)
        end
        if math.abs(root.Position.X-30)<=1.5 then
            held+=dt
            if mode=="pickup" and held>=.3 then part.picked=true end
        end
    end
    local result=P.walk(part,{clock=function() return now end,char=function() return {},root,h end,timeout=2,
        active=function() return mode~="stop" or now<.1 end})
    assert(h.WalkSpeed==60,"restore the configured speed after every exit")
    if mode=="pickup" then assert(result=="collected" and held>=.3 and stopped>0)
    elseif mode=="respawn" then assert(result=="interrupted" and root~=original)
    elseif mode=="stop" then assert(result=="interrupted")
    else assert(result=="timeout" and now<2.1) end
    Speed.stop()
end
for _,mode in ipairs({"pickup","unconfirmed","stuck","stop","respawn"}) do run(mode) end
assert(not pcall(run,"error"));Speed.stop()
print("Pickup passed: 60-speed approach, braking, server animation, no false credit, stop, timeout and respawn")
