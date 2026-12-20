local plans=require("../games/tds_plans")
local function gui(name, enabled)
    local screen={Name=name,Enabled=enabled,IsA=function(_,kind) return kind=="ScreenGui" end}
    return {GetChildren=function() return {screen} end}
end
assert(not plans.hudReady(nil,false))
for _,name in ipairs({"VersionInfo","LoadingScreen","PollenixTDS","ReactLobbyHud"}) do
    assert(not plans.hudReady(gui(name,true),false))
end
assert(plans.hudReady(gui("ReactLobbyHud",true),true))
assert(not plans.hudReady(gui("ReactUniversalHotbar",true),true))
assert(not plans.hudReady(gui("ReactUniversalHotbar",false),false))
assert(plans.hudReady(gui("ReactUniversalHotbar",true),false))
assert(plans.hudReady(gui("ReactGameMapVoting",true),false))
local factory=require("../games/tds_auto")
local cfg={webhook="unchanged",autoClaim=false,maxSpeed=false}
plans.apply(cfg,"Coins")
assert(cfg.autoJoin and cfg.autoSkip and cfg.autoDifficulty and cfg.autoReady and cfg.difficulty=="Easy")
assert(plans.get(cfg.goal).map=="Dead Ahead" and cfg.source=="Auto")
plans.apply(cfg,"Gems")
assert(cfg.joinMode=="hardcore" and plans.difficulty(cfg)=="Hardcore" and not cfg.autoDifficulty)
plans.apply(cfg,"Event")
assert(not cfg.autoJoin and not cfg.autoSkip and not cfg.autoReady and not cfg.autoDifficulty)
assert(plans.eventMap("Krampus Frosthold") and not plans.eventMap("Dead Ahead"))
plans.stop(cfg)
assert(cfg.source=="Off" and cfg.afterGame=="Nothing" and not cfg.autoJoin)
assert(cfg.webhook=="unchanged" and not cfg.autoClaim and not cfg.maxSpeed)
assert(plans.rate(plans.delta(169,100),300)==828)
assert(plans.rate(1100,450)==8800 and plans.rate(0,20)==0)
assert(not plans.delta(nil,42) and not plans.delta(42,nil) and not plans.rate(123,0))

local n=0
local p=plans.refine(function(x,z)
    n+=1
    return {x,z},-((x-.387)^2+(z+1.013)^2)
end)
assert(n==153 and math.abs(p[1]-.387)<.01 and math.abs(p[2]+1.013)<.01)
assert(not plans.refine(function() return nil end))
assert(plans.refine(function(x,z) return x*x+z*z,1 end)==0)

local vectorMeta={}
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z,kind="Vector3"},vectorMeta) end
vectorMeta.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
local sgf={}
local state={Wave=5,Health=100,MapName="Dead Ahead",TotalWaves=20}
local rs={Shared={Modules={GameState=state,SharedGameFunctions=sgf}},FindFirstChild=function() end}
local values={Cash=500,Coins=120,Gems=69}
local player={FindFirstChild=function(_,name) return {Value=values[name]} end}
local services={ReplicatedStorage=rs,Players={LocalPlayer=player},HttpService={}}
local env=setmetatable({
    game={GetService=function(_,k) return services[k] end},
    require=function(mod) return mod end,
    typeof=function(v) return type(v)=="table" and v.kind or type(v) end,
    Vector3={new=vec},CFrame={new=function() return {} end},
    workspace={FindFirstChild=function() return {} end,
        Raycast=function(_,p) return {Position=vec(p.X,1,p.Z)} end},
    RaycastParams={new=function() return {} end},Enum={RaycastFilterType={Include=true}},
    task={wait=function() end,spawn=function(fn) fn() end},
},{__index=getfenv()})
setfenv(factory,env)
local replicatorReads=0
rs.Client={Modules={Replicators=setmetatable({},{__index=function()
    replicatorReads+=1
    return nil
end})}}
local Auto=factory(plans)
assert(replicatorReads==0)
local pending=Auto.new({goal="Custom"})
pending:useAbilities()
assert(replicatorReads==0)
pending.enemyCount=1
pending:useAbilities()
pending:useAbilities()
assert(replicatorReads==1)
local function equipped()
    return {Troops={[1]="Farm",["3"]="Militant",[4]="Scout",[5]="Engineer"}}
