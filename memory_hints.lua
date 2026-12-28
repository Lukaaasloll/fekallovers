-- Remember observed faces only. No clicks, remotes or hidden-face discovery.
return function()
local H={}
function H.new()
    local model={seen={}}
    function model.clear()
        model.board,model.chances=nil,nil
        table.clear(model.seen)
    end
    function model.observe(board,slots,chances)
        if not board then model.clear(); return {} end
        if board~=model.board or (chances and model.chances and chances>model.chances) then
            model.clear(); model.board=board
        end
        model.chances=chances
        local present,hints={},{}
        for _,entry in ipairs(slots) do
            present[entry.slot]=true
            local old=model.seen[entry.slot]
            if old and old.tile~=entry.tile then model.seen[entry.slot]=nil end
            if entry.up==true and entry.visible~=false and entry.face and type(entry.face.image)=="string" and entry.face.image~="" then
                model.seen[entry.slot]={tile=entry.tile,face=table.clone(entry.face)}
            end
            local remembered=model.seen[entry.slot]
            if remembered and not entry.up and entry.visible~=false then hints[entry.slot]=remembered.face end
        end
        for slot in pairs(model.seen) do if not present[slot] then model.seen[slot]=nil end end
        return hints
    end
    return model
end
return H
end
