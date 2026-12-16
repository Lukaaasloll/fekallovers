-- Run with luau tests/mobloot.luau.
local build = require("../mobloot")
local function pos(x, z, y) return {X = x, Y = y or 3, Z = z or 0} end
local objects, now, player = {}, 0, pos(0)
local function token(x, kind, z, y)
    local obj = {Name = "C", Position = pos(x,z,y), Parent = true, Transparency = 0,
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
    tokens = {items = {Blueberry = true, Ticket = true}, name = function(o) return o.kind end},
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
