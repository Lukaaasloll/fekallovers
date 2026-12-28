--========================= GAMESENSE UI ==================--
local GS = {
    bg_outer  = Color3.fromRGB(23, 23, 23),
    bg_inner  = Color3.fromRGB(16, 16, 16),
    bg_group  = Color3.fromRGB(19, 19, 19),
    border    = Color3.fromRGB(38, 38, 38),
    border_lt = Color3.fromRGB(55, 55, 55),
    text_br   = Color3.fromRGB(220, 220, 220),
    text      = Color3.fromRGB(170, 170, 170),
    text_dim  = Color3.fromRGB(100, 100, 100),
    accent    = Color3.fromRGB(230, 200, 80),
    off       = Color3.fromRGB(40, 40, 40),
    tab_on    = Color3.fromRGB(28, 28, 28),
    tab_off   = Color3.fromRGB(16, 16, 16),
}

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset = "_"..randstr(12), false, true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() E.protect_gui(gui); gui.Parent = CoreGui end)
if not gui.Parent then gui.Parent = LP:WaitForChild("PlayerGui") end
trackInst(gui)

local function mk(c, props, parent)
    local i = Instance.new(c)
    for k, v in pairs(props) do i[k] = v end
    if parent then i.Parent = parent end
    return i
end

-- outer window
local root = mk("Frame", {
    Size = UDim2.new(0, 600, 0, 460),
    Position = UDim2.new(0, 60, 0, 60),
    BackgroundColor3 = GS.bg_outer,
    BorderSizePixel = 0,
    Active = true,
}, gui)
mk("UIStroke", { Color = GS.border_lt, Thickness = 1 }, root)

-- top accent line (gamesense signature)
mk("Frame", {
    Position = UDim2.new(0, 0, 0, 0),
    Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = GS.accent,
    BorderSizePixel = 0,
}, root)

-- header
local header = mk("Frame", {
    Position = UDim2.new(0, 0, 0, 1),
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundColor3 = GS.bg_inner,
    BorderSizePixel = 0,
}, root)
mk("TextLabel", {
    Size = UDim2.new(1, -16, 1, 0),
    Position = UDim2.new(0, 8, 0, 0),
    BackgroundTransparency = 1,
    Text = "einstein ~ phantom forces v2",
    TextColor3 = GS.accent,
    TextSize = 11,
    Font = Enum.Font.Code,
    TextXAlignment = Enum.TextXAlignment.Left,
}, header)

-- border below header
mk("Frame", {
    Position = UDim2.new(0, 0, 0, 23),
    Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = GS.border,
    BorderSizePixel = 0,
}, root)

-- drag
do
    local dragging, start, startPos
    track(header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, start, startPos = true, input.Position, root.Position
        end
    end))
    track(header.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
    track(UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - start
            root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
end

-- tab row
local tabrow = mk("Frame", {
    Position = UDim2.new(0, 0, 0, 24),
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundColor3 = GS.bg_inner,
    BorderSizePixel = 0,
}, root)
mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    SortOrder = Enum.SortOrder.LayoutOrder,
}, tabrow)
-- border below tab row
mk("Frame", {
    Position = UDim2.new(0, 0, 0, 46),
    Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = GS.border,
    BorderSizePixel = 0,
}, root)

-- content area
local content = mk("Frame", {
    Position = UDim2.new(0, 10, 0, 56),
    Size = UDim2.new(1, -20, 1, -66),
    BackgroundTransparency = 1,
}, root)

local pages, currentPage = {}, nil

