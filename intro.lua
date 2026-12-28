-- intro.lua - Astra's star assembly over a softly lit violet backdrop.
-- Progress is driven by the loader. Only a successful load reaches 100%.
-- API: local I = Intro.new(); I.progress(p, text); I.finish(true) / I.finish(false, "why"); I.skip(); I.destroy()
return function(req)
local V = req("astra")
local C, make = V.C, V.make
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local plr = Players.LocalPlayer

local Intro = {}

local function tw(o, t, props, style, dir)
    local a = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
    a:Play(); return a
end
local function fadeTo(o, t, v)
    if o:IsA("ImageLabel") then return tw(o, t, { ImageTransparency = v }) end
    return tw(o, t, { BackgroundTransparency = math.max(v, 0.7) })
end

function Intro.new()
    local self = { alive = true }
    local gui = make("ScreenGui", { Name = "AstraSplash", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
    pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not gui.Parent then gui.Parent = plr:WaitForChild("PlayerGui") end
    self.gui = gui
    -- a re-inject removes this gui (loader cleans up AstraSplash): stop the animation with it
    gui.Destroying:Connect(function() if self.destroy then self.destroy() end end)

    -- Match the menu footprint, including its compact layout.
    local screen = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    local width = V.window.X - ((screen.X - 24) / V.window.X < 0.72 and V.rail or 0)
    local height = V.window.Y
    local card = make("CanvasGroup", { Size = UDim2.fromOffset(width, height), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        BackgroundColor3 = C.void, BorderSizePixel = 0, GroupTransparency = 1 }, gui)
    make("UICorner", { CornerRadius = UDim.new(0, 19) }, card)
    make("UIStroke", { Color = V.hex("39384D"), Thickness = 1 }, card)
    local fit = math.max(0.45, math.min(1, (screen.X - 24) / width, (screen.Y - 24) / height))
    local cardScale = make("UIScale", { Scale = fit * 0.96 }, card)
    tw(card, 0.35, { GroupTransparency = 0 }); tw(cardScale, 0.45, { Scale = fit })
    V.veil(card, gui, 0.21)
    local stage = make("Frame", { Size = UDim2.fromOffset(1280, 720), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 5 }, card)
    make("UIScale", { Scale = height / 720 }, stage)
    local MCX, MCY, MS = 640, 275, 160
    -- A quiet orbit around the mark. The small gold satellite moves with a
    -- native tween, independent of the loader's actual progress.
    local orbit = make("Frame", { Size = UDim2.fromOffset(272, 272), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(MCX, MCY), BackgroundTransparency = 1, Rotation = 32, ZIndex = 4 }, stage)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, orbit)
    make("UIStroke", { Color = C.lav, Transparency = 0.79, Thickness = 1 }, orbit)
    local satellite = make("Frame", { Size = UDim2.fromOffset(7, 7), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(1, 0.5), BackgroundColor3 = C.gold, BorderSizePixel = 0 }, orbit)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, satellite)
    V.glow(satellite, C.gold, 0.32, { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromScale(0.5, 0.5) })
    local spin = TweenService:Create(orbit, TweenInfo.new(12, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 392 })
    spin:Play()
    local halo = V.glow(stage, V.hex("7D4CFF"), 1, { Size = UDim2.fromOffset(MS * 2.6, MS * 2.6), Position = UDim2.fromOffset(MCX, MCY + 10), ZIndex = 5 })
    local mark = V.mark(stage, MS, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(MCX, MCY), ZIndex = 6 })
    for _, k in ipairs({ "ml", "mr", "v", "spark" }) do
        local p = mark[k]
        for _, d in ipairs({ p, table.unpack(p:GetDescendants()) }) do pcall(function() d.ZIndex = 6 end) end
    end
    mark.v.ZIndex = 7; mark.spark.ZIndex = 8
    local sparkGlow = V.glow(stage, V.hex("FFCC78"), 1, { Size = UDim2.fromOffset(MS * 0.55, MS * 0.55), Position = UDim2.fromOffset(MCX + MS * 0.34, MCY - MS * 0.32), ZIndex = 7 })
    local name = make("TextLabel", { Size = UDim2.fromOffset(400, 64), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(MCX, MCY + 161),
        BackgroundTransparency = 1, Text = "Astra", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.BuilderSansBold, TextSize = 56,
        TextTransparency = 1, ZIndex = 6 }, stage)
    -- progress: a narrow bar (centered under the wordmark) with the phase on the left, percent on the right
    local BW = 402
    local prog = make("CanvasGroup", { Size = UDim2.fromOffset(BW, 40), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(MCX, 580),
        BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 6 }, stage)
    local track = make("Frame", { Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.83, BorderSizePixel = 0, ZIndex = 6 }, prog)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
    local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 7 }, track)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
    make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, V.hex("845AF8")), ColorSequenceKeypoint.new(0.84, V.hex("D5C6FF")),
        ColorSequenceKeypoint.new(1, V.hex("FFE4A8")) }) }, fill)
    local tip = make("Frame", { Size = UDim2.fromOffset(6, 6), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
        BackgroundColor3 = V.hex("FFF1CF"), BorderSizePixel = 0, ZIndex = 8 }, fill)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, tip)
    local phase = make("TextLabel", { Size = UDim2.new(1, -60, 0, 24), Position = UDim2.fromOffset(0, 14), BackgroundTransparency = 1, Text = "Starting Astra",
        TextColor3 = V.hex("C3BFD8"), Font = Enum.Font.BuilderSansMedium, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 }, prog)
    local pct = make("TextLabel", { Size = UDim2.new(0, 60, 0, 24), Position = UDim2.new(1, -60, 0, 14), BackgroundTransparency = 1, Text = "0%",
        TextColor3 = V.hex("E1DBFF"), Font = Enum.Font.BuilderSansMedium, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 6 }, prog)
    -- skip: leaves only a small status chip (the load itself always runs to the end)
    local skipBtn = make("TextButton", { Size = UDim2.fromOffset(100, 30), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -22, 1, -18),
        BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.955, Text = "Skip intro", TextColor3 = V.hex("C2B9DE"),
        Font = Enum.Font.BuilderSansMedium, TextSize = 14, AutoButtonColor = false, ZIndex = 20 }, card)
    make("UICorner", { CornerRadius = UDim.new(0, 7) }, skipBtn)
    local closeBtn   -- shown only on an error

    -- the small chip after Skip intro
    local chip
    local function chipText()
        if chip then chip.lbl.Text = phase.Text .. "   " .. pct.Text end
    end

    -- assembly (times from the reference video): wings fly in at 110 ms, V drops at 390 ms, the name at 700 ms,
    -- the star lights at 830 ms, complete at ~1.4 s. After that only the sky and the bar move.
    for _, k in ipairs({ "ml", "mr", "v", "spark" }) do
        if mark[k]:IsA("ImageLabel") then mark[k].ImageTransparency = 1 end
    end
    local function show(layer, t)
        if layer:IsA("ImageLabel") then tw(layer, t, { ImageTransparency = 0 })
        else for _, d in ipairs(layer:GetDescendants()) do if d:IsA("Frame") then d.BackgroundTransparency = 1; tw(d, t, { BackgroundTransparency = 0 }) end end end
    end
    mark.ml.Position = UDim2.new(0.5, -70, 0.5, 6); mark.mr.Position = UDim2.new(0.5, 70, 0.5, 6)
    mark.v.Position = UDim2.new(0.5, 0, 0.5, -80)
    mark.spark.Size = UDim2.fromScale(0.2, 0.2); mark.spark.Position = UDim2.new(0.5, 0, 0.5, -48)
    if not mark.image then for _, k in ipairs({ "ml", "mr", "v", "spark" }) do for _, d in ipairs(mark[k]:GetDescendants()) do if d:IsA("Frame") then d.BackgroundTransparency = 1 end end end end
    local seq = {}
    seq[#seq + 1] = task.delay(0.11, function()
        if not self.alive then return end
        show(mark.ml, 0.45); show(mark.mr, 0.45)
        tw(mark.ml, 0.5, { Position = UDim2.fromScale(0.5, 0.5) }); tw(mark.mr, 0.5, { Position = UDim2.fromScale(0.5, 0.5) })
        fadeTo(halo, 1.2, 0.62)
    end)
    seq[#seq + 1] = task.delay(0.39, function()
        if not self.alive then return end
        show(mark.v, 0.4); tw(mark.v, 0.5, { Position = UDim2.fromScale(0.5, 0.5) })
    end)
    seq[#seq + 1] = task.delay(0.58, function() if self.alive then tw(prog, 0.45, { GroupTransparency = 0 }) end end)
    seq[#seq + 1] = task.delay(0.7, function()
        if not self.alive then return end
        name.Position = UDim2.fromOffset(MCX, MCY + 174)
        tw(name, 0.45, { TextTransparency = 0, Position = UDim2.fromOffset(MCX, MCY + 161) })
    end)
    seq[#seq + 1] = task.delay(0.83, function()
        if not self.alive then return end
        show(mark.spark, 0.3)
        tw(mark.spark, 0.55, { Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Back)
        fadeTo(sparkGlow, 0.4, 0.45)
    end)

    local shownP = 0
    function self.progress(p, text)
        if not self.alive then return end
        p = math.clamp(tonumber(p) or 0, 0, self.done and 1 or 0.99)   -- 100 % only after a successful finish
        shownP = math.max(shownP, p)
        if text then phase.Text = text end
        pct.Text = string.format("%d%%", math.floor(shownP * 100 + 0.5))
        tw(fill, 0.35, { Size = UDim2.fromScale(shownP, 1) })
        chipText()
    end

    function self.destroy()
        if not self.alive then return end
        self.alive = false
        spin:Cancel()
        for _, th in ipairs(seq) do pcall(task.cancel, th) end
        pcall(function() gui:Destroy() end)
    end

    function self.skip()
        if not self.alive or chip then return end
        -- only the picture goes: a small chip keeps showing the load until it's done
        spin:Cancel()
        card.Visible = false
        local f = make("Frame", { Size = UDim2.fromOffset(260, 34), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24),
            BackgroundColor3 = C.nav, BorderSizePixel = 0 }, gui)
        make("UICorner", { CornerRadius = UDim.new(0, 10) }, f)
        make("UIStroke", { Color = C.line, Thickness = 1 }, f)
        local lbl = make("TextLabel", { Size = UDim2.new(1, -24, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = "",
            TextColor3 = C.sub, Font = Enum.Font.BuilderSansMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, f)
        chip = { frame = f, lbl = lbl }
        chipText()
        if closeBtn then closeBtn.Parent = f; closeBtn.Position = UDim2.new(1, -8, 0.5, 0); closeBtn.AnchorPoint = Vector2.new(1, 0.5) end
    end
    skipBtn.MouseButton1Click:Connect(self.skip)

    -- ok: Ready 100 % then fade out. not ok: a readable error stays with a Close button.
    function self.finish(ok, why)
        if not self.alive then return end
        if ok then
            self.done = true
            self.progress(1, "Ready")
            task.delay(0.35, function()
                if not self.alive then return end
                self.leaving = true
                tw(card, 0.4, { GroupTransparency = 1 })
                if chip then tw(chip.frame, 0.3, { BackgroundTransparency = 1 }); chip.lbl.Visible = false end
                skipBtn.Visible = false
                task.delay(0.45, self.destroy)
            end)
        else
            phase.Text = tostring(why or "Couldn't load the menu (see F9)")
            phase.TextColor3 = V.hex("FF9D9D")
            phase.Size = UDim2.new(1, 0, 0, 36); phase.TextWrapped = true
            pct.Visible = false
            skipBtn.Visible = false
            closeBtn = make("TextButton", { Size = UDim2.fromOffset(90, 30), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56),
                BackgroundColor3 = C.accent, Text = "Close", TextColor3 = V.hex("1B132E"), Font = Enum.Font.BuilderSansBold, TextSize = 13,
                AutoButtonColor = true, ZIndex = 9 }, prog)
            make("UICorner", { CornerRadius = UDim.new(0, 9) }, closeBtn)
            prog.Size = UDim2.fromOffset(BW, 96)
            closeBtn.MouseButton1Click:Connect(self.destroy)
            if chip then chipText(); closeBtn.Parent = chip.frame; closeBtn.Size = UDim2.fromOffset(60, 24); closeBtn.Position = UDim2.new(1, -6, 0.5, 0); closeBtn.AnchorPoint = Vector2.new(1, 0.5) end
        end
    end

    return self
end

return Intro
end
