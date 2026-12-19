local build = require("../vesper")
setfenv(build, setmetatable({
    Color3 = {fromRGB = function() return {} end},
    Vector2 = {new = function(x, y) return {X = x, Y = y} end},
}, {__index = getfenv()}))
local V = build()
local keys = {"Gathering", "Planters", "Items"}
local anchors = {}
for i, key in ipairs(keys) do anchors[key] = {AbsolutePosition = {Y = i * 300}} end
local page = {
    AbsolutePosition = {Y = 100}, AbsoluteCanvasSize = {Y = 1000},
    AbsoluteWindowSize = {Y = 400}, CanvasPosition = {Y = 0},
}
local function scroll(y)
    page.CanvasPosition.Y = y
    for i, key in ipairs(keys) do anchors[key].AbsolutePosition.Y = i * 300 - y end
    return V.activeSection(keys, anchors, page)
end
assert(scroll(0) == nil and scroll(100) == nil)
assert(scroll(194) == "Gathering")
assert(scroll(494) == "Planters")
assert(scroll(600) == "Items")
assert(scroll(194) == "Gathering" and scroll(0) == nil)

local entries = {
    {text = "Enable Auto Farm", page = "Tools"},
    {text = "Auto Farm Settings", page = "Settings"},
    {text = "Auto Farm", page = "Auto Farm"},
    {text = "Auto Farm", page = "Auto Farm"},
    {text = "Harvest", page = "Auto Farm", group = "Planters"},
    {text = "Harvest", page = "Auto Farm", group = "Items"},
    {text = "Planters", page = "Auto Farm", group = "Planters", anchor = true},
    {text = "Planters", page = "Auto Farm", group = "Planters"},
}
local hits = V.search(entries, "autofarm", 3)
assert(hits[1] == entries[3] and hits[2] == entries[2] and hits[3] == entries[1])
assert(#V.search(entries, "auto-farm", 1) == 1)
assert(#V.search(entries, "harvest", 8) == 2)
for _, q in ipairs({"planters HARVEST", "harvest planters"}) do
    local result = V.search(entries, q, 8)
    assert(#result == 1 and result[1] == entries[5])
end
assert(#V.search(entries, "planters", 8) == 1)
assert(V.search(entries, "planters", 8)[1].anchor)
assert(#V.search(entries, " ", 8) == 0 and #V.search(entries, "%[", 8) == 0)
print("Vesper passed: scroll tracking, short last section, search ranking, context and duplicates")
