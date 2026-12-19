-- Run with luau tests/bossflight.luau. Use the measured stage rotation and volumes.
local build = require("../bossflight")
local mt = {}
local function v(x, y, z) return setmetatable({X=x, Y=y, Z=z}, mt) end
function mt.__div(a, n) return v(a.X/n, a.Y/n, a.Z/n) end
setfenv(build, setmetatable({Vector3 = {new = v}}, {__index = getfenv()}))
local F = build()
local field = {Position=v(-254.5,69,469.5), Size=v(120.3,1,84.3)}
local territory = {Position=v(-256.7,90.2,467.6), Size=v(120.4,53.5,89.1)}
local stage = {
    Name="Stage", Size=v(95,1,120), IsA=function(_, c) return c=="BasePart" end,
    CFrame={
        PointToObjectSpace=function(_, p) return v(p.Z-414, p.Y-134.8, -498-p.X) end,
        PointToWorldSpace=function(_, p) return v(-498-p.Z, 134.8+p.Y, 414+p.X) end,
    },
}
local inner = {Name="Stage", Size=v(64,1,64), IsA=stage.IsA}
local shrine = {GetChildren=function() return {inner,stage} end}
for _, from in ipairs({v(345,24,-47), v(-328,68,-187), v(-200,7,320)}) do
    local goal, via = F.crab(field, territory, shrine, from)
    assert(via.X == -441 and via.Z == 458.5 and math.abs(via.Y-138.3)<0.01)
    assert(goal.X == field.Position.X and goal.Z == field.Position.Z)
    assert(goal.Y > 109 and goal.Y < 111)
end
local goal, via = F.crab(field, territory, nil, v(0,0,0))
assert(via and goal.X == field.Position.X and goal.Z == field.Position.Z)
local _, again = F.crab(field, territory, shrine, goal)
assert(not again)
local _, climb = F.crab(field, territory, shrine, field.Position)
assert(climb.X == field.Position.X and climb.Z == field.Position.Z and climb.Y == goal.Y)
local tunnel = {Position=v(669,18,-46.6), Size=v(690.7,31.4,32.6)}
local entry = F.tunnel(tunnel)
assert(entry.X > 380 and entry.X < 400 and entry.Y == 25)
for _, x in ipairs({345, 420, 890, 1000}) do
    for _, y in ipairs({87, 30, 25, 16, 9, 4}) do
        local p = F.tunnel(tunnel, v(x,y,-46.6), 15)
        assert(p.Y <= 25 and p.Y > 20 and p.X > 330 and p.X < 1010)
        assert(math.sqrt((x-p.X)^2 + (y-p.Y)^2) >= 20.99)
    end
end
print("Boss routes passed: rotated shrine, crab arrival, re-entry, tunnel clearance and reach")
