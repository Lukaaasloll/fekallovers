-- Run with luau tests/beesmas.luau. Fake workspace, stats and clock.
local build = require("../beesmas")
local mt = {}
local function v(x, y, z)
    return setmetatable({X = x, Y = y, Z = z, Magnitude = math.sqrt(x*x+y*y+z*z)}, mt)
end
function mt.__sub(a, b) return v(a.X-b.X, a.Y-b.Y, a.Z-b.Z) end
function mt.__add(a, b) return v(a.X+b.X, a.Y+b.Y, a.Z+b.Z) end
local function group(children)
    return {GetChildren = function() return children end,
        FindFirstChild = function(_, n) for _, c in ipairs(children) do if c.Name == n then return c end end end}
end
local function zone(name, x)
    return {Name = name, Position = v(x, 3, 0), Size = v(60, 2, 60), IsA = function(_, c) return c == "BasePart" end}
end
local function token(id, x)
    return {Name = "C", Position = v(x, 3, 0), Parent = true, Transparency = 0, Orientation = {Z = 0}, id = id,
        IsA = function(_, c) return c == "BasePart" end}
end
local function val(name, value) return {Name = name, Value = value} end
local function toy(name, kids, x)
    local t = {Name = name, kids = kids, attrs = {}}
    for _, c in ipairs(kids) do t[c.Name] = c end
    t.FindFirstChild = function(_, n) for _, c in ipairs(kids) do if c.Name == n then return c end end end
    t.GetAttribute = function(_, k) return t.attrs[k] end
    t.GetPivot = function() return {Position = v(x or 0, 10, 0)} end
    return t
end
local tokens = {}
local house = toy("Gingerbread House", {val("QuestName", "MotherBearXmas26")})
local stock = toy("Stockings", {val("QuestName", "BrownBearXmas26"), val("Cooldown", 3600)})
local box = toy("Lilac Gift Box", {{Name = "Requirements", need = 5}})
local world = {
    FlowerZones = group({zone("Closed", 0), zone("Open", 100), zone("Far", 400)}),
    Collectibles = group(tokens),
    Toys = group({house, stock, box}),
}
world.FindFirstChild = function(self, k) return self[k] end
local now, clock, here = 100000, 1, v(90, 3, 0)
local stats = {Quests = {Completed = {}}, ToyTimes = {}, Eggs = {}}
local flags = {}
local deps = {
    state = {position = function() return here end, char = function() return nil end},
    movement = {tweenTo = function(p) here = p; return true end},
    tokens = {
        id = function(o) return o.id end,
        available = function(o) return o.Parent ~= nil and o.Transparency < 0.95 end,
    },
    actions = {useToy = function() end},
    hive = {stats = function() return stats end},
    config = {flags = flags},
}
setfenv(build, setmetatable({
    workspace = world, Vector3 = {new = v},
    os = {clock = function() return clock end, time = function() return now end, date = function() return "00:00" end},
    task = {wait = function(dt) clock += dt or 0 end},
    require = function(m)
        if m.need then return {{Type = "Have Items", Items = {{Type = "Xmas2026Tracker", Amount = m.need}}}} end
        error("not a module")
    end,
}, {__index = getfenv()}))
local B = build(function(k) return deps[k] end)
B.home = "Open"
local function yes() return true end
local function safe(n) return n ~= "Closed" end
local function nextJob() clock += 2; return B.next(yes, safe) end

-- nothing unlocked, no snowflakes
assert(nextJob() == nil)
-- snowflakes: only in the farmed field, only while standing in it; other tokens are ignored
tokens[1], tokens[2], tokens[3], tokens[4] = token("6087969886", 2), token("6087969886", 410), token("6087969886", 105), token("1471882621", 95)
local j = nextJob()
assert(j and j.part == tokens[3] and j.zone.Name == "Open", "the snowflake in the farmed field")
B.home = "Far"
assert(nextJob() == nil, "not standing in the farmed field: ignored")
here = v(400, 3, 0)
j = nextJob()
assert(j and j.part == tokens[2], "in the new field")
B.home, here = "Open", v(90, 3, 0)
flags.snowflakes = false
assert(nextJob() == nil, "snowflakes off")
flags.snowflakes = nil
table.clear(tokens)
-- machine unlocked by its quest; Gingerbread House first, then a cooldown
stats.Quests.Completed = {"MotherBearXmas26", "BrownBearXmas26"}
j = nextJob()
assert(j and j.toy == house, "gingerbread house once unlocked")
B.step(j, yes)
j = nextJob()
assert(j and j.toy == stock, "stockings next")
stats.ToyTimes.Stockings = now
B.step(j, yes)
assert(nextJob() == nil, "both tried, stockings on cooldown")
now += 3700
j = nextJob()
assert(j and j.toy == house, "the house is looked at again every 15 min")
B.step(j, yes)
j = nextJob()
assert(j and j.toy == stock, "stockings after the cooldown")
B.step(j, yes)
-- gift box needs 5 decorated characters
stats.Eggs.Xmas2026Tracker = 4
assert(nextJob() == nil, "box needs 5")
stats.Eggs.Xmas2026Tracker = 5
j = nextJob()
assert(j and j.toy == box, "box opens at 5")
stats.ToyTimes["Lilac Gift Box"] = now
now += 4000
assert(nextJob() == nil or nextJob().toy ~= box, "an opened box is never used again")
print("Beesmas passed: snowflakes (farmed field only, while in it, off), machines (quest unlock, cooldown), gift boxes")
