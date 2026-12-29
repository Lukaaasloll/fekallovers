-- The actual combat module must start for a farm boss even when every combat switch is off.
local build=require("../combat")
local FarmBoss=require("../farmboss")()
local vectorMeta={}
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},vectorMeta) end
function vectorMeta.__add(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function vectorMeta.__sub(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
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
local combat
setfenv(build,setmetatable({
    getgenv=function() return environment end,
    game={GetService=function(_,name) if name=="Players" then return {LocalPlayer=player} end; return {} end},
    workspace={FindFirstChild=function(_,name)
        if name=="Monsters" then return folder end
        if name=="FlowerZones" then return {GetChildren=function() return {zone} end,FindFirstChild=function(_,key) if key==zone.Name then return zone end end} end
    end},
    Vector3={new=vec},
    RaycastParams={new=function() return {} end},Enum={RaycastFilterType={Exclude=1}},
    task={spawn=function() end,wait=function() if combat then combat.running=false end end},os={clock=function() return now end,time=function() return 10000 end},
},{__index=getfenv()}))
local ours=true
local cfg={flags={}}
local approached=false
local modules={farmboss=FarmBoss,boss_status=require("../boss_status")(),windy={},movement={method="Walk",flyDirect=function(_,_,active)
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
print("Farm/combat integration passed: automatic wake, ownership, pause, conversion, challenges, cooldown and stop")
