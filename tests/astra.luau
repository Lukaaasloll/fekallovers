local build = require("../astra")
setfenv(build, setmetatable({
    Color3 = {fromRGB = function() return {} end},
    Vector2 = {new = function(x, y) return {X = x, Y = y} end},
}, {__index = getfenv()}))
local V = build()
local points=V.starPoints()
assert(#points==8 and points[1][1]==50 and points[1][2]==10)
for i,point in ipairs(points) do
    local radius=math.sqrt((point[1]-50)^2+(point[2]-52)^2)
    assert(math.abs(radius-(i%2==1 and 42 or 16))<0.00001)
end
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
print("Astra passed: scroll tracking, short last section, search ranking, context and duplicates")

-- A single native tween must pause offscreen and release its listeners on reload.
local function widget()
    local obj = {Visible=true, Enabled=true, AbsolutePosition={Y=80}, AbsoluteSize={Y=198}}
    function obj:GetPropertyChangedSignal(key)
        return {Connect=function(_,fn)
            self[key.."Changed"] = fn
            return {Disconnect=function() self[key.."Changed"] = nil end}
        end}
    end
    obj.Destroying = obj:GetPropertyChangedSignal("Destroying")
    return obj
end
local img, home, window, gui = widget(), widget(), widget(), widget()
local cfg = {flags={}}
local starts, pauses, destroyed = 0, 0, false
local service = {Create=function(_,gradient,info,target)
    assert(gradient.Parent==img and gradient.Offset.X<0 and target.Offset.X>0)
    assert(info[4]==-1 and info[5]==true)
    return {
        Play=function() starts+=1 end, Pause=function() pauses+=1 end,
        Destroy=function() destroyed=true end,
    }
end}
local env = getfenv(build)
local function args(...) return {...} end
env.game={GetService=function() return service end}
env.Instance={new=function() return {} end}
env.Enum={EasingStyle={Sine=1}, EasingDirection={InOut=1}}
env.TweenInfo={new=args}
env.ColorSequence, env.ColorSequenceKeypoint = {new=args}, {new=args}
env.NumberSequence, env.NumberSequenceKeypoint = {new=args}, {new=args}
local sync = V.wave(img,home,window,gui,cfg)
sync()
assert(starts==1 and pauses==0)
home.Visible=false; home.VisibleChanged()
window.Visible=false; window.VisibleChanged()
home.Visible=true; home.VisibleChanged()
assert(starts==1 and pauses==1)
window.Visible=true; window.VisibleChanged()
img.AbsolutePosition.Y=-118; home.CanvasPositionChanged()
assert(starts==2 and pauses==2)
img.AbsolutePosition.Y=80; home.CanvasPositionChanged()
cfg.flags.savecpu=true; sync()
assert(starts==3 and pauses==3)
gui.Enabled=false; gui.EnabledChanged()
cfg.flags.savecpu=false; sync()
assert(starts==3)
gui.Enabled=true; gui.EnabledChanged()
assert(starts==4)
img.DestroyingChanged()
assert(destroyed and not home.VisibleChanged and not window.VisibleChanged
    and not home.CanvasPositionChanged and not gui.EnabledChanged)
print("Astra wave passed: visibility, scrolling, performance mode, cleanup")
local watch,refresh=V.refreshers()
local function row(page)
    return {Parent=true,FindFirstAncestorWhichIsA=function(_,kind)
        assert(kind=="ScrollingFrame")
        return page
    end}
end
local pages={{Visible=true},{Visible=false}}
local updates=0
local r=row(pages[1])
watch(r,function() updates+=1 end)
watch(row(pages[2]),function() updates+=10 end)
refresh(pages[1]); refresh(pages[2])
assert(updates==1)
r.Parent=nil
pages[2].Visible=true
refresh(pages[1]); refresh(pages[2])
assert(updates==11)
print("Astra refresh passed: hidden pages and removed rows skipped")

-- Background animation owns six tweens, pauses when hidden, and cleans up on reload.
local skyWindow,skyGui=widget(),widget()
local skyCfg={flags={}}
local created,played,paused,released=0,0,0,0
env.Instance={new=function() return widget() end}
env.UDim2={new=args,fromScale=args,fromOffset=args}
env.UDim={new=args}
env.task={spawn=function() end}
env.game={GetService=function() return {Create=function()
    created+=1
    return {Play=function() played+=1 end,Pause=function() paused+=1 end,Destroy=function() released+=1 end}
end} end}
local sky,syncSky=V.veil(skyWindow,skyGui,0.3,skyCfg)
assert(created==6 and played==6)
assert(V.window.X==896 and V.window.Y==570 and V.rail==183,"the skin preserves the menu footprint")
skyWindow.Visible=false; skyWindow.VisibleChanged()
assert(paused==6)
skyWindow.Visible=true; skyWindow.VisibleChanged()
assert(played==12)
skyCfg.flags.savecpu=true; syncSky()
assert(paused==12)
skyCfg.flags.savecpu=false; syncSky()
assert(played==18)
sky.Parent=nil; sky.DestroyingChanged()
assert(released==6 and not skyGui.EnabledChanged and not skyWindow.VisibleChanged)
print("Astra sky passed: native twinkles, hidden/performance pause, cleanup and unchanged menu dimensions")
