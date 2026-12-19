local build = require("../commando")
local wall = {CanCollide=true,IsA=function(_,kind) return kind=="BasePart" end}
local vines = {FindFirstChild=function() return wall end}
local toys = {FindFirstChild=function() return vines end}
local function v(x,z,y) return {X=x,Y=y or 46.5,Z=z} end
setfenv(build,setmetatable({
    Vector3={new=function(x,y,z) return v(x,z,y) end},
    workspace={FindFirstChild=function(_,key) if key=="Toys" then return toys end end},
},{__index=getfenv()}))
local c=build()
local arena=c.arena()
assert(c.vinesClosed())
wall.CanCollide=false
assert(not c.vinesClosed())
wall=nil
assert(not c.vinesClosed())
local pine,hive=v(-328,-163,68),v(-113,331,6)
for _,goal in ipairs({pine,hive}) do
    local path=c.walkExit(v(492.6,191.1),goal)
    assert(#path==7 and path[1].X>476 and path[7].X==351)
    for _,q in ipairs(path) do assert(math.abs(q.Z-166)<2) end
    assert(c.walkExit(v(406,165,36),goal)[1].X==402)
    assert(not c.walkExit(v(355,167,33),goal))
end
assert(not c.walkExit(pine,hive) and not c.walkExit(arena.entry,v(500,165)))
assert(c.walkExit(arena.entry,v(513,-175,94)))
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

-- Replay the stalled entry from the level 7 fight. Directional input is
-- ignored by the fake character until the controller issues a walk target.
local calls, last, direction = 0, nil, nil
local hum={WalkSpeed=60}
function hum:Move(analog) direction=analog; last=nil end
function hum:MoveTo(point) last=point; calls+=1 end
local entry = arena.entry
local moving = v(33,0)
local drive={}
for i=0,6 do
    assert(c.drive(drive,arena,hum,entry,moving,i/20)=="direction")
    assert(direction.X==33/60 and calls==0)
end
assert(c.drive(drive,arena,hum,entry,moving,0.36)=="walk")
assert(math.abs(last.X-entry.X-33*.14)<.001 and last.Y==arena.y)
c.drive(drive,arena,hum,entry,moving,0.4)
assert(calls==1,"avoid restarting each frame")
c.drive(drive,arena,hum,entry,v(-33,0),0.42)
assert(calls==2 and last.X<entry.X,"turn without waiting for the stride")
for i=1,100 do
    local stopped=c.step(arena,entry,boss,moving,safe,"Hide")
    assert(c.drive(drive,arena,hum,entry,stopped,.42+i/20)=="still")
    assert(not last and direction.X==0 and direction.Z==0)
end
assert(c.drive(drive,arena,hum,entry,moving,6)=="walk" and last)
assert(c.drive(drive,arena,hum,entry,moving,8.1)=="stalled" and not last)

local run={}
for i=0,100 do
    local me=v(entry.X+i*.4,entry.Z)
    assert(c.drive(run,arena,hum,me,moving,i/20)=="direction","moving normally")
end
c.drive({walk=true},arena,hum,v(arena.x1-1,arena.z1-1),v(100,100),0)
assert(last.X==arena.x1 and last.Z==arena.z1)
print("Commando walking passed: ignored input, bounded targets, reversal, Hide and stall timeout")

-- Level 7, just after Hide: 18.9 studs apart and six from the wall.
-- The old 0.92-stud correction was already inside MoveTo's arrival radius.
local rest = v(532.2,129)
local chick = v(548.3,139)
local postHide = {walk=true}
for i=0,80 do
    local request=c.step(arena,rest,chick,v(0,0),safe,"None")
    assert(c.drive(postHide,arena,hum,rest,request,i/20)=="still")
    assert(not last)
end
for i=81,150 do
    assert(c.drive(postHide,arena,hum,rest,v(6.55,0),i/20)=="walk")
end
assert(c.drive(postHide,arena,hum,rest,moving,7.6)=="walk")
assert(c.drive(postHide,arena,hum,rest,moving,9.7)=="stalled")
assert(distance(step(rest,chick,v(0,0),function(q) return distance(q,rest)>4 end),v(0,0))>0)
print("Commando post-Hide pause passed: stationary gap, small corrections and real obstruction")
