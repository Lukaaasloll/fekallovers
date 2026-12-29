local build=require("../windy")
local boundsBuild=require("../fieldbounds")
local battleBuild=require("../battle_tokens")
local mt={}
local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z},mt) end
function mt.__add(a,b) return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function mt.__sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function mt.__mul(a,b) return v(a.X*b,a.Y*b,a.Z*b) end
local function distance(a,b) return math.sqrt((a.X-b.X)^2+(a.Z-b.Z)^2) end
local now,tick=0,nil
setfenv(build,setmetatable({Vector3={new=v,zero=v(0,0,0)},
    task={wait=function(dt) now+=dt;if tick then tick(dt) end end},
    os={clock=function() return now end}},{__index=getfenv()}))
setfenv(boundsBuild,setmetatable({Vector3={new=v}},{__index=getfenv()}))
local Bounds=boundsBuild()
setfenv(battleBuild,setmetatable({Vector3={new=v}},{__index=getfenv()}))
local Tok=require("../tokens")()
local Battle=battleBuild(function(name) return name=="fieldbounds" and Bounds or name=="tokens" and Tok or error(name) end)
local W=build(function(name) return name=="fieldbounds" and Bounds or name=="battle_tokens" and Battle or error(name) end)
local first={Name="First",Position=v(0,0,0),Size=v(150,1,120)}
local second={Name="Second",Position=v(250,40,0),Size=v(120,1,100)}
local fields={first,second}
local zero=v(0,0,0)
local p=W.new(function() return now end)
assert(not p.observe(v(0,10,0),fields,zero))
now=.7;assert(not p.observe(v(0,10,0),fields,zero))
now=1.3;assert(p.observe(v(0,10,0),fields,zero)==first)
now=1.4;assert(not p.observe(v(0,14,0),fields,zero),"vertical takeoff revokes a settled field while still above it")
now=2.8;assert(not p.observe(v(0,14,0),fields,zero))
now=4.1;assert(p.observe(v(0,14,0),fields,zero)==first)
now=4.2;assert(not p.observe(v(4,14,0),fields,zero),"horizontal motion revokes the same field")
now=5;assert(not p.observe(v(125,110,0),fields,zero),"leave the field instead of chasing airborne positions")
now=6;assert(not p.observe(v(250,50,0),fields,v(80,0,0)))
now=7;assert(not p.observe(v(250,50,0),fields,zero))
now=8.3;assert(p.observe(v(250,50,0),fields,zero)==second)
assert(W.inField(first,v(20,3,0)) and not W.inField(first,v(20,40,0)))
assert(not W.inField(first,v(200,3,0)))
local function safe() return true end
local boss,me=v(0,10,0),v(23,3,0)
local start=me
local goal=p.point(first,boss,me,true,safe,safe)
assert(goal.Y==3 and math.abs(distance(goal,boss)-23)<.01)
now+=.1;assert(p.point(first,boss,me,true,safe,safe)==goal,"keep a walk destination while making progress")
for _=1,20 do
    me=goal;now+=.3;goal=assert(p.point(first,boss,me,true,safe,safe))
    assert(goal.Y==3 and distance(goal,boss)>=22.9)
end
assert(distance(me,start)>5,"walk around the boss rather than stand above it")
now+=2;local reversed=p.point(first,boss,me,true,safe,safe)
assert(reversed and reversed~=goal,"a stuck walk changes direction")
local injured=p.point(second,v(250,50,0),v(273,43,0),false,safe,safe)
assert(injured.Y==43 and math.abs(distance(injured,v(250,50,0))-36)<.01,"low health retreats on the ground")
now+=.1
local healed=p.point(second,v(250,50,0),v(273,43,0),true,safe,safe)
assert(math.abs(distance(healed,v(250,50,0))-23)<.01,"health changes immediately replace a cached walk target")
now+=3
local hazard=p.point(first,boss,v(23,3,0),true,function(q) return q.Z<=0 end,safe)
assert(hazard and hazard.Z<=0,"choose a safe arc around a warning disk")
now+=3
assert(not p.point(first,boss,v(23,3,0),true,function() return false end,safe),"do not walk into a field covered by hazards")
now+=3
local edge=p.point(first,v(65,10,0),v(45,3,0),true,safe,safe)
assert(edge and math.abs(edge.X)<=70 and math.abs(edge.Z)<=55,"stay inside field edges")
local corridor=W.new(function() return now end).point(first,boss,v(23,3,0),true,
    function(q) return q.X< -20 and math.abs(q.Z)<1 end,safe)
assert(not corridor,"the emergency fallback must not cut through Windy to reach a clear endpoint")

