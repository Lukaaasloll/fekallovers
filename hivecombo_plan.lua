-- Plan swaps of existing bees. No item use or changes to the supplied hive.
return function()
local P={}
function P.key(x,y) return x..":"..y end
function P.coords(key) local x,y=key:match("^(%d+):(%d+)$");return tonumber(x),tonumber(y) end
function P.flatten(hive,unlocked)
    local out={}
    for y=1,10 do for x=1,5 do
        if (y-1)*5+x<=(unlocked or 25) then
            local c=hive["x"..x];local b=c and c["y"..y]
            out[P.key(x,y)]=type(b)=="table" and b.Type and b.Type~="Empty" and b or false
        end
    end end
    return out
end
function P.expand(map)
    local hive={}
    for key,bee in pairs(map) do
        local x,y=P.coords(key);hive["x"..x]=hive["x"..x] or {};hive["x"..x]["y"..y]=bee or {Type="Empty"}
    end
    return hive
end
local function canonical(v)
    if type(v)~="table" then return type(v)..":"..tostring(v) end
    local keys={};for k in pairs(v) do keys[#keys+1]=k end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local out={}
    for _,k in ipairs(keys) do out[#out+1]=canonical(k).."="..canonical(v[k]) end
    return "{"..table.concat(out,";").."}"
end
function P.fingerprint(bee)
    if not bee then return "empty" end
    return canonical({Type=bee.Type,Lvl=bee.Lvl,Traits=bee.Traits,Mutas=bee.Mutas,Birth=bee.Birth,Equips=bee.Equips})
end
function P.signature(map)
    local out={};for key,bee in pairs(map) do out[key]=P.fingerprint(bee) end;return out
end
function P.same(map,signature)
    for key,bee in pairs(map) do if signature[key]~=P.fingerprint(bee) then return false end end
    for key in pairs(signature) do if map[key]==nil then return false end end
    return true
end
function P.matches(bee,slot,def,mutationGroup)
    if not bee or bee.Type~=slot[3] or (tonumber(bee.Lvl) or 1)<(tonumber(def.Level) or 1) then return false end
    if slot.Gifted or slot[4] then
        local gifted=false;for _,trait in pairs(bee.Traits or {}) do if trait=="Gifted" then gifted=true end end
        if not gifted then return false end
    end
    if def.Mutation then
        local hit=false
        for key in pairs(bee.Mutas or {}) do if mutationGroup(key)==def.Mutation then hit=true end end
        if not hit then return false end
    end
    return true
end
function P.plan(def,map,opts)
    opts=opts or {};local locked=opts.locked or {};local nodes=0
    local keys={};for key in pairs(map) do keys[#keys+1]=key end;table.sort(keys)
    local order={};for i in ipairs(def.Slots) do order[#order+1]=i end
    table.sort(order,function(a,b)
        local ag,bg=def.Slots[a].Gifted or def.Slots[a][4],def.Slots[b].Gifted or def.Slots[b][4]
        if (ag and true or false)~=(bg and true or false) then return ag and true or false end
        return a<b
    end)
    local match=function(bee,i) return P.matches(bee,def.Slots[i],def,opts.mutationGroup or function() end) end
    -- Check a distinct bee exists for each requirement, including duplicate gifted/plain requirements.
    local used={}
    for _,i in ipairs(order) do
        local found
        for _,key in ipairs(keys) do if not used[key] and match(map[key],i) then found=key;break end end
        if not found then return nil,"Missing matching "..(def.Slots[i].Gifted and "gifted " or "")..def.Slots[i][3].." bee, level or mutation" end
        used[found]=true
    end
    local best
    for _,placement in ipairs(def.Placements or {}) do
        if best and #best.moves==0 then break end
        local targets,valid={},true
        for i,slot in ipairs(placement.Slots) do targets[i]=P.key(slot[1],slot[2]);if map[targets[i]]==nil then valid=false end end
        if not valid then continue end
        local state=table.clone(map);local moves,fixed={},{}
        local function search(index)
            nodes+=1;if nodes>(opts.maxNodes or 20000) then return end
            if best and #moves>=#best.moves then return end
            if index>#order then
                if opts.verify and not opts.verify(state,placement) then return end
                best={moves=table.clone(moves),placement=placement,signature=P.signature(map),result=P.signature(state),combo=def.Name}
                return
            end
            local i=order[index];local target=targets[i]
            if match(state[target],i) then fixed[target]=true;search(index+1);fixed[target]=nil;return end
            if locked[target] then return end
            for _,source in ipairs(keys) do
                if source~=target and not locked[source] and not fixed[source] and match(state[source],i) then
                    if opts.canSwap and not opts.canSwap(state,source,target) then continue end
                    local move={from=source,to=target,fromBee=P.fingerprint(state[source]),toBee=P.fingerprint(state[target])}
                    state[source],state[target]=state[target],state[source]
                    moves[#moves+1]=move;fixed[target]=true
                    search(index+1)
                    fixed[target]=nil;moves[#moves]=nil
                    state[source],state[target]=state[target],state[source]
                end
            end
        end
        search(1)
    end
    if best then return best end
    return nil,nodes>=(opts.maxNodes or 20000) and "Search limit reached; try another placement or unlock protected slots" or "No valid arrangement with the current slot and combo protections"
end
function P.execute(plan,ctx)
    if #plan.moves>ctx.budget then return false,"Swap budget is below the preview cost" end
    local map,count=ctx.snapshot()
    if not P.same(map,plan.signature) then return false,"Hive changed; preview again" end
    if count<#plan.moves then return false,"Not enough owned Slot-Swappers" end
    local expectedHive=plan.signature
    for i,move in ipairs(plan.moves) do
        if not ctx.active() then return false,"Stopped" end
        map,count=ctx.snapshot()
        if count<1 or not P.same(map,expectedHive) or P.fingerprint(map[move.from])~=move.fromBee or P.fingerprint(map[move.to])~=move.toBee then return false,"Hive or inventory changed; stopped before the next swap" end
        local expected=table.clone(map);expected[move.from],expected[move.to]=expected[move.to],expected[move.from]
        local signature=P.signature(expected)
        local ok,reason=ctx.swap(move.from,move.to)
        if not ok then return false,"Swap rejected: "..tostring(reason) end
        local deadline=ctx.clock()+8;local applied=false
        repeat
            local latest,remaining=ctx.snapshot()
            if P.same(latest,signature) and remaining==count-1 then applied=true;break end
            if not ctx.active() then return false,"Stopped after the current swap" end
            ctx.wait(.15)
        until ctx.clock()>=deadline
        if not applied then return false,"Swap was not confirmed; stopped without retrying it" end
        expectedHive=signature
        ctx.progress(i,#plan.moves)
    end
    if not ctx.verify() then return false,"Arrangement finished, but the game has not activated this combo" end
    return true,"Combo active"
end
return P
end
