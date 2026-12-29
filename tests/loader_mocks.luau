-- Used by test_loader.py with the actual loader and startup-gate source.
local state={effects={},visual=0,reveals=0,bridge=0,loading=true,files={}}
local environment={}
local scheduler={}
local function spawn(fn,...)
    local thread=type(fn)=="thread" and fn or coroutine.create(fn)
    local ok,message=coroutine.resume(thread,...); assert(ok,message)
    return thread
end
scheduler.spawn=spawn
scheduler.defer=spawn
scheduler.delay=function(_,fn,...) return spawn(fn,...) end
scheduler.wait=function() return coroutine.yield() end
scheduler.cancel=function() end
local introSource=[==[
return function(req)
    req("astra")
    return {new=function()
        local I={alive=true}
        _test.intro=I
        task.spawn(function() _test.visual+=1 end)
        function I.progress() end
        function I.finish(ok,why,callback) I.done=ok; I.why=why; I.callback=callback end
        function I.skip() I.skipped=true end
        function I.destroy() I.alive=false end
        function I.complete()
            I.alive=false
            if I.done and I.callback then local cb=I.callback; I.callback=nil; cb() end
        end
        return I
    end}
end
]==]
local function moduleSource(name)
    return ([==[
return function(req)
    local name=%q
    if name=="ui" then req("core") end
    task.spawn(function()
        assert(_test.reveals>0,"gameplay worker ran while the menu was still loading: "..name)
        _test.effects[name]=(_test.effects[name] or 0)+1
    end)
    if _scenario=="failure" and name=="combat" then error("partial module failure") end
    if name=="ui" then
        local U={gui={Enabled=false}}
        function U.reveal()
            if _scenario=="reveal_failure" then error("reveal failed") end
            _test.reveals+=1; _test.loading=false; U.gui.Enabled=true
        end
        _test.ui=U
        return U
    end
    if name=="config" then return {flags={}} end
    return {Combat={},stop=function() end,toggle=function() end}
end
]==]):format(name)
end
local root={FindFirstChild=function() end}
local player={Name="Test",PlayerGui=root}
local game={GetService=function(_,name)
    if name=="Players" then return {LocalPlayer=player} end
    if name=="HttpService" then return {JSONEncode=function() return "{}" end} end
    return root
end}
function game:HttpGet(url)
    local name=assert(url:match("/([^/]+)%.lua$"))
    assert(next(state.effects)==nil or not state.loading,"automation started before loading completed")
    if scenario=="superseded_during_load" and name=="core" then environment.AstraSID="new session" end
    if name=="startup" then return startupSource end
    if name=="intro" then
        if scenario=="no_intro" then return "error('intro unavailable')" end
        return introSource
    end
    if name=="astra" then return "return function() task.spawn(function() _test.visual+=1 end); return {} end" end
    if name=="bridge" then return "assert(_test.reveals>0); _test.bridge+=1" end
    return moduleSource(name)
end
environment=setmetatable({
    game=game,task=scheduler,getgenv=function() return environment end,gethui=function() return root end,
    _test=state,_scenario=scenario,
    isfile=function(path) return scenario~="no_bridge_marker" and path=="Pollenix_bridge/enabled.txt" end,
    writefile=function(path,value) state.files[path]=value end,
    readfile=function(path) return state.files[path] end,
    warn=function() end,
    loadstring=function(source,name)
        local chunk,message=loadstring(source,name)
        if chunk then setfenv(chunk,environment) end
        return chunk,message
    end,
},{__index=getfenv()})
environment.AstraStartup={cancel=function() state.oldCancelled=true end}
environment.Astra={stop=function() assert(state.oldCancelled) end}
environment.AstraBridgeEnabled=scenario~="bridge_disabled"
local oldBridge={running=true}
environment.AstraBridge_Test=oldBridge
local expectedBridge=scenario=="bridge_disabled" and 0 or 1
local run=assert(loadstring(loaderSource,"loader"))
setfenv(run,environment)
run()
assert(not oldBridge.running,"pause the old account bridge before constructing the new runtime")
local gate=assert(environment.AstraStartup)
if scenario=="no_intro" then
    assert(gate.ready and state.reveals==1 and state.effects.hive and state.bridge==expectedBridge)
else
    assert(state.visual>0,"the loading animation must remain active")
    assert(next(state.effects)==nil and state.reveals==0 and state.bridge==0)
    assert(not gate.ready and not state.ui or not state.ui.gui.Enabled)
    if scenario=="superseded_during_load" then
        assert(gate.phase=="cancelled")
    elseif scenario=="failure" then
        assert(gate.phase=="cancelled" and not state.intro.done and state.intro.why:find("paused"))
        state.intro.complete()
        assert(next(state.effects)==nil and state.reveals==0)
    else
        assert(state.intro.done and environment.AstraLoading==environment.AstraSID)
        local blocked=environment.AstraSSB.handle("farm",true)
        assert(not blocked.ok)
        if scenario=="skip" then
            state.intro.skip()
            assert(next(state.effects)==nil and not gate.ready and state.reveals==0)
        elseif scenario=="superseded_before_reveal" then environment.AstraSID="new session" end
        state.intro.complete()
        if scenario=="superseded_before_reveal" or scenario=="reveal_failure" then
            assert(gate.phase=="cancelled" and next(state.effects)==nil and state.reveals==0)
        else
            assert(gate.ready and state.reveals==1 and state.bridge==expectedBridge)
            assert(state.effects.hive and state.effects.combat and state.effects.movement and state.effects.core)
            assert(environment.AstraLoading==nil and state.ui.gui.Enabled)
            state.intro.complete(); assert(state.reveals==1 and state.bridge==expectedBridge)
        end
    end
end
print("Loader scenario passed: "..scenario)
