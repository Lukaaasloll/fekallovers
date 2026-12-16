-- Run with luau tests/dig.luau. No game or input services.
local build = require("../dig")
local now, sends, loads, plays, destroyed = 0, 0, 0, 0, 0
local anim = {AnimationId = "swing", IsA = function(_, kind) return kind == "Animation" end}
local function child(self, k) return self[k] end
local char = {FindFirstChild = child, Animate = {FindFirstChild = child,
    toolslash = {FindFirstChild = child, ToolSlashAnim = anim}}}
local hum = {Health = 100, FindFirstChildOfClass = child}
local manual = {}
local function rig()
    return {
        LoadAnimation = function(_, a)
            assert(a == anim)
            loads += 1
            return {
                Play = function() plays += 1 end,
                Destroy = function() destroyed += 1 end,
            }
        end,
        GetPlayingAnimationTracks = function() return manual end,
    }
end
local mods = {
    state = {char = function() return char, nil, hum end},
    config = {flags = {autodig = true}},
}
setfenv(build, setmetatable({
    os = {clock = function() return now end},
    Enum = {AnimationPriority = {Action = "Action"}},
}, {__index = getfenv()}))
local collect, release = build(function(k) return mods[k] end)(function() sends += 1 end)
collect() -- rig not ready
assert(sends == 1 and plays == 0)
hum.Animator = rig()
local function tick()
    now += 0.6
    collect()
    collect() -- worker and pattern tick at the same time
end
tick()
tick()
assert(sends == 3 and plays == 2 and loads == 1)
manual[1] = {Animation = anim, IsPlaying = true}
tick()
assert(sends == 4 and plays == 2)
manual[1].IsPlaying = false
hum.Animator = rig()
tick()
assert(sends == 5 and plays == 3 and loads == 2 and destroyed == 1)
mods.config.flags.autodig = false
tick()
assert(sends == 6 and plays == 3)
mods.config.flags.autodig = true
hum.Animator = {LoadAnimation = function() error("animation unavailable") end}
tick()
assert(sends == 7 and plays == 3 and destroyed == 2)
hum.Animator = rig()
tick()
release()
release()
assert(sends == 8 and plays == 4 and destroyed == 3)
print("Auto Dig passed: throttle, animation reuse, respawn, manual swing, missing rig, cleanup")
