-- ui.lua - the Astra menu (AstraMacro; internal names stay Astra): dashboard + settings, outline icons drawn from GUI frames
return function(req)
local SID = getgenv and getgenv().AstraSID  -- a newer inject stops this copy's loops
local Map, Cfg, Move, Core, Combat, A, State = req("map"), req("config"), req("movement"), req("core"), req("combat"), req("actions"), req("state")
local RoboBear = req("robobear")
local Hive = req("hive")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")
local TPS = game:GetService("TeleportService")
local HttpSvc = game:GetService("HttpService")
local plr = Players.LocalPlayer

local fieldNames = {}
for n in pairs(Map.fields) do fieldNames[#fieldNames + 1] = n end
table.sort(fieldNames)

Cfg.flags = Cfg.flags or {}
local function flag(name, on) Cfg.flags[name] = on end

----------------------------------------------------------------------
-- THEME
----------------------------------------------------------------------
-- the Astra palette (the only one)
local function hex(h) return Color3.fromRGB(tonumber(h:sub(1,2),16), tonumber(h:sub(3,4),16), tonumber(h:sub(5,6),16)) end
--            panel    nav      panel2   row      stroke   text     sub      accent   accent2  off
-- one look: Astra (the old theme picker is gone - asked for)
local THEMES = {
    ["Astra"]        = {"0C0D12","12131A","22232E","171820","35333F","F0EFF7","A09CAA","B9AAE8","8975C0","393540"},
}
local DEFAULT_THEME = "Astra"
local KEYS = {"panel","nav","panel2","row","stroke","text","sub","accent","accent2","off"}
local function palette(name)
    local t, src = {}, THEMES[name] or THEMES[DEFAULT_THEME]
    for i, k in ipairs(KEYS) do t[k] = hex(src[i]) end
    t.on = hex("8975C0")
    return t
end
Cfg.flags.theme = DEFAULT_THEME; Cfg.flags.themeV = 4
local T = palette(Cfg.flags.theme)
local FONT, FONTB = Enum.Font.BuilderSansMedium, Enum.Font.BuilderSansBold
local function corner(i,r) local c=Instance.new("UICorner"); c.CornerRadius=UDim.new(0,r or 10); c.Parent=i; return c end
local function stroke(i,col,th)
    local s=Instance.new("UIStroke")
    s.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
    s.Color=col or T.stroke
    s.Thickness=th or 1
    s.Parent=i
    return s
end
local function grad(i,c1,c2,rot) local g=Instance.new("UIGradient"); g.Color=ColorSequence.new(c1,c2); g.Rotation=rot or 0; g.Parent=i; return g end
local function make(class,props,parent) local x=Instance.new(class); for k,v in pairs(props or {}) do x[k]=v end; if parent then x.Parent=parent end; return x end
local function divider(parent, size, pos)
    return make("Frame", {Size = size, Position = pos, BackgroundColor3 = T.stroke, BorderSizePixel = 0}, parent)
end

----------------------------------------------------------------------
-- ICONS: one outline style for every tab, drawn from frames (lines = thin rotated frames with round
-- ends, circles / boxes = UIStroke outlines) on a 24 x 24 grid, so they take any theme colour and
-- need no uploaded images. icon:setColor(c) recolours one.
----------------------------------------------------------------------
local ICONS = {}
local function pt(cx, cy, r, deg) local a = math.rad(deg); return cx + r * math.cos(a), cy - r * math.sin(a) end
local function drawIcon(parent, name, size, color, pos)
    local s = size / 24
    local th = math.max(1.25, 1.8 * s)
    local holder = make("Frame", {Size = UDim2.fromOffset(size, size), Position = pos or UDim2.new(), BackgroundTransparency = 1, Name = "Icon"}, parent)
    local fills, strokes = {}, {}
    local d = {}
    function d.line(x1, y1, x2, y2)
        local dx, dy = x2 - x1, y2 - y1
        local len = math.sqrt(dx * dx + dy * dy) * s
        local f = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((x1 + x2) / 2 * s, (y1 + y2) / 2 * s),
            Size = UDim2.fromOffset(len + th, th), Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = color, BorderSizePixel = 0}, holder)
        make("UICorner", {CornerRadius = UDim.new(1, 0)}, f)
        fills[#fills + 1] = f
    end
    function d.poly(closed, ...)
        local p = {...}
        for i = 1, #p - 2, 2 do d.line(p[i], p[i + 1], p[i + 2], p[i + 3]) end
        if closed then d.line(p[#p - 1], p[#p], p[1], p[2]) end
    end
    function d.arc(cx, cy, r, a0, a1, arrow)
        local n = math.max(3, math.ceil(math.abs(a1 - a0) / 18))
        local px, py = pt(cx, cy, r, a0)
        for i = 1, n do
            local x, y = pt(cx, cy, r, a0 + (a1 - a0) * i / n)
            d.line(px, py, x, y); px, py = x, y
        end
        if arrow then   -- arrow head at the end, pointing along the arc
            local dir = a1 > a0 and 1 or -1
            local tx, ty = -math.sin(math.rad(a1)) * dir, -math.cos(math.rad(a1)) * dir   -- screen tangent
            local bx, by = px - tx * 3.2, py - ty * 3.2
            d.line(px, py, bx - ty * 2.6, by + tx * 2.6)
            d.line(px, py, bx + ty * 2.6, by - tx * 2.6)
        end
    end
    local function outline(f, radius)
        make("UICorner", {CornerRadius = radius}, f)
        strokes[#strokes + 1] = make("UIStroke", {Color = color, Thickness = th, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, f)
        return f
    end
    function d.circle(cx, cy, r)
        local w = 2 * r * s - th
        outline(make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx * s, cy * s), Size = UDim2.fromOffset(w, w), BackgroundTransparency = 1}, holder), UDim.new(1, 0))
    end
    function d.rect(x, y, w, h, rad)
        outline(make("Frame", {Position = UDim2.fromOffset(x * s + th / 2, y * s + th / 2), Size = UDim2.fromOffset(w * s - th, h * s - th), BackgroundTransparency = 1}, holder), UDim.new(0, (rad or 2) * s))
    end
    function d.rrect(cx, cy, w, h, rot, rad)
        outline(make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx * s, cy * s), Size = UDim2.fromOffset(w * s - th, h * s - th), Rotation = rot or 0, BackgroundTransparency = 1}, holder), UDim.new(0, (rad or 2) * s))
    end
    function d.dot(cx, cy, r)
        local f = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx * s, cy * s), Size = UDim2.fromOffset(2 * r * s, 2 * r * s), BackgroundColor3 = color, BorderSizePixel = 0}, holder)
        make("UICorner", {CornerRadius = UDim.new(1, 0)}, f)
        fills[#fills + 1] = f
    end
    function d.ngon(cx, cy, r, n, start)       -- closed regular polygon outline
        local p = {}
        for i = 0, n - 1 do local x, y = pt(cx, cy, r, (start or 90) + 360 * i / n); p[#p + 1] = x; p[#p + 1] = y end
        d.poly(true, table.unpack(p))
    end
    function d.star(cx, cy, ro, ri, n, start)  -- closed star / scalloped badge outline
        local p = {}
        for i = 0, 2 * n - 1 do local x, y = pt(cx, cy, i % 2 == 0 and ro or ri, (start or 90) + 180 * i / n); p[#p + 1] = x; p[#p + 1] = y end
        d.poly(true, table.unpack(p))
    end
    local fn = ICONS[name]
    if fn then pcall(fn, d) end
    local icon = {frame = holder}
    function icon.setColor(c)
        for _, f in ipairs(fills) do f.BackgroundColor3 = c end
        for _, st in ipairs(strokes) do st.Color = c end
    end
    return icon
end

ICONS.home = function(d)
    d.poly(false, 3, 11, 12, 3.5, 21, 11)
    d.poly(false, 5, 9.5, 5, 20.5, 19, 20.5, 19, 9.5)
    d.poly(false, 10, 20.5, 10, 14.5, 14, 14.5, 14, 20.5)
end
ICONS.pin = function(d)
    d.arc(12, 9.5, 6.8, -25, 205)
    local x1, y1 = pt(12, 9.5, 6.8, -25); local x2, y2 = pt(12, 9.5, 6.8, 205)
    d.line(x1, y1, 12, 20); d.line(x2, y2, 12, 20)
    d.circle(12, 9.5, 2.5)
    d.line(7, 21.5, 17, 21.5)
end
ICONS.progress = function(d)
    d.arc(12, 12, 8.5, 20, 160, true)
    d.arc(12, 12, 8.5, 200, 340, true)
    d.poly(true, 10, 8.6, 15.6, 12, 10, 15.4)
end
ICONS.tractor = function(d)
    d.circle(7.5, 16, 4.3)
    d.dot(7.5, 16, 1)
    d.circle(18.3, 17.6, 2.7)
    d.poly(false, 4, 11.5, 4, 5, 10.5, 5, 12, 11.5)
    d.poly(false, 12, 11.5, 20.5, 11.5, 20.5, 15)
    d.line(11.8, 16, 15.6, 16)
    d.line(17, 11.5, 17, 7.5)
end
ICONS.planter = function(d)
    d.line(4.5, 13, 19.5, 13)
    d.poly(false, 6, 13, 7.5, 21, 16.5, 21, 18, 13)
    d.line(12, 13, 12, 7.5)
    d.poly(false, 12, 10, 8.8, 9.6, 7, 7.2, 7.2, 5, 9.8, 5.6, 12, 8.6)
    d.poly(false, 12, 8.6, 13.8, 5, 17, 3.6, 17.6, 6.4, 15.6, 8.6, 12, 9.4)
end
ICONS.quest = function(d)
    d.poly(false, 14.5, 3, 6.5, 3, 5, 4.5, 5, 19.5, 6.5, 21, 17.5, 21, 19, 19.5, 19, 7.5, 14.5, 3)
    d.poly(false, 14, 3.5, 14, 8, 18.5, 8)
    d.poly(false, 8.6, 14.2, 11, 16.6, 15.6, 11.6)
end
ICONS.blender = function(d)
    d.poly(true, 6.5, 3, 17, 3, 15.5, 13, 8, 13)
    d.poly(false, 17, 5, 19.8, 5, 19.8, 10.5, 16.2, 10.5)
    d.rect(6.5, 13, 11, 8, 2)
    d.dot(12, 17, 1.2)
    d.line(10, 7, 14, 7)
end
ICONS.sticker = function(d)
    d.poly(true, 12.5, 3, 21, 3, 21, 11.5, 11.5, 21, 3, 12.5)
    d.circle(16.5, 7.5, 1.6)
    d.arc(11.5, 12, 3, 210, 330)
    d.dot(10, 10.2, 0.8); d.dot(13, 10.2, 0.8)
end
ICONS.swords = function(d)
    d.line(4, 4, 15.5, 15.5); d.line(12.6, 18.6, 18.6, 12.6); d.line(16.6, 16.6, 20.2, 20.2)
    d.line(20, 4, 8.5, 15.5); d.line(5.4, 12.6, 11.4, 18.6); d.line(7.4, 16.6, 3.8, 20.2)
end
ICONS.toolbox = function(d)
    d.rect(3, 7, 18, 13.5, 2)
    d.poly(false, 9, 7, 9, 4, 15, 4, 15, 7)
    d.line(3.5, 12.8, 10.3, 12.8); d.line(13.7, 12.8, 20.5, 12.8)
    d.rect(10.3, 11.2, 3.4, 3.4, 0.8)
end
ICONS.hive = function(d)
    local r = 3.9
    local w = r * math.sqrt(3)
    d.ngon(12, 7.2, r, 6, 90)
    d.ngon(12 - w / 2 - 0.3, 13.4 + 0.3, r, 6, 90)
    d.ngon(12 + w / 2 + 0.3, 13.4 + 0.3, r, 6, 90)
end
ICONS.amulet = function(d)
    d.star(12, 12, 9.4, 8.1, 8, 90)
    d.star(12, 12.3, 4.6, 2.0, 5, 90)
end
ICONS.misc = function(d)
    d.poly(false, 13, 20, 6.5, 20, 5, 18.5, 5, 4.5, 6.5, 3, 15.5, 3, 17, 4.5, 17, 10)
    d.line(8, 7, 14, 7); d.line(8, 10.5, 14, 10.5); d.line(8, 14, 10.5, 14)
    d.rect(12.5, 12.5, 9, 6.5, 1.8)
    d.line(15, 19, 14, 21.3)
end
ICONS.gear = function(d)
    local p = {}
    for k = 0, 7 do
        local b = k * 45
        for _, q in ipairs({{7.2, b - 17}, {9.6, b - 9}, {9.6, b + 9}, {7.2, b + 17}}) do
            local x, y = pt(12, 12, q[1], q[2]); p[#p + 1] = x; p[#p + 1] = y
        end
    end
    d.poly(true, table.unpack(p))
    d.circle(12, 12, 3)
end
ICONS.webhook = function(d)
    d.circle(12, 6.5, 2.6); d.circle(6, 17.5, 2.6); d.circle(18, 17.5, 2.6)
    d.line(10.7, 8.8, 7.3, 15.2)
    d.line(8.6, 17.5, 15.4, 17.5)
    d.line(13.3, 8.8, 16.7, 15.2)
end
ICONS.window = function(d)
    d.rect(3, 4, 18, 16, 2)
    d.line(3.5, 8.8, 20.5, 8.8)
    d.dot(6.2, 6.4, 0.85); d.dot(8.8, 6.4, 0.85)
end
ICONS.wrench = function(d)
    d.arc(16, 8, 4.6, 75, 375 - 60)
    local x1, y1 = pt(16, 8, 4.6, 75); local x2, y2 = pt(16, 8, 4.6, 15)
    d.line(x1, y1, 15.6, 7.6); d.line(x2, y2, 15.6, 7.6)
    d.rrect(8.6, 15.4, 12.5, 4.2, -45, 2)
end
ICONS.cloud = function(d)
    d.arc(7.5, 14.5, 3.5, 90, 270)
    d.arc(12.5, 10.5, 5, 0, 180)
    d.arc(17.5, 14, 4, 90, -90)
    d.line(7.5, 18, 9.6, 18); d.line(14.4, 18, 17.5, 18)
    d.line(12, 21, 12, 13.2)
    d.poly(false, 9.4, 15.6, 12, 13, 14.6, 15.6)
end
ICONS.chevron = function(d) d.poly(false, 7, 9.5, 12, 14.5, 17, 9.5) end
ICONS.search = function(d) d.circle(10.5, 10.5, 6.2); d.line(15.2, 15.2, 20.5, 20.5) end
ICONS.play = function(d) d.poly(true, 7.5, 5, 18.5, 12, 7.5, 19) end
ICONS.stop = function(d) d.rect(6, 6, 12, 12, 2) end
-- Astra set
ICONS.grid = function(d) d.rect(3.5, 3.5, 7.5, 7.5, 2); d.rect(13, 3.5, 7.5, 7.5, 2); d.rect(3.5, 13, 7.5, 7.5, 2); d.rect(13, 13, 7.5, 7.5, 2) end
ICONS.leaf = function(d) d.poly(true, 5, 19, 5.5, 11, 10, 6, 19.5, 4.5, 18.5, 13, 13.5, 18, 5, 19); d.line(5, 19, 13.5, 10.5) end
ICONS.chart = function(d) d.line(4, 20, 20, 20); d.line(7.5, 20, 7.5, 15); d.line(12, 20, 12, 11); d.line(16.5, 20, 16.5, 13); d.poly(false, 5, 10.5, 10, 6.5, 14, 8.5, 19, 4.5) end
ICONS.shield = function(d) d.poly(true, 12, 3, 19, 5.8, 19, 12, 12, 20.5, 5, 12, 5, 5.8); d.line(12, 8.5, 12, 12.5); d.dot(12, 15.6, 1) end
ICONS.box = function(d) d.poly(true, 12, 3, 20, 7, 20, 17, 12, 21, 4, 17, 4, 7); d.poly(false, 4, 7, 12, 11, 20, 7); d.line(12, 11, 12, 21) end
ICONS.tools = function(d) d.line(4.5, 19.5, 13.2, 10.8); d.circle(16, 8, 3.6); d.line(19.5, 19.5, 10.5, 10.5); d.poly(false, 4, 6.5, 6.5, 4, 9.5, 7, 7, 9.5, 4, 6.5) end
ICONS.pause = function(d) d.line(9, 6.5, 9, 17.5); d.line(15, 6.5, 15, 17.5) end
ICONS.minus = function(d) d.line(6, 12, 18, 12) end
ICONS.close = function(d) d.line(6.5, 6.5, 17.5, 17.5); d.line(17.5, 6.5, 6.5, 17.5) end
ICONS.expand = function(d) d.poly(false, 13.5, 4, 20, 4, 20, 10.5); d.poly(false, 10.5, 20, 4, 20, 4, 13.5); d.line(20, 4, 14, 10); d.line(4, 20, 10, 14) end
ICONS.drop = function(d) d.poly(true, 12, 3.5, 17, 10.5, 18, 14.5, 16, 18.5, 12, 20.5, 8, 18.5, 6, 14.5, 7, 10.5) end
ICONS.trend = function(d) d.poly(false, 3.5, 17, 9, 11.5, 13, 15, 20, 8); d.poly(false, 15, 8, 20, 8, 20, 13) end
ICONS.backpack = function(d) d.rect(5, 7, 14, 14, 3); d.poly(false, 9, 7, 9, 4, 15, 4, 15, 7); d.rect(8, 12.5, 8, 5, 1.5) end
ICONS.route = function(d) d.circle(6, 18, 2.2); d.circle(18, 6, 2.2); d.poly(false, 8.2, 18, 15, 18, 17, 16, 16, 13.5, 8, 10.5, 7, 8, 9, 6, 15.8, 6) end
ICONS.target = function(d) d.circle(12, 12, 8); d.circle(12, 12, 4); d.dot(12, 12, 1.2) end
ICONS.menu = function(d) d.line(4, 7, 20, 7); d.line(4, 12, 20, 12); d.line(4, 17, 20, 17) end

----------------------------------------------------------------------
-- ROOT
----------------------------------------------------------------------
-- a reload must not leave the old menu behind (two menus = two sets of buttons on screen)
for _,root in ipairs({(gethui and gethui()) or nil, game:GetService("CoreGui"), plr:FindFirstChild("PlayerGui")}) do
    pcall(function() for _,g in ipairs(root:GetChildren()) do if g:IsA("ScreenGui") and (g.Name=="Astra" or g.Name=="Pollenix" or g.Name=="KittySense") then g:Destroy() end end end)
end
local gui = make("ScreenGui",{Name="Astra",ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,IgnoreGuiInset=true,
    Enabled=not (SID~=nil and getgenv and getgenv().AstraLoading==SID)})
do local sid=getgenv and getgenv().AstraSID
    task.spawn(function() while gui.Parent do if getgenv and getgenv().AstraSID~=sid then gui:Destroy() break end task.wait(2) end end) end
pcall(function() gui.Parent=(gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent=plr:WaitForChild("PlayerGui") end
-- every connection to a service-wide event goes through `bind`, so a reload (gui destroyed) leaves nothing behind
local binds = {}
local function bind(sig, fn)
    local c=sig:Connect(function(...)
        if SID~=nil and getgenv and (getgenv().AstraSID~=SID or getgenv().AstraLoading==SID) then return end
        fn(...)
    end)
    binds[#binds+1]=c; return c
end
gui.Destroying:Connect(function() for _,c in ipairs(binds) do pcall(function() c:Disconnect() end) end end)

local Vs = req("astra")
local VERSION = (tostring((getgenv and getgenv().AstraHub and getgenv().AstraHub.base) or (getgenv and getgenv().AstraBase) or ""):match("/(%x%x%x%x%x%x%x)%x*/$") or "main")
local function tw(o, t, props, style) local a = Tween:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props); a:Play(); return a end
local function short(n)
    n = tonumber(n) or 0
    for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
        if n >= u[1] then return ("%.1f%s"):format(n / u[1], u[2]) end
    end
    return tostring(math.floor(n))
end

-- Keep room for the Overview cards while reducing the desktop footprint.
local W, H, NAV, HEAD, PAD = Vs.window.X, Vs.window.Y, Vs.rail, 68, 23
local win = make("Frame",{Name="Window",Size=UDim2.fromOffset(W,H),Position=UDim2.fromScale(0.5,0.5),
    AnchorPoint=Vector2.new(0.5,0.5),BackgroundColor3=T.panel,BorderSizePixel=0},gui)
corner(win,19); do local rim=stroke(win,hex("BFB0E9"),1.4); rim.Transparency=.24 end
win.BackgroundTransparency=.08
Vs.veil(win,gui,.84,Cfg)
local uiScale = make("UIScale", {}, win)

-- NAVIGATION COLUMN: the star + Astra on top, the pages in two groups, Settings and your profile at the bottom
local nav = make("Frame",{Name="Nav",Size=UDim2.new(0,NAV,1,0),BackgroundColor3=T.nav,BackgroundTransparency=.32,BorderSizePixel=0,ZIndex=3},win)
corner(nav,19)
divider(nav, UDim2.new(0,1,1,0), UDim2.new(1,0,0,0))
local brand = make("Frame",{Size=UDim2.new(1,0,0,78),BackgroundTransparency=1,Active=true},nav)
Vs.mark(brand,34,{Position=UDim2.fromOffset(20,22)})
make("TextLabel",{Size=UDim2.fromOffset(120,78),Position=UDim2.fromOffset(62,0),BackgroundTransparency=1,Text="Astra",TextColor3=T.text,Font=FONTB,TextSize=25,TextXAlignment=Enum.TextXAlignment.Left},brand)
local navList = make("ScrollingFrame",{Name="Sections",Size=UDim2.new(1,-26,1,-(78+82)),Position=UDim2.fromOffset(13,78),BackgroundTransparency=1,BorderSizePixel=0,
    ScrollBarThickness=2,ScrollBarImageColor3=T.stroke,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y},nav)
make("UIListLayout",{Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder},navList)
local navBottom = make("Frame",{Size=UDim2.new(1,-26,0,82),Position=UDim2.new(0,13,1,-82),BackgroundTransparency=1},nav)

-- CONTENT: page title, search + minimise + close on the right, one scrolling page per section
local content = make("Frame",{Name="Content",Size=UDim2.new(1,-NAV,1,0),Position=UDim2.fromOffset(NAV,0),BackgroundTransparency=1},win)
local dragZone = make("Frame",{Size=UDim2.new(1,0,0,HEAD),BackgroundTransparency=1,Active=true},content)
local header = make("TextLabel",{Size=UDim2.new(1,-(PAD+330),0,HEAD),Position=UDim2.fromOffset(PAD,0),BackgroundTransparency=1,Text="Overview",
    TextColor3=T.text,Font=FONTB,TextSize=25,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd},content)
local burger = make("TextButton",{Size=UDim2.fromOffset(31,31),Position=UDim2.fromOffset(PAD-6,22),BackgroundTransparency=1,Text="",Visible=false},content)
drawIcon(burger,"menu",18,T.sub,UDim2.fromOffset(6.5,6.5))
local headRight = make("Frame",{Size=UDim2.fromOffset(282,34),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-(PAD-6),0,21),BackgroundTransparency=1},content)
local searchWrap = make("Frame",{Size=UDim2.fromOffset(186,32),Position=UDim2.fromOffset(0,1),BackgroundColor3=T.row,BorderSizePixel=0},headRight)
corner(searchWrap,8); stroke(searchWrap,T.stroke)
drawIcon(searchWrap,"search",14,T.sub,UDim2.fromOffset(10,9))
local searchBox = make("TextBox",{Size=UDim2.new(1,-86,1,0),Position=UDim2.fromOffset(31,0),BackgroundTransparency=1,PlaceholderText="Search settings",PlaceholderColor3=T.sub,
    Text="",TextColor3=T.text,Font=FONT,TextSize=13,BorderSizePixel=0,ClearTextOnFocus=false,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd},searchWrap)
local kbd = make("TextLabel",{Size=UDim2.fromOffset(44,18),Position=UDim2.new(1,-50,0.5,-9),BackgroundColor3=T.panel2,Text="Ctrl K",TextColor3=T.sub,Font=FONT,TextSize=10,BorderSizePixel=0},searchWrap)
corner(kbd,4); stroke(kbd,T.stroke)
divider(headRight,UDim2.fromOffset(1,21),UDim2.fromOffset(198,6))
local minBtn = make("TextButton",{Size=UDim2.fromOffset(31,31),Position=UDim2.fromOffset(210,1),BackgroundColor3=T.text,BackgroundTransparency=1,Text="",AutoButtonColor=false},headRight)
corner(minBtn,8); drawIcon(minBtn,"minus",16,T.sub,UDim2.fromOffset(7.5,7.5))
local closeBtn = make("TextButton",{Size=UDim2.fromOffset(31,31),Position=UDim2.fromOffset(250,1),BackgroundColor3=T.text,BackgroundTransparency=1,Text="",AutoButtonColor=false},headRight)
corner(closeBtn,8); drawIcon(closeBtn,"close",16,T.sub,UDim2.fromOffset(7.5,7.5))
for _,b in ipairs({minBtn,closeBtn,burger}) do
    b.MouseEnter:Connect(function() b.BackgroundTransparency=0.95 end)
    b.MouseLeave:Connect(function() b.BackgroundTransparency=1 end)
end

-- Only one sidebar group is expanded. Its links follow the visible content.
local NAV_ITEMS = {
    {"Overview","grid"},{"Tasks","progress"},{"Auto Farm","leaf"},{"Progression","chart"},{"Item Goals","target"},
    {"Combat","shield"},{"Tools","tools"},{"Settings","gear"},
}
local panels = {
    ["Auto Farm"]={"Gathering","Priorities","Conversion","Field Events","Planters","Items"},
    Progression={"Route","Quests","Hive","Amulets"},
    ["Item Goals"]={"Blender","Spend Tickets","Dispensers","Shop & Shrine"},
    Combat={"Monsters","Ant Challenge","Robo Bear"},
    Tools={"Teleports","Server Hop","Stickers","Console","Diagnostics"},
    Settings={"Movement","Webhook","Config"},
}
local navTree = {owners={},anchors={}}
local pages, navByName = {}, {}
local current = "Overview"
navTree.watch,navTree.refresh=Vs.refreshers()
do
    local function refresh()
        if gui.Enabled and win.Visible then navTree.refresh(pages[navTree.owners[current] or current]) end
    end
    win:GetPropertyChangedSignal("Visible"):Connect(refresh)
    task.spawn(function()
        while gui.Parent do refresh(); task.wait(0.5) end
    end)
end
local compact, navOpen = false, false
local scrim
local function selectSection(name,key)
    local rec=navByName[name]
    if rec.selected==key then return end
    rec.selected=key
    for k,child in pairs(rec.children) do
        child.TextColor3=k==key and T.accent or T.sub
        child.BackgroundTransparency=k==key and .3 or 1
    end
end
local function newPage(name)
    local top = HEAD
    local page=make("ScrollingFrame",{Name=name,Size=UDim2.new(1,-(PAD*2-8),1,-(top+16)),Position=UDim2.fromOffset(PAD,top),BackgroundTransparency=1,BorderSizePixel=0,
        ScrollBarThickness=3,ScrollBarImageColor3=hex("64617D"),ScrollBarImageTransparency=.42,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y,Visible=false},content)
    make("UIListLayout",{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder},page)
    make("UIPadding",{PaddingRight=UDim.new(0,8),PaddingBottom=UDim.new(0,14),PaddingTop=UDim.new(0,2)},page)
    pages[name]=page
    if panels[name] then
        local function syncSection()
            if page.Visible and navTree.open==name then
                selectSection(name,Vs.activeSection(panels[name],navTree.anchors,page))
            end
        end
        page:GetPropertyChangedSignal("CanvasPosition"):Connect(syncSection)
        page:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(syncSection)
    end
    return page
end
local function paintNav(rec, on)
    rec.btn.BackgroundColor3 = Color3.new(1,1,1)
    tw(rec.btn,.13,{BackgroundTransparency=on and 0 or 1})
    local wasSelected=rec.bar.Visible
    rec.bar.Visible = on
    if on and not wasSelected then
        rec.bar.Size=UDim2.fromOffset(3,0)
        tw(rec.bar,0.22,{Size=UDim2.fromOffset(3,18)},Enum.EasingStyle.Sine)
    end
    rec.icon.setColor(on and T.accent or T.sub)
    rec.lbl.TextColor3 = on and T.text or T.sub
    rec.lbl.Font = on and FONTB or FONT
end
local function showPage(name,toggle)
    -- Only main categories own a scroll view. Child links jump to content
    -- already on that page, so all settings remain accessible by scrolling.
    local parent=navTree.owners[name] or name
    local page=pages[parent]
    if not page then return end
    current=name
    local expand=panels[parent] and parent or nil
    if toggle and navTree.open==name then expand=nil end
    navTree.open=expand
    header.Text=parent
    for _,p in pairs(pages) do p.Visible=(p==page) end
    navTree.refresh(page)
    local anchor=navTree.anchors[name]
    if anchor then
        task.spawn(function()
            task.wait()
            if current~=name then return end
            local y=(anchor.AbsolutePosition.Y-page.AbsolutePosition.Y)/uiScale.Scale+page.CanvasPosition.Y
            page.CanvasPosition=Vector2.new(0,math.max(0,y-6))
        end)
    else
        page.CanvasPosition=Vector2.zero
    end
    for n,rec in pairs(navByName) do
        paintNav(rec,n==parent)
        if rec.arrow then
            local open=n==expand
            tw(rec.arrow,.16,{Rotation=open and 180 or 0})
            tw(rec.group,.18,{Size=UDim2.new(1,0,0,36+(open and #panels[n]*27+4 or 0))})
            selectSection(n,open and anchor and name or nil)
        end
    end
    -- Bring expanded rows into view, including when opening Settings at the bottom.
    task.delay(.2,function()
        if current~=name or not gui.Parent then return end
        local group=navByName[parent].group
        local top=(group.AbsolutePosition.Y-navList.AbsolutePosition.Y)/uiScale.Scale
        local bottom=top+(group.AbsoluteSize.Y-navList.AbsoluteSize.Y)/uiScale.Scale
        local delta=math.min(0,top)+math.max(0,bottom)
        if math.abs(delta)>1 then navList.CanvasPosition=Vector2.new(0,math.max(0,navList.CanvasPosition.Y+delta)) end
    end)
    if compact and navOpen and not (toggle and expand) then
        navOpen=false; nav.Visible=false; if scrim then scrim.Visible=false end
    end
end
local function navButton(name, icon, order)
    local group=make("Frame",{Name=name,Size=UDim2.new(1,0,0,36),BackgroundTransparency=1,ClipsDescendants=true,LayoutOrder=order},navList)
    local btn=make("TextButton",{Name="Header",Size=UDim2.new(1,0,0,36),BackgroundColor3=T.text,BackgroundTransparency=1,AutoButtonColor=false,Text="",BorderSizePixel=0},group)
    corner(btn,9)
    grad(btn,hex("312D40"),hex("24222F"),8)
    local bar=make("Frame",{Position=UDim2.fromOffset(0,9),Size=UDim2.fromOffset(3,18),BackgroundColor3=T.accent,BorderSizePixel=0,Visible=false},btn)
    corner(bar,2)
    local ic=drawIcon(btn,icon,18,T.sub,UDim2.fromOffset(12,9))
    local lbl=make("TextLabel",{Size=UDim2.new(1,-60,1,0),Position=UDim2.fromOffset(39,0),BackgroundTransparency=1,Text=name,TextColor3=T.sub,Font=FONT,TextSize=15,TextXAlignment=Enum.TextXAlignment.Left},btn)
    local rec={btn=btn,bar=bar,icon=ic,lbl=lbl,group=group,children={}}
    navByName[name]=rec
    newPage(name)
    if panels[name] then
        rec.arrow=drawIcon(btn,"chevron",14,T.sub,UDim2.new(1,-23,0,11)).frame
        for i,key in ipairs(panels[name]) do
            navTree.owners[key]=name
            local block=make("Frame",{Name=key,LayoutOrder=10000+i,Size=UDim2.new(1,0,0,0),
                AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1},pages[name])
            make("UIListLayout",{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder},block)
            navTree.anchors[key]=block
            local child=make("TextButton",{Name=key,Size=UDim2.new(1,-22,0,26),Position=UDim2.fromOffset(20,39+(i-1)*27),
                BackgroundColor3=T.panel2,BackgroundTransparency=1,Text=key,Font=FONT,TextSize=14,TextColor3=T.sub,
                TextXAlignment=Enum.TextXAlignment.Left,BorderSizePixel=0},group)
            corner(child,7)
            make("UIPadding",{PaddingLeft=UDim.new(0,14)},child)
            rec.children[key]=child
            child.Activated:Connect(function() showPage(key) end)
        end
    end
    btn.MouseEnter:Connect(function()
        if (navTree.owners[current] or current)~=name then tw(btn,.13,{BackgroundTransparency=.56}) end
    end)
    btn.MouseLeave:Connect(function() paintNav(rec,(navTree.owners[current] or current)==name) end)
    btn.Activated:Connect(function() showPage(name,true) end)
end
for i,it in ipairs(NAV_ITEMS) do navButton(it[1],it[2],i) end

-- profile: initial in a circle, name (or the anonymous name), hive colour; the dot shows whether it farms
local avatar = make("Frame",{Size=UDim2.fromOffset(34,34),Position=UDim2.fromOffset(6,24),BackgroundColor3=Vs.hex("332D45"),BorderSizePixel=0},navBottom)
corner(avatar,17)
local avLetter = make("TextLabel",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Text="",TextColor3=Vs.hex("EEE8FF"),Font=FONTB,TextSize=14},avatar)
local liveDot = make("Frame",{Size=UDim2.fromOffset(10,10),Position=UDim2.new(1,-9,1,-9),BackgroundColor3=Vs.C.live,BorderSizePixel=0},avatar)
corner(liveDot,5); make("UIStroke",{Color=T.nav,Thickness=2},liveDot)
local profName = make("TextLabel",{Size=UDim2.new(1,-56,0,18),Position=UDim2.fromOffset(51,24),BackgroundTransparency=1,Text="",TextColor3=T.text,Font=FONTB,TextSize=14,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd},navBottom)
local profSub = make("TextLabel",{Size=UDim2.new(1,-56,0,16),Position=UDim2.fromOffset(51,43),BackgroundTransparency=1,Text="",TextColor3=T.sub,Font=FONT,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd},navBottom)
local function shownName()
    if Cfg.flags.anonmode then
        local n=Cfg.flags.anonname
        return (type(n)=="string" and n~="") and n or "Anonymous"
    end
    return plr.DisplayName
end
task.spawn(function()
    while gui.Parent do
        local n=shownName()
        profName.Text=n; avLetter.Text=n:sub(1,1):upper()
        local ok,c=pcall(Core.hiveColor)
        profSub.Text=(ok and c and c~="?") and (tostring(c):sub(1,1):upper()..tostring(c):sub(2).." Hive") or "Bee Swarm"
        liveDot.BackgroundColor3=(Core.farmOn or Core.running) and Vs.C.live or Vs.hex("6E6C80")
        task.wait(2)
    end
end)

local function addTab(name)
    return assert(pages[name] or navTree.anchors[name], "Unknown section: "..name)
end

-- SIZE: fit the screen; narrow screens get a fold-away navigation (the burger) and full-width content
local function clampWin()
    local vp=gui.AbsoluteSize
    if vp.X<=0 then return end
    local a,sz=win.AbsolutePosition,win.AbsoluteSize
    local dx,dy=0,0
    if a.Y<0 then dy=-a.Y elseif a.Y>vp.Y-60 then dy=vp.Y-60-a.Y end
    if a.X+sz.X<140 then dx=140-(a.X+sz.X) elseif a.X>vp.X-140 then dx=vp.X-140-a.X end
    if dx~=0 or dy~=0 then win.Position=UDim2.new(win.Position.X.Scale,win.Position.X.Offset+dx,win.Position.Y.Scale,win.Position.Y.Offset+dy) end
end
local function layout()
    local vp=gui.AbsoluteSize
    if vp.X<=0 or vp.Y<=0 then return end
    compact = (vp.X-24)/W < 0.72
    local w = compact and (W-NAV) or W
    win.Size=UDim2.fromOffset(w,H)
    uiScale.Scale=math.max(0.45, math.min(1,(vp.X-24)/w,(vp.Y-24)/H))
    if compact then
        content.Position=UDim2.fromOffset(0,0); content.Size=UDim2.fromScale(1,1)
        header.Position=UDim2.fromOffset(PAD+34,0); burger.Visible=true
        nav.BackgroundTransparency=0
        nav.Visible=navOpen
    else
        nav.BackgroundTransparency=.32
        content.Position=UDim2.fromOffset(NAV,0); content.Size=UDim2.new(1,-NAV,1,0)
        header.Position=UDim2.fromOffset(PAD,0); burger.Visible=false
        nav.Visible=true; navOpen=false
        if scrim then scrim.Visible=false end
    end
    clampWin()
end
scrim = make("TextButton",{Size=UDim2.fromScale(1,1),BackgroundColor3=Vs.hex("060612"),BackgroundTransparency=0.35,Text="",AutoButtonColor=false,Visible=false,ZIndex=2},win)
corner(scrim,22)
scrim.MouseButton1Click:Connect(function() navOpen=false; nav.Visible=false; scrim.Visible=false end)
burger.MouseButton1Click:Connect(function() navOpen=not navOpen; nav.Visible=navOpen; scrim.Visible=navOpen end)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
layout()

-- DRAG: by the page header or the brand; the header always stays on screen
do
    local dragging,sp,so
    local function begin(i) if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then dragging=true; sp=i.Position; so=win.Position end end
    dragZone.InputBegan:Connect(begin); brand.InputBegan:Connect(begin)
    bind(UIS.InputChanged,function(i) if dragging and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then local d=i.Position-sp; win.Position=UDim2.new(so.X.Scale,so.X.Offset+d.X,so.Y.Scale,so.Y.Offset+d.Y) end end)
    bind(UIS.InputEnded,function(i) if dragging and (i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch) then dragging=false; clampWin() end end)
end

-- MINIMISED / CLOSED: a round VM button in Roblox's top bar next to its own buttons (below)
-- Neither changes the farm. Click = open the menu again, drag = move (the spot is remembered).
-- where Roblox's own top-bar buttons end and their vertical centre: the right edge of the left-hand
-- top-bar items, read from CoreGui (220, 12 when it can't be read). AbsolutePosition here is measured below the
-- top-bar inset, our ScreenGui ignores the inset - so the inset is added back for the y.
local function topbarSpot()
    local best, cy
    pcall(function()
        local tb = game:GetService("CoreGui"):FindFirstChild("TopBarApp")
        for _, d in ipairs(tb and tb:GetDescendants() or {}) do
            if d:IsA("GuiObject") and d.Visible and d.AbsoluteSize.Y >= 36 and d.AbsoluteSize.Y <= 52 and d.AbsolutePosition.Y < 30
                and d.AbsolutePosition.X < 600 and d.AbsoluteSize.X < 400 then
                local r = d.AbsolutePosition.X + d.AbsoluteSize.X
                if not best or r > best then best = r; cy = d.AbsolutePosition.Y + d.AbsoluteSize.Y / 2 end
            end
        end
    end)
    -- our ScreenGui starts above that space (IgnoreGuiInset): its own AbsolutePosition is the shift
    local shift = -gui.AbsolutePosition.Y
    if shift <= 0 then pcall(function() shift = game:GetService("GuiService"):GetGuiInset().Y end) end
    return best and (best + 12) or 220, cy and math.floor(cy + shift + 0.5) or 34
end
local mode = "open"
-- minimised / closed: just the star in a round button next to Roblox's mic, the same size and glass as
-- Roblox's own top-bar buttons (asked for: same height, short). A dot shows whether it farms.
-- Click = open the menu, drag = move it (the spot is remembered).
local MINI = 44
local mini = make("TextButton",{Name="AstraMini",Size=UDim2.fromOffset(MINI,MINI),BackgroundColor3=Color3.fromRGB(18,18,21),BackgroundTransparency=0.28,
    Text="",AutoButtonColor=false,BorderSizePixel=0,Visible=false},gui)
corner(mini,MINI/2)
make("UIStroke",{Color=Color3.new(1,1,1),Transparency=0.9,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},mini)
Vs.mark(mini,26,{AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.5)})
local miniDot = make("Frame",{Size=UDim2.fromOffset(8,8),AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.new(1,-8,1,-8),BackgroundColor3=Vs.C.live,BorderSizePixel=0},mini)
corner(miniDot,4); make("UIStroke",{Color=Color3.fromRGB(18,18,21),Thickness=1.5},miniDot)
mini.MouseEnter:Connect(function() tw(mini,0.2,{BackgroundTransparency=0.12}) end)
mini.MouseLeave:Connect(function() tw(mini,0.25,{BackgroundTransparency=0.28}) end)

local function setMode(m)
    mode = m
    win.Visible = (m=="open")
    mini.Visible = (m~="open")
    if m~="open" then
        mini.Size=UDim2.fromOffset(MINI*0.6,MINI*0.6)
        tw(mini,0.4,{Size=UDim2.fromOffset(MINI,MINI)},Enum.EasingStyle.Back)
    else
        clampWin()
    end
end
minBtn.MouseButton1Click:Connect(function() setMode("mini") end)
closeBtn.MouseButton1Click:Connect(function() setMode("closed") end)
-- a spot saved for the old, wider pill doesn't fit the round button: start from Roblox's bar once
if Cfg.flags.pillV ~= 3 then Cfg.flags.pillX, Cfg.flags.pillY, Cfg.flags.pillV = nil, nil, 3 end
local function placeFloat()
    local x, y = tonumber(Cfg.flags.pillX), tonumber(Cfg.flags.pillY)
    if x and y then mini.Position = UDim2.fromOffset(x, y) return end
    local tx, ty = topbarSpot()
    -- centred on Roblox's buttons (the user's screenshot: theirs y 35-78, ours was 39-82 with a +4 here)
    mini.Position = UDim2.fromOffset(tx, ty - MINI / 2)
end
placeFloat()
do
    local down, moved, sp, so
    mini.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            down, moved, sp, so = true, false, i.Position, mini.Position
        end
    end)
    bind(UIS.InputChanged, function(i)
        if down and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - sp
            if d.Magnitude > 4 then moved = true end
            if moved then mini.Position = UDim2.fromOffset(so.X.Offset + d.X, so.Y.Offset + d.Y) end
        end
    end)
    bind(UIS.InputEnded, function(i)
        if down and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
            down = false
            if moved then Cfg.flags.pillX, Cfg.flags.pillY = mini.Position.X.Offset, mini.Position.Y.Offset
            else setMode("open") end
        end
    end)
end
-- keep it next to the mic (Roblox's top bar width changes with chat / voice) unless you moved it
task.spawn(function()
    while gui.Parent do
        if mini.Visible and not (Cfg.flags.pillX and Cfg.flags.pillY) then placeFloat() end
        task.wait(2)
    end
end)
-- the dot breathes while it farms, grey when the farm is off
do
    local t0 = os.clock()
    task.spawn(function()
        while mini.Parent do
            local animate = mini.Visible and gui.Enabled and not Cfg.flags.savecpu
            if mini.Visible and gui.Enabled then
                local on = Core.farmOn or Core.running
                local p = on and animate and (0.5 + 0.5 * math.sin((os.clock() - t0) * 3.2)) or 0
                miniDot.BackgroundColor3 = Core.stopped and Vs.hex("D65C5C") or (on and Vs.C.live or Vs.hex("6E6C80"))
                miniDot.Size = UDim2.fromOffset(8 + p * 2, 8 + p * 2)
            end
            task.wait(animate and 1/15 or 0.5)
        end
    end)
end

-- SEARCH: every page, group, section and setting by name. Ctrl+K opens it, Enter jumps to the first
-- (or the highlighted) result, Up / Down pick, Esc closes. Keys are ignored while you type in another field.
local results = make("Frame",{Size=UDim2.fromOffset(300,0),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-(PAD-6),0,60),BackgroundColor3=T.nav,
    BorderSizePixel=0,Visible=false,ZIndex=10,AutomaticSize=Enum.AutomaticSize.Y},content)
corner(results,12); stroke(results,T.stroke)
make("UIListLayout",{Padding=UDim.new(0,2),SortOrder=Enum.SortOrder.LayoutOrder},results)
make("UIPadding",{PaddingTop=UDim.new(0,6),PaddingBottom=UDim.new(0,6),PaddingLeft=UDim.new(0,6),PaddingRight=UDim.new(0,6)},results)
local hits, sel = {}, 1
local function rowText(row)
    if row:IsA("TextLabel") then return row.Text end
    if row:IsA("TextButton") then return row.Text end
    local t=row:FindFirstChild("t")
    if t and t:IsA("TextLabel") and t.TextColor3~=T.sub then return t.Text end
end
local function searchIndex()
    local out={}
    local function scan(page,pname,group)
        for _,row in ipairs(page:GetChildren()) do
            if row:IsA("GuiObject") then
                if navTree.anchors[row.Name]==row then
                    out[#out+1]={text=row.Name,page=pname,group=row.Name,anchor=true}
                    scan(row,pname,row.Name)
                elseif row.Name=="Pair" or row.Name=="ControlGroup" then
                    scan(row,pname,group)
                else
                    local txt=row.Name~="Status" and rowText(row)
                    if txt and #txt>1 and #txt<70 then
                        out[#out+1]={text=txt,page=pname,row=row,group=group}
                    end
                end
            end
        end
    end
    for _,item in ipairs(NAV_ITEMS) do
        local pname=item[1]
        out[#out+1]={text=pname,page=pname}
        scan(pages[pname],pname)
    end
    return out
end
local function nice(t) t=tostring(t); if t==t:upper() and #t>3 then t=t:sub(1,1)..t:sub(2):lower() end return t end
local function closeSearch()
    results.Visible=false
    searchBox.Text=""
    if searchBox:IsFocused() then searchBox:ReleaseFocus() end
end
local function goTo(h)
    if not h then return end
    closeSearch()
    if mode~="open" then setMode("open") end
    -- Anchors have an automatic list layout. Adding a flash frame to one
    -- would temporarily enlarge the section and displace the following rows.
    showPage(h.anchor and h.group or h.page)
    if h.row then
        task.wait()
        local page=pages[h.page]
        if current~=h.page or not h.row:IsDescendantOf(page) then return end
        local y=(h.row.AbsolutePosition.Y-page.AbsolutePosition.Y)/uiScale.Scale+page.CanvasPosition.Y
        page.CanvasPosition=Vector2.new(0,math.max(0,y-24))
        local flash=make("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=T.accent,BackgroundTransparency=0.7,BorderSizePixel=0,ZIndex=5},h.row)
        corner(flash,9)
        tw(flash,1.1,{BackgroundTransparency=1})
        task.delay(1.2,function() flash:Destroy() end)
    end
end
local function drawResults()
    for _,c in ipairs(results:GetChildren()) do if c:IsA("TextButton") or (c:IsA("TextLabel")) then c:Destroy() end end
    if #hits==0 then
        make("TextLabel",{Size=UDim2.new(1,0,0,30),BackgroundTransparency=1,Text="Nothing found",TextColor3=T.sub,Font=FONT,TextSize=12,ZIndex=11},results)
        return
    end
    for i,h in ipairs(hits) do
        local b=make("TextButton",{Size=UDim2.new(1,0,0,36),BackgroundColor3=Vs.hex("302843"),BackgroundTransparency=(i==sel) and 0 or 1,Text="",AutoButtonColor=false,LayoutOrder=i,ZIndex=11},results)
        corner(b,8)
        make("TextLabel",{Size=UDim2.new(1,-20,0,16),Position=UDim2.fromOffset(10,3),BackgroundTransparency=1,Text=nice(h.text),TextColor3=T.text,Font=FONT,TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=12},b)
        make("TextLabel",{Size=UDim2.new(1,-20,0,14),Position=UDim2.fromOffset(10,19),BackgroundTransparency=1,Text=(navTree.owners[h.page] and navTree.owners[h.page].." / " or "")..h.page..(h.group and (" \u{203A} "..h.group) or ""),TextColor3=T.sub,Font=FONT,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=12},b)
        b.MouseEnter:Connect(function() sel=i; for _,o in ipairs(results:GetChildren()) do if o:IsA("TextButton") then o.BackgroundTransparency=(o.LayoutOrder==sel) and 0 or 1 end end end)
        b.MouseButton1Down:Connect(function() goTo(h) end)
    end
end
local function runSearch()
    local q=searchBox.Text:lower():gsub("^%s+",""):gsub("%s+$","")
    if q=="" then results.Visible=false; hits={}; return end
    hits=Vs.search(searchIndex(),q,8)
    sel=1; results.Visible=true; drawResults()
end
searchBox:GetPropertyChangedSignal("Text"):Connect(runSearch)
searchBox.FocusLost:Connect(function(enter)
    if enter then goTo(hits[sel]) else task.delay(0.15,function() if not searchBox:IsFocused() then results.Visible=false end end) end
end)
bind(UIS.InputBegan,function(i,gp)
    if searchBox:IsFocused() then
        if i.KeyCode==Enum.KeyCode.Down and #hits>0 then sel=math.min(#hits,sel+1); drawResults()
        elseif i.KeyCode==Enum.KeyCode.Up and #hits>0 then sel=math.max(1,sel-1); drawResults()
        elseif i.KeyCode==Enum.KeyCode.Escape then closeSearch() end
        return
    end
    if gp then return end   -- typing in another box / Roblox chat: hands off
    if i.KeyCode==Enum.KeyCode.K and (UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl)) then
        if mode~="open" then setMode("open") end
        searchBox:CaptureFocus()
    end
end)

-- TOASTS: small cards bottom right for one-off results (Windy Favor, what's missing, codes, debug info...)
-- instead of rewriting a button's text. Up to 4 stacked, each fades out after a few seconds or on click.
local toastHolder = make("Frame",{Size=UDim2.fromOffset(320,400),AnchorPoint=Vector2.new(1,1),Position=UDim2.new(1,-18,1,-18),BackgroundTransparency=1},gui)
make("UIListLayout",{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder,VerticalAlignment=Enum.VerticalAlignment.Bottom,HorizontalAlignment=Enum.HorizontalAlignment.Right},toastHolder)
local toastN = 0
local function toast(title, body, kind)
    toastN = toastN + 1
    local accent = (kind == "warn" and Vs.C.honey) or (kind == "good" and Vs.C.live) or Vs.C.accent
    local holder = make("Frame",{Size=UDim2.fromOffset(300,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,LayoutOrder=toastN},toastHolder)
    local card = make("CanvasGroup",{Size=UDim2.fromScale(1,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundColor3=Vs.hex("17161E"),BorderSizePixel=0,GroupTransparency=1,Position=UDim2.fromOffset(24,0)},holder)
    corner(card,12); make("UIStroke",{Color=Vs.hex("494252"),Thickness=1},card)
    make("UIPadding",{PaddingTop=UDim.new(0,12),PaddingBottom=UDim.new(0,12),PaddingLeft=UDim.new(0,16),PaddingRight=UDim.new(0,14)},card)
    make("UIListLayout",{Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder},card)
    make("TextLabel",{Size=UDim2.new(1,0,0,18),BackgroundTransparency=1,Text=tostring(title),TextColor3=accent,Font=FONTB,TextSize=14,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,LayoutOrder=1},card)
    if body and body ~= "" then
        make("TextLabel",{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,Text=tostring(body),TextColor3=Vs.C.text,Font=FONT,TextSize=13,
            TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true,LayoutOrder=2},card)
    end
    local hit = make("TextButton",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Text="",ZIndex=5},holder)
    local kids = toastHolder:GetChildren()
    local frames = {}
    for _, c in ipairs(kids) do if c:IsA("Frame") then frames[#frames+1] = c end end
    if #frames > 4 then table.sort(frames,function(a,b) return a.LayoutOrder<b.LayoutOrder end); frames[1]:Destroy() end
    tw(card,0.3,{GroupTransparency=0,Position=UDim2.fromOffset(0,0)})
    local gone = false
    local function close()
        if gone then return end
        gone = true
        tw(card,0.25,{GroupTransparency=1,Position=UDim2.fromOffset(24,0)})
        task.delay(0.3,function() holder:Destroy() end)
    end
    hit.MouseButton1Click:Connect(close)
    task.delay(math.clamp(3 + #tostring(body or "")/25, 4, 9), close)
end
-- 532438 -> "532 438"
local function spacedNum(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local out = s:reverse():gsub("(%d%d%d)","%1 "):reverse()
    return (out:gsub("^ ",""))
end

----------------------------------------------------------------------
-- CONTROLS
----------------------------------------------------------------------
local sectionIcons = {
    Session="chart", ["Overnight Report"]="trend", ["Boss Tracker"]="shield",
    Pattern="grid", ["Auto Face"]="target", Gathering="leaf", ["Field Events"]="drop",
    ["Auto Planters"]="planter", ["Active Planters"]="planter", ["Nectar Settings"]="drop",
    ["Auto Progression"]="chart", Route="route", ["Item Goals"]="target", Hive="hive",
    Teleports="pin", Travel="route", ["Server Hop"]="cloud", Webhook="webhook",
    ["Auto Bosses"]="swords", ["Auto Monsters"]="shield", ["Ant Challenge"]="swords",
    ["Sticker Stack"]="sticker", ["Blender Queue"]="blender", ["Auto Quest"]="quest",
}
local function section(page,text)
    local title=make("TextLabel",{Name="Group",Size=UDim2.new(1,0,0,32),BackgroundTransparency=1,Text=text,
        TextColor3=hex("DDD3FF"),Font=FONTB,TextSize=16,TextXAlignment=Enum.TextXAlignment.Left},page)
    make("UIPadding",{PaddingLeft=UDim.new(0,25),PaddingTop=UDim.new(0,6)},title)
    drawIcon(title,sectionIcons[text] or "box",17,T.accent,UDim2.new(0,-24,.5,-8))
end

-- Keep the halves of a paired row independent for search, hover and input.
local function pair(page,left,right)
    local line=make("Frame",{Name="Pair",LayoutOrder=left.LayoutOrder,Size=UDim2.new(1,0,0,42),BackgroundTransparency=1},page)
    for i,row in ipairs({left,right}) do
        row.Parent=line
        row.Size=UDim2.new(.5,0,1,0)
        row.Position=UDim2.fromScale((i-1)*.5,0)
        row.t.Size=UDim2.new(1,-76,1,0)
    end
    divider(line,UDim2.fromOffset(1,18),UDim2.new(.5,0,.5,-9))
end
local function baseRow(page,h)
    local r=make("Frame",{Name="Control",Size=UDim2.new(1,0,0,h or 42),BackgroundColor3=T.accent,
        BackgroundTransparency=1,BorderSizePixel=0},page)
    corner(r,9)
    r.MouseEnter:Connect(function() tw(r,.14,{BackgroundTransparency=.93}) end)
    r.MouseLeave:Connect(function() tw(r,.18,{BackgroundTransparency=1}) end)
    local t=make("TextLabel",{Name="t",Size=UDim2.new(1,-148,1,0),Position=UDim2.fromOffset(16,0),BackgroundTransparency=1,
        TextColor3=T.text,Font=FONT,TextSize=15,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=Enum.TextXAlignment.Left},r)
    return r,t
end
-- Live values use plain, wrapping text rather than separate cards.
local function info(page,text)
    return make("TextLabel",{Name="Status",Size=UDim2.new(1,-8,0,0),AutomaticSize=Enum.AutomaticSize.Y,
        BackgroundTransparency=1,Text=text,TextColor3=T.sub,Font=FONT,TextSize=14,
        TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true},page)
end
local function label(page,text) return make("TextLabel",{Size=UDim2.new(1,0,0,18),BackgroundTransparency=1,Text=text,TextColor3=T.sub,Font=FONT,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true},page) end
-- get (optional): a function returning the real state; the switch follows it live, so it never shows
-- OFF while the thing runs (Auto Farm started from elsewhere needed two clicks to stop - reported)
local function toggle(page,text,default,cb,get)
    local r,t=baseRow(page); t.Text=text; r.Name="Switch"
    if get then default=get() and true or false end
    local tr=make("Frame",{Size=UDim2.fromOffset(36,20),Position=UDim2.new(1,-52,0.5,-10),BackgroundColor3=default and T.on or T.off,BorderSizePixel=0},r); corner(tr,10)
    local dot=make("Frame",{Size=UDim2.fromOffset(14,14),Position=default and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7),BackgroundColor3=default and T.text or T.sub,BorderSizePixel=0},tr); corner(dot,7)
    local st=default or false
    local function show(v)
        Tween:Create(tr,TweenInfo.new(0.15),{BackgroundColor3=v and T.on or T.off}):Play()
        Tween:Create(dot,TweenInfo.new(0.15),{BackgroundColor3=v and T.text or T.sub,Position=v and UDim2.new(1,-17,0.5,-7) or UDim2.new(0,3,0.5,-7)}):Play()
    end
    make("TextButton",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text=""},r).MouseButton1Click:Connect(function()
        st=not st
        show(st)
        if cb then task.spawn(cb,st) end
    end)
    if get then
        navTree.watch(r,function()
            local real=get() and true or false
            if real~=st then st=real; show(st) end
        end)
    end
    return r
end
bind(UIS.InputChanged,function(i)
    if navTree.drag and (i.UserInputType==Enum.UserInputType.MouseMovement or i==navTree.touch) then
        navTree.drag(i.Position.X)
    end
end)
bind(UIS.InputEnded,function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i==navTree.touch then
        navTree.drag,navTree.touch=nil,nil
    end
end)
local function slider(page,text,min,max,default,cb,get)
    local r,t=baseRow(page,56); t.Text=text; t.Size=UDim2.new(1,-120,0,36)
    local val=make("TextBox",{Size=UDim2.fromOffset(70,24),Position=UDim2.new(1,-86,0,6),BackgroundColor3=T.panel2,BackgroundTransparency=.28,Text=tostring(default),
        TextColor3=T.accent,Font=FONTB,TextSize=14,ClearTextOnFocus=false,BorderSizePixel=0},r)
    corner(val,6)
    val.Focused:Connect(function() val.BackgroundTransparency=0 end)
    local bar=make("Frame",{Size=UDim2.new(1,-38,0,4),Position=UDim2.new(0,19,1,-15),BackgroundColor3=T.off,BorderSizePixel=0},r); corner(bar,2)
    local fill=make("Frame",{Size=UDim2.new((default-min)/(max-min),0,1,0),BackgroundColor3=Color3.new(1,1,1),BorderSizePixel=0},bar)
    corner(fill,2); grad(fill,T.accent2,T.accent,0)
    local thumb=make("Frame",{Size=UDim2.fromOffset(12,12),Position=UDim2.new(1,-6,.5,-6),BackgroundColor3=T.text,BorderSizePixel=0},fill)
    corner(thumb,6); stroke(thumb,T.accent2,2)
    local last=tonumber(default) or min
    local function set(px) local rel=math.clamp((px-bar.AbsolutePosition.X)/bar.AbsoluteSize.X,0,1); local v=math.floor(min+(max-min)*rel+0.5); last=v; fill.Size=UDim2.new((v-min)/(max-min),0,1,0); val.Text=tostring(v); if cb then task.spawn(cb,v) end end
    val.FocusLost:Connect(function()
        val.BackgroundTransparency=.28
        local v=tonumber((val.Text:gsub(",",".")))
        if not v then val.Text=tostring(last) return end
        v=math.clamp(math.floor(v+0.5),min,max)
        last=v; val.Text=tostring(v); fill.Size=UDim2.new((v-min)/(max-min),0,1,0)
        if cb then task.spawn(cb,v) end
    end)
    local b=make("TextButton",{Size=UDim2.new(1,0,0,20),Position=UDim2.new(0,0,1,-20),BackgroundTransparency=1,Text=""},r)
    b.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
            navTree.drag,navTree.touch=set,i.UserInputType==Enum.UserInputType.Touch and i or nil
            set(i.Position.X)
        end
    end)
    if get then  -- follow the stored value (presets change it from code)
        navTree.watch(r,function()
            local v=tonumber(get())
            if v and navTree.drag~=set and not val:IsFocused() and val.Text~=tostring(v) then
                v=math.clamp(v,min,max); last=v; val.Text=tostring(v); fill.Size=UDim2.new((v-min)/(max-min),0,1,0)
            end
        end)
    end
    return r
end
local function decorateChoice(box)
    corner(box,7)
    box.TextXAlignment=Enum.TextXAlignment.Left
    make("UIPadding",{PaddingLeft=UDim.new(0,11),PaddingRight=UDim.new(0,28)},box)
    return drawIcon(box,"chevron",15,T.accent,UDim2.new(1,4,.5,-7)).frame
end
local function dropdown(page,text,values,default,cb)
    -- values: a list, or a function returning one (re-read every time the list opens).
    -- Long lists (Item Goals...) get a search box on top: type part of the name to filter.
    local function getVals() local v=(type(values)=="function") and values() or values; return (type(v)=="table" and #v>0) and v or {"None"} end
    local r,t=baseRow(page); t.Text=text; t.Size=UDim2.new(1,-204,0,42)
    r.ClipsDescendants=true
    local first=getVals()
    local box=make("TextButton",{Size=UDim2.fromOffset(168,28),Position=UDim2.new(1,-184,0,7),BackgroundColor3=T.panel2,Text=tostring(default or first[1] or ""),TextColor3=T.text,Font=FONT,TextSize=14,BorderSizePixel=0,AutoButtonColor=false,TextTruncate=Enum.TextTruncate.AtEnd},r)
    local arrow=decorateChoice(box)
    local filter=make("TextBox",{Size=UDim2.new(1,-16,0,28),Position=UDim2.fromOffset(8,42),BackgroundColor3=T.panel2,Text="",PlaceholderText="Type to search...",PlaceholderColor3=T.sub,
        TextColor3=T.text,Font=FONT,TextSize=14,BorderSizePixel=0,ClearTextOnFocus=false,Visible=false,TextXAlignment=Enum.TextXAlignment.Left},r)
    corner(filter,7); stroke(filter,T.stroke); make("UIPadding",{PaddingLeft=UDim.new(0,10)},filter)
    local list=make("ScrollingFrame",{Size=UDim2.new(1,-16,0,28),Position=UDim2.fromOffset(8,42),BackgroundColor3=T.panel2,BorderSizePixel=0,Visible=false,
        ScrollBarThickness=3,ScrollBarImageColor3=T.stroke,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y},r)
    corner(list,7); make("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder},list)
    local open,shown,searchable=false,1,false
    local function setOpen(v)
        arrow.Rotation=v and 180 or 0
        open=v; list.Visible=v; filter.Visible=v and searchable
        local top=searchable and 34 or 0
        list.Position=UDim2.fromOffset(8,42+top)
        r.Size=v and UDim2.new(1,0,0,42+top+math.max(1,shown)*28+10) or UDim2.new(1,0,0,42)
        if not v and filter:IsFocused() then filter:ReleaseFocus() end
    end
    local function build()
        for _,c in ipairs(list:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
        local all=getVals()
        searchable=#all>10
        local q=filter.Text:lower()
        local vals={}
        for _,v in ipairs(all) do
            local sv=tostring(v):lower()
            if q=="" or sv:find(q,1,true) or sv:gsub("%s",""):find(q:gsub("%s",""),1,true) then vals[#vals+1]=v end
        end
        -- names that start with what you typed first
        if q~="" then table.sort(vals,function(a,b) local A,B=tostring(a):lower():sub(1,#q)==q,tostring(b):lower():sub(1,#q)==q; if A~=B then return A end return tostring(a)<tostring(b) end) end
        shown=math.min(#vals,6); list.Size=UDim2.new(1,-16,0,math.max(1,shown)*28)
        if #vals==0 then make("TextButton",{Size=UDim2.new(1,0,0,28),BackgroundTransparency=1,Text="Nothing found",TextColor3=T.sub,Font=FONT,TextSize=14,AutoButtonColor=false},list) end
        for i,v in ipairs(vals) do
            local o=make("TextButton",{Size=UDim2.new(1,0,0,28),BackgroundColor3=T.panel2,BackgroundTransparency=1,Text=tostring(v),TextColor3=(box.Text==tostring(v)) and T.text or T.sub,Font=FONT,TextSize=14,BorderSizePixel=0,AutoButtonColor=false,LayoutOrder=i},list)
            o.MouseEnter:Connect(function() o.TextColor3=T.accent end)
            o.MouseLeave:Connect(function() o.TextColor3=(box.Text==tostring(v)) and T.text or T.sub end)
            o.MouseButton1Click:Connect(function() box.Text=tostring(v); setOpen(false); if cb then task.spawn(cb,v) end end)
        end
        if open then setOpen(true) end
    end
    filter:GetPropertyChangedSignal("Text"):Connect(function() if open then list.CanvasPosition=Vector2.new(); build() end end)
    -- Enter in the search box picks the first match
    filter.FocusLost:Connect(function(enter)
        if not enter then return end
        for _,o in ipairs(list:GetChildren()) do
            if o:IsA("TextButton") and o.LayoutOrder==1 then box.Text=o.Text; setOpen(false); if cb then task.spawn(cb,o.Text) end break end
        end
    end)
    build()
    box.MouseButton1Click:Connect(function()
        if not open then filter.Text=""; open=true; build(); setOpen(true); if searchable then filter:CaptureFocus() end
        else setOpen(false) end
    end)
    return r,box,function()
        if open then build(); setOpen(true) end
    end
end
-- multi-select: tick any number of values; the set lives in Cfg.flags[key] as { [value] = true }
local function multiselect(page,text,values,key,cb)
    local function getVals() local v=(type(values)=="function") and values() or values; return (type(v)=="table" and #v>0) and v or {"None"} end
    if type(Cfg.flags[key])~="table" then Cfg.flags[key]={} end
    local sel=Cfg.flags[key]
    local r,t=baseRow(page); t.Text=text; t.Size=UDim2.new(1,-204,0,42)
    r.ClipsDescendants=true
    local box=make("TextButton",{Size=UDim2.fromOffset(168,28),Position=UDim2.new(1,-184,0,7),BackgroundColor3=T.panel2,Text="",TextColor3=T.text,Font=FONT,TextSize=14,BorderSizePixel=0,AutoButtonColor=false,TextTruncate=Enum.TextTruncate.AtEnd},r)
    local arrow=decorateChoice(box)
    local function summary()
        local vals,n,last=getVals(),0,nil
        for _,v in ipairs(vals) do if sel[v] then n=n+1; last=v end end
        box.Text=(n==0 and "None") or (n==#vals and "All ("..n..")") or (n==1 and tostring(last)) or (n.." selected")
    end
    local list=make("ScrollingFrame",{Size=UDim2.new(1,-16,0,28),Position=UDim2.fromOffset(8,42),BackgroundColor3=T.panel2,BorderSizePixel=0,Visible=false,
        ScrollBarThickness=3,ScrollBarImageColor3=T.stroke,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y},r)
    corner(list,7); make("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder},list)
    local open,shown=false,1
    local function setOpen(v)
        arrow.Rotation=v and 180 or 0
        open=v; list.Visible=v
        r.Size=v and UDim2.new(1,0,0,42+shown*28+10) or UDim2.new(1,0,0,42)
    end
    local build
    local function item(label,order,isOn,onClick)
        local o=make("TextButton",{Size=UDim2.new(1,0,0,28),BackgroundTransparency=1,Text=(isOn and "\u{2713}  " or "     ")..label,TextColor3=isOn and T.text or T.sub,Font=FONT,TextSize=14,BorderSizePixel=0,AutoButtonColor=false,TextXAlignment=Enum.TextXAlignment.Left,LayoutOrder=order},list)
        make("UIPadding",{PaddingLeft=UDim.new(0,10)},o)
        o.MouseEnter:Connect(function() o.TextColor3=T.accent end)
        o.MouseLeave:Connect(function() o.TextColor3=isOn and T.text or T.sub end)
        o.MouseButton1Click:Connect(onClick)
    end
    build=function()
        for _,c in ipairs(list:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
        local vals=getVals()
        shown=math.min(#vals+2,7); list.Size=UDim2.new(1,-16,0,shown*28)
        item("Select All",0,false,function() for _,v in ipairs(vals) do sel[v]=true end summary(); build(); if cb then task.spawn(cb,sel) end end)
        item("Clear",1,false,function() for k in pairs(sel) do sel[k]=nil end summary(); build(); if cb then task.spawn(cb,sel) end end)
        for i,v in ipairs(vals) do
            item(tostring(v),i+1,sel[v]==true,function() sel[v]=(not sel[v]) or nil; summary(); build(); if cb then task.spawn(cb,sel) end end)
        end
        if open then setOpen(true) end
    end
    summary(); build()
    box.MouseButton1Click:Connect(function() if not open then build() end setOpen(not open) end)
    return r
end
local function button(page,text,cb)
    -- calm button: soft surface + accent text instead of a bright filled gradient
    local r=make("TextButton",{Size=UDim2.new(1,0,0,36),BackgroundColor3=T.panel2,Text=text,TextColor3=T.accent,Font=FONTB,TextSize=14,BorderSizePixel=0,AutoButtonColor=true},page)
    corner(r,10); r.BackgroundTransparency=.16
    r.MouseButton1Click:Connect(function() if cb then task.spawn(cb) end end)
    return r
end
local function input(page,text,default,cb)
    local r,t=baseRow(page); t.Text=text
    local box=make("TextBox",{Size=UDim2.fromOffset(110,28),Position=UDim2.new(1,-126,0.5,-14),BackgroundColor3=T.panel2,Text=tostring(default or ""),TextColor3=T.text,Font=FONT,TextSize=14,BorderSizePixel=0,ClearTextOnFocus=false},r)
    corner(box,7); stroke(box,T.stroke)
    box.FocusLost:Connect(function() if cb then task.spawn(cb,box.Text) end end)
    return r,box
end
-- flag toggle shorthand (stores to Cfg.flags[key])
-- both follow Cfg.flags live (presets / quests flip flags from code, the switch must show it)
local function ft(page,text,key,default) if default then Cfg.flags[key]=(Cfg.flags[key]~=false) end return toggle(page,text,default or Cfg.flags[key] or false,function(on) flag(key,on) end,function() return Cfg.flags[key] end) end
-- the slider's value is stored right away (before, nothing was stored until you dragged it, so the
-- code used its own fallback instead of the number shown)
local function fs(page,text,min,max,def,key)
    if Cfg.flags[key]==nil then Cfg.flags[key]=def end
    return slider(page,text,min,max,tonumber(Cfg.flags[key]) or def,function(v) Cfg.flags[key]=v end,function() return Cfg.flags[key] end)
end
-- shows the saved value (it showed the default, so a saved webhook URL looked empty after a restart)
local function fi(page,text,def,key) local cur=Cfg.flags[key]; return input(page,text,(cur~=nil and cur~="") and cur or def,function(v) local n=tonumber(v); Cfg.flags[key]=(n and #tostring(v)<=15) and n or v end) end  -- long ids (Discord) stay text
local function fd(page,text,vals,def,key) return dropdown(page,text,vals,def,function(v) Cfg.flags[key]=v end) end

----------------------------------------------------------------------
-- OVERVIEW (live: what it does now, honey, the route and the item goal, quick switches)
----------------------------------------------------------------------
local pHome=addTab("Overview")
local function hms(s) s=math.floor(s) return ("%02d:%02d:%02d"):format(math.floor(s/3600),math.floor(s/60)%60,s%60) end
local t0=os.clock()
local HONEY, LIVE, INK = Vs.C.honey, Vs.C.live, Vs.hex("18151F")
-- Stop Everything: a pause switch. ON = every feature off and all movement blocked (the speed hack,
-- walk/tween speed and the safety/cosmetic settings stay as they are); OFF = everything you had on comes back.
-- While stopped nothing is auto-saved, so the stop never overwrites your config.
local STOP_KEEP={speedhack=true,autosave=true,hidename=true,anonmode=true,hidefx=true,hidetokens=true,savecpu=true,
    reconnect=true,reconnectPublic=true,resumefarm=true,statsDiscord=true,themeV=true,mmHints=true}
local stopBackup
local function setStopped(on)
    if on then
        if Core.stopped then return end
        stopBackup={farm=Core.farmOn,flags={}}
        for k,v in pairs(Cfg.flags) do
            if v==true and not STOP_KEEP[k] and k~="_farmWasOn" then stopBackup.flags[k]=true; Cfg.flags[k]=false end
        end
        Core.stopped=true
        Move.halt(true)
        Core.toggle(false); Combat.stop(); RoboBear.stop()
        Core.paused=false; Core.converting=false
        pcall(function()
            local c=plr.Character; local r=c and c:FindFirstChild("HumanoidRootPart")
            if r then for _,n in ipairs({"KSHold","KSMove"}) do local h=r:FindFirstChild(n); if h then h:Destroy() end end end
            local hum=c and c:FindFirstChildOfClass("Humanoid"); if hum and r then hum:MoveTo(r.Position) end
        end)
    else
        if not Core.stopped then return end
        Core.stopped=false
        Move.halt(false)
        if stopBackup then
            for k in pairs(stopBackup.flags) do Cfg.flags[k]=true end
            if stopBackup.farm then Core.toggle(true) end
        end
        stopBackup=nil
    end
end
do
local Prog; pcall(function() Prog=req("progression") end)
local Route; pcall(function() Route=req("route") end)
local Goals; pcall(function() Goals=req("itemgoals") end)
local function card(parent,h,props)
    local f=make("Frame",{Size=UDim2.new(1,0,0,h),BackgroundColor3=T.row,BorderSizePixel=0},parent); corner(f,14); stroke(f,T.stroke)
    for k,v in pairs(props or {}) do f[k]=v end
    return f
end
local function txt(parent,props)
    props.BackgroundTransparency=1; props.Font=props.Font or FONT
    props.TextXAlignment=props.TextXAlignment or Enum.TextXAlignment.Left
    return make("TextLabel",props,parent)
end
local function meter(parent,pos,size,c1,c2)
    local tr=make("Frame",{Position=pos,Size=size,BackgroundColor3=T.off,BorderSizePixel=0},parent); corner(tr,4)
    local fl=make("Frame",{Size=UDim2.fromScale(0,1),BackgroundColor3=Color3.new(1,1,1),BorderSizePixel=0},tr); corner(fl,4)
    make("UIGradient",{Name="VKeep",Color=ColorSequence.new(c1,c2)},fl)
    return fl
end
local function spaced(k) return (tostring(k):gsub("(%l)(%u)","%1 %2")) end
local function cap(s) s=tostring(s or ""); return s:sub(1,1):upper()..s:sub(2) end

-- HERO: the illustration with what it does right now, the field and why, Pause / Resume and Stop all
local hero=make("Frame",{Size=UDim2.new(1,0,0,198),BackgroundColor3=Vs.hex("101116"),BorderSizePixel=0},pHome)
local syncWave
corner(hero,16); make("UIStroke",{Color=Vs.hex("C2B2F1"),Transparency=0.85,Thickness=1},hero)
do
    local art=Vs.asset("panel_stars.png")
    if art then
        -- Keep the full 3:1 artwork on the right and fade it under long quest text.
        local img=make("ImageLabel",{AnchorPoint=Vector2.new(1,0),Position=UDim2.fromScale(1,0),
            Size=UDim2.fromOffset(594,198),BackgroundTransparency=1,Image=art},hero)
        corner(img,16)
        syncWave=Vs.wave(img,pHome,win,gui,Cfg)
    else
        hero.BackgroundColor3=Color3.new(1,1,1)
        make("UIGradient",{Name="VKeep",Color=ColorSequence.new(Vs.hex("191720"),Vs.hex("272230")),Rotation=0},hero)
    end
end
local eyeDot=make("Frame",{Size=UDim2.fromOffset(7,7),Position=UDim2.fromOffset(26,32),BackgroundColor3=LIVE,BorderSizePixel=0},hero); corner(eyeDot,4)
local eyebrow=txt(hero,{Size=UDim2.fromOffset(300,14),Position=UDim2.fromOffset(40,29),Text="",TextColor3=Vs.hex("84EFD2"),Font=FONTB,TextSize=11})
local heroTitle=txt(hero,{Size=UDim2.new(0.6,0,0,42),Position=UDim2.fromOffset(25,47),Text="\u{2014}",TextColor3=Color3.new(1,1,1),Font=FONTB,TextSize=32,TextTruncate=Enum.TextTruncate.AtEnd})
local heroSub=txt(hero,{Size=UDim2.new(0.56,0,0,18),Position=UDim2.fromOffset(26,92),Text="",TextColor3=Vs.hex("B8B2C6"),TextSize=14,TextTruncate=Enum.TextTruncate.AtEnd})
local farmBtn=make("TextButton",{Size=UDim2.fromOffset(126,35),Position=UDim2.fromOffset(26,134),BackgroundColor3=Vs.hex("DFD5F5"),Text="",AutoButtonColor=true,BorderSizePixel=0},hero)
corner(farmBtn,9)
local fIcoPause=drawIcon(farmBtn,"pause",14,INK,UDim2.fromOffset(16,10.5))
local fIcoPlay=drawIcon(farmBtn,"play",14,INK,UDim2.fromOffset(16,10.5))
local farmLbl=txt(farmBtn,{Size=UDim2.new(1,-40,1,0),Position=UDim2.fromOffset(38,0),Text="Pause farm",TextColor3=INK,Font=FONTB,TextSize=13})
local stopBtn=make("TextButton",{Size=UDim2.fromOffset(86,35),Position=UDim2.fromOffset(162,134),BackgroundColor3=Color3.new(1,1,1),BackgroundTransparency=0.88,
    Text="Stop all",TextColor3=Color3.new(1,1,1),Font=FONTB,TextSize=13,AutoButtonColor=true,BorderSizePixel=0},hero)
corner(stopBtn,9)
-- Pause / Resume = the same switch as Auto Farm (Quick controls and the Auto Farm page follow it)
farmBtn.MouseButton1Click:Connect(function() if Core.stopped then return end task.spawn(Core.toggle, not Core.farmOn) end)
stopBtn.MouseButton1Click:Connect(function() task.spawn(setStopped, not Core.stopped) end)
-- why this field (Core.farmField's reason), in words
local function reasonText(r, f)
    r=tostring(r or ""):match("%((.-)%)") or ""
    local out
    if r=="quest" then
        local q=Core.questStatus
        out=(q and q~="None") and ("For your quest: "..tostring(q)) or "For your quest"
        if f and f==Core.goalField and Cfg.flags.itemGoalOn then
            out="Quest + "..tostring(Cfg.flags.itemGoal).." \u{00B7} "..tostring(q)
        end
    elseif r=="item goal" or r=="route" then
        local g=Cfg.flags.itemGoal
        out=(type(g)=="string" and g~="") and ("Collecting for "..g) or "Collecting for your route"
    elseif r=="fireflies" then out="Catching fireflies and collecting Moon Charms"
    elseif r=="monsters" then out="Monsters to clear here"
    elseif r=="boosted" then out="Field boost is on"
    elseif r=="Robo round" then out="Robo Bear round"
    elseif r=="fallback" then out="Best field you can reach"
    else out=Cfg.flags.autoprog and "Best field for your hive" or "Your farming field" end
    local qf=Core.questField
    if qf and f and qf~=f and r~="quest" then out=out.." \u{00B7} quest field: "..tostring(qf) end
    return out
end
local function heroState()
    local f=Core.targetField or Cfg.field
    if Core.stopped then return "STOPPED",Vs.hex("FF9D9D"),"Everything stopped","Stop all is on \u{2014} Resume brings back what you had on" end
    if Combat.antPlaying then return "ANT CHALLENGE",Vs.C.accent,Combat.antStatus,"Score: "..tostring(Combat.antScore or "--") end
    if Combat.busy then return "FIGHTING",Vs.C.accent,tostring(Combat.fightName or "Monster"),"Your bees are on it" end
    if Core.roboRound then return "ROBO BEAR",Vs.C.accent,"Robo Bear Challenge",tostring(Core.questStatus or "") end
    if Core.converting then return "CONVERTING",HONEY,"Making honey","Back to "..tostring(f or "the field").." when the bag is empty" end
    if Core.paused then return "BUSY",HONEY,tostring(Core.pauseWhat or "Fetching"),"The farm waits for this" end
    if Core.farmOn or Core.running then
        local why=reasonText(Core.targetReason,f)
        if Move.travelGen then return "TRAVELLING",LIVE,tostring(f or "\u{2014}"),"On the way \u{00B7} "..why end
        return "FARMING",LIVE,tostring(f or "\u{2014}"),why
    end
    return "PAUSED",Vs.hex("FED793"),tostring(Cfg.field or "Farm off"),"Resume farm starts it again"
end

-- TASKS: a task manager - every part of the script, whether it is working and what it does right now
do
    local pTasks=addTab("Tasks")
    local Amulet; pcall(function() Amulet=req("amulet") end)
    local Stickers; pcall(function() Stickers=req("stickers") end)
    local function strip(x) x=tostring(x or "") return (x:gsub("^%d%d:%d%d ","")) end
    local function on(v) return v and true or false end
    local TASKS={
        {"Farm","leaf",function()
            local t,_,a,b=heroState()
            return t~="PAUSED" and t~="STOPPED", cap(tostring(t):lower())..": "..tostring(a or "")..((b and b~="") and (" \u{00B7} "..tostring(b)) or "")
        end},
        {"Combat","swords",function()
            if Combat.antPlaying then return true,"Ant Challenge: "..strip(Combat.antStatus) end
            if Combat.busy then return true,"Fighting "..tostring(Combat.fightName or "a monster") end
            return false,"Nothing to fight right now"
        end},
        {"Robo Bear","shield",function() return on(Core.roboRound), Core.roboRound and "Playing a Robo Bear round" or "Not in a round" end},
        {"Quests","quest",function() local o=on(Cfg.flags.autoquests or Cfg.flags.repeatquests) return o, o and strip(Core.questStatus or "None") or "Off" end},
        {"Beesmas","box",function()
            local f=Cfg.flags
            local o=on((Core.running or Core.farmOn) and (f.beesmasquests~=false or f.snowflakes~=false or f.beesmasToys~=false or f.beesmasBoxes~=false))
            local b=Core.beesmas or {}
            local parts={}
            if f.beesmasquests~=false and Core.beesmasQuests then parts[#parts+1]=Core.beesmasQuests end
            if b.status and b.status~="idle" then parts[#parts+1]=strip(b.status) end
            if f.snowflakes~=false then parts[#parts+1]="+"..tostring(b.snowGained or 0).." Snowflakes" end
            return o, #parts>0 and table.concat(parts," \u{00B7} ") or "Off"
        end},
        {"Route","route",function() local o=on(Cfg.flags.routeRun) return o, o and strip(Route and Route.status or "Starting") or "Off" end},
        {"Progression","chart",function() local o=on(Cfg.flags.autoprog) return o, o and strip(Prog and Prog.status or "Starting") or "Off" end},
        {"Item Goal","target",function() local o=on(Cfg.flags.itemGoalOn) return o, o and strip(Goals and Goals.status or "Starting") or "Off" end},
        {"Planters","planter",function() local o=on(Cfg.flags.autoplanters) return o, o and strip(Core.planterStatus or "Waiting for a nectar") or "Off" end},
        {"Blender","blender",function() local x=Core.blenderStatus return x~=nil and x~="idle", cap(strip(x or "idle")) end},
        {"Hive","hive",function() local x=Hive and Hive.status return x~=nil and x~="Idle", strip(x or "Idle") end},
        {"Amulets","amulet",function() local x=Amulet and Amulet.status return x~=nil and x~="None", strip(x or "None") end},
        {"Sticker Stack","sticker",function() local o=on(Cfg.flags.autoStickerStack) return o, o and strip(Stickers and Stickers.stackStatus or "Checking") or "Off" end},
        {"Tickets","box",function() return false, strip(A.ticketStatus or "Nothing bought") end},
    }
    info(pTasks,"What every part of the script is doing right now. Green = working, grey = off or idle; the time is how long ago its status last changed.")
    if Cfg.flags.miniTasks==nil then Cfg.flags.miniTasks=true end
    info(pTasks,"The small task card can be dragged anywhere; right-click it to put it back under the round button.")
    toggle(pTasks,"Show running tasks under the button when the menu is minimised",Cfg.flags.miniTasks,function(v) Cfg.flags.miniTasks=v end,function() return Cfg.flags.miniTasks end)
    -- the minimised view: a small glass card under the round button with only the tasks that are working
    local float=make("Frame",{Name="AstraTasks",Size=UDim2.fromOffset(330,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundColor3=Color3.fromRGB(18,18,21),
        BackgroundTransparency=0.22,BorderSizePixel=0,Visible=false},gui)
    corner(float,12)
    make("UIStroke",{Color=Color3.new(1,1,1),Transparency=0.88,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},float)
    make("UIPadding",{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12),PaddingTop=UDim.new(0,8),PaddingBottom=UDim.new(0,9)},float)
    make("UIListLayout",{Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder},float)
    local floatLines={}
    for i=1,#TASKS do
        local l=make("TextLabel",{Size=UDim2.new(1,0,0,17),BackgroundTransparency=1,Text="",RichText=true,TextColor3=Color3.fromRGB(226,222,240),
            Font=FONT,TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,LayoutOrder=i,Visible=false},float)
        floatLines[i]=l
    end
    local function esc(x) return (tostring(x):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")) end
    local function placeTasks()
        local vp=gui.AbsoluteSize
        local sx,sy=tonumber(Cfg.flags.tasksX),tonumber(Cfg.flags.tasksY)
        if sx and sy then   -- moved by hand: stays there (right-click puts it back under the button)
            float.Position=UDim2.fromOffset(math.clamp(sx,0,math.max(0,vp.X-330)),math.clamp(sy,0,math.max(0,vp.Y-40)))
            return
        end
        local p=mini.AbsolutePosition
        local x=math.clamp(p.X,6,math.max(6,vp.X-336))
        float.Position=UDim2.fromOffset(x,p.Y+MINI+8)
    end
    -- drag the card anywhere; the spot is saved (tasksX/tasksY). Right-click = back under the round button.
    float.Active=true
    do
        local down,moved,sp,so
        float.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
                down,moved,sp,so=true,false,i.Position,float.Position
            elseif i.UserInputType==Enum.UserInputType.MouseButton2 then
                Cfg.flags.tasksX,Cfg.flags.tasksY=nil,nil
                placeTasks()
            end
        end)
        bind(UIS.InputChanged,function(i)
            if down and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then
                local d=i.Position-sp
                if d.Magnitude>4 then moved=true end
                if moved then
                    float.Position=UDim2.fromOffset(so.X.Offset+d.X,so.Y.Offset+d.Y)
                    Cfg.flags.tasksX,Cfg.flags.tasksY=float.Position.X.Offset,float.Position.Y.Offset
                end
            end
        end)
        bind(UIS.InputEnded,function(i)
            if down and (i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch) then down=false end
        end)
    end
    local rows={}
    for i,task in ipairs(TASKS) do
        local c=card(pTasks,52,{LayoutOrder=i+100})
        drawIcon(c,task[2],17,T.accent,UDim2.fromOffset(16,17))
        local name=txt(c,{Size=UDim2.fromOffset(120,20),Position=UDim2.fromOffset(44,16),Text=task[1],TextColor3=T.text,Font=FONTB,TextSize=15})
        local st=txt(c,{Size=UDim2.new(1,-300,1,0),Position=UDim2.fromOffset(170,0),Text="\u{2014}",TextColor3=T.sub,TextSize=14,TextTruncate=Enum.TextTruncate.AtEnd})
        local pill=make("Frame",{Size=UDim2.fromOffset(74,22),AnchorPoint=Vector2.new(1,0.5),Position=UDim2.new(1,-62,0.5,0),BackgroundColor3=T.off,BorderSizePixel=0},c); corner(pill,11)
        local pt=txt(pill,{Size=UDim2.fromScale(1,1),Text="Off",TextColor3=T.sub,Font=FONTB,TextSize=12,TextXAlignment=Enum.TextXAlignment.Center})
        local ago=txt(c,{Size=UDim2.fromOffset(52,20),AnchorPoint=Vector2.new(1,0.5),Position=UDim2.new(1,-8,0.5,0),Text="",TextColor3=T.sub,TextSize=12,TextXAlignment=Enum.TextXAlignment.Right})
        rows[i]={task=task,st=st,pill=pill,pt=pt,ago=ago,name=name}
    end
    local function since(t)
        local d=math.floor(os.clock()-t)
        if d<60 then return d.."s" elseif d<3600 then return math.floor(d/60).."m" end
        return math.floor(d/3600).."h"
    end
    task.spawn(function()
        while pTasks.Parent do
            local showFloat=Cfg.flags.miniTasks and mode=="mini" and mini.Visible and gui.Enabled
            float.Visible=showFloat and true or false
            if pTasks.Visible or showFloat then
                local shown=0
                for i,r in ipairs(rows) do
                    local ok,o,text=pcall(r.task[3])
                    if not ok then o,text=false,"\u{2014}" end
                    text=tostring(text or "")
                    if text~=r.last then r.last=text; r.changed=os.clock() end
                    r.st.Text=text
                    r.st.TextColor3=o and T.text or T.sub
                    r.pill.BackgroundColor3=o and LIVE or T.off
                    r.pt.Text=o and "Working" or "Idle"
                    r.pt.TextColor3=o and INK or T.sub
                    r.ago.Text=r.changed and since(r.changed) or ""
                    local l=floatLines[i]
                    l.Visible=o and true or false
                    if o then
                        shown+=1
                        l.Text=('<font color="#84EFD2"><b>%s</b></font>  %s'):format(esc(r.task[1]),esc(text))
                    end
                end
                if showFloat then
                    if shown==0 then floatLines[1].Visible=true floatLines[1].Text='<font color="#9A96AE">Nothing is running</font>' end
                    placeTasks()
                end
            end
            task.wait(1)
        end
    end)
end

-- Visible only for a live boss or a pending route retry, so idle layouts stay compact.
local bossCard=card(pHome,146,{Visible=false})
txt(bossCard,{Position=UDim2.fromOffset(21,13),Size=UDim2.new(1,-42,0,16),Text="Boss activity",TextColor3=T.sub,TextSize=12})
local bossName=txt(bossCard,{Position=UDim2.fromOffset(21,35),Size=UDim2.new(1,-165,0,24),Text="",TextColor3=T.text,Font=FONTB,TextSize=18,TextTruncate=Enum.TextTruncate.AtEnd})
local retryRoute=make("TextButton",{Position=UDim2.new(1,-120,0,31),Size=UDim2.fromOffset(99,28),Text="Retry route",TextColor3=Vs.C.accent,TextSize=12,Font=FONTB,BackgroundColor3=T.off,BorderSizePixel=0,Visible=false},bossCard)
corner(retryRoute,8)
retryRoute.MouseButton1Click:Connect(function()
    if Move.resetRoutes then Move.resetRoutes();toast("Route retry","The next attempt can run now.","good") end
end)
local bossHp=txt(bossCard,{Position=UDim2.fromOffset(21,67),Size=UDim2.new(.65,-21,0,18),Text="",TextColor3=T.sub,TextSize=12})
local bossEta=txt(bossCard,{Position=UDim2.new(.65,0,0,67),Size=UDim2.new(.35,-21,0,18),Text="",TextColor3=Vs.C.accent,TextSize=12,TextXAlignment=Enum.TextXAlignment.Right})
local bossFill=meter(bossCard,UDim2.fromOffset(21,94),UDim2.new(1,-42,0,5),Vs.C.accent,Vs.C.lav)
local bossReason=txt(bossCard,{Position=UDim2.fromOffset(21,108),Size=UDim2.new(1,-42,0,29),Text="",TextColor3=T.sub,TextSize=12,TextWrapped=true})
local function bossTime(seconds)
    seconds=math.max(0,math.ceil(seconds))
    if seconds<60 then return seconds.."s" end
    if seconds<3600 then return ("%dm %02ds"):format(math.floor(seconds/60),seconds%60) end
    return ("%dh %02dm"):format(math.floor(seconds/3600),math.floor(seconds/60)%60)
end
local function updateBossCard()
    local data
    if Combat.bossStatus then local ok,result=pcall(Combat.bossStatus);if ok then data=result end end
    local wait=Move.routeStatus and Move.routeStatus()
    bossCard.Visible=data~=nil or wait~=nil
    if not bossCard.Visible then return end
    bossName.Text=data and data.name or "Route recovery"
    retryRoute.Visible=wait~=nil
    bossFill.Parent.Visible=data~=nil and data.ratio~=nil
    if data then
        bossHp.Text=data.hp and (short(data.hp).." / "..short(data.maxHp).." HP") or "HP unavailable"
        bossFill.Size=UDim2.fromScale(data.ratio or 0,1)
        bossEta.Text=data.eta and ("ETA "..bossTime(data.eta)) or (data.hp and "ETA: measuring" or "ETA unavailable")
        bossReason.Text=data.reason or ""
    else
        bossHp.Text=wait.failures.." unsuccessful attempts"
        bossEta.Text="Retry in "..wait.seconds.."s"
        bossReason.Text=wait.reason
    end
end

-- METRICS: honey, honey / hour (gains only, purchases don't pull it down), backpack. Sparklines from what we measured.
local metrics=card(pHome,88)
local function metric(i,w,x,icon,name,color)
    local col=make("Frame",{Size=UDim2.new(w,0,1,0),Position=UDim2.new(x,0,0,0),BackgroundTransparency=1},metrics)
    if i>1 then divider(col,UDim2.new(0,1,0,54),UDim2.fromOffset(0,17)) end
    drawIcon(col,icon,15,color or T.sub,UDim2.fromOffset(21,18))
    txt(col,{Size=UDim2.new(1,-60,0,16),Position=UDim2.fromOffset(44,17),Text=name,TextColor3=T.sub,TextSize=13})
    local val=txt(col,{Size=UDim2.new(0.62,-21,0,30),Position=UDim2.fromOffset(21,40),Text="\u{2014}",TextColor3=color or T.text,Font=FONTB,TextSize=24,TextTruncate=Enum.TextTruncate.AtEnd})
    return col,val
end
local mHoneyCol,mHoney=metric(1,0.32,0,"drop","Honey",HONEY)
local mRateCol,mRate=metric(2,0.32,0.32,"trend","Honey / hour",nil)
local mBagCol,mBag=metric(3,0.36,0.64,"backpack","Backpack",nil)
local mBagPct=txt(mBagCol,{Size=UDim2.fromOffset(60,16),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-21,0,17),Text="",TextColor3=LIVE,Font=FONTB,TextSize=12,TextXAlignment=Enum.TextXAlignment.Right})
mBag.RichText=true
-- a sparkline: fixed segments (reused), drawn in the box from the measured series
local function sparkline(parent,color)
    local box=make("Frame",{Size=UDim2.new(0.34,0,0,35),AnchorPoint=Vector2.new(1,1),Position=UDim2.new(0.92,0,1,-12),BackgroundTransparency=1,ClipsDescendants=false},parent)
    local segs={}
    for i=1,23 do
        local s=make("Frame",{AnchorPoint=Vector2.new(0.5,0.5),BackgroundColor3=color,BorderSizePixel=0,Visible=false},box)
        corner(s,1); segs[i]=s
    end
    return function(series)
        local n=#series
        local w,h=box.AbsoluteSize.X/uiScale.Scale,box.AbsoluteSize.Y/uiScale.Scale
        if n<3 or w<=0 then for _,s in ipairs(segs) do s.Visible=false end box.Visible=false return end
        box.Visible=true
        local lo,hi=math.huge,-math.huge
        for _,v in ipairs(series) do lo=math.min(lo,v); hi=math.max(hi,v) end
        if hi-lo<1e-9 then hi=lo+1 end
        local pts={}
        local m=math.min(n,24)
        for i=1,m do
            local v=series[n-m+i]
            pts[i]=Vector2.new((i-1)/(m-1)*w, h-2-(v-lo)/(hi-lo)*(h-4))
        end
        for i,s in ipairs(segs) do
            local a,b=pts[i],pts[i+1]
            if a and b then
                local d=b-a
                s.Visible=true
                s.Position=UDim2.fromOffset((a.X+b.X)/2,(a.Y+b.Y)/2)
                s.Size=UDim2.fromOffset(d.Magnitude+1.5,2)
                s.Rotation=math.deg(math.atan2(d.Y,d.X))
            else s.Visible=false end
        end
    end
end
local sparkHoney=sparkline(mHoneyCol,HONEY)
local sparkRate=sparkline(mRateCol,Vs.hex("B7A2DE"))

-- ROUTE + ITEM GOAL: two cards side by side
local pair=make("Frame",{Size=UDim2.new(1,0,0,203),BackgroundTransparency=1},pHome)
local routeCard=card(pair,203,{Size=UDim2.new(0.5,-7,1,0)})
local goalCard=card(pair,203,{Size=UDim2.new(0.5,-7,1,0),Position=UDim2.new(0.5,7,0,0)})
local function cardHead(c,icon,title,linkText,onLink)
    drawIcon(c,icon,18,T.accent,UDim2.fromOffset(20,19))
    local t=txt(c,{Size=UDim2.new(1,-160,0,20),Position=UDim2.fromOffset(46,18),Text=title,TextColor3=T.text,Font=FONTB,TextSize=16,TextTruncate=Enum.TextTruncate.AtEnd})
    local l=make("TextButton",{Size=UDim2.fromOffset(110,20),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-18,0,18),BackgroundTransparency=1,
        Text=linkText.."  \u{203A}",TextColor3=Vs.hex("B9AAE8"),Font=FONTB,TextSize=12,TextXAlignment=Enum.TextXAlignment.Right},c)
    l.MouseButton1Click:Connect(onLink)
    return t,l
end
local function badge(c,icon)
    local b=make("Frame",{Size=UDim2.fromOffset(44,44),Position=UDim2.fromOffset(20,56),BackgroundColor3=Vs.hex("30293E"),BorderSizePixel=0},c); corner(b,11)
    drawIcon(b,icon,24,Vs.hex("D0C4EE"),UDim2.fromOffset(10,10))
end
-- "Details" / "View route" jump to the matching part of Progression
local function jump(pageName, sectionText)
    showPage(pageName)
    if navTree.anchors[pageName] then return end
    local page=pages[pageName]
    for _,c in ipairs(page:GetChildren()) do
        if c:IsA("TextLabel") and c.Text:lower()==sectionText:lower() then
            task.wait()
            page.CanvasPosition=Vector2.new(0,math.max(0,(c.AbsolutePosition.Y-page.AbsolutePosition.Y)/uiScale.Scale+page.CanvasPosition.Y-10))
            break
        end
    end
end
local rTitle=cardHead(routeCard,"route","Route","View route",function() jump("Route","Route") end)
badge(routeCard,"hive")
local rStep=txt(routeCard,{Size=UDim2.new(1,-96,0,20),Position=UDim2.fromOffset(77,58),Text="\u{2014}",TextColor3=T.text,Font=FONTB,TextSize=16,TextTruncate=Enum.TextTruncate.AtEnd})
local rSub=txt(routeCard,{Size=UDim2.new(1,-96,0,16),Position=UDim2.fromOffset(77,81),Text="",TextColor3=T.sub,TextSize=12,TextTruncate=Enum.TextTruncate.AtEnd})
local rFill=meter(routeCard,UDim2.fromOffset(20,129),UDim2.new(1,-150,0,6),Vs.hex("8873BC"),Vs.hex("CDBDEB"))
local rCount=txt(routeCard,{Size=UDim2.fromOffset(110,18),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-20,0,123),Text="",TextColor3=T.text,Font=FONTB,TextSize=13,TextXAlignment=Enum.TextXAlignment.Right})
drawIcon(routeCard,"drop",14,T.sub,UDim2.fromOffset(20,163))
local rHint=txt(routeCard,{Size=UDim2.new(1,-62,0,18),Position=UDim2.fromOffset(41,161),Text="",TextColor3=Vs.hex("A09CAA"),TextSize=13,TextTruncate=Enum.TextTruncate.AtEnd})

local _,gLink=cardHead(goalCard,"target","Item goal","Details",function() jump("Item Goals","Item Goals") end)
badge(goalCard,"box")
local gName=txt(goalCard,{Size=UDim2.new(1,-96,0,20),Position=UDim2.fromOffset(77,58),Text="\u{2014}",TextColor3=T.text,Font=FONTB,TextSize=16,TextTruncate=Enum.TextTruncate.AtEnd})
local gSub=txt(goalCard,{Size=UDim2.new(1,-96,0,16),Position=UDim2.fromOffset(77,81),Text="",TextColor3=T.sub,TextSize=12,TextTruncate=Enum.TextTruncate.AtEnd})
local gRows={}
for i=1,3 do
    local y=114+(i-1)*27
    local nm=txt(goalCard,{Size=UDim2.new(0.44,-20,0,18),Position=UDim2.fromOffset(20,y),Text="",TextColor3=T.text,TextSize=13,TextTruncate=Enum.TextTruncate.AtEnd})
    local fl=meter(goalCard,UDim2.new(0.44,6,0,y+6),UDim2.new(0.33,0,0,5),Vs.hex("8873BC"),Vs.hex("CDBDEB"))
    local ct=txt(goalCard,{Size=UDim2.fromOffset(84,18),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-20,0,y),Text="",TextColor3=Vs.hex("D3C2EF"),Font=FONTB,TextSize=12,TextXAlignment=Enum.TextXAlignment.Right})
    gRows[i]={nm=nm,fl=fl,ct=ct}
end

-- QUICK CONTROLS: the very same switches as on the Auto Farm / Quests / Inventory pages
local quick=card(pHome,58)
txt(quick,{Size=UDim2.fromOffset(160,58),Position=UDim2.fromOffset(20,0),Text="Quick controls",TextColor3=T.text,Font=FONTB,TextSize=16})
local function inlineSwitch(xScale,xOff,text,get,set)
    local holder=make("TextButton",{Size=UDim2.fromOffset(170,58),AnchorPoint=Vector2.new(1,0),Position=UDim2.new(xScale,xOff,0,0),BackgroundTransparency=1,Text="",AutoButtonColor=false},quick)
    txt(holder,{Size=UDim2.new(1,-46,1,0),Text=text,TextColor3=T.text,TextSize=13,TextXAlignment=Enum.TextXAlignment.Right})
    local tr=make("Frame",{Size=UDim2.fromOffset(35,20),Position=UDim2.new(1,-35,0.5,-10),BackgroundColor3=T.off,BorderSizePixel=0},holder); corner(tr,10)
    local dot=make("Frame",{Size=UDim2.fromOffset(14,14),Position=UDim2.fromOffset(3,3),BackgroundColor3=Vs.hex("E3DDED"),BorderSizePixel=0},tr); corner(dot,7)
    local st
    local function show(v)
        st=v
        tw(tr,0.15,{BackgroundColor3=v and Vs.hex("8975C0") or T.off}); tw(dot,0.15,{Position=UDim2.fromOffset(v and 18 or 3,3),BackgroundColor3=v and Color3.new(1,1,1) or Vs.hex("E3DDED")})
    end
    show(get() and true or false)
    holder.MouseButton1Click:Connect(function() local v=not st; show(v); task.spawn(set,v) end)
    navTree.watch(holder,function() local r=get() and true or false; if r~=st then show(r) end end)
end
inlineSwitch(0.52,0,"Auto Farm",function() return Core.farmOn end,function(v) if Core.stopped and v then return end Core.toggle(v) end)
inlineSwitch(0.76,0,"Auto Quest",function() return Cfg.flags.autoquests end,function(v) Cfg.flags.autoquests=v end)
inlineSwitch(1,-20,"Auto Planters",function() return Cfg.flags.autoplanters end,function(v) Cfg.flags.autoplanters=v end)

-- the live loop: hero (1 s), numbers + sparklines (sample every 10 s), route + goal (2 s)
local samples={}            -- { t, honey } every 10 s, the last ~30 min
local rates={}              -- honey / hour, one per sample
local lastSample=0
local function goalShown()
    local g=Cfg.flags.itemGoal
    if type(g)=="string" and g~="" and g~="Pick an item" and (Cfg.flags.itemGoalOn or Cfg.flags.routeRun) then return g end
    local parked=Route and Route.parked
    if parked and parked[1] then return parked[1] end
    return nil
end
local goalCache,goalAt,goalFor=nil,0,nil
task.spawn(function()
    local tick=0
    while hero.Parent do
        tick=tick+1
        if syncWave then syncWave() end
        -- Keep the ten-second honey history intact while the dashboard is hidden.
        local visible = win.Visible and gui.Enabled and pHome.Visible
        if visible then updateBossCard() end
        if not visible and os.clock()-lastSample<10 then task.wait(1); continue end
        -- hero
        local tag,col,title,sub=heroState()
        eyebrow.Text=tag; eyebrow.TextColor3=col; eyeDot.BackgroundColor3=col
        heroTitle.Text=title; heroSub.Text=sub
        local on=Core.farmOn or Core.running
        farmLbl.Text=on and "Pause farm" or "Resume farm"
        fIcoPause.frame.Visible=on; fIcoPlay.frame.Visible=not on
        farmBtn.BackgroundTransparency=Core.stopped and 0.5 or 0
        stopBtn.Text=Core.stopped and "Resume all" or "Stop all"
        stopBtn.Size=UDim2.fromOffset(Core.stopped and 100 or 86,35)
        stopBtn.BackgroundColor3=Core.stopped and Vs.hex("D65C5C") or Color3.new(1,1,1)
        stopBtn.BackgroundTransparency=Core.stopped and 0 or 0.88
        -- numbers
        local h=tonumber(State.honey and State.honey())
        if h then mHoney.Text=short(h) else mHoney.Text="\u{2014}" end
        local cur,capv=State.pollen()
        if cur and capv and capv>0 then
            mBag.Text=short(cur)..' <font size="14" color="#A19FB6">/ '..short(capv)..'</font>'
            mBagPct.Text=math.floor(cur/capv*100+0.5).."%"
        else mBag.Text="\u{2014}"; mBagPct.Text="" end
        if h and os.clock()-lastSample>=10 then
            lastSample=os.clock()
            samples[#samples+1]={os.clock(),h}
            if #samples>180 then table.remove(samples,1) end
            -- honey / hour from the gains over the last 10 min (a purchase is not a loss of income)
            local gain,span=0,0
            for i=#samples,2,-1 do
                local a,b=samples[i-1],samples[i]
                if samples[#samples][1]-a[1]>600 then break end
                gain=gain+math.max(0,b[2]-a[2]); span=samples[#samples][1]-a[1]
            end
            if span>=60 then rates[#rates+1]=gain/span*3600; if #rates>180 then table.remove(rates,1) end end
            local hs={} for i,s in ipairs(samples) do hs[i]=s[2] end
            sparkHoney(hs); sparkRate(rates)
        end
        mRate.Text=rates[#rates] and short(rates[#rates]) or "\u{2014}"
        -- route / progression + item goal
        if visible and tick%2==0 then
            pcall(function()
                local bees,slots=0,0
                if Prog then pcall(function() bees=Prog.beeCount() end) end
                local st=Hive.stats(30)
                for _,c in pairs(st and st.Honeycomb or {}) do if type(c)=="table" then for _,cell in pairs(c) do if type(cell)=="table" then slots=slots+1 end end end end
                if Cfg.flags.routeRun and Route and Route.status then
                    rTitle.Text=tostring(Cfg.flags.routeName or "Route"):gsub("%.json$","")
                    local i,n,typ,msg=tostring(Route.status):match("step (%d+)/(%d+) ([^:]+): (.*)")
                    if i then
                        local item=msg:match("[Bb]uy%w* (.-) ?%(") or msg:match("for an? (.-) %(") or msg:match("for (.-) %(")
                        rStep.Text=(typ=="Bees" and "Grow your hive") or (typ=="Purchase" and ("Buy "..tostring(item or "the next item"))) or (typ=="Farming Field" and "Farm a new field") or (typ=="Codes" and "Redeem codes") or tostring(typ)
                        rSub.Text=("Step %s of %s"):format(i,n)
                        local b1,b2=msg:match("(%d+)/(%d+) bees")
                        if b1 then rFill.Size=UDim2.fromScale(math.clamp(tonumber(b1)/math.max(1,tonumber(b2)),0,1),1); rCount.Text=b1.." / "..b2.." bees"
                        else rFill.Size=UDim2.fromScale(math.clamp(tonumber(i)/math.max(1,tonumber(n)),0,1),1); rCount.Text=i.." / "..n.." steps" end
                        rHint.Text=cap(msg:gsub(" %- %d+/%d+ bees",""))
                    else
                        rStep.Text=cap(tostring(Route.status)); rSub.Text=""; rCount.Text=""; rHint.Text=""
                    end
                else
                    rTitle.Text=Cfg.flags.autoprog and "Auto Progression" or "Progression"
                    local stg=Prog and Prog.stage and Prog.stage(bees)
                    rStep.Text=stg and tostring(stg.name) or "No route running"
                    rSub.Text=stg and tostring(stg.goal) or "Pick a route in Progression"
                    rFill.Size=UDim2.fromScale(slots>0 and math.clamp(bees/slots,0,1) or 0,1)
                    rCount.Text=slots>0 and (bees.." / "..slots.." bees") or (bees.." bees")
                    local ps=Prog and tostring(Prog.status or ""):gsub("^%d+:%d+ ","") or ""
                    rHint.Text=(ps=="off" or ps=="") and "Auto Progression is off" or cap(ps)
                end
                -- item goal: what it takes and what you have (no sample numbers)
                local g=goalShown()
                if not g then
                    gName.Text="No item goal"; gSub.Text="Pick one in Item Goals"
                    for _,r in ipairs(gRows) do r.nm.Text=""; r.ct.Text=""; r.fl.Parent.Visible=false end
                    gLink.Text="Details  \u{203A}"
                else
                    if g~=goalFor or os.clock()-goalAt>10 then
                        goalFor,goalAt=g,os.clock()
                        local ok,rq=pcall(Goals.requirements,g,Cfg.flags.itemGoalQty or 1)
                        goalCache=ok and rq or nil
                    end
                    gName.Text=g
                    local s=tostring(Goals and Goals.status or "")
                    gSub.Text=(Cfg.flags.itemGoalOn and s~="off" and s~="") and cap(s) or "Gathering materials"
                    local rows={}
                    for _,it in ipairs(goalCache and goalCache.items or {}) do rows[#rows+1]={spaced(it.name),it.have,it.need,false} end
                    if goalCache and (goalCache.honey or 0)>0 then rows[#rows+1]={"Honey",goalCache.honeyHave or 0,goalCache.honey,true} end
                    for i,r in ipairs(gRows) do
                        local e=rows[i]
                        r.fl.Parent.Visible=e~=nil
                        if e then
                            r.nm.Text=e[1]
                            r.fl.Size=UDim2.fromScale(math.clamp((tonumber(e[2]) or 0)/math.max(1,tonumber(e[3]) or 1),0,1),1)
                            r.ct.Text=e[4] and (short(e[2]).." / "..short(e[3])) or (tostring(math.floor(e[2])).." / "..tostring(math.floor(e[3])))
                            r.ct.TextColor3=e[4] and HONEY or Vs.hex("D3C2EF")
                        else r.nm.Text=""; r.ct.Text="" end
                    end
                    gLink.Text=(#rows>3) and ("Details ("..#rows..")  \u{203A}") or "Details  \u{203A}"
                    if #rows==0 then gRows[1].nm.Text=goalCache and "Nothing else needed" or "Reading the recipe..." end
                end
            end)
        end
        task.wait(1)
    end
end)
end

-- SESSION (below the cards): session stats, rejoin, codes, Windy Favor, boss timers
section(pHome,"Session")
local Stats; pcall(function() Stats=req("sessionstats") end)
local lSession=info(pHome,"Session: 00:00:00")
local statLbl=label(pHome,"\u{2014}"); statLbl.Size=UDim2.new(1,0,0,0); statLbl.AutomaticSize=Enum.AutomaticSize.Y
task.spawn(function()
    while statLbl.Parent do
        lSession.Text="Session: "..hms(os.clock()-t0)
        if Stats and win.Visible and pHome.Visible and statLbl.Visible then pcall(function() statLbl.Text=table.concat(Stats.lines(),"\n") end) end
        task.wait(5)
    end
end)
button(pHome,"Reset Session Stats",function() if Stats then Stats.reset(); toast("Session stats reset","Counting from zero again.","good") end end)
-- (the separate SSB text stats are gone: the webhook message + StatMonitor image cover them)
Cfg.flags.statsDiscord=false
do
    section(pHome,"Overnight Report")
    ft(pHome,"Send morning report to Discord","overnightDiscord")
    local night=info(pHome,"Waiting for a sample")
    task.spawn(function()
        while night.Parent and Stats do
            night.Text=Stats.reportError or table.concat(Stats.overnight(),"\n")
            task.wait(10)
        end
    end)
end
ft(pHome,"Resume Farm After Rejoin","resumefarm",true)
button(pHome,"Redeem Codes",function() toast("Redeeming codes...","Every known code is tried once.",nil); A.redeemAll(true) end)
local bFavor
bFavor=button(pHome,"Check Windy Favor",function()
    local st=Hive.stats(0)
    if not (st and st.WindShrine) then pcall(function() st=require(game:GetService("ReplicatedStorage").ClientStatCache):Get() end) end
    local wf
    pcall(function() wf=st.WindShrine and st.WindShrine.WindyFavor end)
    if wf==nil then pcall(function() wf=st.WindyFavor or (st.Totals and st.Totals.WindyFavor) end) end
    if tonumber(wf) then toast("Windy Favor: "..spacedNum(wf),"",tonumber(wf)>0 and "good" or nil)
    else toast("Windy Favor: ?","The game didn't report it right now - try again in a moment.","warn") end
end)
section(pHome,"Boss Tracker")
-- {label, spawner key in stats.MonsterTimes, respawn cooldown in seconds}
local BOSSES={{"Commando Chick","Commando Chick",1800},{"Coconut Crab","CoconutCrab",129600},{"Tunnel Bear","TunnelBear",172800},{"Stump Snail","StumpSnail",345600},{"King Beetle","King Beetle Cave",86400},{"Mondo Chick"}}
local lBoss={}
for _,b in ipairs(BOSSES) do lBoss[b[1]]=info(pHome,b[1]..": \u{2014}") end
local function shortN(n) n=tonumber(n); if not n then return "?" end local u={"","K","M","B","T","Qa"} local i=1 while n>=1000 and i<#u do n=n/1000 i=i+1 end return (i==1 and tostring(math.floor(n)) or string.format("%.2f%s",n,u[i])) end
-- boss timer: last kill time (stats.MonsterTimes) + respawn cooldown; spawner label as fallback
local function bossTimer(b)
    if b[1]=="Mondo Chick" then
        local now=os.date("*t")
        local mons=workspace:FindFirstChild("Monsters")
        for _,mob in ipairs(mons and mons:GetChildren() or {}) do
            if mob.Name:find("Mondo Chick",1,true) then return "Spawned" end
        end
        return now.min<18 and "Spawn window" or "Next window in "..hms(3600-now.min*60-now.sec)
    end
    local st=Hive.stats(30)
    local mt=st and st.MonsterTimes
    local last=mt and tonumber(mt[b[2]])
    if last then
        local rem=last+b[3]-os.time()
        if rem<=0 then return "Ready" end
        return hms(rem)
    end
    local ms=workspace:FindFirstChild("MonsterSpawners")
    local sp=ms and ms:FindFirstChild(b[2])
    if sp then
        for _,d in ipairs(sp:GetDescendants()) do
            if d:IsA("TextLabel") and d.Name=="TimerLabel" then
                local t=d.Text:match("(%d+:%d+:%d+)") or d.Text:match("(%d+:%d+)")
                if d.Visible and t then return t end
            end
        end
        return "Ready"
    end
end

-- Diagnostics stay at the end of Tools.
do
    local page=addTab("Console")
    section(page,"Client Console")
    info(page,"Local client messages, including game messages. Keeps the latest 100 entries.")
    local book=req("logbook").new(100)
    local filter="All"
    dropdown(page,"Category",{"All","Info","Warnings","Errors"},filter,function(value) filter=value end)
    button(page,"Clear Console",book.clear)
    local output=info(page,"No messages")
    local function record(message,kind)
        local category=kind==Enum.MessageType.MessageError and "Errors"
            or kind==Enum.MessageType.MessageWarning and "Warnings" or "Info"
        book.append(category,message,os.date("%H:%M:%S"))
    end
    local connection
    local ok=pcall(function()
        local service=game:GetService("LogService")
        for _,entry in ipairs(service:GetLogHistory()) do record(entry.message,entry.messageType) end
        connection=service.MessageOut:Connect(record)
    end)
    local function disconnect() if connection then connection:Disconnect(); connection=nil end end
    gui.Destroying:Connect(disconnect)
    task.spawn(function()
        while gui.Parent and (not getgenv or getgenv().AstraSID==SID) do
            if gui.Enabled and win.Visible and page.Visible then
                local lines=book.lines(filter)
                output.Text=#lines>0 and table.concat(lines,"\n") or (ok and "No messages in this category" or "Client logs are unavailable")
            end
            task.wait(0.5)
        end
        disconnect()
    end)
end
local diag=addTab("Diagnostics")
section(diag,"Script")
info(diag,"Script version: Astra v1 ("..VERSION..")")
local lTask=info(diag,"Current Task: Stopped")
section(diag,"Stats Tracker")
local lUp=info(diag,"Uptime: 00:00:00")
local lSrv=info(diag,"Server Uptime: 00:00:00")
local lDaily=info(diag,"Daily Honey: ?")
local lHourly=info(diag,"Hourly Honey: ?")
do
    toggle(diag,"Show Live Tracker",Cfg.flags.trackerOn==true,function(on) Cfg.flags.trackerOn=on end,
        function() return Cfg.flags.trackerOn==true end)
    local tracker=make("Frame",{Name="AstraTracker",Size=UDim2.fromOffset(250,122),AnchorPoint=Vector2.new(1,0),
        Position=UDim2.new(1,-14,0,70),BackgroundColor3=T.panel,BorderSizePixel=0,Visible=false},gui)
    corner(tracker,10); stroke(tracker)
    local text=make("TextLabel",{Size=UDim2.new(1,-20,1,-16),Position=UDim2.fromOffset(10,8),
        BackgroundTransparency=1,Text="Astra",TextColor3=T.text,Font=FONT,TextSize=13,
        TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,TextWrapped=true},tracker)
    local frames,elapsed,fps=0,0,0
    local connection=game:GetService("RunService").RenderStepped:Connect(function(dt)
        if not tracker.Visible then return end
        frames+=1; elapsed+=dt
        if elapsed>=1 then fps=math.floor(frames/elapsed+0.5); frames,elapsed=0,0 end
    end)
    gui.Destroying:Connect(function() connection:Disconnect() end)
    task.spawn(function()
        while gui.Parent and (not getgenv or getgenv().AstraSID==SID) do
            tracker.Visible=Cfg.flags.trackerOn==true
            if tracker.Visible then
                local ok=pcall(function()
                    local lines=Stats and Stats.lines() or {}
                    local current,capacity=State.pollen()
                    local bag=current and capacity and capacity>0 and ("%.0f%%"):format(current/capacity*100) or "?"
                    local ping="?"
                    pcall(function() ping=tostring(math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()+0.5)) end)
                    text.Text="Astra  |  "..tostring(Core.targetField or Cfg.field).."\n"..(lines[1] or "Session: starting")
                        .."\n"..(lines[2] or "Honey / hour: ?").."\nBag: "..bag.."  |  FPS: "..fps.."  |  Ping: "..ping.." ms"
                end)
                if not ok then text.Text="Astra tracker: waiting for game data" end
            else frames,elapsed=0,0 end
            task.wait(1)
        end
        connection:Disconnect(); tracker:Destroy()
    end)
end
section(diag,"Debug")
local lDbgId
button(diag,"Copy Debug Info",function()
    local out={}
    local ok,ex=pcall(function() return identifyexecutor and identifyexecutor() or "unknown" end)
    out[#out+1]="Executor: "..tostring(ok and ex or "unknown")
    out[#out+1]="Uptime: "..hms(os.clock()-t0).." | Farming: "..tostring(Core.running).." | Field: "..tostring(Cfg.field)
    pcall(function() out[#out+1]="Config: "..HttpSvc:JSONEncode(Cfg) end)
    pcall(function()
        local hist=game:GetService("LogService"):GetLogHistory()
        out[#out+1]="--- last console messages ---"
        for i=math.max(1,#hist-30),#hist do out[#out+1]=hist[i].message end
    end)
    local txt=table.concat(out,"\n")
    local f=setclipboard or toclipboard or writeclipboard
    if f then pcall(f,txt); lDbgId.Text="ID: Copied to clipboard"; toast("Debug info copied","Paste it wherever you need it.","good")
    else lDbgId.Text="ID: Clipboard not supported"; toast("Debug info","Your executor has no clipboard support.","warn") end
end)
lDbgId=info(diag,"")
-- last error / kills
local lErr=info(diag,"Last error: none")
local lKills=info(diag,"Kills this session: none")
task.spawn(function()
    while lErr.Parent do
        local e=Core.lastError
        if Combat.lastError and (not e or Combat.lastError>e) then e=Combat.lastError end
        lErr.Text="Last error: "..(e and e:sub(1,90) or "none")
        local ks={}
        for n,c in pairs(Combat.kills or {}) do ks[#ks+1]=n.." "..c end
        lKills.Text="Kills this session: "..(#ks>0 and table.concat(ks,", ") or "none")
        task.wait(1)
    end
end)
task.spawn(function()
    local hBase,hBaseT=nil,os.clock()
    local daily,lastStats=nil,0
    while lUp.Parent do
        lUp.Text="Uptime: "..hms(os.clock()-t0)
        lSrv.Text="Server Uptime: "..hms(workspace.DistributedGameTime)
        local fld,why=Core.targetField or Cfg.field,Core.targetReason or ""
        lTask.Text="Current Task: "..(Core.running and ("Farming "..tostring(fld)..why) or "Stopped")
        local h=State.honey()
        if h then
            if not hBase then hBase,hBaseT=h,os.clock() end
            local dt=os.clock()-hBaseT
            if dt>5 then lHourly.Text="Hourly Honey: "..shortN((h-hBase)/dt*3600) end
        end
        -- daily honey from player stats if present (every 60s), else honey gained this session
        if os.clock()-lastStats>60 then
            lastStats=os.clock()
            pcall(function()
                local st=Hive.stats(60)
                if type(st)=="table" then
                    for k,v in pairs(st) do
                        local lk=tostring(k):lower()
                        if lk:find("daily") and lk:find("honey") and tonumber(v) then daily=tonumber(v) end
                    end
                end
            end)
        end
        if daily then lDaily.Text="Daily Honey: "..shortN(daily)
        elseif h and hBase then lDaily.Text="Daily Honey: "..shortN(h-hBase) end
        for _,b in ipairs(BOSSES) do
            local ok,t=pcall(bossTimer,b)
            local enabled=Cfg.flags["boss_"..(b[1]=="Coconut Crab" and "Crab" or b[1])]
            lBoss[b[1]].Text=b[1].."  /  "..((ok and t) or "Unknown").."  /  "..(enabled and "Tracking" or "Off")
            lBoss[b[1]].TextColor3=enabled and t=="Ready" and T.accent or T.sub
        end
        task.wait(1)
    end
end)

-- TELEPORTS
do
local pTp=addTab("Teleports","pin")
section(pTp,"Teleports")
-- teleport to any named object in the workspace (exact first, then case-insensitive contains)
local function tpTo(name)
    local best
    for _,d in ipairs(workspace:GetDescendants()) do
        if (d:IsA("Model") or d:IsA("BasePart")) and d.Name==name then best=d; break end
    end
    if not best then
        local ln=name:lower()
        for _,d in ipairs(workspace:GetDescendants()) do
            if (d:IsA("Model") or d:IsA("BasePart")) and d.Name:lower():find(ln,1,true) then best=d; break end
        end
    end
    if not best then return end
    local pos
    if best:IsA("Model") then local ok,cf=pcall(function() return best:GetPivot() end); pos=(ok and cf.Position) or (best.PrimaryPart and best.PrimaryPart.Position)
    else pos=best.Position end
    if pos then Move.tweenTo(pos+Vector3.new(0,3,0)) end
end
local NPCS_TP={"Black Bear","Brown Bear","Bucko Bee","Dapper Bear","Gummy Bear","Honey Bee","Mother Bear","Onett","Panda Bear","Polar Bear","Riley Bee","Science Bear","Spirit Bear","Stick Bug"}
local SHOPS_TP={"Badge Building","Blue HQ","Dapper's Shop","Mountain Top Shop","Noob Shop","Pro Shop","Red HQ","Ticket Shop"}
-- names straight from the game's own folders (1:1 with what exists), sorted; fallback lists otherwise
local function folderNames(folder,fallback)
    local f=workspace:FindFirstChild(folder); local t,seen={},{}
    if f then for _,c in ipairs(f:GetChildren()) do if not seen[c.Name] then seen[c.Name]=true t[#t+1]=c.Name end end end
    if #t==0 then return fallback end
    table.sort(t); return t
end
local function tpIn(folder,name)
    local f=workspace:FindFirstChild(folder)
    local obj=f and f:FindFirstChild(name)
    if obj then
        local pos
        if obj:IsA("Model") then local ok,cf=pcall(function() return obj:GetPivot() end); pos=ok and cf.Position
        elseif obj:IsA("BasePart") then pos=obj.Position
        else local p=obj:FindFirstChildWhichIsA("BasePart",true); pos=p and p.Position end
        if pos then Move.tweenTo(pos+Vector3.new(0,3,0)) return end
    end
    tpTo(name)
end
dropdown(pTp,"Fields",folderNames("FlowerZones",fieldNames),nil,function(v) Cfg.field=v; tpIn("FlowerZones",v) end)
dropdown(pTp,"NPCs",folderNames("NPCs",NPCS_TP),nil,function(v) tpIn("NPCs",v) end)
dropdown(pTp,"Toys",folderNames("Toys",A.TOYS),nil,function(v) tpIn("Toys",v) end)
dropdown(pTp,"Shops",folderNames("Shops",SHOPS_TP),nil,function(v) tpIn("Shops",v) end)

end
-- AUTO PROGRESSION
do
local Prog=req("progression")
local pProg=addTab("Progression","progress")
section(pProg,"Auto Progression")
ft(pProg,"Auto Progression","autoprog")
ft(pProg,"Improve hive & amulets","progHive",true)
local lAdv=info(pProg,"Hive: \u{2014}")
task.spawn(function()
    local Adv; pcall(function() Adv=req("advance") end)
    while lAdv.Parent do
        if Adv then lAdv.Text="Hive: "..tostring(Adv.summary or "\u{2014}").."  |  "..tostring(Adv.status) end
        task.wait(3)
    end
end)
local lProg=info(pProg,"Status: off")
local lGoal=info(pProg,"Goal: \u{2014}")
local lRank={info(pProg,"1. \u{2014}"),info(pProg,"2. \u{2014}"),info(pProg,"3. \u{2014}")}
local Goals=req("itemgoals")
-- Item Goals has its own page now (it was a section of Progression - "people get lost in there", user)
local pIG=addTab("Item Goals")
section(pIG,"Item Goals")
local _,goalBox=dropdown(pIG,"Item",function() local ok,l=pcall(Goals.targets) return ok and l or {} end,Cfg.flags.itemGoal or "Pick an item",function(v) Goals.restore(); Cfg.flags.itemGoalByRoute=false; Cfg.flags.itemGoal=v end)
local _,qtyBox=input(pIG,"How many",Cfg.flags.itemGoalQty or 1,function(v) Cfg.flags.itemGoalQty=math.max(1,math.floor(tonumber(v) or 1)) end)
ft(pIG,"Go For Item Goal","itemGoalOn")
ft(pIG,"Buy materials with honey (Royal Jelly, Treats)","itemGoalBuyMats",true)
fs(pIG,"Keep honey (billions) - never spend below",0,1000,0,"itemGoalKeepHoney")
button(pIG,"Check What's Missing",function()
    local goal=Cfg.flags.itemGoal
    if type(goal)~="string" or goal=="" or goal=="Pick an item" then toast("Pick an item first","Choose an item above, then check again.","warn") return end
    pcall(Goals.step,true)
    local ok,rq=pcall(Goals.requirements,goal,Cfg.flags.itemGoalQty or 1)
    local miss={}
    if ok and rq then
        for _,it in ipairs(rq.items) do
            local m=(tonumber(it.need) or 0)-(tonumber(it.have) or 0)
            if m>0 then miss[#miss+1]=("Missing %s %s"):format(spacedNum(m),(tostring(it.name):gsub("(%l)(%u)","%1 %2"))) end
        end
        if (rq.honey or 0)>(rq.honeyHave or 0) then miss[#miss+1]="Missing "..spacedNum(rq.honey-rq.honeyHave).." honey" end
    end
    if #miss>0 then toast(goal,table.concat(miss,"\n"),"warn")
    elseif ok and rq then toast(goal,"You have everything it needs.","good")
    else toast(goal,tostring(Goals.status or "Couldn't read its recipe"),"warn") end
end)
local lIG=info(pIG,"Item Goal: off")
local lIGl={}
for i=1,6 do lIGl[i]=label(pIG,"") end
task.spawn(function()
    while lIG.Parent do
        goalBox.Text=Cfg.flags.itemGoal or "Pick an item"
        if not qtyBox:IsFocused() then qtyBox.Text=tostring(Cfg.flags.itemGoalQty or 1) end
        local status="Item Goal: "..((Cfg.flags.itemGoalOn or tostring(Goals.status):find("^done") or tostring(Goals.status):find("^bought")) and tostring(Goals.status) or ("off"..(Goals.lastPlan and (" (last check: "..tostring(Goals.status)..")") or "")))
        local missing=Goals.missingMoonCharms()
        if missing>0 then
            local action=Core.targetReason==" (fireflies)" and "Catching fireflies" or "Catch Fireflies at night"
            status=status.."\n"..action.." for "..spacedNum(missing).." missing Moon Charms"
        end
        lIG.Text=status
        for i=1,6 do lIGl[i].Text=(Goals.lines and Goals.lines[i]) and ("  \u{2022} "..Goals.lines[i]) or "" end
        task.wait(2)
    end
end)
do
    section(pIG,"Goal Queue")
    local name,qty,priority=nil,1,5
    dropdown(pIG,"Next item",function() local ok,l=pcall(Goals.targets) return ok and l or {} end,"Pick an item",function(v) name=v end)
    input(pIG,"Quantity",1,function(v) qty=tonumber(v) or 1 end)
    slider(pIG,"Priority",1,9,5,function(v) priority=v end)
    local list=info(pIG,"Queue empty")
    button(pIG,"Add to queue",function()
        if not Goals.enqueue(name,qty,priority) then toast("Goal queue","Pick an item. The queue holds up to 12 goals.","warn") end
    end)
    button(pIG,"Start next queued goal",function()
        if not Goals.nextGoal() then toast("Goal queue","Pause the active goal first and make sure the queue has an item.","warn") end
    end)
    local idx=1
    input(pIG,"Queue position to remove",1,function(v) idx=math.floor(tonumber(v) or 0) end)
    button(pIG,"Remove queued goal",function()
        local q=Goals.queue()
        if q[idx] then table.remove(q,idx); if Goals.checkpoint then pcall(Goals.checkpoint) end end
    end)
    section(pIG,"Material Reserves")
    local reserves=Cfg.flags.materialReserves or {}
    Cfg.flags.materialReserves=reserves
    local selected="MoonCharm"
    local amountBox
    dropdown(pIG,"Material",function()
        local names,seen={},{}
        local function add(k)
            if not seen[k] and A.allowedMaterial(k) then table.insert(names,k); seen[k]=true end
        end
        for k in pairs(Goals.SOURCES) do add(k) end
        for k in pairs(Goals.BLENDABLE) do add(k) end
        for k in pairs((Hive.stats(5) or {}).Eggs or {}) do add(k) end
        for k in pairs(reserves) do add(k) end
        table.sort(names)
        return names
    end,selected,function(v) selected=v; amountBox.Text=tostring(reserves[v] or 0) end)
    local _,box=input(pIG,"Keep at least",reserves[selected] or 0,function(v)
        local n=tonumber(v)
        if n and n>=0 and n<=1e9 then reserves[selected]=n>=1 and math.floor(n) or nil end
        amountBox.Text=tostring(reserves[selected] or 0)
        if Goals.checkpoint then pcall(Goals.checkpoint) end
    end)
    amountBox=box
    local limits=info(pIG,"No material reserves")
    task.spawn(function()
        while list.Parent do
            local lines,items={},{}
            for i,g in ipairs(Goals.queue()) do lines[i]=("%d. %s x%d  (priority %d)"):format(i,g.name,g.qty,g.priority) end
            for k,n in pairs(reserves) do table.insert(items,k.." "..spacedNum(n)) end
            table.sort(items)
            list.Text=#lines>0 and table.concat(lines,"\n") or "Queue empty"
            limits.Text=#items>0 and table.concat(items,"  /  ") or "No material reserves"
            task.wait(1)
        end
    end)
end
local pTickets=addTab("Spend Tickets")
section(pTickets,"Spend Tickets")
ft(pTickets,"Buy items with Tickets","tkItems")
ft(pTickets,"Speed up Blender with Tickets","tkBlender")
fs(pTickets,"Keep Tickets (minimum balance)",0,5000,500,"tkKeep")
fs(pTickets,"Max Tickets per Blender speed-up",1,500,50,"tkBlendMax")
local lTk=info(pTickets,"Tickets: \u{2014}")
task.spawn(function()
    while lTk.Parent do
        pcall(function()
            local have=A.tickets()
            local cost=A.blenderSpeedCost()
            local t="Tickets: "..spacedNum(have).."  |  Available above reserve: "..spacedNum(math.max(0,have-A.ticketReserve()))
            if cost and cost>0 then t=t.."  |  Blender speed-up now: "..cost end
            local last=A.ticketStatus
            if last then t=t.."\n"..tostring(last) end
            lTk.Text=t
        end)
        task.wait(3)
    end
end)
local Route=req("route")
local pRoute=addTab("Route")
section(pRoute,"Route")
dropdown(pRoute,"Route",Route.list,Cfg.flags.routeName or "Pick a route",function(v) Cfg.flags.routeName=v end)
ft(pRoute,"Run Route","routeRun")
ft(pRoute,"Park purchases stuck on missing items (10 min)","routeSkipStuck",true)
ft(pRoute,"Collect missing materials with Item Goals","routeUseGoals",true)
local lRoute=info(pRoute,"Route: off")
-- 40 discovered gifted bee types unlock the Supreme Star Amulet - the point where guides say to commit to a colour
local lGift=info(pRoute,"Gifted bee types: \u{2014}")
task.spawn(function()
    while lGift.Parent do
        pcall(function()
            local st=Hive.stats(60)
            local n=0; for _ in pairs(st.DiscGiftTypes or {}) do n=n+1 end
            local core=getgenv and getgenv().Astra
            local col=core and core.hiveColor and core.hiveColor() or "?"
            lGift.Text=n>=40 and ("Gifted bee types: %d/40 - Supreme Star Amulet unlocked, %s hive route fits"):format(n,col)
                or ("Gifted bee types: %d/40 - stay with a mixed hive until 40 (unlocks the Supreme Star Amulet), then pick a colour"):format(n)
        end)
        task.wait(30)
    end
end)
button(pRoute,"Restart Route From Step 1",function() if Cfg.flags.routeName then Route.reset(Route.realName(Cfg.flags.routeName)) end end)
task.spawn(function() while lRoute.Parent do lRoute.Text="Route: "..(Cfg.flags.routeRun and tostring(Route.status) or "off")..((Route.parked and #Route.parked>0) and (" | parked: "..table.concat(Route.parked,", ")) or "") task.wait(2) end end)
task.spawn(function()
    while lProg.Parent do
        lProg.Text="Status: "..tostring(Prog.status)
        local ok,best,color,bees,rank=pcall(Prog.best)
        if ok and bees then
            local st=Prog.stage(bees)
            lGoal.Text="Goal: "..(st and (st.name.." \u{2014} "..st.goal) or "\u{2014}")
        end
        if ok and rank then
            for i=1,3 do
                local e=rank[i]
                lRank[i].Text=e and ("%d. %s  (value %.2f for a %s hive, %d bees)"):format(i,e[1],e[2],tostring(color),bees) or (i..". \u{2014}")
            end
        end
        task.wait(10)
    end
end)

end
-- AUTO FARM
do
local pFarm=addTab("Auto Farm","tractor")
toggle(pFarm,"Auto Farm",false,function(on) Core.toggle(on) end,function() return Core.farmOn end)
ft(pFarm,"Auto Dig","autodig",true)
dropdown(pFarm,"Farming Field",fieldNames,Cfg.field,function(v) Cfg.field=v end)
-- Retire the old click-based animation settings.
Cfg.flags.diganim=nil; Cfg.flags.digmode=nil
toggle(pFarm,"Auto Sprinkler",Cfg.useSprinkler,function(on) Cfg.useSprinkler=on end)
ft(pFarm,"Sprinkler In Field Center","sprcenter",true)
local pGather=addTab("Gathering")
section(pGather,"Gathering")
ft(pGather,"Ignore Honey Token","ignorehoney")
ft(pGather,"Farm Bubbles","farmbubbles")
ft(pGather,"Farm Fuzzy Bombs","fuzzybombs")
ft(pGather,"Farm Puppy Ball","puppyball")
ft(pGather,"Farm Under Clouds","underclouds")
ft(pGather,"Farm Under Balloons","underballoons")
ft(pGather,"Farm Showers","showers")
ft(pGather,"Farm Coconuts","coconuts")
ft(pGather,"Farm Coconut Combo","coconutcombo")
dropdown(pGather,"Showers/Coconuts Farm Method",{"Nearest","Stay in Field","Follow"},Cfg.flags.showerMethod,function(v) Cfg.flags.showerMethod=v end)
ft(pGather,"Farm Duped Tokens","duped")
ft(pGather,"Allow All Duped Tokens","allduped")
do
    local P,Tok=req("priorities"),req("tokens")
    local page=addTab("Priorities")
    section(page,"Farm Activity Order")
    ft(page,"Use Custom Farm Order","farmCustomOrder")
    info(page,"Earlier activities run first. Activities you omit keep their normal order afterwards. Enable their Gathering switches too.")
    local function editor(key,title,choices)
        local allowed={}
        for _,value in ipairs(choices) do allowed[value]=true end
        local selected=choices[1]
        dropdown(page,title,choices,selected,function(value) selected=value end)
        local caption=info(page,"")
        local function current()
            Cfg.flags[key]=P.normalize(Cfg.flags[key],allowed)
            return Cfg.flags[key]
        end
        local function refresh()
            local list=current()
            caption.Text=#list>0 and table.concat(list," > ") or "Using the normal order"
        end
        local function change(fn) fn(current()); refresh() end
        button(page,"Add Selected "..title,function() change(function(list) P.add(list,selected) end) end)
        button(page,"Move Selected Earlier",function() change(function(list) P.move(list,selected,-1) end) end)
        button(page,"Move Selected Later",function() change(function(list) P.move(list,selected,1) end) end)
        button(page,"Remove Selected "..title,function() change(function(list) P.remove(list,selected) end) end)
        navTree.watch(caption,refresh)
        refresh()
    end
    editor("farmOrder","Activity",P.activities)
    section(page,"Priority Tokens")
    ft(page,"Use Custom Token Priorities","priorityTokensEnabled")
    local names={}
    for _,name in ipairs(Tok.names) do if name~="None" then names[#names+1]=name end end
    info(page,tostring(#names).." recognized tokens. Custom priorities apply to nearby detours; field and safety limits still apply.")
    editor("priorityTokens","Token",names)
end
local pEvents=addTab("Field Events")
section(pEvents,"Field Events")
ft(pEvents,"Farm Sprouts","sprouts")
ft(pEvents,"Catch Fireflies","fireflies")
ft(pEvents,"Farm Boosted Fields","boostedfields")
ft(pEvents,"Boosted: any colour (off = only your hive colour)","boostAnyColor")
local lBoost=info(pEvents,"Boosted: none")
task.spawn(function()
    while lBoost.Parent do
        local ok,b=pcall(Core.fieldBoosts)
        local parts={}
        if ok and b then for f,n in pairs(b) do parts[#parts+1]=f.." x"..n end end
        lBoost.Text="Boosted: "..(#parts>0 and table.concat(parts,", ") or "none")
        task.wait(5)
    end
end)
ft(pGather,"Smart Precise Crosshair","smartcross")
dropdown(pGather,"Smart Crosshair Farm",{"Off","Nearest Token","Densest"},Cfg.flags.crosshairMode,function(v) Cfg.flags.crosshairMode=v end)
dropdown(pGather,"Follow Player",function() local t={"Off"} for _,pl in ipairs(game:GetService("Players"):GetPlayers()) do if pl~=plr then t[#t+1]=pl.Name end end return t end,Cfg.flags.followPlayer,function(v) Cfg.flags.followPlayer=v end)
section(pEvents,"Beesmas")
ft(pEvents,"Beesmas Quests","beesmasquests",true)
ft(pEvents,"Collect Snowflakes (only in the field you farm)","snowflakes",true)
ft(pEvents,"Use Beesmas Machines","beesmasToys",true)
ft(pEvents,"Open Gift Boxes","beesmasBoxes",true)
local lBeesmas=info(pEvents,"Beesmas: idle")
task.spawn(function()
    while lBeesmas.Parent do
        local b=Core.beesmas
        if b then lBeesmas.Text="Beesmas: "..tostring(b.status).."  |  Snowflakes this session: +"..tostring(b.snowGained or 0) end
        task.wait(3)
    end
end)
section(pEvents,"Puffshrooms")
ft(pEvents,"Farm Puffshrooms","puffshrooms")
fs(pEvents,"Minimum Level",1,16,1,"puffMin")
fs(pEvents,"Maximum Level",1,16,16,"puffMax")
dropdown(pEvents,"Level Priority",{"Highest","Lowest"},Cfg.flags.puffLevelPrio,function(v) Cfg.flags.puffLevelPrio=v end)
dropdown(pEvents,"Rarity Priority",{"Highest","Lowest"},Cfg.flags.puffRarityPrio,function(v) Cfg.flags.puffRarityPrio=v end)

section(pFarm,"Pattern")
do
    local Pat = req("patterns")
    local listedField
    local function choices()
        listedField = Core.patternField()
        return Pat.choices(listedField)
    end
    local _,box,refresh = dropdown(pFarm,"Farm Pattern",choices,Cfg.pattern,function(v)
        Cfg.pattern,Cfg.patternSize = Pat.selection(listedField,v,Cfg.patternSize)
    end)
    local sizeRow,sizeBox = dropdown(pFarm,"Pattern Size",{"XS","S","M","L","XL"},Cfg.patternSize or "M",function(v)
        Cfg.patternSize=v
    end)
    local patLbl = info(pFarm,"Farming: -")
    task.spawn(function()
        local lastField,lastPattern,lastSize
        while patLbl.Parent do
            local field = Core.patternField()
            if field~=lastField or Cfg.pattern~=lastPattern or Cfg.patternSize~=lastSize then
                local cfg = Pat.forField(field,Cfg.pattern,Cfg.patternSize)
                box.Text = cfg == Pat.presets[field] and Pat.label(field,Cfg.pattern) or Cfg.pattern
                sizeRow.Visible = Cfg.pattern == cfg.pattern
                sizeBox.Text = Cfg.patternSize or "M"
                if field~=listedField then refresh() end
                patLbl.Text = "Farming: "..Core.patternInfo()
                lastField,lastPattern,lastSize = field,Cfg.pattern,Cfg.patternSize
            end
            task.wait(0.5)
        end
    end)
end
section(pFarm,"Auto Face")
ft(pFarm,"Face Field Center","facecenter")
ft(pFarm,"Face Golden Balloons","facegolden")
ft(pFarm,"Face Bubbles","facebubbles")
ft(pFarm,"Face Flames","faceflames")

end
-- AUTO QUEST
do
local pQ=addTab("Quests","quest")
section(pQ,"Status")
local QuestMark=req("questmark")
local marker=QuestMark.new(T.accent)
local lQuest=info(pQ,"Quest: None")
local lObjective=info(pQ,"No quest objective selected")
local function pinQuest()
    local q=Core.activeQuest
    if q and q.canPin then Cfg.flags.pinnedQuestId=q.id;if Core.refreshQuestPlan then Core.refreshQuestPlan() end end
end
button(pQ,"Pin current quest for priority",pinQuest)
button(pQ,"Clear quest pin",function() Cfg.flags.pinnedQuestId=nil;if Core.refreshQuestPlan then Core.refreshQuestPlan() end end)
toggle(pQ,"Highlight active quest in the game",Cfg.flags.questHighlight~=false,function(v) Cfg.flags.questHighlight=v end)
toggle(pQ,"Show pinned quest tracker",Cfg.flags.questTracker~=false,function(v) Cfg.flags.questTracker=v end)
local tracker=make("Frame",{Name="AstraQuestTracker",Size=UDim2.fromOffset(340,148),AnchorPoint=Vector2.new(.5,0),Position=UDim2.new(.5,0,0,78),BackgroundColor3=T.panel,BorderSizePixel=0,Visible=false},gui)
corner(tracker,10);stroke(tracker)
local trackerText=make("TextLabel",{Size=UDim2.new(1,-24,1,-42),Position=UDim2.fromOffset(12,10),BackgroundTransparency=1,Text="",TextColor3=T.text,Font=FONT,TextSize=13,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top},tracker)
local trackerPin=make("TextButton",{Size=UDim2.fromOffset(110,24),Position=UDim2.new(0,12,1,-30),Text="Pin this quest",Font=FONTB,TextSize=12,BackgroundColor3=T.panel2,TextColor3=T.accent,BorderSizePixel=0},tracker)
corner(trackerPin,6);bind(trackerPin.MouseButton1Click,pinQuest)
local trackerHide=make("TextButton",{Size=UDim2.fromOffset(70,24),Position=UDim2.new(1,-82,1,-30),Text="Hide",Font=FONT,TextSize=12,BackgroundColor3=T.panel2,TextColor3=T.sub,BorderSizePixel=0},tracker)
corner(trackerHide,6);bind(trackerHide.MouseButton1Click,function() Cfg.flags.questTracker=false end)
gui.Destroying:Connect(marker.clear)
task.spawn(function()
    while gui.Parent and (not getgenv or getgenv().AstraSID==SID) do
        local q=QuestMark.summary(Core,Combat,Cfg.flags,Move)
        local prefix=q and ((q.pinned and "PINNED · " or "")..q.mode) or "No quest selected"
        lQuest.Text=q and (prefix.."\n"..tostring(q.npc or "Quest")..": "..q.title) or prefix
        local progress=q and q.have and q.need and ("\nProgress: "..short(q.have).." / "..short(q.need)) or ""
        lObjective.Text=q and (q.task.."\nField: "..tostring(q.field or "--")..progress) or "Astra will show the quest selected by its farm planner here."
        tracker.Visible=Cfg.flags.questTracker~=false and q~=nil
        if q then
            trackerText.Text=prefix.." · "..tostring(q.npc or "Quest").."\n"..q.title.."\n"..q.task:sub(1,110).."\nField: "..tostring(q.field or "--")..progress
            trackerPin.Visible=q.canPin==true
        end
        local native
        pcall(function() native=plr.PlayerGui.ScreenGui.Menus.Children.Quests end)
        marker.paint(native,Cfg.flags.questHighlight~=false and q or nil)
        task.wait(.5)
    end
    marker.clear()
end)
section(pQ,"Auto Quest")
ft(pQ,"Auto Quests","autoquests")
ft(pQ,"Auto Repeatable Quests","repeatquests")
ft(pQ,"Accept All Quests","acceptall")
for _,q in ipairs({"Black Bear","Brown Bear","Mother Bear","Panda Bear","Science Bear","Polar Bear","Spirit Bear","Bucko Bee","Riley Bee","Honey Bee","Dapper Bear","Onett With Stickers"}) do ft(pQ,q.." Quests","quest_"..q) end
section(pQ,"Auto Quest Priority")
dropdown(pQ,"NPC",{"None","Black Bear","Brown Bear","Mother Bear","Panda Bear","Science Bear","Polar Bear","Spirit Bear","Bucko Bee","Riley Bee","Honey Bee","Onett"},Cfg.flags.questNPC or "None",function(v) Cfg.flags.questNPC=(v~="None") and v or nil end)
section(pQ,"Auto Quest Tasks")
for _,t in ipairs({"Farm Blooms","Collect Pollen","Defeat Monsters","Kill Ants","Feed Bees","Use Toys","Use Items","Do Memory Match Quests","Donate To Wind Shrine","Collect Goo"}) do ft(pQ,t,"qtask_"..t) end
ft(pQ,"Buy Treats For Feed Quests","questBuyTreats",true)
if Cfg.flags.gooMethod~="Gumdrops" then Cfg.flags.gooMethod="Passive" end
dropdown(pQ,"Farm Goo Method",{"Passive","Gumdrops"},Cfg.flags.gooMethod,function(v) Cfg.flags.gooMethod=v end)
section(pQ,"Best Fields")
dropdown(pQ,"Best Blue Pollen Field",fieldNames,Cfg.flags.bestBlue,function(v) Cfg.flags.bestBlue=v end)
dropdown(pQ,"Best Red Pollen Field",fieldNames,Cfg.flags.bestRed,function(v) Cfg.flags.bestRed=v end)
dropdown(pQ,"Best White Pollen Field",fieldNames,Cfg.flags.bestWhite,function(v) Cfg.flags.bestWhite=v end)

end
-- AUTO PLANTERS
do
local pPl=addTab("Planters","planter")
section(pPl,"Auto Planters")
ft(pPl,"Auto Planters","autoplanters")
section(pPl,"Active Planters")
local lPlant={info(pPl,"1: \u{2014}"),info(pPl,"2: \u{2014}"),info(pPl,"3: \u{2014}")}
-- active planters: YOUR planters from the game's own planter list (A.myPlanters - workspace.Planters also holds
-- other players' planters, so the list showed someone's Ticket Planter), growth %, age from PlayerActiveTimes
local function fieldAt(pos)
    local z=workspace:FindFirstChild("FlowerZones"); if not (z and pos) then return "?" end
    for _,p in ipairs(z:GetChildren()) do
        if p:IsA("BasePart") and math.abs(pos.X-p.Position.X)<=p.Size.X/2 and math.abs(pos.Z-p.Position.Z)<=p.Size.Z/2 then return p.Name end
    end
    return "?"
end
task.spawn(function()
    while lPlant[1].Parent do
        local list={}
        pcall(function() list=A.myPlanters() end)
        local st=Hive.stats(60)
        local times=st and st.PlayerActiveTimes
        for i=1,3 do
            local p=list[i]
            if p then
                local placed=times and tonumber(times[tostring(p.type).." Planter"])
                local age=placed and (math.floor((os.time()-placed)/3600).."h "..(math.floor((os.time()-placed)/60)%60).."m") or "?"
                lPlant[i].Text=("%d: %s | %s | %d%% grown | placed %s ago"):format(i,tostring(p.type),fieldAt(p.pos),math.floor((p.growth or 0)*100+0.5),age)
            else
                lPlant[i].Text=i..": \u{2014}"
            end
        end
        task.wait(5)
    end
end)
section(pPl,"Nectar Settings")
local lNect=info(pPl,"Nectar: \u{2014}")
local lPlStat=info(pPl,"Planters: idle")
task.spawn(function()
    while lNect.Parent do
        local ok,lv=pcall(Core.nectarLevels)
        if ok and lv then
            lNect.Text=("Nectar: Comf %d%% | Moti %d%% | Sati %d%% | Refr %d%% | Invi %d%%"):format(lv.Comforting,lv.Motivating,lv.Satisfying,lv.Refreshing,lv.Invigorating)
        end
        lPlStat.Text="Planters: "..tostring(Core.planterStatus or (Core.nectarMode and Core.nectarMode() and "waiting for a nectar under its Min %" or "tick a nectar below to start the cycle"))
        task.wait(3)
    end
end)
-- presets: the nectars that boost that hive colour (from the nectar buffs in game), best first
local NECTAR_PRESETS={
    Red={Invigorating={1,80},Refreshing={2,80},Satisfying={3,60}},     -- x1.5 red pollen, x1.5 red pollen, x2 red bee convert
    Blue={Comforting={1,80},Motivating={2,80},Satisfying={3,70},Refreshing={4,60}},  -- blue hive guide: Comforting >= Motivating >= Satisfying > Refreshing > Invigorating
    White={Satisfying={1,80},Comforting={2,60},Motivating={3,50}},     -- x2 white pollen, x2 colorless convert, x1.5 convert
}
dropdown(pPl,"Preset",{"Custom","Red","Blue","White"},Cfg.flags.nectarPreset or "Custom",function(v)
    Cfg.flags.nectarPreset=v
    local p=NECTAR_PRESETS[v]; if not p then return end
    for _,n in ipairs({"Comforting","Motivating","Satisfying","Refreshing","Invigorating"}) do
        local e=p[n]
        Cfg.flags["nectar_"..n]=e and true or false
        if e then Cfg.flags["prio_"..n]=e[1]; Cfg.flags["min_"..n]=e[2] end
    end
end)
local NECS={{"Satisfying",3,80},{"Comforting",1,70},{"Invigorating",5,40},{"Motivating",2,80},{"Refreshing",4,80}}
for i,n in ipairs(NECS) do
    ft(pPl,"Farm "..n[1].." Nectar","nectar_"..n[1])
    fs(pPl,n[1].." Priority",1,10,n[2],"prio_"..n[1])
    fs(pPl,n[1].." Min %",0,100,n[3],"min_"..n[1])
end
section(pPl,"Harvest")
multiselect(pPl,"Allowed Planters (none = any reusable)",A.PLANTERS,"allowedPlanters")
multiselect(pPl,"Allowed Fields (none = any)",fieldNames,"allowedFields")
fs(pPl,"Harvest Every (hours)",0,24,4,"harvestEvery")
fs(pPl,"Harvest At (%)",0,100,95,"harvestAt")
ft(pPl,"Use Glitter After Planting","glitter")

end
-- AUTO BLENDER
do
local pBl=addTab("Blender","blender")
section(pBl,"Blender Queue")
multiselect(pBl,"Queue (blended in turn)",A.RECIPES,"blendQueueSet")
local lBl=info(pBl,"Blender: \u{2014}")
task.spawn(function() while lBl.Parent do lBl.Text="Blender: "..tostring(Core.blenderStatus or "idle") task.wait(3) end end)
section(pBl,"Blend Material")
local blendMat=Cfg.flags.blendMat or "RedExtract"
button(pBl,"Blend",function() A.blend(blendMat, Cfg.flags.blendQty or 1) end)
dropdown(pBl,"Material",A.RECIPES,blendMat,function(v) blendMat=v; Cfg.flags.blendMat=v end)
fi(pBl,"Material Quantity","1","blendQty")
section(pBl,"Auto Blender Settings")
ft(pBl,"Auto Blender","autoblender")
dropdown(pBl,"Quantity Method",{"Fixed","Fill Bag","Max"},Cfg.flags.blendQtyMethod,function(v) Cfg.flags.blendQtyMethod=v end)

end
-- STICKERS
do
local pSt=addTab("Stickers","sticker")
section(pSt,"Sticker Stack")
ft(pSt,"Auto Sticker Stack","autoStickerStack",false)
local stackStatus=info(pSt,"Donates one common sticker only with 2+ free copies. Never spends Tickets.")
local discardInfo=info(pSt,"Auto-confirm removes all free copies of common stacked types, including the last copy.")
button(pSt,"Discard Duplicate Stickers (Permanent)",function()
    local stickers=req("stickers")
    if stickers.discarding then return end
    discardInfo.Text="Checking the Stack and removing extra copies..."
    discardInfo.Text=stickers.discardDuplicates()
end)
local lStack=info(pSt,"Stack: \u{2014}")
task.spawn(function()
    while lStack.Parent do
        pcall(function()
            local SS=require(game:GetService("ReplicatedStorage").StickerStack)
            local st=Hive.stats(10)
            local d=SS.GetStackData(st)
            local stickers=req("stickers")
            stackStatus.Text=Cfg.flags.autoStickerStack and (stickers.stackStatus or "Checking Sticker Stack...")
                or "Donates one common sticker only with 2+ free copies. Never spends Tickets."
            if not stickers.discarding and discardInfo.Text:find("^Auto%-confirm") then
                discardInfo.Text=("Auto-confirm: %d free copies of common stacked types, including the last copy."):format(stickers.duplicateCount(st))
            end
            local dur=math.min(SS.BOOST_DUR_MAX,SS.BOOST_DUR_BASE+SS.BOOST_DUR_PER_STICKER*#d.IDs)
            local left=(tonumber(d.LastActivateTime) or 0)+dur-os.time()
            lStack.Text=("Stack: %d stickers, boost %d min | %s"):format(#d.IDs,math.floor(dur/60),
                SS.IsOffCooldown(st) and "ready to activate" or ("active, %d min left"):format(math.max(0,math.ceil(left/60))))
        end)
        task.wait(10)
    end
end)
section(pSt,"Auto Sticker Printer")
ft(pSt,"Auto Print","autoprint")
dropdown(pSt,"Egg",{"Basic Egg","Silver Egg","Gold Egg","Diamond Egg","Mythic Egg","Star Egg"},Cfg.flags.printEgg or "Basic Egg",function(v) Cfg.flags.printEgg=v end)
section(pSt,"Hidden Stickers")
ft(pSt,"Collect Hidden Stickers","hiddenstickers")
button(pSt,"Collect Hidden Stickers Now",function()
    local St=getgenv().Astra and getgenv().Astra.Stickers
    if St then task.spawn(St.collectAll) end
end)

end
-- COMBAT
do
local pCombat=addTab("Combat","swords")
do
    local pAnt=addTab("Ant Challenge")
    section(pAnt,"Ant Challenge")
    ft(pAnt,"Auto Ant Challenge","antchallenge")
    dropdown(pAnt,"Run When",{"Quest Only","Whenever Available"},Cfg.flags.antMode or "Whenever Available",function(v) Cfg.flags.antMode=v end)
    fs(pAnt,"Keep Ant Passes",0,10,0,"antKeep")
    ft(pAnt,"Claim Free Ant Pass","buyantpass")
    ft(pAnt,"Switch to Spark Staff","sparkstaff")
    if Cfg.flags.antAmulet==nil then Cfg.flags.antAmulet=Cfg.flags.progHive~=false and (Cfg.flags.autoprog or Cfg.flags.routeRun) or false end
    ft(pAnt,"Auto Equip Better Ant Amulet","antAmulet")
    local label=info(pAnt,"Ant Challenge: Idle")
    task.spawn(function()
        while label.Parent do
            local h=Combat.antHistory
            label.Text=("%s | Score: %s | Best: %s | Rounds: %d"):format(
                Combat.antStatus,tostring(Combat.antScore or "--"),tostring(h.best or "--"),h.total)
            task.wait(1)
        end
    end)
end
section(pCombat,"Auto Bosses")
for _,b in ipairs({"Crab","Commando Chick","King Beetle","Tunnel Bear","Mondo Chick","Stump Snail"}) do ft(pCombat,"Auto kill "..b,"boss_"..b) end
ft(pCombat,"Convert Honey (When killing Snail)","convertsnail")
Cfg.flags.crabStyle="Above"   -- the only crab style now (Circle + Dodge removed, asked for)
fs(pCombat,"Crab Platform Height (studs over the crab)",3,25,10,"crabPadHeight")
ft(pCombat,"Collect tokens on the crab platform","crabTokens",true)
ft(pCombat,"Use Stingers on Bosses","stingerboss")
-- bosses only (Werewolf is an ordinary mob - it was in this list by mistake)
if Cfg.flags.stingerBoss=="Werewolf" then Cfg.flags.stingerBoss="Tunnel Bear" end
dropdown(pCombat,"Stinger Bosses",{"Tunnel Bear","King Beetle","Stump Snail","Commando Chick","Coconut Crab","Mondo Chick"},Cfg.flags.stingerBoss,function(v) Cfg.flags.stingerBoss=v end)
pCombat=addTab("Monsters")
section(pCombat,"Auto Monsters")
for _,m in ipairs({"Ladybug","Rhino Beetle","Spider","Mantis","Scorpion","Werewolf"}) do ft(pCombat,"Auto kill "..m,"mob_"..m) end
ft(pCombat,"Only Kill When All Available","killallavail")
section(pCombat,"Auto Vicious")
ft(pCombat,"Auto Vicious","vicious")
fs(pCombat,"Minimum Level",1,12,1,"viciousMin")
fs(pCombat,"Maximum Level",1,12,12,"viciousMax")
section(pCombat,"Auto Windy")
ft(pCombat,"Auto Wild Windy","windy")
fs(pCombat,"Minimum Level",1,31,1,"windyMin")
fs(pCombat,"Maximum Level",1,31,31,"windyMax")
ft(pCombat,"Use Stingers","windystinger")
section(pCombat,"Auto Stick Bug")
ft(pCombat,"Auto Stick Bug","stickbug")
fs(pCombat,"Minimum Level",1,26,1,"stickMin")
fs(pCombat,"Maximum Level",1,26,26,"stickMax")
pCombat=addTab("Robo Bear")
section(pCombat,"Robo Bear Challenge")
ft(pCombat,"Auto Robo Bear Challenge","robobear")
fs(pCombat,"Max New Challenges (0 = no limit)",0,10,0,"roboMax")
task.spawn(function() -- keeps the challenge going while the toggle is on (uses Robo Passes)
    local sid=getgenv and getgenv().AstraSID
    while (not getgenv or getgenv().AstraSID==sid) do
        if Cfg.flags.robobear and not RoboBear.running then RoboBear.start() end
        if not Cfg.flags.robobear and RoboBear.running then RoboBear.stop() end
        task.wait(5)
    end
end)
button(pCombat,"Start Robo Bear (auto)",function() RoboBear.start() end)
button(pCombat,"Stop Robo Bear",function() RoboBear.stop() end)

end
-- ITEMS
do
local pItems=addTab("Items","toolbox")
section(pItems,"Use When Converting Bag")
ft(pItems,"Auto Use Micro-Converter","item_Micro-Converter")
ft(pItems,"Auto Use Whirligig","item_Whirligig")
section(pItems,"Auto Use")
for _,it in ipairs({"Gumdrops","Gumdrops When Unlimited","Magic Bean","Festive Bean","Jelly Beans","Oil","Tropical Drink","Blue Extract","Red Extract","Stinger","Enzymes","Glue","Purple Potion","Super Smoothie","Instant Converter","Marshmallow Bee"}) do ft(pItems,"Auto "..it,"item_"..it) end

end
-- HIVE
do
local pHive=addTab("Hive","hive")
section(pHive,"Hive Combos")
local Combo=req("hivecombo")
local comboNames,comboIds={},{}
local comboDefault="Select a combo"
local function comboOptions()
    comboNames,comboIds={},{}
    for _,entry in ipairs(Combo.catalog()) do
        comboNames[#comboNames+1]=entry.name;comboIds[entry.name]=entry.id
        if Cfg.flags.comboTarget==entry.id then comboDefault=entry.name end
    end
    return comboNames
end
comboOptions()
info(pHive,"Arrange existing matching bees with owned Slot-Swappers. Preview first; no bees are rerolled or purchased.")
dropdown(pHive,"Combo",comboOptions,comboDefault,function(value) Cfg.flags.comboTarget=comboIds[value];Combo.plan=nil end)
toggle(pHive,"Protect existing active combos",Cfg.flags.comboProtectActive~=false,function(v) Cfg.flags.comboProtectActive=v;Combo.plan=nil end)
fs(pHive,"Maximum Slot-Swappers per run",0,50,5,"comboMaxSwaps")
button(pHive,"Preview combo arrangement",function() Combo.preview(Cfg.flags.comboTarget) end)
local comboStatus=info(pHive,Combo.status)
button(pHive,"Arrange preview with Slot-Swappers",Combo.start)
button(pHive,"Stop combo arrangement",Combo.stop)
button(pHive,"Lock selected bee slot",function()
    local x,y=Hive.selected();Cfg.flags.comboLockedSlots=Cfg.flags.comboLockedSlots or {};Cfg.flags.comboLockedSlots[x..":"..y]=true;Combo.plan=nil
end)
button(pHive,"Unlock selected bee slot",function()
    local x,y=Hive.selected();if Cfg.flags.comboLockedSlots then Cfg.flags.comboLockedSlots[x..":"..y]=nil end;Combo.plan=nil
end)
local comboLocks=info(pHive,"Locked slots: none")
task.spawn(function()
    while comboStatus.Parent do
        comboStatus.Text=Combo.status
        local keys={};for key,value in pairs(Cfg.flags.comboLockedSlots or {}) do if value then keys[#keys+1]=key end end
        table.sort(keys);comboLocks.Text="Locked slots: "..(#keys>0 and table.concat(keys,", ") or "none")
        task.wait(.5)
    end
end)
section(pHive,"Bee Selector")
local lSelBee=info(pHive,"Selected Bee: \u{2014}")
fi(pHive,"Left \u{2192} Right","1","beeCol")
fi(pHive,"Down \u{2192} Up","1","beeRow")
section(pHive,"Auto Royal Jelly")
dropdown(pHive,"Selected Bees",{"Any","Basic","Brave","Bomber","Rad","Hasty","Bumble","Cool","Rage","Fire","Frosty","Honey","Bubble","Fuzzy","Shy","Diamond","Baby","Lion","Music","Demon","Precise","Ninja","Vicious","Crimson","Cobalt","Windy","Riley","Bucko","Gummy","Photon","Puppy","Festive","Tabby","Marshmallow","Digital","Stripe","Bear"},Cfg.flags.rjBee,function(v) Cfg.flags.rjBee=v end)
dropdown(pHive,"Selected Rarities",{"Common","Rare","Epic","Legendary","Mythic","Event","Gifted"},Cfg.flags.rjRarity,function(v) Cfg.flags.rjRarity=v end)
ft(pHive,"Stop on any gifted","rjstopgifted")
button(pHive,"Start Auto Royal Jelly",function() flag("rj",true) end)
button(pHive,"Stop Auto Royal Jelly",function() flag("rj",false) end)
section(pHive,"Auto Gifted Basic Bee")
fi(pHive,"Basic Eggs to buy","1","basicEggs")
button(pHive,"Buy Basic Eggs",function() pcall(A.buy,"Basic Egg",tonumber(Cfg.flags.basicEggs) or 1,"Eggs") end)
button(pHive,"Start Auto Gifted Basic Bee",function() flag("giftedbasic",true) end)
button(pHive,"Stop Auto Gifted Basic Bee",function() flag("giftedbasic",false) end)
section(pHive,"Auto Mutations")
dropdown(pHive,"Selected Mutations",{"Any","Movespeed","Convert Rate","Gather","Attack","Ability Rate","Critical Chance","Instant Conversion","Energy"},Cfg.flags.mutType or "Any",function(v) Cfg.flags.mutType=v end)
fi(pHive,"Bitterberry Feed Amount","1","bitterFeed")
button(pHive,"Start Auto Mutations",function() flag("mutations",true) end)
button(pHive,"Stop Auto Mutations",function() flag("mutations",false) end)
section(pHive,"Auto Feed")
local lLikes=info(pHive,"Selected Bee Likes: "..tostring(Cfg.flags.treatType or "Treat"))
local lHave=info(pHive,"You have: \u{2014}")
dropdown(pHive,"Treat",A.TREATS,Cfg.flags.treatType or "Treat",function(v) Cfg.flags.treatType=v; lLikes.Text="Selected Bee Likes: "..v end)
fs(pHive,"Fruits To Feed",0,5000,500,"fruitsFeed")
fs(pHive,"Fruits Limit",0,10000,6968,"fruitsLimit")
button(pHive,"Start Auto Feed",function() flag("feed",true) end)
button(pHive,"Stop Auto Feed",function() flag("feed",false) end)
local lHiveStatus=info(pHive,"Status: Idle")
task.spawn(function()
    while lSelBee.Parent do
        pcall(function() lSelBee.Text=Hive.selectedText() end)
        local item=Cfg.flags.treatType or "Treat"
        local n=Hive.count(item)
        lHave.Text="You have: "..(n and (tostring(n).." "..item) or "\u{2014}")
        lHiveStatus.Text="Status: "..tostring(Hive.status)
        task.wait(2)
    end
end)

end
-- AMULETS
do
local pAm=addTab("Amulets","amulet")
section(pAm,"Star Amulet Generator")
local ddAm=dropdown(pAm,"Amulet",{"Bronze Star Amulet","Silver Star Amulet","Gold Star Amulet","Diamond Star Amulet","Supreme Star Amulet"},Cfg.flags.amulet or "Bronze Star Amulet",function(v) Cfg.flags.amulet=v end)
local ddPass=dropdown(pAm,"Passives for selected Amulet",{"Any","Any passive","Star Shower","Pop Star","Gummy Star","Guiding Star","Scorching Star","Star Saw"},Cfg.flags.amuletPassive or "Any",function(v) Cfg.flags.amuletPassive=v end)
local ddBuff=dropdown(pAm,"Buffs (all required)",{"Any","Capacity","Pollen","Blue Pollen","Red Pollen","White Pollen","Convert Rate","Instant Conversion","Critical Chance","Bee Ability Rate","Bee Gather Pollen"},Cfg.flags.amuletBuffs or "Any",function(v) Cfg.flags.amuletBuffs=v end)
local ddBuff2=dropdown(pAm,"Second Buff (also required)",{"Any","Capacity","Pollen","Blue Pollen","Red Pollen","White Pollen","Convert Rate","Instant Conversion","Critical Chance","Bee Ability Rate","Bee Gather Pollen"},Cfg.flags.amuletBuffs2 or "Any",function(v) Cfg.flags.amuletBuffs2=v end)
section(pAm,"Good stats for your hive (X/5)")
local ddHive=dropdown(pAm,"Roll for hive",{"Off","Blue","Red","White"},Cfg.flags.amuletHive or "Off",function(v) Cfg.flags.amuletHive=v end)
fs(pAm,"Good stats needed (out of 5)",0,5,0,"amuletGoodMin")
slider(pAm,"Min Buff Value (%, Convert x1.15 = 15)",0,70,Cfg.flags.amuletBuffMin or 0,function(v) Cfg.flags.amuletBuffMin=v end)
slider(pAm,"Max Rolls per Start (0 = no limit)",0,1000,Cfg.flags.amuletMaxRolls or 100,function(v) Cfg.flags.amuletMaxRolls=v end)
ft(pAm,"Require two passives","amuletTwoPassives")
ft(pAm,"Must beat current amulet (chosen buffs higher, keep passives)","amuletBeatCurrent")
Cfg.flags.amulet500b=false
ft(pAm,"Auto Claim Matching Amulet","amuletAutoClaim")
-- one click: the Supreme Star Amulet your hive colour wants (guides: Blue = Pop Star, Red = Scorching Star,
-- White = Gummy Star) with that colour's pollen buff, never worse than the amulet you have. Rolling starts
-- only when you press Start (an SSA roll costs 10B honey).
local lAmPreset
button(pAm,"Set up for my hive colour (SSA)",function()
    local core=getgenv and getgenv().Astra
    local col=core and core.hiveColor and core.hiveColor() or "blue"
    local pass=({blue="Pop Star",red="Scorching Star",white="Gummy Star"})[col] or "Pop Star"
    local buff=({blue="Blue Pollen",red="Red Pollen",white="White Pollen"})[col] or "Blue Pollen"
    Cfg.flags.amulet="Supreme Star Amulet"; Cfg.flags.amuletPassive=pass
    Cfg.flags.amuletBuffs=buff; Cfg.flags.amuletBuffs2="Any"; Cfg.flags.amuletBeatCurrent=true
    local function setBox(row,v) pcall(function() for _,c in ipairs(row:GetChildren()) do if c:IsA("TextButton") and c.Size.X.Offset==150 then c.Text=v end end end) end
    local H=({blue="Blue",red="Red",white="White"})[col] or "Blue"
    Cfg.flags.amuletHive=H
    if (tonumber(Cfg.flags.amuletGoodMin) or 0)<3 then Cfg.flags.amuletGoodMin=3 end
    setBox(ddAm,"Supreme Star Amulet"); setBox(ddPass,pass); setBox(ddBuff,buff); setBox(ddBuff2,"Any"); setBox(ddHive,H)
    if lAmPreset then lAmPreset.Text=("Preset: %s hive -> Supreme Star Amulet, %s, %s, at least %d/5 good stats, 10B per roll"):format(col,pass,buff,tonumber(Cfg.flags.amuletGoodMin) or 3) end
end)
lAmPreset=info(pAm,"Preset: \u{2014}")
local lAmStatus=info(pAm,"Status: None")
local Amulet=req("amulet")
task.spawn(function() while lAmStatus.Parent do lAmStatus.Text="Status: "..tostring(Amulet.status) task.wait(1) end end)
button(pAm,"Start Auto Star Amulet",function() flag("amuletRun",true) end)
button(pAm,"Stop Auto Star Amulet",function() flag("amuletRun",false) end)

end
-- MISCELLANEOUS
do
local pMisc=addTab("Settings","misc")
section(pMisc,"Performance")
ft(pMisc,"Performance Mode (Save CPU)","savecpu")
ft(pMisc,"Hide Tokens","hidetokens")
ft(pMisc,"Hide Frogs","hidefrogs")
ft(pMisc,"Hide Decoration","hidedeco")
ft(pMisc,"Hide FX","hidefx")
pMisc=addTab("Field Events")
section(pMisc,"TP to Rare")
ft(pMisc,"TP To Rares \u{26A0}\u{FE0F}","tprares")
dropdown(pMisc,"Rares",{"Any","Star Jelly","Diamond Egg","Gold Egg","Royal Jelly","Glitter","Glue","Loaded Dice","Smooth Dice","Ticket","Enzymes","Broken Drive","Cloud Vial","Micro-Converter","Soft Wax","Whirligig","Honeysuckle","Ant Pass","Robo Pass"},Cfg.flags.shopRares or "Any",function(v) Cfg.flags.shopRares=v end)
pMisc=addTab("Shop & Shrine")
section(pMisc,"Auto Donate Windshrine")
ft(pMisc,"Auto Donate Windshrine","donatewind")
dropdown(pMisc,"Item to Donate",{"Treat","Blueberry","Strawberry","Pineapple","Sunflower Seed","Royal Jelly","Gumdrops"},Cfg.flags.donateItem,function(v) Cfg.flags.donateItem=v end)
fs(pMisc,"Quantity to Donate",0,100,5,"donateQty")
pMisc=addTab("Server Hop")
section(pMisc,"Reconnect")
ft(pMisc,"Auto Reconnect","reconnect")
ft(pMisc,"Reconnect: Allow Public Server","reconnectPublic")
pMisc=addTab("Dispensers")
section(pMisc,"Dispensers")
multiselect(pMisc,"Dispensers",A.DISPENSERS,"dispensers")
ft(pMisc,"Auto Use Selected Dispensers","autoDispensers")
ft(pMisc,"Auto Claim Badges","autobadges",true)
local dispLbl=label(pMisc,"Timers: …"); dispLbl.Size=UDim2.new(1,0,0,0); dispLbl.AutomaticSize=Enum.AutomaticSize.Y
task.spawn(function()
    while dispLbl.Parent do
        if Core.toyReadyIn and dispLbl.Visible then
            local pick, out = Cfg.flags.dispensers or {}, {}
            for _,d in ipairs(A.DISPENSERS) do if pick[d] then
                local ok,left = pcall(Core.toyReadyIn,d)
                out[#out+1] = (d=="Field Booster" and "Mountain Booster" or d:gsub(" Dispenser",""):gsub(" Field Booster"," Booster"))..": "..((ok and left and left>0) and hms(left) or "ready")
            end end
            dispLbl.Text = #out>0 and table.concat(out,"  ·  ") or "Timers: pick dispensers above"
        end
        task.wait(5)
    end
end)
button(pMisc,"Use Selected Dispensers Now",function()
    for _,d in ipairs(A.DISPENSERS) do if Cfg.flags.dispensers[d] then pcall(A.useToy,d); task.wait(1) end end
end)
pMisc=addTab("Tools")
section(pMisc,"Quick Actions")
local OTHER={
    ["Redeem All Codes"]=function() A.redeemAll(true) end,
    ["Collect All Planters"]=function() for i=1,8 do A.collectPlanter(i); task.wait(0.2) end end,
    ["Use All Dispensers"]=function() for _,d in ipairs(A.DISPENSERS) do A.useToy(d); task.wait(1) end end,
    ["Claim Free Royal Jelly"]=function() A.royalJellyDispenser() end,
    ["Claim Free Ant Pass"]=function() A.antPassDispenser() end,
    ["Place Sprinkler"]=function() A.placeSprinkler() end,
    ["Use Field Dice"]=function() A.fieldDice() end,
}
local OTHER_LIST={"Redeem All Codes","Collect All Planters","Use All Dispensers","Claim Free Royal Jelly","Claim Free Ant Pass","Place Sprinkler","Use Field Dice"}
multiselect(pMisc,"Other Automations",OTHER_LIST,"otherAuto")
local function runOther()
    for _,n in ipairs(OTHER_LIST) do if Cfg.flags.otherAuto[n] and OTHER[n] then pcall(OTHER[n]); task.wait(1) end end
end
button(pMisc,"Run Selected Now",function() runOther() end)
ft(pMisc,"Repeat Selected Every 10 Min","otherAutoRepeat")
task.spawn(function()
    local sid=getgenv and getgenv().AstraSID
    local last=-1e9
    while (not getgenv or getgenv().AstraSID==sid) do
        if Cfg.flags.otherAutoRepeat and os.clock()-last>=600 then last=os.clock(); runOther() end
        task.wait(5)
    end
end)
section(pMisc,"Auto Memory Match")
ft(pMisc,"Remember Revealed Cards","mmHints",true)
dropdown(pMisc,"Auto Memory Match",{"Off","Memory Match","Mega Memory Match","Night Memory Match","Extreme Memory Match","All"},Cfg.flags.mmType or "Off",function(v) Cfg.flags.mmType=v; Cfg.flags.memorymatch=(v~="Off") end)
pMisc=addTab("Shop & Shrine")
section(pMisc,"Shop")
ft(pMisc,"Buy Dapper Beequips","buydapper")
dropdown(pMisc,"Beequips",{"Dapper Bundle 1","Dapper Bundle 2","Dapper Bundle 3"},Cfg.flags.dapperBundle or "Dapper Bundle 1",function(v) Cfg.flags.dapperBundle=v end)
pMisc=addTab("Items")
section(pMisc,"Auto Field Dice")
ft(pMisc,"Auto Use Dice","fielddice")
dropdown(pMisc,"Dice",{"Field Dice","Smooth Dice","Loaded Dice","Precise Dice"},Cfg.flags.diceType or "Field Dice",function(v) Cfg.flags.diceType=v end)

end
-- SETTINGS
do
local pSet=addTab("Hive","gear")
section(pSet,"Hive")
dropdown(pSet,"Hive Colour",{"Auto","Blue","Red","White"},Cfg.flags.hiveColorSet or "Auto",function(v) Cfg.flags.hiveColorSet=v end)
local lHive=info(pSet,"Hive colour: \u{2014}")
task.spawn(function() while lHive.Parent do local ok,c=pcall(Core.hiveColor); lHive.Text="Hive colour: "..tostring(ok and c or "?") task.wait(10) end end)
pSet=addTab("Conversion")
section(pSet,"Conversion & Equipment")
toggle(pSet,"Convert Honey",Cfg.autoConvert,function(on) Cfg.autoConvert=on end)
slider(pSet,"Convert Honey At",50,100,math.floor(Cfg.convertAt*100),function(v) Cfg.convertAt=v/100 end)
ft(pSet,"Convert Hive Balloon","convballoon")
ft(pSet,"Use Honey Wreath When Converting","honeywreath")
do
    local title="Convert Balloon Every (minutes)"
    local row=fs(pSet,title,1,120,30,"balloonAt")
    local caption=row:FindFirstChildOfClass("TextLabel")
    local balloon=req("balloon")
    navTree.watch(caption,function()
        local left=Cfg.flags.convballoon and balloon.remaining()
        caption.Text=left and ("%s     •     Blessing %d:%02d"):format(title,math.floor(left/60),left%60) or title
    end)
end
fs(pSet,"Farm In Field When Full (seconds)",0,60,15,"farmWhenFull")
dropdown(pSet,"Default Mask",{"None","Diamond Mask","Gummy Mask","Demon Mask","Bubble Mask","Fire Mask","Honey Mask","Marshmallow Mask","Cool Mask","Rad Mask"},Cfg.flags.defaultMask,function(v) Cfg.flags.defaultMask=v end)
dropdown(pSet,"Default Tool",{"Scooper","Rake","Scythe","Spinner","Petal Wand","Dark Scythe","Tide Popper","Gummybearjitsu","Porcelain Petal Wand","Bubble Wand","Golden Rake"},Cfg.flags.defaultTool,function(v) Cfg.flags.defaultTool=v end)
ft(pSet,"Auto Honey Mask","honeymask")
pSet=addTab("Movement")
section(pSet,"Local Player Settings")
Cfg.flags.walkspeed=Cfg.flags.walkspeed or 16
Cfg.flags.tweenspeed=Cfg.flags.tweenspeed or 7
local WalkSpeed=req("walkspeed")
-- sliders only STORE the values; they take effect only while Speed Hack is on
slider(pSet,"Walkspeed",16,70,Cfg.flags.walkspeed,function(v) Cfg.flags.walkspeed=v end)
slider(pSet,"Tween Speed",1,10,Cfg.flags.tweenspeed,function(v) Cfg.flags.tweenspeed=v end)
toggle(pSet,"Speed Hack",false,function(on) Cfg.flags.speedhack=on end)
-- Temporary pickup / combat limits share this speed owner, including native haste updates.
task.spawn(function()
    while (not getgenv or getgenv().AstraSID == SID) do
        local h=plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
        WalkSpeed.sync(h)
        if Cfg.flags.speedhack then
            Move.speed = (Cfg.flags.tweenspeed or 7) * 10
        else
            Move.speed = 70
        end
        Cfg.moveSpeed = Move.speed
        Move.tweenAtPlayerSpeed = Cfg.flags.tweenAtPlayerSpeed == true
        task.wait(1)
    end
    WalkSpeed.stop()
end)
section(pSet,"Travel")
dropdown(pSet,"Movement Method",{"Tween","Walk"},Move.method,function(v) Cfg.flags.moveMethod=v; Move.method=v end)
toggle(pSet,"Tween At Player Speed",Cfg.flags.tweenAtPlayerSpeed==true,function(on)
    Cfg.flags.tweenAtPlayerSpeed=on; Move.tweenAtPlayerSpeed=on
end,function() return Cfg.flags.tweenAtPlayerSpeed==true end)
ft(pSet,"Walk: Use Red Cannon (to Mountain Top)","walkCannon",true)
ft(pSet,"Walk: Glide down to lower places (e.g. back to hive)","walkGlide",true)
pSet=addTab("Settings")
section(pSet,"Anonymous Mode")
ft(pSet,"Anonymous Mode","anonmode")
ft(pSet,"Hide name on Hive","hidename")
local lCurName=info(pSet,"Current Name: "..tostring((Cfg.flags.anonname and Cfg.flags.anonname~="" and Cfg.flags.anonname) or plr.Name))
input(pSet,"Name",Cfg.flags.anonname or "",function(v) Cfg.flags.anonname=v; lCurName.Text="Current Name: "..(v~="" and v or plr.Name) end)

end
-- WEBHOOK
do
local pWh=addTab("Webhook","webhook")
section(pWh,"Webhook")
ft(pWh,"Send Webhook","wh_send")
fs(pWh,"Webhook frequency (mins)",1,120,30,"wh_freq")
fi(pWh,"URL","","wh_url")
fi(pWh,"Discord User ID","","wh_userid")
fi(pWh,"Webhook Hex Color","","wh_color")
ft(pWh,"Ping Discord ID","wh_ping")
ft(pWh,"Update one message (no spam)","wh_edit",true)
button(pWh,"Test Webhook",function() flag("wh_test",true) end)
local lWh=info(pWh,"Last send: \u{2014}")
task.spawn(function()
    while lWh.Parent do
        local W=getgenv and getgenv().AstraMods and getgenv().AstraMods.webhook
        if W and W.last then lWh.Text="Last send: "..W.last end
        task.wait(2)
    end
end)
section(pWh,"Webhook Settings")
for _,w in ipairs({"Shorten Numbers","Show Daily Honey","Show Honey Per Hour","Show Total Honey","Show Balloon","Show Nectars","Show Planters","Send on quest complete","Send Item Changes","Send on Auto Blender Complete","Send on Auto Progress Update","Send on boss kill"}) do ft(pWh,w,"whs_"..w) end

end
-- CONFIG
do
local pCfg=addTab("Config","wrench")
section(pCfg,"Save Config")
local cfgName="default"
input(pCfg,"Name","default",function(v) cfgName=v end)
-- what gets saved: everything except run-once switches and flags a quest turned on for itself
local TRANSIENT={amuletRun=true,rj=true,giftedbasic=true,mutations=true,feed=true,retroswarm=true,wh_test=true}
local function snapshot()
    local copy={}
    for k,v in pairs(Cfg) do if k~="flags" then copy[k]=v end end
    copy.flags={}
    local qo=Core.questOn or {}
    for k,v in pairs(Cfg.flags) do
        if not TRANSIENT[k] and not qo[k] then copy.flags[k]=v end
    end
    req("itemgoals").savedFlags(copy.flags)
    return copy
end
-- Persist a manual pause and a queue handoff before the next periodic save.
local function checkpoint()
    if Cfg.flags.autosave ~= false and not Core.stopped and writefile and getgenv and getgenv().AstraCfgFile then
        writefile(getgenv().AstraCfgFile, HttpSvc:JSONEncode(snapshot()))
    end
end
Core.checkpoint=checkpoint
req("itemgoals").checkpoint=checkpoint
local function saveTo(name)
    if not writefile then return false end
    return pcall(function() writefile("Astra_"..name..".json", HttpSvc:JSONEncode(snapshot())) end)
end
button(pCfg,"Save Config",function() saveTo(cfgName) end)
-- auto-save: settings survive a restart / teleport / rejoin without pressing Save (loaded back on start;
-- every account has its own file, Astra_acct_<name>.json); written only when something changed
ft(pCfg,"Auto Save Settings (this account)","autosave",true)
local lSaved=info(pCfg,"Last auto-save: \u{2014}")
task.spawn(function()
    local sid=getgenv and getgenv().AstraSID
    local last
    task.wait(20)   -- let everything load (and a reload restore its flags) first
    while (not getgenv or getgenv().AstraSID==sid) do
        if Cfg.flags.autosave ~= false and not Core.stopped then
            local ok,js=pcall(function() return HttpSvc:JSONEncode(snapshot()) end)
            if ok and js~=last then
                if pcall(function() writefile((getgenv and getgenv().AstraCfgFile) or "Astra_default.json", js) end) then
                    last=js; lSaved.Text="Last auto-save: "..os.date("%H:%M:%S")
                end
            end
        end
        task.wait(15)
    end
end)
section(pCfg,"Import Settings")
local MW; pcall(function() MW=req("mwimport") end)
local mwPick=(MW and (MW.mine() or MW.list()[1])) or nil
dropdown(pCfg,"Source profile",function() return (MW and #MW.list()>0) and MW.list() or {"(no compatible profiles found)"} end,mwPick,function(v) mwPick=v end)
local lMw=info(pCfg,MW and MW.mine() and ("Profile: "..MW.mine()) or "")
button(pCfg,"Import profile",function()
    if not (MW and mwPick and mwPick:sub(1,1)~="(") then lMw.Text="No compatible profile to import." return end
    local n,skipped=MW.apply(mwPick)
    if not n then lMw.Text="Could not read the selected profile." return end
    pcall(function() writefile((getgenv and getgenv().AstraCfgFile) or "Astra_default.json", HttpSvc:JSONEncode(snapshot())) end)
    lMw.Text=("Imported %d settings from %s.%s Reloading..."):format(n,mwPick,(#skipped>0) and ("  Not in Astra: "..table.concat(skipped,", ")..".") or "")
    task.delay(4,function()
        local base=(getgenv and getgenv().AstraBase) or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
        pcall(function() loadstring(game:HttpGet(base.."hub.lua"))() end)
    end)
end)
section(pCfg,"Load Config")
local function savedConfigs()
    local t,seen={},{}
    pcall(function() for _,f in ipairs(listfiles("")) do
        local n=tostring(f):match("Astra_(.-)%.json$") or tostring(f):match("KittySense_(.-)%.json$")
        if n and not seen[n] then t[#t+1]=n; seen[n]=true end
    end end)
    if #t==0 then t={"default"} end
    table.sort(t); return t
end
dropdown(pCfg,"Load Config",savedConfigs,nil,function(v)
    local file="Astra_"..v..".json"
    if isfile and not isfile(file) then file="KittySense_"..v..".json" end
    if readfile and isfile and isfile(file) then
        pcall(function()
            local saved = HttpSvc:JSONDecode(readfile(file))
            if type(saved)=="table" then for k,val in pairs(saved) do Cfg[k]=val end end
        end)
    end
end)

end
-- SERVER HOP
do
local pHop=addTab("Server Hop","cloud")
section(pHop,"Server Hop")
button(pHop,"Server Hop",function() pcall(function() req("serverhop").hop() end) end)
ft(pHop,"Continuous Hop","continuoushop")
fs(pHop,"Hop Delay After Finished (If Continuous) (seconds)",0,120,15,"hopDelay")
dropdown(pHop,"Hop For:",{"Night","Mountain Top Boost","Blue Boost","Red Boost","Any Boost","Ant Challenge","Vicious Bee","Low Player Count"},Cfg.flags.hopFor,function(v) Cfg.flags.hopFor=v end)

end
----------------------------------------------------------------------
-- INIT
----------------------------------------------------------------------
-- Lay out adjacent short switches in pairs without changing checkbox callbacks.
do
    local function compactRows(container)
        local pending
        for index,row in ipairs(container:GetChildren()) do
            if row:IsA("GuiObject") and row.LayoutOrder==0 then
                row.LayoutOrder=index
                if row.Name=="Switch" and #row.t.Text<=34 then
                    if pending then pair(container,pending,row); pending=nil else pending=row end
                else
                    pending=nil
                end
            end
        end

        -- Pairing appends frames, so restore visual order before collecting
        -- adjacent controls. Titles, actions, status and anchors break a run.
        local ordered={}
        for _,row in ipairs(container:GetChildren()) do
            if row:IsA("GuiObject") then ordered[#ordered+1]=row end
        end
        table.sort(ordered,function(a,b) return a.LayoutOrder<b.LayoutOrder end)
        local card
        for _,row in ipairs(ordered) do
            if row.Name=="Switch" or row.Name=="Pair" or row.Name=="Control" then
                if not card then
                    card=make("Frame",{Name="ControlGroup",LayoutOrder=row.LayoutOrder,Size=UDim2.new(1,0,0,0),
                        AutomaticSize=Enum.AutomaticSize.Y,BackgroundColor3=T.row,BackgroundTransparency=.10,BorderSizePixel=0},container)
                    corner(card,13)
                    stroke(card,T.stroke).Transparency=.35
                    make("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder},card)
                    make("UIPadding",{PaddingTop=UDim.new(0,3),PaddingBottom=UDim.new(0,3)},card)
                else
                    make("Frame",{Size=UDim2.new(1,-32,0,1),Position=UDim2.fromOffset(16,0),
                        BackgroundColor3=T.stroke,BackgroundTransparency=.43,BorderSizePixel=0},row)
                end
                row.Parent=card
            else
                card=nil
            end
        end
    end
    for name,page in pairs(pages) do if name~="Overview" then compactRows(page) end end
    for _,block in pairs(navTree.anchors) do compactRows(block) end
end
showPage("Overview")
-- the menu key (the one right of L - "u with ring" on a Czech keyboard): open <-> mini bar
bind(UIS.InputBegan,function(i,gp) if gp then return end if i.KeyCode==Enum.KeyCode.Semicolon then setMode(mode=="open" and "mini" or "open") end end)
-- loader: the menu fades in while the intro leaves
local function reveal()
    gui.Enabled=true
    local base=uiScale.Scale
    uiScale.Scale=base*0.985
    tw(uiScale,0.4,{Scale=base},Enum.EasingStyle.Sine)
end
return { gui=gui, win=win, drawIcon=drawIcon, icons=ICONS, reveal=reveal, show=setMode, toast=toast, page=showPage }
end
