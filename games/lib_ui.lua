-- games/lib_ui.lua — shared Pollenix menu for the per-game scripts (calm Matcha look).
-- local UI = loadstring(game:HttpGet(BASE .. "games/lib_ui.lua"))()
-- local w = UI.window("Pollenix", "Game name", "PollenixSPTS")
-- w:section("Training")  w:button(text, cb)  w:toggle(text, get, set)  w:slider(text, min, max, get, set)
-- w:choice(text, {"A","B"}, get, set)  local lbl = w:info("text")  lbl.Text = "..."   w:destroy()
-- w:tab("Main") — optional tab pages; elements added after it go onto that tab
-- The key right of L (ů on Czech / Semicolon on US) hides or shows the window.

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local plr = Players.LocalPlayer

local function hex(h) return Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16)) end
local C = { bg = hex("1B1F1C"), row = hex("232925"), row2 = hex("2B322D"), text = hex("E6EAE4"), sub = hex("8F988F"),
    accent = hex("9CC3A5"), accent2 = hex("7FA388") }
local FONT, FONTB = Enum.Font.GothamMedium, Enum.Font.GothamBold

local function make(class, props, parent)
    local x = Instance.new(class)
    for k, v in pairs(props or {}) do x[k] = v end
    if parent then x.Parent = parent end
    return x
end
local function corner(o, r) make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, o) end
local function tw(o, t, p) TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), p):Play() end
local function isPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
local function isMove(i) return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch end

local UI = { colors = C }

