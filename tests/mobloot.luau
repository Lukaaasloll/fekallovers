-- Run with luau tests/mobloot.luau.
local build = require("../mobloot")
local tokens = require("../tokens")()
tokens.name = function(o) return o.kind end
local function pos(x, z, y) return {X = x, Y = y or 3, Z = z or 0} end
local objects, now, player = {}, 0, pos(0)
local function token(x, kind, z, y)
    local obj = {Name = "C", Position = pos(x,z,y), Parent = true, Transparency = 0, Orientation = {Z=0},
        IsA = function(_, k) return k == "BasePart" end, kind = kind}
    table.insert(objects, obj)
    return obj
end
local delayed
setfenv(build, setmetatable({
    os = {clock = function() return now end},
    task = {wait = function(dt)
        now += dt
        if delayed and now >= delayed.at then
            delayed.run()
            delayed = nil
        end
    end},
    workspace = {FindFirstChild = function() return {GetChildren = function() return objects end} end},
}, {__index = getfenv()}))
local mods = {
    state = {position = function() return player end},
    tokens = tokens,
}
local start = build(function(k) return mods[k] end)
local center, size = pos(0), pos(140, 80)
local function mob(x)
    return {Parent = true, Position = pos(x), Health = 10}
end
local function active() return true end
local picked = {}
local function walk(goal)
    player = goal
    for _, t in ipairs(objects) do
        if t.Position == goal then
            picked[t] = true
            t.Parent = nil
        end
    end
end
local old = token(-24, "Blueberry")
local left, right = mob(-30), mob(30)
local fight = start(center, size)
fight.watch(left, left, left)
fight.watch(right, right, right)
local early = token(35, "Ticket")
fight.sample()
now = 2
left.Health = 0
local first = token(-31, "Ticket")
local buff = token(-29, "Haste")
local high = token(-32, "Ticket", 0, 40)
local far = token(-30, "Ticket", 38)
fight.sample()
now = 8 -- the other mantis dies six seconds later
right.Parent = nil
fight.sample()
local second
delayed = {at = 9, run = function() second = token(27, "Blueberry") end}
fight.collect(active, walk)
assert(picked[first] and picked[second])
assert(not picked[old] and not picked[early] and not picked[buff] and not picked[high] and not picked[far])
assert(now < 11)
local stopped = start(center, size)
stopped.watch(left, left, left)
token(-30, "Blueberry")
stopped.sample()
stopped.collect(function() return false end, function() error("paused farm moved") end)
print("Mob loot passed: two kills, early and delayed drops, old items, ability tokens, height, range, pause")
assert(tokens.priority("Moon Charm")>tokens.priority("Ticket") and tokens.priority("Ticket")>100)
assert(tokens.priority(nil)==0 and tokens.priority("Haste")<100)
tokens.boost={Blueberry=120}
assert(tokens.priority("Blueberry")>tokens.priority("Moon Charm"))
assert(tokens.priority("Diamond Egg")>tokens.priority("Blueberry"))
tokens.boost=nil
do
    objects,player={},pos(0)
    local drops,enemy=start(center,size),mob(0)
    drops.watch(enemy,enemy,enemy)
    enemy.Parent=nil
    drops.sample()
    local honey,moon=token(1,"Honey"),token(18,"Moon Charm")
    local first
    drops.collect(active,function(goal) first=first or goal; walk(goal) end)
    assert(first==moon.Position and picked[honey],"collect the distant Moon Charm before Honey")
end

objects, player = {}, pos(0)
local encounter = start(center,size)
local bug = mob(5)
encounter.watch(bug,bug,bug)
bug.Health=0
local blocked, stalled, good = token(4,"Ticket"), token(10,"Blueberry"), token(18,"Ticket")
encounter.sample()
local count, skips = 0, {}
local t0 = now
encounter.collect(active,function(pt)
    if pt == stalled.Position then count+=1 else walk(pt) end
end,{
    blocked=function(_,pt) return pt==blocked.Position and "PineappleEgg" or nil end,
    mark=function() end,
    skip=function(_,reason) skips[reason]=true end,
})
assert(skips.PineappleEgg and skips["no progress"] and count==1)
assert(picked[good] and not picked[blocked] and now-t0<3)
print("Drop recovery passed: blocked and stalled drops skipped, reachable drop collected")

