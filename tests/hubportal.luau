local build=require("../hubportal")
local mt={}
local function v(x,y,z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},mt)
end
function mt.__sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
setfenv(build,setmetatable({Vector3={new=v}},{__index=getfenv()}))
local P=build()
local center=v(216.2,54,513.5)
assert(P.inside(v(214.32,54.07,512.10)) and P.inside(v(218.09,54.07,514.92)))
local function check(a,b,walk)
    local path=assert(P.route(a,b,walk))
    assert(path[#path]==b)
    for _,p in ipairs(path) do
        assert(not P.crosses(a,p))
        a=p
    end
    return #path
end
for _,walk in ipairs({true,false}) do
    for deg=0,355,5 do
        local x,z=60*math.cos(math.rad(deg)),60*math.sin(math.rad(deg))
        assert(check(v(center.X+x,54,center.Z+z),v(center.X-x,54,center.Z-z),walk)>1)
    end
    assert(check(v(150,90,514),v(280,90,514),walk)==1)
    assert(check(v(150,54,410),v(280,54,410),walk)==1)
    assert(not P.route(v(0,0,0),center,walk))
    local escape=P.route(v(222,54,518),v(100,54,410),walk)
    assert(escape[1].X>222 and not P.inside(escape[1]))
end
assert(check(v(216,0,514),v(216,100,514),false)>1)
print("Sticker Hub passed: both triggers, 144 crossings, clear routes, vertical flight and safe exit")
