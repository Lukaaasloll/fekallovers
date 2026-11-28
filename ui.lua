-- ui.lua — KittySense menu (aesthetic two-panel UI) <3
return function(req)
local Map, Cfg, Move, Core, Combat, A = req("map"), req("config"), req("movement"), req("core"), req("combat"), req("actions")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")

local fieldNames = {}
for n in pairs(Map.fields) do fieldNames[#fieldNames + 1] = n end
table.sort(fieldNames)

Cfg.flags = Cfg.flags or {}
local function flag(name, on) Cfg.flags[name] = on end

----------------------------------------------------------------------
-- THEME (soft / aesthetic)
----------------------------------------------------------------------
local T = {
    bg      = Color3.fromRGB(20, 17, 26),
    panel   = Color3.fromRGB(28, 23, 36),
    panel2  = Color3.fromRGB(37, 30, 48),
    row     = Color3.fromRGB(33, 27, 43),
    stroke  = Color3.fromRGB(58, 48, 74),
    text    = Color3.fromRGB(243, 238, 250),
    sub     = Color3.fromRGB(168, 156, 184),
    accent  = Color3.fromRGB(255, 140, 205),   -- pink
    accent2 = Color3.fromRGB(190, 150, 255),   -- lavender
    on      = Color3.fromRGB(255, 140, 205),
    off     = Color3.fromRGB(60, 52, 74),
}
local FONT, FONTB = Enum.Font.GothamMedium, Enum.Font.GothamBold

local function corner(i, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 10); c.Parent = i; return c end
local function stroke(i, col, th) local s = Instance.new("UIStroke"); s.Color = col or T.stroke; s.Thickness = th or 1; s.Parent = i; return s end
local function grad(i, c1, c2, rot)
    local g = Instance.new("UIGradient"); g.Color = ColorSequence.new(c1, c2); g.Rotation = rot or 0; g.Parent = i; return g
end
local function make(class, props, parent)
    local x = Instance.new(class)
    for k, v in pairs(props or {}) do x[k] = v end
    if parent then x.Parent = parent end
    return x
end

----------------------------------------------------------------------
-- ROOT
----------------------------------------------------------------------
local gui = make("ScreenGui", { Name = "KittySense", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true })
pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui") end

local container = make("Frame", {
    Size = UDim2.fromOffset(700, 450), Position = UDim2.new(0.5, -350, 0.5, -225),
    BackgroundTransparency = 1,
}, gui)

-- drag (whole window, grabbed from sidebar header)
local function dragify(handle)
    local dragging, startPos, startOff
    handle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; startPos = i.Position; startOff = container.Position
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - startPos
            container.Position = UDim2.new(startOff.X.Scale, startOff.X.Offset + d.X, startOff.Y.Scale, startOff.Y.Offset + d.Y)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)
end

----------------------------------------------------------------------
-- SIDEBAR PANEL
----------------------------------------------------------------------
local side = make("Frame", { Size = UDim2.new(0, 210, 1, 0), BackgroundColor3 = T.panel, BorderSizePixel = 0 }, container)
corner(side, 16); stroke(side, T.stroke, 1.5)

