-- Ordered preferences are opt-in; omitted activities retain their normal order.
return function()
local P={}
P.activities={"Tokens","Duped Tokens","Bubbles","Coconuts","Crosshairs","Fuzzy Bombs","Showers","Puppy Ball"}
function P.normalize(values,allowed)
    local result,seen={},{}
    for _,value in ipairs(type(values)=="table" and values or {}) do
        if type(value)=="string" and not seen[value] and (not allowed or allowed[value]) then
            result[#result+1]=value; seen[value]=true
        end
    end
    return result
end
function P.move(values,value,offset)
    local index=table.find(values,value)
    if not index then return false end
    local target=math.clamp(index+offset,1,#values)
    table.remove(values,index); table.insert(values,target,value)
    return true
end
function P.add(values,value)
    if type(value)~="string" or value=="" or table.find(values,value) then return false end
    values[#values+1]=value; return true
end
function P.remove(values,value)
    local index=table.find(values,value)
    if index then table.remove(values,index); return true end
    return false
end
function P.run(order,jobs,active)
    local sequence=P.normalize(order,jobs)
    for _,name in ipairs(P.activities) do P.add(sequence,name) end
    for _,name in ipairs(sequence) do
        if not active() then return false end
        if jobs[name] then
            local ok,message=pcall(jobs[name])
            if not ok then return false,name..": "..tostring(message) end
        end
    end
    return active()
end
return P
end
