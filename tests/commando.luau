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
local function step(p,b,w,clear)
    local q=c.step(arena,p,b,w,clear or safe)
    assert(q.Y==arena.y and q.X>=arena.x0 and q.X<=arena.x1 and q.Z>=arena.z0 and q.Z<=arena.z1)
    return q
end
local boss,p=v(515,160,47.6),v(535,160)
assert(not c.outside(arena.entry,arena) and c.outside(v(0,0),arena))
local side=step(p,boss,v(0,0))
assert(math.abs(distance(side,boss)-c.gap)<0.01 and distance(side,p)>8)
for _,w in ipairs({v(32.5,0),v(-32.5,0),v(0,32.5),v(0,-32.5),v(15,18)}) do
    local q=step(p,boss,w)
    assert(math.abs(q.X-p.X-w.X*0.16)<0.01 and math.abs(q.Z-p.Z-w.Z*0.16)<0.01)
end
assert(step(v(520,160),boss,v(0,0)).X>530)
assert(step(v(546,160),boss,v(0,0)).X<540)
local function clear(q) return distance(p,q)>9 end
assert(clear(step(p,boss,v(0,0),clear)))
-- Simulate repeated charges, with the player updating every 50 ms.
local function advance(a,b,speed)
    local t=math.min(1,speed*0.05/math.max(0.01,distance(a,b)))
    return v(a.X+(b.X-a.X)*t,a.Z+(b.Z-a.Z)*t)
end
local minGap,maxGap=100,0
for _=1,1200 do
    local nextBoss=advance(boss,p,32.5)
    local q=step(p,boss,v((nextBoss.X-boss.X)*20,(nextBoss.Z-boss.Z)*20))
    boss,p=nextBoss,advance(p,q,60)
    minGap=math.min(minGap,distance(p,boss))
    maxGap=math.max(maxGap,distance(p,boss))
end
print(("Commando: 60s chase, min %.1f max %.1f studs"):format(minGap,maxGap))
assert(minGap>=10 and maxGap<=30)
print("Commando passed: grounded entry, mirroring, spacing, hazards and wall turns")
