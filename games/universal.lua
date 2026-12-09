-- games/universal.lua — Pollenix universal menu for games without their own script.
-- Loaded by hub.lua. Scan the game, copy its IDs, basic movement tools.
-- Press the key right of L (ů on a Czech layout / Semicolon on US) to hide or show it.

local env = (getgenv and getgenv()) or _G
local HUB = env.PollenixHub or {}
local BASE = HUB.base or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local plr = Players.LocalPlayer

-- re-inject safety
pcall(function() if env.PollenixUniversal and env.PollenixUniversal.stop then env.PollenixUniversal.stop() end end)
local U = { conns = {}, flags = { ws = 16, jp = 50, keepWs = false, noclip = false, infJump = false, antiAfk = true } }
env.PollenixUniversal = U
local function conn(c) U.conns[#U.conns + 1] = c return c end

---------------------------------------------------------------- look (Matcha, same as the Pollenix menu)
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

local root = (gethui and gethui()) or game:GetService("CoreGui")
pcall(function() local old = root:FindFirstChild("PollenixUniversal") if old then old:Destroy() end end)
local gui = make("ScreenGui", { Name = "PollenixUniversal", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 50 })
if not pcall(function() gui.Parent = root end) or not gui.Parent then gui.Parent = plr:WaitForChild("PlayerGui") end

local win = make("Frame", { Size = UDim2.fromOffset(320, 420), Position = UDim2.new(0, 40, 0.5, -210), BackgroundColor3 = C.bg,
    BorderSizePixel = 0, Active = true }, gui)
corner(win, 16)
make("UIStroke", { Color = C.row, Thickness = 1 }, win)

-- header (drag handle)
local header = make("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1 }, win)
make("TextLabel", { Text = "Pollenix", Font = FONTB, TextSize = 18, TextColor3 = C.text, BackgroundTransparency = 1,
    Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -60, 0, 22), TextXAlignment = Enum.TextXAlignment.Left }, header)
local gameLbl = make("TextLabel", { Text = "Universal", Font = FONT, TextSize = 12, TextColor3 = C.sub, BackgroundTransparency = 1,
    Position = UDim2.fromOffset(18, 32), Size = UDim2.new(1, -60, 0, 16), TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd }, header)
local closeBtn = make("TextButton", { Text = "×", Font = FONTB, TextSize = 20, TextColor3 = C.sub, BackgroundTransparency = 1,
    Position = UDim2.new(1, -42, 0, 12), Size = UDim2.fromOffset(28, 28) }, header)
task.spawn(function()
    local name = "Unknown game"
    pcall(function() name = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
    gameLbl.Text = "Universal · " .. name
end)

do -- dragging
    local dragging, start, startPos
    conn(header.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, start, startPos = true, i.Position, win.Position
        end
    end))
    conn(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - start
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
    conn(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end))
end

local list = make("ScrollingFrame", { Position = UDim2.fromOffset(12, 60), Size = UDim2.new(1, -24, 1, -72), BackgroundTransparency = 1,
    BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = C.row2, CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.Y }, win)
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
local order = 0
local function nextOrder() order = order + 1 return order end

local function label(text)
    make("TextLabel", { Text = text:upper(), Font = FONTB, TextSize = 11, TextColor3 = C.sub, BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = nextOrder() }, list)
end

local function row(h)
    local f = make("Frame", { Size = UDim2.new(1, 0, 0, h or 40), BackgroundColor3 = C.row, BorderSizePixel = 0, LayoutOrder = nextOrder() }, list)
    corner(f, 10)
    return f
end

local function button(text, cb)
    local f = row(40)
    local b = make("TextButton", { Text = text, Font = FONT, TextSize = 13, TextColor3 = C.text, BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1), AutoButtonColor = false }, f)
    conn(b.MouseEnter:Connect(function() tw(f, 0.2, { BackgroundColor3 = C.row2 }) end))
    conn(b.MouseLeave:Connect(function() tw(f, 0.2, { BackgroundColor3 = C.row }) end))
    conn(b.MouseButton1Click:Connect(function() task.spawn(cb, b) end))
    return b
end