-- user card
local card = make("Frame", { Size = UDim2.new(1, -20, 0, 62), Position = UDim2.fromOffset(10, 10), BackgroundColor3 = T.panel2, BorderSizePixel = 0 }, side)
corner(card, 12); stroke(card, T.stroke)
local av = make("Frame", { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(11, 11), BackgroundColor3 = T.accent, BorderSizePixel = 0 }, card)
corner(av, 20); grad(av, T.accent, T.accent2, 45)
make("TextLabel", { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(11, 11), BackgroundTransparency = 1, Text = "ᓚᘏᗢ", TextColor3 = Color3.fromRGB(40, 25, 50), Font = FONTB, TextSize = 14 }, card)
make("TextLabel", { Size = UDim2.new(1, -62, 0, 20), Position = UDim2.fromOffset(60, 12), BackgroundTransparency = 1, Text = "xvcelm", TextColor3 = T.text, Font = FONTB, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left }, card)
make("TextLabel", { Size = UDim2.new(1, -62, 0, 16), Position = UDim2.fromOffset(60, 33), BackgroundTransparency = 1, Text = "KittySense \u{2661}", TextColor3 = T.accent, Font = FONT, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, card)

-- search box
local searchBox = make("TextBox", {
    Size = UDim2.new(1, -20, 0, 32), Position = UDim2.fromOffset(10, 82), BackgroundColor3 = T.row,
    PlaceholderText = "Search", PlaceholderColor3 = T.sub, Text = "", TextColor3 = T.text, Font = FONT, TextSize = 13,
    BorderSizePixel = 0, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
}, side)
corner(searchBox, 8); stroke(searchBox, T.stroke)
make("UIPadding", { PaddingLeft = UDim.new(0, 10) }, searchBox)

-- nav
local nav = make("ScrollingFrame", {
    Size = UDim2.new(1, -16, 1, -160), Position = UDim2.fromOffset(8, 122), BackgroundTransparency = 1,
    BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, side)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, nav)

make("TextLabel", { Size = UDim2.new(1, -20, 0, 24), Position = UDim2.new(0, 10, 1, -32), BackgroundTransparency = 1, Text = "KittySense \u{2661} v1", TextColor3 = T.sub, Font = FONT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, side)

dragify(card)

----------------------------------------------------------------------
-- CONTENT PANEL
----------------------------------------------------------------------
local content = make("Frame", { Size = UDim2.new(1, -222, 1, 0), Position = UDim2.fromOffset(222, 0), BackgroundColor3 = T.panel, BorderSizePixel = 0 }, container)
corner(content, 16)
local glow = stroke(content, T.accent, 1.6); glow.Transparency = 0.15

local header = make("TextLabel", { Size = UDim2.new(1, -28, 0, 44), Position = UDim2.fromOffset(16, 6), BackgroundTransparency = 1, Text = "Home", TextColor3 = T.text, Font = FONTB, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Left }, content)

local pages = {}
local function showPage(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    header.Text = name
end

local navItems = {}
local function setActive(btn)
    for _, it in ipairs(navItems) do
        it.btn.BackgroundColor3 = T.panel
        it.ico.TextColor3 = T.sub; it.lbl.TextColor3 = T.sub
    end
    btn.active.BackgroundColor3 = T.panel2
    btn.ico.TextColor3 = T.text; btn.lbl.TextColor3 = T.text
end

local function addTab(name, icon)
    local btn = make("TextButton", { Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = T.panel, AutoButtonColor = false, Text = "", BorderSizePixel = 0 }, nav)
    corner(btn, 10)
    local ico = make("TextLabel", { Size = UDim2.fromOffset(30, 38), Position = UDim2.fromOffset(8, 0), BackgroundTransparency = 1, Text = icon or "\u{2661}", TextColor3 = T.sub, Font = FONT, TextSize = 15 }, btn)
    local lbl = make("TextLabel", { Size = UDim2.new(1, -44, 1, 0), Position = UDim2.fromOffset(40, 0), BackgroundTransparency = 1, Text = name, TextColor3 = T.sub, Font = FONTB, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left }, btn)

    local page = make("ScrollingFrame", {
        Size = UDim2.new(1, -24, 1, -56), Position = UDim2.fromOffset(16, 50), BackgroundTransparency = 1,
        BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = T.stroke,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false,
    }, content)
    make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, page)
    make("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 12) }, page)
    pages[name] = page

    local rec = { btn = btn, ico = ico, lbl = lbl, active = btn, name = name }
    navItems[#navItems + 1] = rec
    btn.MouseButton1Click:Connect(function() setActive(rec); showPage(name) end)
    return page
end

-- search filter
searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    local q = searchBox.Text:lower()
    for _, it in ipairs(navItems) do
        it.btn.Visible = (q == "" or it.name:lower():find(q, 1, true) ~= nil)
    end
end)

----------------------------------------------------------------------
-- CONTROLS
----------------------------------------------------------------------
local function section(page, text)
    make("TextLabel", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = text:upper(), TextColor3 = T.accent2, Font = FONTB, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, page)
end
local function baseRow(page, h)
    local r = make("Frame", { Size = UDim2.new(1, 0, 0, h or 40), BackgroundColor3 = T.row, BorderSizePixel = 0 }, page)
    corner(r, 10); stroke(r, T.stroke)
    local t = make("TextLabel", { Name = "t", Size = UDim2.new(1, -130, 1, 0), Position = UDim2.fromOffset(14, 0), BackgroundTransparency = 1, TextColor3 = T.text, Font = FONT, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left }, r)
    return r, t
end
local function toggle(page, text, default, cb)
    local r, t = baseRow(page); t.Text = text
    local track = make("Frame", { Size = UDim2.fromOffset(44, 22), Position = UDim2.new(1, -58, 0.5, -11), BackgroundColor3 = default and T.on or T.off, BorderSizePixel = 0 }, r)
    corner(track, 11)
    local dot = make("Frame", { Size = UDim2.fromOffset(16, 16), Position = default and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0 }, track)
    corner(dot, 8)
    local state = default or false
    make("TextButton", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "" }, r).MouseButton1Click:Connect(function()
        state = not state
        Tween:Create(track, TweenInfo.new(0.15), { BackgroundColor3 = state and T.on or T.off }):Play()
        Tween:Create(dot, TweenInfo.new(0.15), { Position = state and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8) }):Play()
        if cb then task.spawn(cb, state) end
    end)
    return r
end
local function slider(page, text, min, max, default, cb)
    local r, t = baseRow(page, 50); t.Text = text
    local val = make("TextLabel", { Size = UDim2.fromOffset(60, 18), Position = UDim2.new(1, -74, 0, 7), BackgroundTransparency = 1, Text = tostring(default), TextColor3 = T.accent, Font = FONTB, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right }, r)
    local bar = make("Frame", { Size = UDim2.new(1, -28, 0, 6), Position = UDim2.new(0, 14, 1, -16), BackgroundColor3 = T.off, BorderSizePixel = 0 }, r)
    corner(bar, 3)
    local fill = make("Frame", { Size = UDim2.new((default - min) / (max - min), 0, 1, 0), BackgroundColor3 = T.accent, BorderSizePixel = 0 }, bar)
    corner(fill, 3); grad(fill, T.accent2, T.accent, 0)
    local dragging = false
    local function set(px)
        local rel = math.clamp((px - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        local v = math.floor(min + (max - min) * rel + 0.5)
        fill.Size = UDim2.new((v - min) / (max - min), 0, 1, 0); val.Text = tostring(v)
        if cb then task.spawn(cb, v) end
    end
    local b = make("TextButton", { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 1, -22), BackgroundTransparency = 1, Text = "" }, r)
    b.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true; set(i.Position.X) end end)
    b.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end end)
    UIS.InputChanged:Connect(function(i) if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then set(i.Position.X) end end)
    return r