local function newTab(name)
    local btn = mk("TextButton", {
        Size = UDim2.new(0, 68, 1, 0),
        BackgroundColor3 = GS.tab_off,
        BorderSizePixel = 0,
        Text = name,
        TextColor3 = GS.text_dim,
        TextSize = 11,
        Font = Enum.Font.Code,
        AutoButtonColor = false,
    }, tabrow)
    local ind = mk("Frame", {
        Position = UDim2.new(0, 0, 1, 0),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = GS.accent,
        BorderSizePixel = 0,
        Visible = false,
    }, btn)

    local page = mk("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Visible = false,
    }, content)
    local leftCol = mk("Frame", {
        Size = UDim2.new(0.5, -5, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1,
    }, page)
    mk("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, leftCol)
    local rightCol = mk("Frame", {
        Size = UDim2.new(0.5, -5, 1, 0),
        Position = UDim2.new(0.5, 5, 0, 0),
        BackgroundTransparency = 1,
    }, page)
    mk("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, rightCol)

    track(btn.MouseButton1Click:Connect(function()
        if currentPage then
            currentPage.page.Visible = false
            currentPage.btn.BackgroundColor3 = GS.tab_off
            currentPage.btn.TextColor3 = GS.text_dim
            currentPage.ind.Visible = false
        end
        page.Visible = true
        btn.BackgroundColor3 = GS.tab_on
        btn.TextColor3 = GS.accent
        ind.Visible = true
        currentPage = { page = page, btn = btn, ind = ind }
    end))

    local tab = { page = page, btn = btn, ind = ind, left = leftCol, right = rightCol }
    pages[name] = tab
    return tab
end

-- group: fieldset-style boxed container with floating title
local function newGroup(tab, title, side)
    local parent = (side == "right") and tab.right or tab.left
    local group = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundColor3 = GS.bg_group,
        BorderSizePixel = 0,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, parent)
    mk("UIStroke", { Color = GS.border, Thickness = 1 }, group)
    mk("UIPadding", {
        PaddingTop = UDim.new(0, 14),
        PaddingBottom = UDim.new(0, 8),
        PaddingLeft = UDim.new(0, 8),
        PaddingRight = UDim.new(0, 8),
    }, group)

    -- floating title overlapping the top border
    local tLabel = mk("TextLabel", {
        Position = UDim2.new(0, 6, 0, -5),
        Size = UDim2.new(0, 0, 0, 10),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = GS.bg_outer,
        BorderSizePixel = 0,
        Text = " "..title:lower().." ",
        TextColor3 = GS.text,
        TextSize = 10,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, group)

    local inner = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, group)
    mk("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, inner)
    return inner
end

-- gamesense checkbox: tiny square with yellow fill when on
local function addToggle(parent, label, key)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 14),
        BackgroundTransparency = 1,
    }, parent)
    local box = mk("Frame", {
        Size = UDim2.new(0, 9, 0, 9),
        Position = UDim2.new(0, 0, 0.5, -4),
        BackgroundColor3 = cfg[key] and GS.accent or GS.off,
        BorderSizePixel = 0,
    }, row)
    mk("UIStroke", { Color = GS.border_lt, Thickness = 1 }, box)
    mk("TextLabel", {
        Position = UDim2.new(0, 16, 0, 0),
        Size = UDim2.new(1, -16, 1, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = cfg[key] and GS.text_br or GS.text,
        TextSize = 11,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    }, row)
    track(btn.MouseButton1Click:Connect(function()
        cfg[key] = not cfg[key]
        box.BackgroundColor3 = cfg[key] and GS.accent or GS.off
        row:FindFirstChildOfClass("TextLabel").TextColor3 = cfg[key] and GS.text_br or GS.text
    end))
end

-- gamesense slider: thin bar, value on right in accent color
local function addSlider(parent, label, key, min, max, step)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundTransparency = 1,
    }, parent)
    local lab = mk("TextLabel", {
        Size = UDim2.new(1, -42, 0, 11),
        Position = UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = GS.text,
        TextSize = 11,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local val = mk("TextLabel", {
        Size = UDim2.new(0, 42, 0, 11),
        Position = UDim2.new(1, -42, 0, 0),
        BackgroundTransparency = 1,
        Text = (step and step >= 1) and tostring(math.floor(cfg[key])) or string.format("%.2f", cfg[key]),
        TextColor3 = GS.accent,
        TextSize = 11,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, row)
    local bar = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 3),
        Position = UDim2.new(0, 0, 0, 16),
        BackgroundColor3 = GS.off,
        BorderSizePixel = 0,
    }, row)
    local fill = mk("Frame", {
        Size = UDim2.new((cfg[key] - min) / (max - min), 0, 1, 0),
        BackgroundColor3 = GS.accent,
        BorderSizePixel = 0,
    }, bar)

    local dragging = false
    local function set(x)
        local rel = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        local v = min + (max - min) * rel
        if step then v = math.floor(v / step + 0.5) * step end
        cfg[key] = v
        fill.Size = UDim2.new(rel, 0, 1, 0)
        if step and step >= 1 then
            val.Text = tostring(math.floor(v))
        else
            val.Text = string.format("%.2f", v)
        end
    end

    track(bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true; set(input.Position.X)
        end
    end))
    track(bar.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end))
    track(UIS.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            set(input.Position.X)
        end
    end))
end

-- gamesense button: flat with hover
local function addButton(parent, label, onClick)
    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 16),
        BackgroundColor3 = GS.bg_inner,
        BorderSizePixel = 0,
        Text = label:lower(),
        TextColor3 = GS.text,
        TextSize = 11,
        Font = Enum.Font.Code,
        AutoButtonColor = false,
    }, parent)
    mk("UIStroke", { Color = GS.border_lt, Thickness = 1 }, btn)
    track(btn.MouseEnter:Connect(function()
        btn.BackgroundColor3 = GS.tab_on
        btn.TextColor3 = GS.accent
    end))
    track(btn.MouseLeave:Connect(function()
        btn.BackgroundColor3 = GS.bg_inner
        btn.TextColor3 = GS.text
    end))
    track(btn.MouseButton1Click:Connect(onClick))
