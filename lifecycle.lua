-- Session-owned connections and cleanup; closing is synchronous and idempotent.
return function()
local Lifecycle={}
function Lifecycle.new(current)
    local closed=false
    local cleanups={}
    local L={}
    function L.current() return not closed and current() end
    function L.add(value)
        local cleanup=type(value)=="function" and value or function() value:Disconnect() end
        if closed then pcall(cleanup) else cleanups[#cleanups+1]=cleanup end
        return value
    end
    function L.connect(signal,callback)
        if not L.current() then return nil end
        return L.add(signal:Connect(function(...)
            if L.current() then return callback(...) end
        end))
    end
    function L.close()
        if closed then return end
        closed=true
        for i=#cleanups,1,-1 do pcall(cleanups[i]) end
        table.clear(cleanups)
    end
    return L
end
return Lifecycle
end