objects, player = {}, pos(0)
local retry = start(center,size,"Test")
retry.watch(bug,bug,bug)
local rare = token(7,"Ticket")
retry.sample()
local via, sideways, tries, metrics = pos(4,7), false, 0, {}
local motion = {
    blocked=function() end, mark=function() end,
    skip=function() error("reachable drop skipped") end,
    side=function() return via end,
    event=function(field,key)
        assert(field=="Test")
        metrics[key]=(metrics[key] or 0)+1
    end,
}
retry.collect(active,function(goal)
    if goal==via then sideways=true end
    if goal==rare.Position then tries+=1 end
    if sideways then walk(goal) else player=pos(6) end
end,motion)
assert(tries==2 and picked[rare] and metrics.retryCleared==1 and metrics.retries==1)
local landing=start(center,size,"Test")
landing.watch(bug,bug,bug)
local moving=token(8,"Ticket")
landing.sample()
local oldPos=moving.Position
delayed={at=now+0.12,run=function() moving.Position=pos(11) end}
landing.collect(active,function(goal)
    if goal~=oldPos then walk(goal) end
end,motion)
assert(picked[moving] and metrics.cleared==2 and metrics.retries==1)
local revoked=start(center,size,"Test")
revoked.watch(bug,bug,bug)
local remaining=token(18,"Ticket")
revoked.sample()
local canRun,steps=true,0
revoked.collect(function() return canRun end,function(goal)
    steps+=1
    if goal==via then canRun=false end
end,motion)
assert(steps==2 and not picked[remaining] and not canRun,"lost movement ownership during retry")
print("Smart loot passed: proximity alone is not pickup, side retry, landing retarget")

-- Recorded pickup: Honey remained opaque after rotating from 0 to 55 degrees.
-- By that time the character had already passed the four-stud radius.
objects, player = {}, pos(0)
local sweep = start(center,size,"Test")
sweep.watch(bug,bug,bug)
local honey, oldAnimation, nextDrop = token(2,"Honey"), token(4,"Ticket"), token(14,"Blueberry")
oldAnimation.Orientation.Z = 90
sweep.sample()
local arrived, cleared = nil, metrics.cleared
delayed = {at=now+0.16,run=function()
    player=pos(6.4)
    honey.Orientation.Z=55
    honey.Position=pos(2,0,7)
end}
local began = now
sweep.collect(active,function(goal)
    assert(goal~=oldAnimation.Position,"must not retry a token already rising")
    if goal==honey.Position then player=pos(0.1)
    else arrived=now; walk(goal) end
end,motion)
assert(honey.Parent and honey.Transparency==0 and picked[nextDrop])
assert(arrived-began<0.5 and metrics.cleared==cleared+2)
objects,player={},pos(0)
local distant=start(center,size,"Test")
distant.watch(bug,bug,bug)
local away=token(18,"Ticket")
distant.sample()
cleared=metrics.cleared
distant.collect(active,function() away.Orientation.Z=-90 end,motion)
assert(metrics.cleared==cleared,"remote pickup must not be credited locally")
print("Pickup animation passed: opaque Honey, immediate next target, no credit at distance")

-- Pineapple Patch: crossed Honey 9.4 studs overhead, landed 6.7 studs past it.
objects,player={},pos(17,0,3)
local jump=start(center,size,"Test")
jump.watch(bug,bug,bug)
local missed=token(0,"Honey",0,5.6)
jump.sample()
local commands=0
delayed={at=now+0.18,run=function() player=pos(-6.7,0,3) end}
jump.collect(active,function(goal)
    commands+=1
    if commands==1 then player=pos(1.4,0,15) else walk(goal) end
end,motion)
assert(commands==2 and picked[missed])
objects,player={},pos(1.4,0,15)
local airborne=start(center,size,"Test")
airborne.watch(bug,bug,bug)
local vanished=token(0,"Honey",0,5.6)
airborne.sample()
cleared=metrics.cleared
airborne.collect(active,function() vanished.Parent=nil end,motion)
assert(metrics.cleared==cleared,"passing over a drop is not a pickup")
print("Jump drops passed: correct overshoot once, no credit from above")
