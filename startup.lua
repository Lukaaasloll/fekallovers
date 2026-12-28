-- Hold this script's background jobs until loading succeeds and the splash closes.
-- Does not replace Roblox's global task library or affect other scripts.
return function()
local Startup={}
function Startup.new(scheduler,current)
    local gate={ready=false,phase="loading"}
    local queue,pending={},{}
    current=current or function() return true end
    gate.task=setmetatable({},{__index=scheduler})
    local function schedule(kind,seconds,fn,...)
        assert(type(fn)=="function" or type(fn)=="thread","expected a function or coroutine")
        local args=table.pack(...)
        local function invoke()
            if not gate.ready or not current() then return end
            if type(fn)=="thread" then return scheduler.spawn(fn,table.unpack(args,1,args.n)) end
            return fn(table.unpack(args,1,args.n))
        end
        if gate.phase=="ready" and current() then
            if kind=="delay" then return scheduler.delay(seconds,invoke) end
            return scheduler[kind](invoke)
        end
        local handle=coroutine.create(invoke)
        if gate.phase=="loading" and current() then
            local job={handle=handle,kind=kind,seconds=seconds}
            queue[#queue+1]=job; pending[handle]=job
        else
            coroutine.resume(handle) -- return an inert, completed handle after cancellation
        end
        return handle
    end
    function gate.task.spawn(fn,...) return schedule("spawn",nil,fn,...) end
    function gate.task.defer(fn,...) return schedule("defer",nil,fn,...) end
    function gate.task.delay(seconds,fn,...) return schedule("delay",seconds,fn,...) end
    function gate.task.cancel(handle)
        local job=pending[handle]
        if job then job.cancelled=true; pending[handle]=nil; return end
        return scheduler.cancel(handle)
    end
    function gate.cancel()
        gate.ready=false; gate.phase="cancelled"
        for _,job in ipairs(queue) do job.cancelled=true end
        table.clear(queue); table.clear(pending)
    end
    function gate.release()
        if gate.phase~="loading" then return false end
        if not current() then gate.cancel(); return false end
        gate.phase="ready"; gate.ready=true
        local jobs=queue; queue={}
        for _,job in ipairs(jobs) do
            pending[job.handle]=nil
            if not current() or not gate.ready then gate.cancel(); return false end
            if not job.cancelled and coroutine.status(job.handle)=="suspended" then
                if job.kind=="delay" then scheduler.delay(job.seconds,job.handle)
                else scheduler[job.kind](job.handle) end
            end
        end
        return true
    end
    return gate
end
return Startup
end