end
local selected,indices=Auto.equipped(equipped,"Coins")
assert(#selected==1 and selected[1]=="Militant" and indices.Militant==3)
assert(#Auto.equipped(equipped,"Custom")==4 and #Auto.equipped(equipped,"Gems")==4)
local actions={{kind="place",name="Scout",idx=1,x=1.211,y=1,z=3}}
local fast={win=true,actions=actions,seconds=300,coins=800,hp=1}
local slow={win=true,actions=actions,seconds=700,coins=900,hp=500}
local gem={win=false,actions=actions,seconds=300,gems=69}
local data={runs={slow,fast,gem}}
assert(Auto.bestRun(data,{Scout=true},"Coins")==fast)
assert(Auto.bestRun(data,{Scout=true},"Gems")==gem)
assert(Auto.bestRun(data,{Scout=true},"Custom")==slow)
assert(not Auto.bestRun(data,{},"Coins"))
local sent,received
local bot=Auto.new({goal="Gems",onResult=function(r) received=r end,invoke=function(_,act,info)
    assert(act=="Place")
    sent=info.Position
    return {kind="Instance",Parent=true,GetPivot=function() return {Position=vec(1.245,4,3)} end}
end})
bot.stats={Scout={price=100,role="Offense"}}
bot.towers,bot.counts,bot.planMap,bot.actionsLog={},{},{},{}
bot.afterPlaced=function() end
bot.canPlace=function() return true end
bot.plan,bot.planIndex=fast,1
sgf.CheckTowerCollisions=function(_,pos) return true,vec(1.25,2,pos.Z) end
assert(bot:replayStep())
assert(sent.X==1.25 and sent.Y==2 and bot.towers[1].pos.X==1.245)
assert(bot.actionsLog[1].x==1.245 and bot.actionsLog[1].y==2 and bot.planMap[1]==bot.towers[1])
sent=nil
sgf.CheckTowerCollisions=function() error("unavailable") end
assert(not bot:placeAt("Scout",vec(7,1,7)) and not sent)
bot.stats.Scout.range=10
bot.samples={{pos=vec(20.3,1,9)}}
local sp={pos=vec(10,1,9),kind="Ground"}
assert(not bot:refine("Scout",sp))
sgf.CheckTowerCollisions=function(_,p) return p.X<=10.341,vec(p.X,1.125,p.Z) end
local target=bot:refine("Scout",sp)
assert(target.X>10.33 and target.X<=10.341 and target.Y==1.125)
bot.rankSpots=function() return {{sp=sp,key="test"}} end
bot.badSpot={}
sgf.CheckTowerCollisions=function() return false end
assert(not bot:place("Scout") and not sent, "must never fall back to an unchecked center")
sgf.CheckTowerCollisions=function() return false end
assert(not bot:placeAt("Scout",vec(7,1,7)) and not sent)
bot.learn={runs={},map="Test",difficulty="Hardcore"}
bot.map,bot.difficulty=bot.learn.map,bot.learn.difficulty
bot.running,bot.lastWaveSeen,bot.lastHealth=true,22,0
bot.coinsStart,bot.gemsStart,bot.startClock=120,0,os.clock()-300
bot:finishRun("base destroyed")
assert(received and received.gems==69 and received.coins==0 and not bot.settling)
bot:finishRun("game over")
assert(#bot.learn.runs==1)
print("TDS passed: presets, event isolation, rates, plan selection, fine placement, accepted coordinates and rewards")
