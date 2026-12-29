local build=require("../fieldbounds")
local function v(x,y,z) return {X=x,Y=y,Z=z} end
setfenv(build,setmetatable({Vector3={new=v}},{__index=getfenv()}))
local F=build()
local function yes() return true end
for _,size in ipairs({v(80,1,100),v(150,1,120),v(10,1,8),v(1,1,1)}) do
    local field={Position=v(-188,65,-184),Size=size}
    for angle=0,350,10 do
        local a=math.rad(angle)
        local me=v(field.Position.X+math.cos(a)*(size.X/2+3),68,field.Position.Z+math.sin(a)*(size.Z/2+3))
        local preferred=v(me.X+math.cos(a)*14,200,me.Z+math.sin(a)*14)
        local bounded=F.clamp(field,preferred)
        assert(F.contains(field,bounded) and bounded.Y==68)
        local goal=assert(F.recover(field,me,yes,yes,preferred))
        assert(F.contains(field,goal) and F.onField(field,goal))
        assert(math.abs(goal.X-field.Position.X)<=size.X/2 and math.abs(goal.Z-field.Position.Z)<=size.Z/2)
    end
end
local field={Position=v(0,0,0),Size=v(80,1,80)}
local recovered=F.recover(field,v(43,3,0),function(p) return p.X<5 end,yes)
assert(recovered and recovered.X<5 and F.contains(field,recovered),"a blocked edge searches inside the field")
assert(not F.recover(field,v(43,3,0),function() return false end,yes))
assert(not F.recover(field,v(43,3,0),yes,function() return false end))
assert(not F.onField(field,v(20,40,0)) and not F.contains(field,v(39,3,0)))
print("Field bounds passed: 144 edge escapes, narrow fields, ground height, safe alternatives, blocked paths and no unsafe fallback")
