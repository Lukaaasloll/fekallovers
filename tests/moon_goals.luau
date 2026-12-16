-- Run with luau tests/moon_goals.luau. No game, background workers or purchases.
local build = require("../itemgoals")
local flags = {itemGoalOn = true, itemGoal = "Glitter", itemGoalQty = 2}
local st = {Eggs = {MoonCharm = 10, MagicBean = 3}}
local modules = {
    config = {flags = flags},
    hive = {stats = function() return st end},
    tokens = {},
    actions = {recipe = function(k)
        if k == "Glitter" then
            return {Ingredients = {{Type = "MoonCharm", Amount = 25}, {Type = "MagicBean", Amount = 1}}}
        end
    end},
}
setfenv(build, setmetatable({
    game = {GetService = function() return {} end},
    task = {spawn = function() end},
}, {__index = getfenv()}))
local G = build(function(k) return modules[k] end)
local core = {fieldOpen = function() return true end}
G.step(true)
assert(G.missingMoonCharms() == 0)
G.initialField(core)
assert(G.missingMoonCharms() == 40 and flags.fireflies == nil)
flags.itemGoalQty = 3
assert(G.missingMoonCharms() == 0)
G.step()
assert(G.missingMoonCharms() == 65)
flags.itemGoalOn = false
assert(G.missingMoonCharms() == 0)
flags.itemGoalOn, flags.fireflies = true, true
flags.itemGoal, flags.itemGoalQty = "MoonCharm", 22
G.step()
assert(G.missingMoonCharms() == 12)
st.Eggs.MoonCharm = 22
G.step()
assert(not flags.itemGoalOn and G.missingMoonCharms() == 0 and flags.fireflies == true)
flags.itemGoalOn, flags.fireflies = true, false
flags.itemGoal, flags.itemGoalQty = "Glitter", 1
G.initialField(core)
assert(G.missingMoonCharms() == 3)
st.Eggs.MoonCharm = 25
G.initialField(core)
assert(G.missingMoonCharms() == 0 and flags.fireflies == false)
print("Moon goal tests passed: nested demand, direct goal, preview, switch, completion, manual settings")
