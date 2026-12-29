-- The actual combat module must start for a farm boss even when every combat switch is off.
local build=require("../combat")
local FarmBoss=require("../farmboss")()
local vectorMeta={}
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},vectorMeta) end
function vectorMeta.__add(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function vectorMeta.__sub(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function vectorMeta.__mul(a,b) return vec(a.X*b,a.Y*b,a.Z*b) end
function vectorMeta.__unm(a) return vec(-a.X,-a.Y,-a.Z) end
function vectorMeta.__index(a,key) if key=="Unit" then return a*(1/a.Magnitude) end end
local boundsBuild=require("../fieldbounds")
setfenv(boundsBuild,setmetatable({Vector3={new=vec}},{__index=getfenv()}))
local Bounds=boundsBuild()
local battleBuild=require("../battle_tokens")
setfenv(battleBuild,setmetatable({Vector3={new=vec}},{__index=getfenv()}))
local Tok=require("../tokens")()
local Battle=battleBuild(function(name) return name=="fieldbounds" and Bounds or name=="tokens" and Tok or error(name) end)
local environment={AstraSID="test"}
local field,now="Coconut Field",0
local core={farmOn=true,requestedField=function() return field end}
environment.Astra=core
local root={Parent=true,Position=vec(-254,72,469)}
local humanoid={Health=100}
local model={Name="Coconut Crab (Lvl 12)",Parent=true}
function model:FindFirstChild(name) if name=="HumanoidRootPart" then return root end end
function model:FindFirstChildOfClass(name) if name=="Humanoid" then return humanoid end end
function model:GetAttribute() return nil end
local folder={GetChildren=function() return {model} end}
local zone={Name="Coconut Field",Position=vec(-254,69,469),Size=vec(120,1,84),IsA=function() return true end}
local player={CharacterAdded={Connect=function() return {Disconnect=function() end} end}}
local combat,duringWait
local drops={}
local spikeFolder
setfenv(build,setmetatable({
    getgenv=function() return environment end,
    game={GetService=function(_,name) if name=="Players" then return {LocalPlayer=player} end; return {} end},
    workspace={FindFirstChild=function(_,name)
        if name=="Monsters" then return folder end
        if name=="Collectibles" then return {GetChildren=function() return drops end} end
        if name=="Particles" then return spikeFolder end
        if name=="FlowerZones" then return {GetChildren=function() return {zone} end,FindFirstChild=function(_,key) if key==zone.Name then return zone end end} end
    end,Raycast=function(_,from,delta) if delta.Y<0 then return {Position=vec(from.X,zone.Position.Y,from.Z)} end end},
    Vector3={new=vec,zero=vec(0,0,0)},
    RaycastParams={new=function() return {} end},Enum={RaycastFilterType={Exclude=1}},
    task={spawn=function() end,wait=function() if duringWait then duringWait() elseif combat then combat.running=false end end},os={clock=function() return now end,time=function() return 10000 end,date=function() return "test" end},
},{__index=getfenv()}))
local ours=true
local cfg={flags={}}
local approached=false
local modules={walkspeed={limit=function() return function() end end},pickup={},farmboss=FarmBoss,fieldbounds=Bounds,battle_tokens=Battle,boss_status=require("../boss_status")(),windy={},movement={method="Walk",flyDirect=function(_,_,active)
        assert(active(),"boss approach must accept farm priority with the Crab switch off")
        core.farmOn=false;assert(not active(),"farm off cancels the forced approach");core.farmOn=true
        approached=true;return false
    end},actions={},config=cfg,hive={stats=function() return {MonsterTimes={}} end},nightreport={record=function() end},
    bossflight={crab=function(f) return f.Position end},commando={},
    state={alive=function() return true end,mobTarget=function() return ours end,
        char=function() return nil,nil,nil end,position=function() return vec(-254,3,400) end},
    challenges=function(C) C.antChallenge=function() return false end end,mobspacing=function() end}
local C=build(function(name) return assert(modules[name],name) end)
combat=C
local selected,selectedField=C.farmBoss()
assert(selected and selected.model==model and selectedField==field)
assert(C.anyEnabled(),"farming must wake combat without changing any toggle")
assert(next(cfg.flags)==nil)
for _,flag in ipairs({"stopped","paused","converting","roboRound"}) do
    core[flag]=true;assert(not C.farmBoss(),flag.." owns the character");core[flag]=false
end
C.antPlaying=true;assert(not C.farmBoss());C.antPlaying=false
core.farmOn=false;assert(not C.anyEnabled());core.farmOn=true
field="Pepper Patch";assert(not C.farmBoss());field="Coconut Field"
ours=false;assert(not C.farmBoss());ours=true
C.skipUntil["Coconut Crab"]=100
assert(not C.farmBoss() and C.farmBoss(field,nil,true),"recovery prevents farming this field without forcing a death loop")
now=101;assert(C.farmBoss())
humanoid.Health=0;assert(not C.farmBoss())
C.farmPriority={name="Coconut Crab",field=field};C.stop();assert(not C.farmPriority)
humanoid.Health=100
C.run()
assert(approached,"actual combat dispatch must choose the requested field boss")
assert(next(cfg.flags)==nil,"forcing a boss must not enable or save its standalone toggle")
local walked=false
approached=false
modules.movement.walkFor=function(goal) assert(goal==zone.Position);walked=true;return false end
C.run()
assert(walked and not approached,"Walk approaches the Coconut field first; a failed walk must not turn into a long flight")
humanoid.MaxHealth=100;humanoid.Health=100
C.activeTarget="Coconut Crab";C.statusTarget={model=model,root=root,hum=humanoid,name=model.Name}
C.busy=true;C.farmPriority={name="Coconut Crab",field=field}
local first=C.bossStatus();assert(first.hp==100 and first.ratio==1 and not first.eta)
now+=5;humanoid.Health=75
local nextStatus=C.bossStatus();assert(nextStatus.hp==75 and nextStatus.eta==15)
assert(nextStatus.reason=="Clearing the field before farming")
C.stop();core.farmOn=false;assert(not C.bossStatus(),"stopped fights cannot leave stale cards")
local windyDispatched=false
model.Name="Wild Windy Bee (Lvl 12)";cfg.flags.windy=true
modules.windy.fight=function(ctx)
    assert(ctx.active() and ctx.target.model==model)
    windyDispatched=true;C.running=false
end
C.run();assert(windyDispatched,"Windy must use the dedicated walking routine, never generic hover attack")
-- Exercise Vicious's real boxed-in fallback at the field edge.
model.Name="Vicious Bee (Lvl 12)";cfg.flags.windy=false;cfg.flags.vicious=true
local avatar={Position=zone.Position+vec(53,3,0),FindFirstChild=function() end}
local goals={}
local playerHum={Health=100,MaxHealth=100,Move=function() end}
function playerHum:MoveTo(goal) assert(Bounds.contains(zone,goal));goals[#goals+1]=goal end
modules.state.char=function() return {},avatar,playerHum end
modules.state.position=function() return avatar.Position end
modules.movement.method="Tween"
modules.movement.flyFor=function() error("an on-field Vicious fight must not fly outside") end
C.hazards={{pos=zone.Position,r=30,untilT=10000}}
C.run()
assert(#goals>0 and goals[1].X<=zone.Position.X+zone.Size.X/2-6,"boxed-in retreat clamps to a safe point inside the field")
goals={};C.hazards={{pos=zone.Position,r=200,untilT=10000}}
C.run();assert(#goals==0,"an entirely unsafe field must not trigger an out-of-field escape")
goals={};C.hazards={}
local waits=0
duringWait=function()
    waits+=1
    if waits==1 then avatar.Position=zone.Position+vec(65,3,0) else C.running=false end
end
C.run();duringWait=nil
assert(#goals>=2 and Bounds.contains(zone,goals[2]),"Vicious walks back to a bounded destination after knockback")
avatar.Position=zone.Position+vec(53,3,0);goals={};waits=0
local fallReturns=0
modules.movement.flyFor=function(goal)
    assert(goal==zone.Position);fallReturns+=1;avatar.Position=goal+vec(0,3,0);return true
end
duringWait=function()
    waits+=1
    if waits==1 then avatar.Position=zone.Position+vec(65,-20,0) else C.running=false end
end
C.run();duringWait=nil
assert(fallReturns==1 and Bounds.onField(zone,avatar.Position),"fall recovery returns to the original field before fighting again")
avatar.Position=zone.Position+vec(53,3,0);goals={}
local focus={Name="C",Parent=true,Position=zone.Position+vec(50,3,4),Transparency=0,Orientation={Z=0},IsA=function() return true end}
function focus:FindFirstChild(name) if name=="FrontDecal" then return {Texture="rbxassetid://1629649299"} end end
drops={focus}
C.run()
assert(#goals>0 and goals[1].X==focus.Position.X and goals[1].Z==focus.Position.Z,"the actual Vicious fight walks over a safe Focus token before resuming the dodge pattern")
goals={};local spikeDisconnected=false
local thorn={Name="Thorn",Parent=true,Position=focus.Position,IsA=function() return true end}
spikeFolder={GetChildren=function() return {thorn} end,ChildAdded={Connect=function()
    return {Disconnect=function() spikeDisconnected=true end}
end}}
C.run()
assert(#goals>0 and (goals[1].X~=focus.Position.X or goals[1].Z~=focus.Position.Z),"existing spikes block token detours when joining an active fight")
assert(spikeDisconnected)
print("Farm/combat integration passed: automatic wake, ownership, pause, conversion, challenges, cooldown and stop")
