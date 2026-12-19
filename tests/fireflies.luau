-- Run with luau tests/fireflies.luau. Use a fake workspace and clock.
local build = require("../fireflies")
local tokensModule = require("../tokens")()
tokensModule.name = function(o) return o.kind end
local function group(children)
    return {GetChildren = function() return children end}
end
local mt = {}
local function v(x, y, z)
    return setmetatable({X = x, Y = y, Z = z, Magnitude = math.sqrt(x*x+y*y+z*z)}, mt)
end
function mt.__sub(a, b) return v(a.X-b.X, a.Y-b.Y, a.Z-b.Z) end
local function part(name, x, y)
    return {Name = name, Position = v(x, y or 3, 0), Size = v(60, 2, 60), Parent = true,
        Transparency = 0, Orientation = {Z=0}, IsA = function(_, class) return class == "BasePart" end}
end
local lighting = {ClockTime = 13}
local flies, tokens = {}, {}
local world = {
    FlowerZones = group({part("Closed", 0), part("Open", 100), part("Next", 240)}),
    NPCBees = group(flies), Collectibles = group(tokens),
    FindFirstChild = function(self, key) return self[key] end,
}
local time, here, trips = 1, v(0, 3, 0), 0
local deps = {
    state = {position = function() return here end},
    movement = {fly = function(pos) trips += 1; here = pos; return true end},
    tokens = tokensModule,
}
setfenv(build, setmetatable({
    game = {GetService = function() return lighting end}, workspace = world,
    Vector3 = {new = v}, os = {clock = function() return time end},
    task = {wait = function(dt) time += dt end},
}, {__index = getfenv()}))
local F = build(function(k) return deps[k] end)
local function target()
    return F.find(function(n) return n ~= "Closed" end, function(o) return o.Name == "C" and not o.noSparkles end)
end
local function yes() return true end
local function walk(pos) here = pos end
flies[1], flies[2] = part("Firefly", 0), part("Firefly", 103)
flies[3], flies[4] = part("Firefly", 100, 50), part("Windy", 101)
assert(not target())
lighting.ClockTime = 0
local t = target()
assert(t and t.part == flies[2] and t.zone.Name == "Open")
F.step(t, function() return false end, walk)
assert(trips == 0)
F.step(t, yes, walk)
assert(trips == 1)
F.step(target(), yes, walk)
assert(here.X == flies[2].Position.X and trips == 1)
table.clear(flies)
assert(target().zone.Name == 'Open' and not target().part)
tokens[1], tokens[2], tokens[3] = part("C", 104), part("C", 111), part("C", 75)
tokens[1].kind, tokens[2].kind, tokens[3].kind = "Ticket", "Moon Charm", "Moon Charm"
assert(target().part == tokens[2])
local moves = 0
F.step(target(), yes, function(p)
    walk(p)
    moves += 1
    if moves == 1 then tokens[2].Position = v(112,3,0) else tokens[2].Transparency = 1 end
end)
assert(moves == 2 and here.X == 112)
tokens[3].noSparkles = true
assert(target().part == tokens[3])
F.step(target(), yes, walk)
assert(target().part == tokens[3]) -- still there after reaching its center
F.step(target(), yes, walk)
assert(F.moonRetries == 1)
assert(target().part == tokens[1])
table.clear(tokens)
flies[1] = part('Firefly', 101, 42)
time += 5
assert(target().zone.Name == 'Open' and not target().part)
table.clear(flies)
time += 30
F.step(target(), yes, walk)
assert(trips == 1 and target().zone.Name == "Open")
flies[1] = part("Firefly", 118)
F.step(target(), yes, walk)
assert(trips == 1 and here.X == 118)
flies[1] = part("Firefly", 245)
assert(not target().part) -- delayed loot window
time += 1.1
tokens[1] = part("C", 78)
tokens[1].kind = "Moon Charm"
assert(target().part == tokens[1])
tokens[1].Parent = nil
F.step(target(), yes, walk)
assert(trips == 2 and here.X == 245)
table.clear(flies)
time += 40
assert(target().zone.Name == "Next")
tokens[1] = part("C", 241)
tokens[1].kind = "Moon Charm"
assert(target().part == tokens[1]) -- swarm disappeared during the flight
F.step(target(), yes, function() deps.movement._gen = 2 end)
assert(target().part == tokens[1]) -- movement interruption must not blacklist it
tokens[1].Orientation.Z = 2
local charm = target()
assert(charm.part == tokens[1])
local started = time
F.step(charm,yes,function() tokens[1].Orientation.Z = 89 end)
assert(time-started<0.18 and not target().part, "stop tracking the collected Moon Charm")
F.step(charm,yes,function() error("stale pickup target") end)
tokens[2] = part("C",245)
tokens[2].kind = "Moon Charm"
assert(target().part==tokens[2],"a new charm must remain eligible")
lighting.ClockTime = 13
assert(not target())
lighting.ClockTime = 0
assert(not target())
print("Firefly tests passed: night, gate, height, travel, interruption, Moon Charm priority, night hold, next field, dawn")
