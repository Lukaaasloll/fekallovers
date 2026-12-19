local build = require("../commando")
local function v(x,z,y) return {X=x,Y=y or 46.5,Z=z} end
setfenv(build,setmetatable({
    Vector3={new=function(x,y,z) return v(x,z,y) end},
    workspace={FindFirstChild=function() end},
},{__index=getfenv()}))
local c=build()
local arena=c.arena()
local function safe() return true end
local function distance(p,q) return math.sqrt((p.X-q.X)^2+(p.Z-q.Z)^2) end
local function step(p,b,w,clear,emote,limit)
    local speed=limit or 60
    local input=c.input(c.step(arena,p,b,w,clear or safe,emote),speed)
    assert(input.Y==0 and input.X^2+input.Z^2<=1.00001)
    return v(input.X*speed,input.Z*speed)
end
local boss,p=v(515,160,47.6),v(535,160)
assert(not c.outside(arena.entry,arena) and c.outside(v(0,0),arena))
local function danger() return false end
for _,pos in ipairs({p,v(516,160),v(550,160)}) do
    assert(distance(step(pos,boss,v(32.5,0,9),danger,"Hide"),v(0,0))==0)
end
assert(distance(step(p,boss,v(0.1,0.2,12)),v(0,0))==0)
for _,w in ipairs({v(32.5,0),v(-32.5,0),v(0,32.5),v(0,-32.5),v(15,18)}) do
    assert(distance(step(p,boss,w),w)<0.01)
    assert(distance(step(v(534,160),boss,w),w)<0.01)
end
assert(step(p,boss,v(32.5,0),nil,nil,16).X==16)
assert(step(p,boss,v(32.5,0),nil,nil,0).X==0)
assert(step(v(520,160),boss,v(0,0)).X>0)
assert(step(v(546,160),boss,v(0,0)).X<0)
local function clear(q) return distance(p,q)>9 end
assert(distance(step(p,boss,v(0,0),clear),v(0,0))>0)
-- Simulate repeated charges, with the player updating every 50 ms.
local function advance(a,b,speed)
    local t=math.min(1,speed*0.05/math.max(0.01,distance(a,b)))
    return v(a.X+(b.X-a.X)*t,a.Z+(b.Z-a.Z)*t)
end
local minGap,maxGap=100,0
for _=1,1200 do
    local nextBoss=advance(boss,p,32.5)
    local q=step(p,boss,v((nextBoss.X-boss.X)*20,(nextBoss.Z-boss.Z)*20))
    boss,p=nextBoss,v(p.X+q.X*.05,p.Z+q.Z*.05)
    assert(p.X>=arena.x0 and p.X<=arena.x1 and p.Z>=arena.z0 and p.Z<=arena.z1)
    minGap=math.min(minGap,distance(p,boss))
    maxGap=math.max(maxGap,distance(p,boss))
end
print(("Commando: 60s chase, min %.1f max %.1f studs"):format(minGap,maxGap))
assert(minGap>=10 and maxGap<=30)
print("Commando passed: grounded entry, mirroring, spacing, hazards and wall turns")
