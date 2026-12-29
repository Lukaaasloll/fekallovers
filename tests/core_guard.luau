local build=require("../core_guard")
local Lifecycle=require("../lifecycle")()
local function signal()
    local S={connections={}}
    function S:Connect(callback)
        local c={Connected=true,callback=callback};function c:Disconnect() self.Connected=false end
        self.connections[#self.connections+1]=c;return c
    end
    function S:Fire(...)
        for _,c in ipairs(self.connections) do if c.Connected then c.callback(...) end end
    end
    function S:count() local n=0;for _,c in ipairs(self.connections) do if c.Connected then n+=1 end end;return n end
    return S
end
for _,supersede in ipairs({false,true}) do
    local idle,errors,desc=signal(),signal(),signal()
    local env={AstraSID="old"};local jobs={};local clicks,teleports=0,0
    local scheduler={wait=function() coroutine.yield() end,cancel=function() error("executor cannot cancel") end}
    function scheduler.spawn(fn)
        local thread=coroutine.create(fn);jobs[#jobs+1]=thread
        local ok,message=coroutine.resume(thread);assert(ok,message);return thread
    end
    local player={Idled=idle,Name="Demo",DisplayName="Demo"}
    local core={running=false,fieldMotion={}}
    local cfg={flags={reconnect=true},autoClaimHive=false}
    local services={Players={LocalPlayer=player},GuiService={ErrorMessageChanged=errors},
        VirtualUser={CaptureController=function() end,ClickButton2=function() clicks+=1 end},
        TeleportService={TeleportToPlaceInstance=function() teleports+=1 end}}
    setfenv(build,setmetatable({getgenv=function() return env end,task=scheduler,
        game={GetService=function(_,key) return services[key] end,PlaceId=1,JobId="test"},
        Vector2={new=function() return {} end},workspace={DescendantAdded=desc,GetDescendants=function() return {} end,FindFirstChild=function() end},
    },{__index=getfenv()}))
    build(function(name) assert(name=="lifecycle");return Lifecycle end)({SID="old",Core=core,S={},Combat={},Move={},Cfg=cfg,loop=scheduler.spawn})
    assert(idle:count()==1 and errors:count()==1 and desc:count()==1)
    idle:Fire();assert(clicks==1)
    errors:Fire("disconnected");assert(teleports==1)
    if supersede then env.AstraSID="new" else core.guardScope.close() end
    for _,thread in ipairs(jobs) do
        if coroutine.status(thread)=="suspended" then local ok,message=coroutine.resume(thread);assert(ok,message) end
    end
    idle:Fire();errors:Fire("again")
    assert(clicks==1 and teleports==1,"old handlers and retries must never act after cleanup")
    assert(idle:count()==0 and errors:count()==0 and desc:count()==0)
    core.guardScope.close()
end
print("Guard cleanup passed: idle, reconnect, effects connections, in-flight retries, repeated close and supersession")