local function toggle(text, key, onChange)
    local f = row(40)
    make("TextLabel", { Text = text, Font = FONT, TextSize = 13, TextColor3 = C.text, BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -70, 1, 0), TextXAlignment = Enum.TextXAlignment.Left }, f)
    local track = make("Frame", { Size = UDim2.fromOffset(36, 20), Position = UDim2.new(1, -50, 0.5, -10), BackgroundColor3 = C.row2, BorderSizePixel = 0 }, f)
    corner(track, 10)
    local knob = make("Frame", { Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = C.sub, BorderSizePixel = 0 }, track)
    corner(knob, 7)
    local function paint()
        local on = U.flags[key]
        tw(track, 0.2, { BackgroundColor3 = on and C.accent2 or C.row2 })
        tw(knob, 0.2, { Position = UDim2.fromOffset(on and 19 or 3, 3), BackgroundColor3 = on and C.text or C.sub })
    end
    local b = make("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, f)
    conn(b.MouseButton1Click:Connect(function()
        U.flags[key] = not U.flags[key]
        paint()
        if onChange then onChange(U.flags[key]) end
    end))
    paint()
end

local function slider(text, key, min, max, onChange)
    local f = row(54)
    make("TextLabel", { Text = text, Font = FONT, TextSize = 13, TextColor3 = C.text, BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -80, 0, 20), TextXAlignment = Enum.TextXAlignment.Left }, f)
    local val = make("TextLabel", { Text = tostring(U.flags[key]), Font = FONTB, TextSize = 13, TextColor3 = C.accent, BackgroundTransparency = 1,
        Position = UDim2.new(1, -64, 0, 6), Size = UDim2.fromOffset(50, 20), TextXAlignment = Enum.TextXAlignment.Right }, f)
    local bar = make("Frame", { Position = UDim2.new(0, 14, 0, 36), Size = UDim2.new(1, -28, 0, 6), BackgroundColor3 = C.row2, BorderSizePixel = 0 }, f)
    corner(bar, 3)
    local fill = make("Frame", { Size = UDim2.fromScale((U.flags[key] - min) / (max - min), 1), BackgroundColor3 = C.accent, BorderSizePixel = 0 }, bar)
    corner(fill, 3)
    local held = false
    local function set(x)
        local a = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        local v = math.floor(min + (max - min) * a + 0.5)
        U.flags[key] = v
        val.Text = tostring(v)
        fill.Size = UDim2.fromScale(a, 1)
        if onChange then onChange(v) end
    end
    local hit = make("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 26), Size = UDim2.new(1, 0, 0, 26) }, f)
    conn(hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then held = true set(i.Position.X) end
    end))
    conn(UIS.InputChanged:Connect(function(i)
        if held and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then set(i.Position.X) end
    end))
    conn(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then held = false end
    end))
end

local function humanoid()
    local ch = plr.Character
    return ch and ch:FindFirstChildOfClass("Humanoid")
end

local function notify(text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Pollenix", Text = text, Duration = 5 })
    end)
end

---------------------------------------------------------------- content
label("This game")
button("Scan this game", function(b)
    b.Text = "Scanning..."
    local ok, err = pcall(function() loadstring(game:HttpGet(BASE .. "universal_scan.lua"), "=universal_scan")() end)
    b.Text = ok and "Scan done — saved to Pollenix_dumps" or "Scan failed (F9)"
    if not ok then warn("[Pollenix] scan: " .. tostring(err)) end
    task.wait(4)
    b.Text = "Scan this game"
end)
button(("Copy IDs  ·  Place %d  ·  Game %d"):format(game.PlaceId, game.GameId), function(b)
    if setclipboard then
        setclipboard(("PlaceId = %d, GameId = %d"):format(game.PlaceId, game.GameId))
        b.Text = "Copied"
        task.wait(1.5)
        b.Text = ("Copy IDs  ·  Place %d  ·  Game %d"):format(game.PlaceId, game.GameId)
    end
end)

label("Movement")
slider("Walk speed", "ws", 16, 150, function(v)
    local h = humanoid()
    if h then h.WalkSpeed = v end
end)
toggle("Keep walk speed", "keepWs")
slider("Jump power", "jp", 50, 200, function(v)
    local h = humanoid()
    if h then h.UseJumpPower = true h.JumpPower = v end
end)
toggle("Infinite jump", "infJump")
toggle("Noclip", "noclip")

label("Session")
toggle("Anti AFK", "antiAfk")
button("Rejoin this server", function()
    local TPS = game:GetService("TeleportService")
    if #Players:GetPlayers() > 1 then TPS:TeleportToPlaceInstance(game.PlaceId, game.JobId, plr) else TPS:Teleport(game.PlaceId, plr) end
end)

---------------------------------------------------------------- loops
conn(RunService.Stepped:Connect(function()
    local ch = plr.Character
    if not ch then return end
    if U.flags.noclip then
        for _, p in ipairs(ch:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
        end
    end
    if U.flags.keepWs then
        local h = ch:FindFirstChildOfClass("Humanoid")
        if h and h.WalkSpeed ~= U.flags.ws then h.WalkSpeed = U.flags.ws end
    end
end))

conn(UIS.JumpRequest:Connect(function()
    if U.flags.infJump then
        local h = humanoid()
        if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))

conn(plr.Idled:Connect(function()
    if not U.flags.antiAfk then return end
    local VU = game:GetService("VirtualUser")
    VU:CaptureController()
    VU:ClickButton2(Vector2.new())
end))

conn(UIS.InputBegan:Connect(function(i, gp)
    if gp then return end
    if i.KeyCode == Enum.KeyCode.Semicolon then win.Visible = not win.Visible end
end))

function U.stop()
    for _, c in ipairs(U.conns) do pcall(function() c:Disconnect() end) end
    U.conns = {}
    pcall(function() gui:Destroy() end)
end
conn(closeBtn.MouseButton1Click:Connect(U.stop))

notify("Universal menu loaded — this game has no own script yet")
