-- Run with luau tests/mobspacing.luau.
local build = require("../mobspacing")
local function v(x, y, z) return {X = x, Y = y, Z = z} end
setfenv(build, setmetatable({Vector3 = {new = v}}, {__index = getfenv()}))
local step = build()
local center, size = v(0, 0, 0), v(100, 1, 80)
local function at(x, z) return v(x, 3, z) end
local function dist(p, m) return math.sqrt((p.X - m.X)^2 + (p.Z - m.Z)^2) end
local function point(p, mobs, approach)
    local goal = step(p, mobs, center, size, approach)
    if goal then
        assert(math.abs(goal.X) <= 45 and math.abs(goal.Z) <= 35 and goal.Y == p.Y)
    end
    return goal
end
for _, approach in ipairs({true, false}) do
    assert(not point(center, {}, approach))
    assert(not point(center, {at(15, 0)}, approach))
    local near = at(5, 0)
    local away = point(center, {near}, approach)
    assert(dist(away, near) >= 18.9)
    local edge = point(at(45, 0), {at(40, 0)}, approach)
    assert(math.abs(edge.Z) > 10)
    local other = at(-7, 0)
    local side = point(center, {near, other}, approach)
    assert(dist(side, near) >= 14 and dist(side, other) >= 14)
    assert(point(at(45, 35), {at(45, 35)}, approach))
end
local far = at(40, 0)
assert(not point(center, {far}, false))
assert(dist(point(center, {far}, true), far) == 19)
print("Mob spacing tests passed: retreat, edges, overlapping mobs, bee range, no unnecessary approach")
