local build=require("../zone35")
local function v(x,y,z) return {X=x,Y=y,Z=z} end
setfenv(build,setmetatable({Vector3={new=v},Enum={PathWaypointAction={Jump="Jump",Walk="Walk"}}},{__index=getfenv()}))
local Z=build()
local coconut,pepper=v(-254,69,469),v(-489,121,536)
assert(Z.escape(v(-253,29,422)).Z<408)
assert(not Z.escape(coconut) and not Z.escape(pepper))
local function check(from,goal)
    local pts=assert(Z.route(from,goal)); local jumps=0
    for i,wp in ipairs(pts) do
        if i>1 then
            local previous=pts[i-1].Position
            local rise=wp.Position.Y-previous.Y
            assert(rise<20,"never fly over the 35-bee wall")
            if rise>4 then assert(wp.Action=="Jump"); jumps+=1 end
        end
    end
    return pts,jumps
end
local pts,n=check(v(-245,17,422),coconut)
local gate=false
for _,wp in ipairs(pts) do if wp.Position.X==-383 and wp.Position.Z==394 then gate=true end end
assert(pts[1].Position.X==-302 and gate and n==6)
local _,all=check(v(-113,4,331),pepper); assert(all==9)
local plateau,nPlateau=check(v(-360,50,378),coconut); assert(plateau[1].Position.X==-360 and nPlateau==3)
local east,nEast=check(coconut,pepper); assert(east[1].Position.X==-311 and nEast==4)
local west,nWest=check(v(-420,72,448),pepper); assert(west[1].Position.X==-378 and nWest==4)
local _,upper=check(v(-410,97,490),pepper); assert(upper==2)
local down,nDown=check(pepper,coconut); assert(nDown==0)
assert(down[#down].Position.X==-308)
assert(not Z.route(pepper,pepper) and not Z.route(coconut,coconut))
assert(not Z.route(coconut,v(200,20,20)))
print("35-bee routes passed: gate approach, both Coconut sides, Pepper steps, descent and other fields")
