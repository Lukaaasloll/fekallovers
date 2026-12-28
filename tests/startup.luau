local Startup=require("../startup")()
local calls,scheduled={},{}
local scheduler={wait=function() return "native wait" end}
local function run(fn,...)
    local thread=type(fn)=="thread" and fn or coroutine.create(fn)
    local ok,message=coroutine.resume(thread,...); assert(ok,message)
    return thread
end
function scheduler.spawn(fn,...) scheduled[#scheduled+1]="spawn"; return run(fn,...) end
function scheduler.defer(fn,...) scheduled[#scheduled+1]="defer"; return run(fn,...) end
function scheduler.delay(seconds,fn,...)
    scheduled[#scheduled+1]=seconds; return run(fn,...)
end
function scheduler.cancel() error("a queued cancellation must not reach the native scheduler") end
local current=true
local gate=Startup.new(scheduler,function() return current end)
gate.task.spawn(function(a,b,c) calls[#calls+1]="farm"; assert(a==1 and b==nil and c==3) end,1,nil,3)
gate.task.defer(function() calls[#calls+1]="movement" end)
gate.task.delay(12,function() calls[#calls+1]="claim hive" end)
local cancelled=gate.task.spawn(function() error("cancelled job ran") end)
gate.task.cancel(cancelled)
assert(#calls==0 and #scheduled==0 and not gate.ready,"nothing runs while the loader builds modules")
assert(gate.task.wait()=="native wait","module initialization may still wait for game objects")
assert(gate.release() and #calls==3 and calls[1]=="farm" and calls[3]=="claim hive")
assert(scheduled[1]=="spawn" and scheduled[2]=="defer" and scheduled[3]==12,"retain scheduling modes after readiness")
assert(not gate.release() and #calls==3,"readiness is released only once")
gate.task.spawn(function() calls[#calls+1]="normal task" end)
assert(#calls==4)
gate=Startup.new(scheduler,function() return current end)
gate.task.spawn(function() error("failed load must not start automation") end)
gate.cancel(); assert(not gate.release())
gate.task.spawn(function() error("cancelled load must stay inert") end)
gate=Startup.new(scheduler,function() return current end)
gate.task.spawn(function() error("superseded load ran") end)
current=false; assert(not gate.release() and gate.phase=="cancelled")
current=true
gate=Startup.new(scheduler,function() return current end)
gate.task.spawn(function() current=false end)
gate.task.spawn(function() error("old queue continued after a newer injection") end)
assert(not gate.release())
current=true
local delayed
local delayedScheduler=setmetatable({delay=function(_,fn) delayed=fn end},{__index=scheduler})
gate=Startup.new(delayedScheduler,function() return current end)
assert(gate.release())
gate.task.delay(10,function() error("a previously ready session leaked work into a new load") end)
gate.cancel(); delayed()
print("Startup gate passed: passive loading, scheduling, arguments, cancellation, failure and supersession")
