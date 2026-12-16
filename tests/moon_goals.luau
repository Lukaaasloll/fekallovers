-- Run with luau tests/moon_goals.luau. No game, background workers or purchases.
local build = require("../itemgoals")
local flags = {itemGoalOn = true, itemGoal = "Glitter", itemGoalQty = 2}
local st = {Eggs = {MoonCharm = 10, MagicBean = 3}}
local materials = require("../materials")(function() return {flags=flags} end)
local modules = {
    config = {flags = flags},
    hive = {stats = function() return st end},
    tokens = {},
    actions = {materials = materials, recipe = function(k)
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

flags.materialReserves = {MoonCharm=20}
assert(G.plan("Glitter",1).base.MoonCharm==20)
assert(G.plan("MoonCharm",25).base.MoonCharm==nil)
local costs={{Category="Eggs",Type="MoonCharm",Amount=2},{Category="Eggs",Type="MoonCharm",Amount=1}}
assert(materials.permits(costs,1,st.Eggs) and not materials.permits(costs,2,st.Eggs))
assert(G.enqueue("Stinger",15,5) and G.enqueue("MoonCharm",30,2) and G.enqueue("MagicBean",4,5))
assert(not G.nextGoal() and #G.queue()==3)
G.step(true)
assert(#G.queue()==3)
flags.materialReserves={}
flags.itemGoal="MoonCharm"
flags.itemGoalQty=25
G.step()
assert(flags.itemGoalOn and flags.itemGoal=="MoonCharm" and flags.itemGoalQty==30)
assert(G.queue()[1].name=="Stinger" and G.queue()[2].name=="MagicBean")
flags.itemGoalOn=false
assert(G.nextGoal() and flags.itemGoal=="Stinger")
local commits=0
G.checkpoint=function() commits+=1 end
flags.itemGoalOn=false
G.nextGoal()
assert(commits==1 and flags.itemGoal=="MagicBean" and #G.queue()==0)
print("Item Goals passed: material floors, output stock, priority, ties, pause, preview and handoff")
