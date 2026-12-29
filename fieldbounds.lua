-- Shared ground destinations for field fights, with room for the character at every edge.
return function()
local F={}
local function limits(field,margin)
    margin=margin or 6
    return math.max(0,field.Size.X/2-math.min(margin,math.max(0,field.Size.X/2-1))),
        math.max(0,field.Size.Z/2-math.min(margin,math.max(0,field.Size.Z/2-1)))
end
function F.contains(field,p,margin)
    local x,z=limits(field,margin)
    return math.abs(p.X-field.Position.X)<=x and math.abs(p.Z-field.Position.Z)<=z
end
function F.onField(field,p,margin)
    return F.contains(field,p,margin) and math.abs(p.Y-field.Position.Y-3)<10
end
function F.clamp(field,p)
    local x,z=limits(field)
    return Vector3.new(math.clamp(p.X,field.Position.X-x,field.Position.X+x),field.Position.Y+3,
        math.clamp(p.Z,field.Position.Z-z,field.Position.Z+z))
end
function F.recover(field,me,clear,walkable,preferred)
    preferred=F.clamp(field,preferred or me)
    local best,score
    local function consider(p)
        p=F.clamp(field,p)
        if not clear(p) or (walkable and not walkable(me,p)) then return end
        local value=(p.X-preferred.X)^2+(p.Z-preferred.Z)^2+.15*((p.X-me.X)^2+(p.Z-me.Z)^2)
        if not score or value<score then best,score=p,value end
    end
    consider(preferred)
    if best then return best end
    for _,radius in ipairs({8,16,24,40}) do
        for i=0,15 do
            local a=i*math.pi/8
            consider(Vector3.new(preferred.X+math.cos(a)*radius,preferred.Y,preferred.Z+math.sin(a)*radius))
        end
    end
    -- If a warning disk covers the nearest edge, search the field rather than escaping outside it.
    for x=1,5 do for z=1,5 do
        consider(Vector3.new(field.Position.X+field.Size.X*(x/6-.5),preferred.Y,field.Position.Z+field.Size.Z*(z/6-.5)))
    end end
    return best
end
return F
end
