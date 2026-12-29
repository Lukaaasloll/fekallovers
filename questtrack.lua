-- Use Bee Swarm's own checkbox / tracker; preserve tracks the player already chose.
return function()
local Q={}
function Q.new(data,refresh)
    local selected,mode
    local T={}
    local function release()
        if selected and mode=="auto" and data.IsTracked(selected) then data.SetTracked(selected,false);refresh(selected,false) end
        selected,mode=nil,nil
    end
    function T.sync(id,inField)
        if id~=selected then
            release()
            selected=id
            if id then mode=data.IsTracked(id) and "manual" or "pending" end
        end
        if not selected then return end
        local checked=data.IsTracked(selected)
        if (mode=="auto" or mode=="manual") and not checked then
            -- Leaving and re-entering the field must not undo a manual uncheck.
            mode="suppressed"
        elseif mode=="pending" and checked then mode="manual" end
        if inField==false then
            if mode=="auto" then
                data.SetTracked(selected,false);mode="pending";refresh(selected,false)
            end
            return
        end
        if mode=="pending" then
            data.SetTracked(selected,true);mode="auto";refresh(selected,true)
        end
    end
    function T.clear() release() end
    return T
end
return Q
end
