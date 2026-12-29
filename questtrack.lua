-- Use Bee Swarm's own checkbox / tracker; preserve tracks the player already chose.
return function()
local Q={}
function Q.new(data,refresh)
    local selected,owned
    local T={}
    local function release()
        if selected and owned and data.IsTracked(selected) then data.SetTracked(selected,false);refresh(selected,false) end
        selected,owned=nil,nil
    end
    function T.sync(id)
        if id==selected then
            -- A manual uncheck wins until Astra selects a different quest.
            if selected and not data.IsTracked(selected) then owned=false end
            return
        end
        release()
        selected=id
        if id and not data.IsTracked(id) then
            data.SetTracked(id,true);owned=true;refresh(id,true)
        end
    end
    function T.clear() release() end
    return T
end
return Q
end
