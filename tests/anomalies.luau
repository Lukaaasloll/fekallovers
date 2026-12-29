local build=require("../core_anomalies")
local planBuild=require("../anomalyplan")
local boundsBuild=require("../fieldbounds")
local Lifecycle=require("../lifecycle")()
local mt={}
local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z},mt) end
function mt.__add(a,b) return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function mt.__sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function mt.__mul(a,b) return v(a.X*b,a.Y*b,a.Z*b) end
function mt.__index(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end end
local vectorEnv=setmetatable({Vector3={new=v}},{__index=getfenv()})
setfenv(boundsBuild,vectorEnv);setfenv(planBuild,vectorEnv)
local Bounds=boundsBuild();local Plan=planBuild(function() return Bounds end)
for _,mode in ipairs({"existing","ready","cooldown","stopTravel","respawn","failure","noProgress","activation"}) do
    local now,connected,listener,presses,reservations,released,speedReleased,moves=0,0,nil,0,0,0,0,0
    local env={AstraSID="test"}
    local field={Position=v(0,0,0),Size=v(100,1,100)}
    local root={Position=v(0,3,0)};local actor=root
    local hum={Health=100,FloorMaterial="Ground",Move=function() end,MoveTo=function(_,p) moves+=1;root.Position=p end}
    local source={id="Bucko",have=0,index=1}
    local goal=mode=="activation" and Plan.goal("Activate 25 Anomalies",source) or Plan.goal("Grow 50 Bamboo Shoots",source)
    local core={farmOn=true,running=true,anomalyGoals={goal}}
    local attrs={Need=10,Meter=0,Solid=false,Locked=false}
    local platform={Position=v(8,0,0),Size=v(2,2,2),IsA=function() return true end}
    local model={GetAttribute=function(_,key) if mode=="failure" and now>1 then error("scene removed") end;return attrs[key] end,FindFirstChild=function() return platform end}
    local f={GetChildren=function() return {model} end,GetAttribute=function() return nil end}
    local active=mode=="existing" or mode=="respawn" or mode=="failure" or mode=="noProgress" or mode=="activation"
    local rune={GetAttribute=function() return 1 end}
    local nativeRunes={Config={TEXT_BUTTON="Activate the Rune"},GetFolder=function() return {GetChildren=function() return {rune} end} end}
    local nativeLR={GetButtonText=function() return mode=="cooldown" and "sleeping" or "Activate the Rune" end,
        FindCombo=function() return {} end,FindRune=function() return rune end,
        Press=function() presses+=1;active=true end}
    local entry={ID=1,Field="Bamboo Field",CFrame={Position=v(0,0,0)}}
    local remote={OnClientEvent={Connect=function(_,cb)
        connected+=1;listener=cb
        return {Disconnect=function() connected-=1 end}
    end}}
    local nativeEvents={RuneOwnEvent=remote,ClientCall=function(name,action)
        assert(name=="RuneEvent" and action=="List","only the native read-only list protocol is called directly")
        listener("List",{entry})
    end}
    local rs={Runes="runes",LocalRunes="localRunes",Events=nativeEvents}
    local move={tweenTo=function()
        if mode=="stopTravel" then core.farmOn=false end
        return true
    end}
    move.reserve=function()
        reservations+=1;local token={};move.reservation=token
        return function() released+=1;move.reservation=nil end,token
    end
    setfenv(build,setmetatable({getgenv=function() return env end,Vector3={new=v,zero=v(0,0,0)},
        require=function(key) return key=="runes" and nativeRunes or key=="localRunes" and nativeLR or key==nativeEvents and nativeEvents or error(tostring(key)) end,
        typeof=function(value) return getmetatable(value)==mt and "Vector3" or type(value) end,
        game={GetService=function(_,key) if key=="ReplicatedStorage" then return rs end;return {LocalPlayer={}} end},
        workspace={FindFirstChild=function(_,key)
            if key=="FlowerZones" then return {FindFirstChild=function() return field end} end
            if key=="Happenings" then return {FindFirstChild=function(_,name) return active and name=="BambooMinigame" and f or nil end} end
        end,GetServerTimeNow=function() return now end},
        Enum={Material={Air="Air"}},os={clock=function() return now end},
        task={wait=function(dt)
            now+=dt
            if mode~="noProgress" then attrs.Meter=now;source.have=now end
            if mode=="respawn" and now>1 then root={Position=v(0,3,0)} end
            if mode~="noProgress" and now>2 then core.farmOn=false end
            if now>(mode=="noProgress" and 64 or 11) then env.AstraSID="replaced" end
            assert(now<75,"bounded worker")
        end},
    },{__index=getfenv()}))
    local modules={anomalyplan=Plan,lifecycle=Lifecycle,walkspeed={limit=function() return function() speedReleased+=1 end end},pickup={}}
    build(function(name) return assert(modules[name],name) end)({Core=core,S={char=function() return {},root,hum end,alive=function() return true end},
        A={collect=function() end,useActive=function(name) assert(name=="Sprinkler Builder") end},Move=move,Cfg={flags={}},Combat={},SID="test",Tok={},loop=function(fn) fn() end})
    assert(connected==0 and not core.paused and not core.anomalyActive and not move.reservation,"always release listeners, pause and movement")
    if mode=="cooldown" or mode=="activation" then assert(presses==0 and reservations==0)
    else
        assert(reservations==1 and released==1 and speedReleased==1)
        if mode=="ready" then assert(presses==1 and moves>0 and core.lastAnomaly.progressed,tostring(presses).." presses, "..moves.." moves; "..tostring(core.lastAnomaly.reason))
        elseif mode=="stopTravel" then assert(presses==0 and moves==0)
        elseif mode=="failure" then assert(core.lastAnomaly.reason:find("scene removed"))
        elseif mode=="noProgress" then assert(core.lastAnomaly.reason:find("55 seconds") and not core.lastAnomaly.progressed)
        elseif mode=="respawn" then assert(root~=actor) end
    end
end
print("Anomaly worker passed: existing games, eligible native rune press, sleeping runes, no fake activation, stop, respawn, scene errors, stalled progress and cleanup")
