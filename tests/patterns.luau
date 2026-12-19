local build = require("../patterns")
setfenv(build, setmetatable({Vector3={new=function(x,y,z)
    return {X=x,Y=y,Z=z}
end}}, {__index=getfenv()}))
local P = build()
local pine = "Pine Tree Forest"
assert(P.forField(pine,"Auto","L").pattern=="Kettle")
assert(P.forField(pine,"Pineshift Redux","L").pattern=="Pineshift Redux")
assert(P.forField("Rose Field","Kettle","L")==P.presets["Rose Field"])
assert(P.forField("Rose Field","Snake","L").size=="L")
local cfg = P.forField(pine,"Kettle")
local start = P.sprinklerOffset(cfg)
assert(start.X==-28 and start.Z==28 and cfg.reps==1 and cfg.size=="M")
local pts = P.build(cfg)
local function close(a,b) return math.abs(a-b)<0.001 end
assert(#pts==88 and close(pts[1].X,12.5) and close(pts[1].Z,0))
assert(close(pts[6].X,12.5) and close(pts[6].Z,12.5))
assert(close(pts[7].Z,18.5) and close(pts[17].X,-18.5))
for _,size in ipairs({"XS","S","M","L","XL"}) do
    local path=P.build(P.forField(pine,"Kettle",size))
    for i,p in ipairs(path) do
        assert(p.Y==0 and math.abs(p.X)<39 and math.abs(p.Z)<54)
        if i%44==0 then assert(close(p.X,0) and close(p.Z,0)) end
        if i>44 then
            assert(close(p.X,path[i-44].X) and close(p.Z,path[i-44].Z))
        end
    end
end
print("Kettle passed: Pine only, wall offsets, dual circuits, bounds, sizes and presets")

local map = require("../map")
setfenv(map,getfenv(build))
local tested = 0
for field,f in pairs(map().fields) do
    local choices = P.choices(field)
    assert(choices[1]=="Auto" and #choices==13)
    local seen,marked = {},0
    for _,label in ipairs(choices) do
        local name,size = P.selection(field,label,"XL")
        assert(not seen[name] and (name=="Auto" or type(P[name])=="function"))
        seen[name]=true
        assert(P.label(field,name)==label)
        if label~=name then
            marked+=1
            assert(label==name.." (Best)" and label==choices[2])
            local best = P.forField(field,"Auto","XL")
            assert(name==best.pattern and size==best.size and P.forField(field,name,size)==best)
            assert(P.forField(field,name,"XL").size=="XL" and best.size==size)
            local x0,x1,z0,z1 = 0,0,0,0
            for _,p in ipairs(P.build(best)) do
                x0,x1 = math.min(x0,p.X),math.max(x1,p.X)
                z0,z1 = math.min(z0,p.Z),math.max(z1,p.Z)
            end
            assert(x1>x0 and z1>z0 and x1-x0<=f.size.X-12 and z1-z0<=f.size.Z-12,field)
        else
            assert(size=="XL")
        end
    end
    assert(marked==(field=="Ant Field" and 0 or 1))
    tested+=marked
end
assert(tested==17 and P.forField("Unknown","Auto").pattern=="Snake")
print("Pattern recommendations passed: 17 fields, menu labels, overrides, dimensions and fallback")
