-- Select only live bosses that actually block the requested farming field.
return function()
local P = {}
local fixed = {["Mondo Chick"]="Mountain Top Field",["Coconut Crab"]="Coconut Field",Crab="Coconut Field",["Stump Snail"]="Stump Field"}
function P.choose(field,list,options)
    local best,bestRank
    for _,mob in ipairs(list) do
        local name = mob.name:gsub("%s*%(.*$", "")
        local bossField,rank = fixed[name],2
        if bossField then rank=1
        elseif name:find("Vicious",1,true) or name:find("Windy",1,true) or name:find("Stick Bug",1,true) then
            bossField=options.fieldOf(mob.root.Position)
        end
        if bossField==field and options.alive(mob) and options.mine(mob)
            and (options.includeSkipped or options.now >= (options.skipUntil[name] or 0)) then
            if not bestRank or rank < bestRank then best,bestRank=mob,rank end
        end
    end
    return best
end
return P
end