end
local function dropdown(page, text, values, default, cb)
    local r, t = baseRow(page); t.Text = text
    local box = make("TextButton", { Size = UDim2.fromOffset(150, 28), Position = UDim2.new(1, -164, 0.5, -14), BackgroundColor3 = T.panel2, Text = tostring(default or values[1] or ""), TextColor3 = T.text, Font = FONT, TextSize = 12, BorderSizePixel = 0, AutoButtonColor = false }, r)
    corner(box, 7); stroke(box, T.stroke)
    local list = make("Frame", { Size = UDim2.new(1, 0, 0, 0), Position = UDim2.new(0, 0, 1, 44), BackgroundColor3 = T.panel2, BorderSizePixel = 0, Visible = false, ClipsDescendants = true, ZIndex = 5 }, r)
    corner(list, 7); stroke(list, T.stroke)
    make("UIListLayout", {}, list)
    for _, v in ipairs(values) do
        local o = make("TextButton", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = T.panel2, Text = tostring(v), TextColor3 = T.sub, Font = FONT, TextSize = 12, BorderSizePixel = 0, ZIndex = 6 }, list)
        o.MouseButton1Click:Connect(function()
            box.Text = tostring(v); list.Visible = false; r.Size = UDim2.new(1, 0, 0, 40)
            if cb then task.spawn(cb, v) end
        end)
    end
    local open = false
    box.MouseButton1Click:Connect(function()
        open = not open; list.Visible = open
        r.Size = open and UDim2.new(1, 0, 0, 40 + math.min(#values, 6) * 26 + 6) or UDim2.new(1, 0, 0, 40)
    end)
    return r
end
local function button(page, text, cb)
    local r = make("TextButton", { Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = T.accent, Text = text, TextColor3 = Color3.fromRGB(40, 25, 50), Font = FONTB, TextSize = 13, BorderSizePixel = 0, AutoButtonColor = true }, page)
    corner(r, 10); grad(r, T.accent2, T.accent, 15)
    r.MouseButton1Click:Connect(function() if cb then task.spawn(cb) end end)
    return r
end
local function label(page, text)
    make("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Text = text, TextColor3 = T.sub, Font = FONT, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true }, page)
end

----------------------------------------------------------------------
-- TABS
----------------------------------------------------------------------
-- HOME
local pHome = addTab("Home", "\u{2302}")
section(pHome, "Quick Start")
toggle(pHome, "Auto Farm", false, function(on) Core.toggle(on) end)
dropdown(pHome, "Field", fieldNames, Cfg.field, function(v) Cfg.field = v end)
slider(pHome, "Convert at %", 50, 100, math.floor(Cfg.convertAt * 100), function(v) Cfg.convertAt = v / 100 end)
toggle(pHome, "Auto Convert", Cfg.autoConvert, function(on) Cfg.autoConvert = on end)
button(pHome, "Stop Everything", function() Core.stop(); Combat.stop() end)

-- FARM
local pFarm = addTab("Farm", "\u{2698}")
section(pFarm, "Farming")
toggle(pFarm, "Auto Dig (Tool Collect)", true, function(on) flag("autodig", on) end)
toggle(pFarm, "Place Sprinkler", Cfg.useSprinkler, function(on) Cfg.useSprinkler = on end)
dropdown(pFarm, "Convert Mode", { "Hive", "Converter" }, Cfg.convertMode, function(v) Cfg.convertMode = v end)
slider(pFarm, "Pattern Density", 4, 20, Cfg.rows, function(v) Cfg.rows = v end)

-- COMBAT
local pCombat = addTab("Combat", "\u{2694}")
section(pCombat, "Auto Combat")
toggle(pCombat, "Enable Auto Kill", false, function(on) if on then Combat.start() else Combat.stop() end end)
section(pCombat, "Bosses")
for _, b in ipairs({ "TunnelBear", "KingBeetle", "CoconutCrab", "StumpSnail", "CommandoChick", "MondoChick" }) do
    toggle(pCombat, b, false, function(on) flag("boss_" .. b, on) end)
end
section(pCombat, "Monsters")
for _, m in ipairs({ "Ladybug", "RhinoBeetle", "Spider", "Mantis", "Scorpion", "Werewolf" }) do
    toggle(pCombat, m, false, function(on) flag("mob_" .. m, on) end)
end

-- ITEMS
local pItems = addTab("Items", "\u{2766}")
section(pItems, "Auto Use")
for _, it in ipairs({ "Gumdrops", "Oil", "Enzymes", "Glue", "Blue Extract", "Red Extract", "Super Smoothie", "Tropical Drink" }) do
    toggle(pItems, "Auto " .. it, false, function(on) flag("item_" .. it, on) end)
end

-- HIVE
local pHive = addTab("Hive", "\u{2B22}")
section(pHive, "Hive")
toggle(pHive, "Auto Royal Jelly", false, function(on) flag("rj", on) end)
toggle(pHive, "Auto Feed Bees", false, function(on) flag("feed", on) end)
label(pHive, "More hive automation coming once we capture the remotes.")

-- PLANTERS
local pPlant = addTab("Planters", "\u{2698}")
section(pPlant, "Planters")
toggle(pPlant, "Auto Planters", false, function(on) flag("planters", on) end)
button(pPlant, "Collect Planters Now", function() for i = 1, 3 do A.collectPlanter(i) end end)
label(pPlant, "Nectar/field strategy will be added next.")

-- MOVEMENT
local pMove = addTab("Movement", "\u{279C}")
section(pMove, "Movement")
slider(pMove, "Speed (studs/s)", 10, 120, Cfg.moveSpeed, function(v) Cfg.moveSpeed = v; Move.speed = v end)
slider(pMove, "Hover Height", 0, 15, Cfg.hoverY, function(v) Cfg.hoverY = v; Move.hoverY = v end)
toggle(pMove, "Noclip (during tween)", Cfg.noclip, function(on) Cfg.noclip = on; Move.noclip = on end)
button(pMove, "Test Move (3 fields)", function() Core.testMove() end)

-- MISC
local pMisc = addTab("Misc", "\u{2699}")
section(pMisc, "Boosts")
toggle(pMisc, "Auto Dispensers", Cfg.useDispensers, function(on) Cfg.useDispensers = on end)
button(pMisc, "Redeem All Codes", function() A.redeemAll() end)
section(pMisc, "Automation")
toggle(pMisc, "Auto Reconnect", false, function(on) flag("reconnect", on) end)

-- SETTINGS
local pSet = addTab("Settings", "\u{2692}")
section(pSet, "About")
label(pSet, "KittySense \u{2661} — your own Bee Swarm macro.")
label(pSet, "Press \u{016F} (key right of L / Semicolon): hide or show this menu.")
label(pSet, "Console: KittySense.start() / KittySense.stop()")

----------------------------------------------------------------------
-- INIT
----------------------------------------------------------------------
setActive(navItems[1]); showPage("Home")
-- toggle key: the key right of L ("ů" on a Czech layout = Semicolon on US layout)
UIS.InputBegan:Connect(function(i, gp)
    if gp then return end
    if i.KeyCode == Enum.KeyCode.Semicolon then
        container.Visible = not container.Visible
    end
end)

return { gui = gui, container = container }
end
