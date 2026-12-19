-- Offline route comparison. Run with luau tests/patterncoverage.luau.
-- Estimates flower coverage and pickup opportunities, not actual honey or drops.
local map, patterns = require("../map"), require("../patterns")
local env = setmetatable({Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}}, {__index=getfenv()})
setfenv(map, env)
setfenv(patterns, env)
local P = patterns()

-- Sample a closed circuit at most two studs apart. At an assumed 28 studs/s, measure
-- the chance a grid point is reached within 5 s (token) or 10 s (flowers)
-- from a uniformly random start time. Include the walk back to the origin.
local function visits(pts)
    local grid = {}
    local x,z,length = 0,0,0
    local x0,x1,z0,z1 = 0,0,0,0
    for _,p in ipairs(pts) do
        x0,x1 = math.min(x0,p.X),math.max(x1,p.X)
        z0,z1 = math.min(z0,p.Z),math.max(z1,p.Z)
    end
    local function hit(times,key,at,window)
        local prev = times[key]
        if prev then
            prev.total += math.min(window,at-prev.last)
            prev.last = at
        else
            times[key] = {first=at,last=at,total=0}
        end
    end
    table.insert(pts,{X=0,Z=0})
    for _,p in ipairs(pts) do
        local dx,dz = p.X-x,p.Z-z
        local dist = math.sqrt(dx*dx+dz*dz)
        local steps = math.ceil(dist/2)
        for i=1,steps do
            local a,b = x+dx*i/steps-(x0+x1)/2,z+dz*i/steps-(z0+z1)/2
            local at = length+dist*i/steps
            for u=math.ceil((a-6)/2),math.floor((a+6)/2) do
                for v=math.ceil((b-6)/2),math.floor((b+6)/2) do
                    local d2 = (u*2-a)^2+(v*2-b)^2
                    if d2>36 then continue end
                    local key = u*1000+v
                    local c = grid[key] or {x=math.abs(u*2),z=math.abs(v*2)}
                    grid[key] = c
                    hit(c,"flowers",at,280)
                    if d2<=16 then hit(c,"tokens",at,140) end
                end
            end
        end
        length += dist
        x,z = p.X,p.Z
    end
    local function chance(t,window)
        if not t then return 0 end
        return (t.total+math.min(window,length+t.first-t.last))/length
    end
    for _,c in pairs(grid) do
        c.flowers,c.tokens = chance(c.flowers,280),chance(c.tokens,140)
    end
    return {grid=grid,w=x1-x0,d=z1-z0}
end

-- Compare both orientations in the central half of each usable dimension.
-- Discard clipped paths. The geometric mean gives equal weight to both goals.
local function score(route,w,d)
    if route.w>w or route.d>d then return 0 end
    local flowers,tokens = 0,0
    for _,c in pairs(route.grid) do
        if c.x<=w/4 and c.z<=d/4 then
            flowers += c.flowers
            tokens += c.tokens
        end
    end
    return math.sqrt(flowers*tokens)
end

local routes = {}
for _,name in ipairs({"Lines","Snake","Squares","XSnake","CornerXSnake","e_lol","Fork","SuperCat","Diamond"}) do
    for _,size in ipairs({"XS","S","M","L","XL"}) do
        for reps=1,7 do
            local route = visits(P.build({pattern=name,size=size,reps=reps}))
            route.id = name.." "..size.." x"..reps
            table.insert(routes,route)
        end
    end
end
-- Pine uses its field-specific wall alignment, not a centered sweep.
for field,f in pairs(map().fields) do
    if field=="Ant Field" or field=="Pine Tree Forest" then continue end
    local w,d = f.size.X-12,f.size.Z-12
    local best,id = 0,nil
    for _,route in ipairs(routes) do
        local normal,turned = score(route,w,d),score(route,d,w)
        if math.max(normal,turned)>best then
            best = math.max(normal,turned)
            id = route.id..(turned>normal and " rotated" or "")
        end
    end
    local cfg = P.forField(field,"Auto")
    local chosen = visits(P.build(cfg))
    assert(best>0 and score(chosen,w,d)>=best-1e-6, field.." expected "..id)
end
print("Route coverage passed: 16 fields, 315 configurations in both orientations")