local function fight(scenario)
    now=0
    local flights,moves,collects,releases,stingers=0,0,0,0,0
    local waiting,walking,stopped=false,false,0
    local knocked=false
    local tokenPicked,tokenStatus=false,false
    local tokenGoal=v(23,3,9)
    local cancelled=false
    local root={Position=(scenario=="transfer" or scenario=="cancel") and v(250,43,0) or v(23,3,0)}
    local actor=root
    local hum={Health=scenario=="injured" and 30 or 100,MaxHealth=100}
    local target={root={Position=v(0,10,0),AssemblyLinearVelocity=zero}}
    local destination
    function hum:Move() destination=nil;stopped+=1 end
    function hum:MoveTo(q)
        moves+=1;destination=q
        local f=q.X>150 and second or first
        assert(Bounds.contains(f,q),"every walking destination stays inside the field margin")
        assert(q.Y==f.Position.Y+3,"walking never follows boss altitude")
        if scenario=="injured" then assert(distance(q,target.root.Position)>35) end
    end
    tick=function(dt)
        if scenario=="transfer" then
            if now>=4 then target.root.Position=v(250,50,0)
            elseif now>=3 then target.root.Position=v(125,110,0) end
            if now>=3 and now<4 then assert(flights==1,"no flight while Windy is between fields") end
        end
        if scenario=="respawn" and now>.9 then root={Position=v(250,43,0)} end
        if (scenario=="knockback" or scenario=="knockbackTransit" or scenario=="fallTransit") and now>2 and not knocked then
            root.Position=scenario=="fallTransit" and v(90,-20,0) or v(78,3,0);knocked=true
            if scenario~="knockback" then target.root.Position=v(125,110,0) end
        end
        if scenario=="airborne" and now>2 and not knocked then root.Position=v(23,40,0);knocked=true end
        if scenario=="airborne" and now>3.5 then root.Position=v(root.Position.X,3,root.Position.Z) end
        if scenario=="airborne" and now>2 and now<3.5 then assert(flights==0,"an upward knockback must not start a flight") end
        if destination and root==actor then
            local d=distance(root.Position,destination)
            if d>.01 then root.Position=root.Position+(destination-root.Position)*(math.min(1,16*dt/d)) end
        end
        assert(now<10,"bounded test")
    end
    W.fight({target=target,clock=function() return now end,
        active=function() return not cancelled and now<8 end,current=function() return true end,
        alive=function() return true end,char=function() return {},root,hum end,fields=function() return fields end,
        safe=safe,walkable=safe,release=function() releases+=1 end,
        fly=function(q,active)
            flights+=1;assert(active())
            if scenario=="cancel" then cancelled=true;assert(not active());return false end
            if scenario=="transfer" and flights==1 then
                local previous=target.root.Position;target.root.Position=v(125,110,0)
                assert(active(),"finish a safe field landing when Windy leaves instead of dropping midway")
                target.root.Position=previous
            end
            local f=q.X>150 and second or first
            assert(q.Y==f.Position.Y+3 and distance(q,target.root.Position)>14,"land beside Windy on the field")
            root.Position=q;return true
        end,
        status=function(text)
            if text then
                waiting=waiting or text:find("Waiting",1,true)~=nil;walking=walking or text:find("Walking",1,true)~=nil
                tokenStatus=tokenStatus or text:find("Collecting Rage",1,true)~=nil
            end
        end,
        tokens=function(_,_,_,healthy)
            if scenario=="tokens" and healthy and not tokenPicked then return tokenGoal,"Rage" end
        end,
        collect=function()
            collects+=1
            if scenario=="tokens" and distance(root.Position,tokenGoal)<1 then tokenPicked=true end
        end,tooStrong=function() return false end,stinger=function() stingers+=1 end})
    tick=nil
    if scenario=="transfer" then assert(flights==2 and waiting and walking and moves>5 and collects>5)
    elseif scenario=="cancel" then assert(flights==1 and moves==0)
    elseif scenario=="respawn" then assert(now<1.2)
    else
        assert(flights==0 and moves>5 and stingers>5,"on-field combat stays grounded and waits during airborne field changes")
        if knocked and scenario~="fallTransit" then assert(Bounds.onField(first,root.Position),"walk back inside after a knockback, including while Windy is travelling") end
        if scenario=="tokens" then assert(tokenPicked and tokenStatus,"walk over a battle token, then resume circling") end
    end
    assert(releases>=1 and stopped>0)
end
fight("ground")
fight("injured")
fight("transfer")
fight("cancel")
fight("respawn")
fight("knockback")
fight("knockbackTransit")
fight("fallTransit")
fight("tokens")
fight("airborne")
print("Windy passed: settled fields, grounded circles, spacing, hazards, boundaries, low HP, transfers, no airborne chase, cancellation and respawn")
