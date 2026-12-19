-- Deterministic Ant Field, including start, interruption and pass guards.
local build=require("../challengeplan")
local controller=require("../challenges")
local mt={}
local function v(x,y,z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt)
end
function mt.__sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
setfenv(build,setmetatable({Vector3={new=v}},{__index=getfenv()}))
local P=build()
assert(P.ant("Army Ant (Lvl 4)") and P.ant("Giant Ant") and not P.ant("Mantis"))
assert(P.antTask("Defeat 20 Ants") and P.antTask("Score 100 in the Ant Challenge"))
assert(not P.antTask("Defeat Mantises") and not P.antTask("Collect white pollen"))
assert(not P.antTask("Defeat a spider for an Ant Pass"))
local f={antchallenge=true,antMode="Quest Only",antKeep=2,sparkstaff=true}
assert(not P.permit(f,false,3) and not P.permit(f,true,2) and P.permit(f,true,3))
assert(not P.permit(f,true,nil))
assert(P.permit({["qtask_Kill Ants"]=true},true,1))
local function yes() return true end
local center=v(0,0,0)
local zone={Position=center,Size=v(120,1,44),IsA=yes}
local here=v(0,3,0)
local token=v(14,3,0)
assert(P.canPlace(zone,here,"Basic Sprinkler",{}))
assert(not P.canPlace(zone,here,"Basic Sprinkler",{token}))
assert(not P.canPlace(zone,here,"Silver Soakers",{token}))
assert(P.canPlace(zone,v(-25,3,0),"Silver Soakers",{token}))
assert(not P.canPlace(zone,v(-25,3,0),"Silver Soakers",{token,here}))
assert(not P.canPlace(zone,v(59,3,0),"Golden Gushers",{}))
assert(not P.canPlace(zone,here,"Unknown",{}))
local good=P.step(zone,here,{}, {},{token},yes)
assert(good.X==token.X and good.Z==token.Z)
local hot=P.step(zone,here,{},{{p=token,radius=7}},{token},yes)
assert((hot-token).Magnitude>7)
local fire={p=v(11,3,0),radius=8,fire=true}
local across=P.step(zone,here,{}, {fire},{v(23,3,0)},yes)
assert(across.X<10,"do not run through fire to a safe token")
local flee=P.step(zone,v(9,3,0),{}, {fire},{v(22,3,0)},yes)
assert(flee.X<=9 and (flee-fire.p).Magnitude>8,"leave fire without crossing it")
local mower=P.step(zone,here,{},{{p=v(30,3,0),v=v(-40,0,0),radius=7}},{token},yes)
assert((mower-token).Magnitude>7)
local edge=P.step(zone,v(55,3,14),{{p=v(40,3,12)}},{},{v(60,3,20)},yes)
assert(P.inside(zone,edge,4))
local dodge=P.step(zone,here,{}, {},{token},function(p) return p.X<5 end)
assert(dodge.X<5)
print("Ant planning passed: quest filter, reserve, bounds, moving mower, fire, warning disks and safe tokens")

local function node(t)
    t.FindFirstChild=function(self,k) return self[k] end
    t.GetDescendants=function() return {} end
    return t
end
local pad=v(100,3,0)
local toy=node({Platform={Position=pad,IsA=yes},Busy={Value=false},CostType={Value="AntPass"},CostAmount={Value=1}})
local label={IsA=yes,Text="Score: 37",Name="Score"}
toy.GetDescendants=function() return {label} end
local world=node({Toys=node({["Ant Challenge"]=toy}),FlowerZones=node({["Ant Field"]=zone})})
local clock,passes,uses,tool,steps,save=0,3,0,"Petal Wand",0,nil
local running=true
local mode="normal"
local function wait(dt)
    clock+=dt
    if mode=="cancel" and here~=pad then running=false end
    if mode=="normal" and steps>=6 then here=pad end
end
local env={
    game={GetService=function(_,k)
        if k=="Players" then return {LocalPlayer={Name="Test"}} end
        return {JSONEncode=function(_,data) return data end}
    end},
    workspace=world,os={clock=function() return clock end,time=function() return 500 end},
    task={wait=wait},getgenv=function() return {} end,
    isfile=function() return false end,writefile=function(_,data) save=data end,
}
setfenv(controller,setmetatable(env,{__index=getfenv()}))
local deps={challengeplan=P,config={flags=f},progression={beeCount=function() return 20 end},
    hive={count=function() return 3 end},
    state={alive=yes,position=function() return here end,char=function() return nil,nil,{MoveTo=function(_,p)
        assert(P.inside(zone,p,4)); steps+=1
    end} end},
    actions={getStats=function() return {Eggs={AntPass=passes}} end,
        getCollector=function() return tool end,equip=function(t) tool=t end,
        antChallenge=function()
            uses+=1
            if mode~="timeout" then here=v(0,3,0) end
        end,collect=function() end}}
local function run()
    local c={antNeeded=true}
    here=v(100,3,0)
    controller(function(k) return deps[k] end)(c,function() return running end,function() return {} end,
        function() here=pad;return true end,yes,yes)
    c.antChallenge()
    assert(not c.busy and not c.antPlaying and tool=="Petal Wand")
    return c
end
toy.Busy.Value=true
assert(run().antStatus=="Arena occupied" and uses==0)
toy.Busy.Value=false
toy.CostType.Value="Ticket"
assert(run().antStatus=="Check entry cost" and uses==0)
toy.CostType.Value="AntPass"
passes=2
run()
assert(uses==0,"reserve changed during travel")
passes=3
local c=run()
assert(uses==1 and save.player=="Test" and save.total==1 and save.best==37 and save.rounds[1].score==37)
c.antChallenge()
assert(uses==1,"immediate restart")
mode="timeout"
c=run()
assert(c.antStatus=="Entry not confirmed" and c.antHistory.total==0)
mode="cancel"
c=run()
assert(uses==3 and tool=="Petal Wand" and c.antStatus=="Cancelled")
running,mode,steps=true,"normal",0
f.antchallenge,f.antMode=false,nil
c=run()
c.antNeeded=false
clock+=30
assert(c.requestAntOnce(3) and not c.requestAntOnce(0))
c.antChallenge()
assert(uses==3 and c.antStatus=="Keeping pass reserve")
clock+=30
assert(c.requestAntOnce(1))
c.antChallenge()
clock+=601
c.antChallenge()
assert(uses==4 and not f.antchallenge and f.antKeep==2)
print("Ant lifecycle passed: pass recheck, confirmed entry, history, cooldown, timeout, cancellation and tool restoration")