end

-- =================== pages ===================
local tAim = newTab("AIM")
local gAb = newGroup(tAim, "AIMBOT", "left")
addToggle(gAb, "aimbot (rmb)", "aim_enabled")
addToggle(gAb, "wall check", "aim_wallcheck")
addToggle(gAb, "auto switch", "aim_auto_switch")
addToggle(gAb, "use max dist", "aim_max_dist_on")
addSlider(gAb, "fov", "aim_fov", 20, 400, 5)
addSlider(gAb, "smoothing", "aim_smoothing", 0.05, 1, 0.05)
addSlider(gAb, "max distance", "aim_max_dist", 50, 1000, 10)

local gSi = newGroup(tAim, "SILENT AIM", "right")
addToggle(gSi, "enabled", "silent_enabled")
addToggle(gSi, "visible only", "silent_visible")
addSlider(gSi, "silent fov (deg)", "silent_fov_deg", 3, 90, 1)
addSlider(gSi, "hit rate", "silent_hit_rate", 0.2, 1, 0.05)
addSlider(gSi, "max range", "silent_max_range", 50, 1000, 10)

local tWep = newTab("WEAPON")
local gR = newGroup(tWep, "RECOIL CONTROL", "left")
addToggle(gR, "no recoil", "norecoil")
addToggle(gR, "no spread", "nospread")

local tESP = newTab("ESP")
local gE1 = newGroup(tESP, "GENERAL", "left")
addToggle(gE1, "enabled", "esp_enabled")
addToggle(gE1, "visibility color", "esp_visibility")
addToggle(gE1, "use fov circle", "esp_use_fov")
addSlider(gE1, "max distance", "esp_max_dist", 50, 1000, 10)

local gE2 = newGroup(tESP, "OVERLAY", "right")
addToggle(gE2, "box", "esp_box")
addToggle(gE2, "name", "esp_name")
addToggle(gE2, "distance", "esp_distance")
addToggle(gE2, "tracer", "esp_tracer")
addToggle(gE2, "head dot", "esp_head_dot")
addToggle(gE2, "health bar", "esp_health")

local gE3 = newGroup(tESP, "CHAMS", "left")
addToggle(gE3, "enabled", "chams_enabled")
addToggle(gE3, "through walls", "chams_top")
addSlider(gE3, "transparency", "chams_trans", 0, 1, 0.05)

local tESP2 = newTab("ESP+")
local gX1 = newGroup(tESP2, "RADAR", "left")
addToggle(gX1, "enabled", "radar_enabled")
addSlider(gX1, "size", "radar_size", 100, 320, 10)
addSlider(gX1, "range", "radar_range", 50, 1000, 25)

local gX2 = newGroup(tESP2, "ENEMY INFO", "right")
addToggle(gX2, "weapon esp", "weapon_esp")
addToggle(gX2, "look-at-me", "look_enabled")
addToggle(gX2, "facing arrow", "facing_enabled")
addToggle(gX2, "spectator warn", "spec_enabled")

local gX3 = newGroup(tESP2, "HUD & ARROWS", "left")
addToggle(gX3, "off-screen arrows", "arrow_enabled")
addToggle(gX3, "hud stats", "hud_enabled")
addToggle(gX3, "fov circle", "fov_circle")
addSlider(gX3, "fov radius", "fov_radius", 30, 400, 1)

local tHit = newTab("HIT")
local gH1 = newGroup(tHit, "HIT FEEDBACK", "left")
addToggle(gH1, "hitmarker", "hitmarker")
addToggle(gH1, "hit sound", "hit_sound")
addToggle(gH1, "damage numbers", "dmg_numbers")

local gH2 = newGroup(tHit, "BULLET TRACERS", "right")
addToggle(gH2, "enabled", "bullets_enabled")
addToggle(gH2, "only aimed at me", "bullets_only_me")

local gH3 = newGroup(tHit, "GRENADES", "left")
addToggle(gH3, "tracker", "grenades_enabled")
addToggle(gH3, "warn sound", "grenade_sound")
addSlider(gH3, "blast radius", "grenade_blast", 5, 30, 1)
addSlider(gH3, "warn radius", "grenade_warn", 10, 50, 1)

