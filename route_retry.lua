-- Per-destination recovery, independent of movement generations and rendering.
return function()
local Retry={}
function Retry.new(clock)
    local entries,last={},nil
    local function key(p) return ("%d:%d:%d"):format(math.floor(p.X/8+.5),math.floor(p.Y/8+.5),math.floor(p.Z/8+.5)) end
    local function copy(p) return {X=p.X,Y=p.Y,Z=p.Z} end
    local function distant(a,b) return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2>24^2 end
    local R={}
    function R.clear() table.clear(entries);last=nil end
    function R.success(goal)
        local k=key(goal);if last==entries[k] then last=nil end;entries[k]=nil
    end
    function R.wait(goal,start)
        local k=key(goal);local e=entries[k]
        if not e then return 0 end
        if clock()-e.at>120 or distant(e.start,start) then R.success(goal);return 0 end
        return math.max(0,(e.untilTime or 0)-clock())
    end
    function R.failure(goal,start,reason)
        local k,now=key(goal),clock()
        R.wait(goal,start)
        local e=entries[k]
        if not e or now-e.at>45 then e={hits=0};entries[k]=e end
        e.hits+=1;e.at=now;e.start=copy(start);e.goal=copy(goal);e.reason=tostring(reason or "No route progress"):sub(1,180)
        if e.hits>=3 then e.untilTime=now+math.min(60,15*2^(math.min(e.hits,5)-3));last=e end
        local count=0;for _ in pairs(entries) do count+=1 end
        if count>24 then
            local oldest,at
            for name,item in pairs(entries) do if name~=k and (not at or item.at<at) then oldest,at=name,item.at end end
            if oldest then entries[oldest]=nil end
        end
    end
    function R.status(goal)
        local e
        if goal then e=entries[key(goal)] else e=last end
        if not e or (e.untilTime or 0)<=clock() then return nil end
        return {seconds=math.ceil(e.untilTime-clock()),goal=copy(e.goal),reason=e.reason,failures=e.hits}
    end
    return R
end
return Retry
end
