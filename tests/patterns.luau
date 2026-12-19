local build = require("../patterns")
setfenv(build, setmetatable({Vector3={new=function(x,y,z)
    return {X=x,Y=y,Z=z}
end}}, {__index=getfenv()}))
local P = build()
local pine = "Pine Tree Forest"
assert(P.forField(pine,"Auto","L").pattern=="Pineshift Redux")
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