function UI.window(title, subtitle, guiName)
    local W = { conns = {}, order = 0 }
    local function conn(c) W.conns[#W.conns + 1] = c return c end
    local root = (gethui and gethui()) or game:GetService("CoreGui")
    guiName = guiName or "PollenixGame"
    pcall(function() local old = root:FindFirstChild(guiName) if old then old:Destroy() end end)
    pcall(function() local old = plr.PlayerGui:FindFirstChild(guiName) if old then old:Destroy() end end)
    local gui = make("ScreenGui", { Name = guiName, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 50 })
    if not pcall(function() gui.Parent = root end) or not gui.Parent then gui.Parent = plr:WaitForChild("PlayerGui") end
    W.gui = gui

    local win = make("Frame", { Size = UDim2.fromOffset(330, 470), Position = UDim2.new(0, 40, 0.5, -235), BackgroundColor3 = C.bg,
        BorderSizePixel = 0, Active = true }, gui)
    corner(win, 16)
    make("UIStroke", { Color = C.row, Thickness = 1 }, win)
    W.frame = win

    local header = make("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1 }, win)
    make("TextLabel", { Text = title or "Pollenix", Font = FONTB, TextSize = 18, TextColor3 = C.text, BackgroundTransparency = 1,
        Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -60, 0, 22), TextXAlignment = Enum.TextXAlignment.Left }, header)
    W.subtitle = make("TextLabel", { Text = subtitle or "", Font = FONT, TextSize = 12, TextColor3 = C.sub, BackgroundTransparency = 1,
        Position = UDim2.fromOffset(18, 32), Size = UDim2.new(1, -60, 0, 16), TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd }, header)
    local closeBtn = make("TextButton", { Text = "×", Font = FONTB, TextSize = 20, TextColor3 = C.sub, BackgroundTransparency = 1,
        Position = UDim2.new(1, -42, 0, 12), Size = UDim2.fromOffset(28, 28) }, header)

    do -- drag
        local dragging, start, startPos
        conn(header.InputBegan:Connect(function(i) if isPress(i) then dragging, start, startPos = true, i.Position, win.Position end end))
        conn(UIS.InputChanged:Connect(function(i)
            if dragging and isMove(i) then
                local d = i.Position - start
                win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end))
        conn(UIS.InputEnded:Connect(function(i) if isPress(i) then dragging = false end end))
    end

    local function newList(top)
        local l = make("ScrollingFrame", { Position = UDim2.fromOffset(12, top), Size = UDim2.new(1, -24, 1, -(top + 12)), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = C.row2, CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y }, win)
        make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, l)
        make("UIPadding", { PaddingBottom = UDim.new(0, 6), PaddingRight = UDim.new(0, 4) }, l)
        return l
    end
    local list = newList(60)

    -- optional tabs: w:tab("Main") starts a page; everything added afterwards goes onto that page
    local tabBar, tabs = nil, {}
    local function paintTabs(active)
        for _, t in ipairs(tabs) do
            local on = t.page == active
            t.page.Visible = on
            tw(t.btn, 0.2, { BackgroundColor3 = on and C.accent2 or C.row, TextColor3 = on and C.bg or C.sub })
        end
    end
    function W:tab(name)
        if not tabBar then
            list:Destroy()
            tabBar = make("Frame", { Position = UDim2.fromOffset(12, 58), Size = UDim2.new(1, -24, 0, 30), BackgroundTransparency = 1 }, win)
            make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, tabBar)
        end
        local page = newList(96)
        local btn = make("TextButton", { Text = name, Font = FONTB, TextSize = 12, AutoButtonColor = false, BackgroundColor3 = C.row,
            TextColor3 = C.sub, Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = #tabs + 1 }, tabBar)
        corner(btn, 8)
        make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, btn)
        tabs[#tabs + 1] = { page = page, btn = btn }
        conn(btn.MouseButton1Click:Connect(function() paintTabs(page) end))
        list = page
        paintTabs(tabs[1].page)
        return page
    end
    local function nextOrder() W.order = W.order + 1 return W.order end
    local function row(h)
        local f = make("Frame", { Size = UDim2.new(1, 0, 0, h or 40), BackgroundColor3 = C.row, BorderSizePixel = 0, LayoutOrder = nextOrder() }, list)
        corner(f, 10)
        return f
    end
    local function rowLabel(f, text, y)
        return make("TextLabel", { Text = text, Font = FONT, TextSize = 13, TextColor3 = C.text, BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, y or 0), Size = UDim2.new(1, -90, 0, y and 20 or 40), TextXAlignment = Enum.TextXAlignment.Left }, f)
    end

    function W:section(text)
        make("TextLabel", { Text = text:upper(), Font = FONTB, TextSize = 11, TextColor3 = C.sub, BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = nextOrder() }, list)
    end

    function W:info(text)
        local f = row(10)
        f.AutomaticSize = Enum.AutomaticSize.Y
        make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, f)
        return make("TextLabel", { Text = text or "", Font = FONT, TextSize = 12, TextColor3 = C.sub, BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, RichText = true,
            TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 1.15 }, f)
    end

    function W:button(text, cb)
        local f = row(40)
        local b = make("TextButton", { Text = text, Font = FONT, TextSize = 13, TextColor3 = C.text, BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1), AutoButtonColor = false }, f)
        conn(b.MouseEnter:Connect(function() tw(f, 0.2, { BackgroundColor3 = C.row2 }) end))
        conn(b.MouseLeave:Connect(function() tw(f, 0.2, { BackgroundColor3 = C.row }) end))
        conn(b.MouseButton1Click:Connect(function() task.spawn(cb, b) end))
        return b
    end

    function W:toggle(text, get, set)
        local f = row(40)
        rowLabel(f, text)
        local track = make("Frame", { Size = UDim2.fromOffset(36, 20), Position = UDim2.new(1, -50, 0.5, -10), BackgroundColor3 = C.row2, BorderSizePixel = 0 }, f)
        corner(track, 10)
        local knob = make("Frame", { Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = C.sub, BorderSizePixel = 0 }, track)
        corner(knob, 7)
        local function paint()
            local on = get()
            tw(track, 0.2, { BackgroundColor3 = on and C.accent2 or C.row2 })
            tw(knob, 0.2, { Position = UDim2.fromOffset(on and 19 or 3, 3), BackgroundColor3 = on and C.text or C.sub })
        end
        local b = make("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, f)
        conn(b.MouseButton1Click:Connect(function() set(not get()) paint() end))
        paint()
        return { refresh = paint }
    end

    function W:slider(text, min, max, get, set)
        local f = row(54)
        rowLabel(f, text, 6)
        local val = make("TextLabel", { Text = tostring(get()), Font = FONTB, TextSize = 13, TextColor3 = C.accent, BackgroundTransparency = 1,
            Position = UDim2.new(1, -64, 0, 6), Size = UDim2.fromOffset(50, 20), TextXAlignment = Enum.TextXAlignment.Right }, f)
        local bar = make("Frame", { Position = UDim2.new(0, 14, 0, 36), Size = UDim2.new(1, -28, 0, 6), BackgroundColor3 = C.row2, BorderSizePixel = 0 }, f)
        corner(bar, 3)
        local fill = make("Frame", { Size = UDim2.fromScale(math.clamp((get() - min) / (max - min), 0, 1), 1), BackgroundColor3 = C.accent, BorderSizePixel = 0 }, bar)
        corner(fill, 3)
        local held = false
        local function setX(x)
            local a = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
            local v = math.floor(min + (max - min) * a + 0.5)
            val.Text = tostring(v)
            fill.Size = UDim2.fromScale(a, 1)
            set(v)
        end
        local hit = make("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 26), Size = UDim2.new(1, 0, 0, 26) }, f)
        conn(hit.InputBegan:Connect(function(i) if isPress(i) then held = true setX(i.Position.X) end end))
        conn(UIS.InputChanged:Connect(function(i) if held and isMove(i) then setX(i.Position.X) end end))
        conn(UIS.InputEnded:Connect(function(i) if isPress(i) then held = false end end))
    end

    -- text input on the right of a row; set() is called when the box loses focus
    function W:input(text, placeholder, get, set)
        local f = row(40)
        make("TextLabel", { Text = text, Font = FONT, TextSize = 13, TextColor3 = C.text, BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -170, 1, 0), TextXAlignment = Enum.TextXAlignment.Left }, f)
        local box = make("TextBox", { Text = get() or "", PlaceholderText = placeholder or "", Font = FONT, TextSize = 13,
            TextColor3 = C.text, PlaceholderColor3 = C.sub, BackgroundColor3 = C.row2, BorderSizePixel = 0, ClearTextOnFocus = false,
            Position = UDim2.new(1, -152, 0.5, -13), Size = UDim2.fromOffset(140, 26), TextXAlignment = Enum.TextXAlignment.Left }, f)
        corner(box, 8)
        make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
        conn(box.FocusLost:Connect(function() set(box.Text) end))
        return box
    end

    -- segmented choice: one row of small pill buttons
    function W:choice(text, options, get, set)
        local f = row(text and 66 or 40)
        if text then rowLabel(f, text, 6) end
        local holder = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 10, 0, text and 30 or 6), Size = UDim2.new(1, -20, 0, 28) }, f)
        make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
        local pills = {}
        local w = 1 / #options
        local function paint()
            for opt, p in pairs(pills) do
                local on = get() == opt
                tw(p, 0.2, { BackgroundColor3 = on and C.accent2 or C.row2, TextColor3 = on and C.bg or C.sub })
            end
        end
        for i, opt in ipairs(options) do
            local p = make("TextButton", { Text = opt, Font = FONTB, TextSize = 12, AutoButtonColor = false, BackgroundColor3 = C.row2,
                TextColor3 = C.sub, Size = UDim2.new(w, -6 + 6 / #options, 1, 0), LayoutOrder = i }, holder)
            corner(p, 8)
            pills[opt] = p
            conn(p.MouseButton1Click:Connect(function() set(opt) paint() end))
        end
        paint()
        return { refresh = paint }
    end

    conn(UIS.InputBegan:Connect(function(i, gp)
        if gp then return end
        if i.KeyCode == Enum.KeyCode.Semicolon then win.Visible = not win.Visible end
    end))

    function W:destroy()
        for _, c in ipairs(W.conns) do pcall(function() c:Disconnect() end) end
        W.conns = {}
        pcall(function() gui:Destroy() end)
        if W.onClose then pcall(W.onClose) end
    end
    conn(closeBtn.MouseButton1Click:Connect(function() W:destroy() end))
    return W
end

function UI.notify(text, dur)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Pollenix", Text = text, Duration = dur or 5 })
    end)
end

return UI
