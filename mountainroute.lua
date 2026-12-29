-- Tween travel between the 10- and 15-bee plateaus goes to Mountain Top first.
return function()
local R={}
local function plateau(p)
    if p.Y<45 or p.Y>150 then return nil end
    if p.X>=-455 and p.X<=-115 and p.Z>=-275 and p.Z<=-30 then return "west" end
    if p.X>=110 and p.X<=500 and p.Z>=-280 and p.Z<=-65 then return "east" end
end
local function inside(p)
    return p.X>=-150 and p.X<=-25 and p.Y>=40 and p.Y<=118 and p.Z>=-215 and p.Z<=-85
end
function R.crosses(a,b)
    -- An explicit destination inside the cave remains available to combat.
    if inside(a) or inside(b) then return false end
    local first,last=0,1
    for _,axis in ipairs({{"X",-150,-25},{"Y",40,118},{"Z",-215,-85}}) do
        local p,d=a[axis[1]],b[axis[1]]-a[axis[1]]
        if math.abs(d)<1e-8 then
            if p<axis[2] or p>axis[3] then return false end
        else
            local lo,hi=(axis[2]-p)/d,(axis[3]-p)/d
            first,last=math.max(first,math.min(lo,hi)),math.min(last,math.max(lo,hi))
            if first>last then return false end
        end
    end
    return true
end
function R.route(a,b,mountain)
    local function atMountain(p)
        return math.abs(p.X-mountain.X)<50 and math.abs(p.Z-mountain.Z)<57 and p.Y>=mountain.Y-8
    end
    if atMountain(a) or atMountain(b) then return {b} end
    local from,to=plateau(a),plateau(b)
    if from and to and from~=to then return {mountain,b} end
    return {b}
end
return R
end