local tVis = newTab("VISUAL")
local gV1 = newGroup(tVis, "VIEWMODEL", "left")
addToggle(gV1, "enabled", "vm_enabled")
addSlider(gV1, "offset x", "vm_x", -3, 3, 0.05)
addSlider(gV1, "offset y", "vm_y", -3, 3, 0.05)
addSlider(gV1, "offset z", "vm_z", -3, 3, 0.05)
addSlider(gV1, "roll", "vm_roll", -180, 180, 1)
addSlider(gV1, "scale", "vm_scale", 0.3, 2.5, 0.05)
addSlider(gV1, "transparency", "vm_trans", 0, 1, 0.05)

local gV2 = newGroup(tVis, "VIEWMODEL PRESETS", "right")
addButton(gV2, "centered", function() cfg.vm_x=-1.3 cfg.vm_y=0 cfg.vm_z=0 cfg.vm_pitch=0 cfg.vm_yaw=0 cfg.vm_roll=0 cfg.vm_scale=1 cfg.vm_trans=0 end)
addButton(gV2, "low", function() cfg.vm_x=0 cfg.vm_y=-0.8 cfg.vm_z=0 cfg.vm_pitch=-3 cfg.vm_yaw=0 cfg.vm_roll=0 cfg.vm_scale=1 cfg.vm_trans=0 end)
addButton(gV2, "invisible", function() cfg.vm_trans=1 end)
addButton(gV2, "default", function() cfg.vm_x=0 cfg.vm_y=0 cfg.vm_z=0 cfg.vm_pitch=0 cfg.vm_yaw=0 cfg.vm_roll=0 cfg.vm_scale=1 cfg.vm_trans=0 end)

local gV3 = newGroup(tVis, "ASPECT RATIO", "right")
addToggle(gV3, "enabled", "aspect_enabled")
addSlider(gV3, "fov lock", "aspect_fov", 40, 110, 1)
for _, r in ipairs({"4:3", "5:4", "16:10", "21:9"}) do
    addButton(gV3, r, function() cfg.aspect_ratio = r end)
end

local tSkin = newTab("SKINS")
local gS1 = newGroup(tSkin, "CONFIG", "left")
addToggle(gS1, "enabled", "skin_enabled")
addToggle(gS1, "viewmodel", "skin_viewmodel")
addToggle(gS1, "world model", "skin_worldmodel")

local gS2 = newGroup(tSkin, "PRESETS", "right")
for name in pairs(SKIN_PRESETS) do
    addButton(gS2, name, function() cfg.skin_preset = name end)
end

local tPlr = newTab("PLAYER")
local gP1 = newGroup(tPlr, "MOVEMENT", "left")
addSlider(gP1, "walkspeed", "walkspeed", 0, 0.17, 0.01)
addSlider(gP1, "jump power", "jumppower", 30, 100, 1)
addToggle(gP1, "jump delay bypass", "jump_bypass")

local gP2 = newGroup(tPlr, "PROTECTION", "right")
addToggle(gP2, "votekick rejoin", "votekick_rejoin")

local tCfg = newTab("CFG")
local gC1 = newGroup(tCfg, "CONFIG", "left")
addButton(gC1, "save config", function()
    if not E.writefile then return end
    if E.makefolder and not E.isfolder("einstein_pf") then pcall(E.makefolder, "einstein_pf") end
    pcall(E.writefile, "einstein_pf/config.json", HTTP:JSONEncode(cfg))
end)
addButton(gC1, "load config", function()
    if not E.readfile or not E.isfile or not E.isfile("einstein_pf/config.json") then return end
    local ok, data = pcall(function() return HTTP:JSONDecode(E.readfile("einstein_pf/config.json")) end)
    if ok and type(data) == "table" then
        for k, v in pairs(data) do if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end end
    end
end)
addButton(gC1, "unload", function() pcall(getgenv().__einstein_pf_unload) end)

-- auto-open first tab
pages["AIM"].btn.BackgroundColor3 = GS.tab_on
pages["AIM"].btn.TextColor3 = GS.accent
pages["AIM"].ind.Visible = true
pages["AIM"].page.Visible = true
currentPage = { page = pages["AIM"].page, btn = pages["AIM"].btn, ind = pages["AIM"].ind }

-- hotkey
track(UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == cfg.ui_key then root.Visible = not root.Visible end
end))

--========================= UNLOAD ========================--
getgenv().__einstein_pf_unload = function()
    getgenv().__einstein_pf_loaded = false
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for _, d in ipairs(drawings_all) do pcall(function() d.Visible = false d:Remove() end) end
    for _, i in ipairs(instances_all) do pcall(function() i:Destroy() end) end
    getgenv().print, getgenv().warn = realPrint, realWarn
end

realPrint("[einstein_pf v2] loaded — RightShift toggles UI")
