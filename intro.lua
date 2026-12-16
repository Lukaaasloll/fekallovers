-- intro.lua - Vesper loading screen ("Shooting stars"): the VM mark assembles over a night sky while the
-- modules load. The bar shows the loader's real progress; Ready / 100 % only after a successful load.
-- API: local I = Intro.new(); I.progress(p, text); I.finish(true) / I.finish(false, "why"); I.skip(); I.destroy()
return function(req)
local V = req("vesper")
local C, make = V.C, V.make
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local plr = Players.LocalPlayer

local Intro = {}

local function tw(o, t, props, style, dir)
    local a = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
    a:Play(); return a
end
local function alpha(o, t)   -- an ImageLabel or a Frame, whichever it is
    if o:IsA("ImageLabel") then o.ImageTransparency = t else o.BackgroundTransparency = t end
end
local function fadeTo(o, t, v)
    if o:IsA("ImageLabel") then return tw(o, t, { ImageTransparency = v }) end
    return tw(o, t, { BackgroundTransparency = math.max(v, 0.7) })
end

function Intro.new()
    local self = { alive = true }
    local conns = {}
    local gui = make("ScreenGui", { Name = "PollenixSplash", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
    pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not gui.Parent then gui.Parent = plr:WaitForChild("PlayerGui") end
    self.gui = gui
    -- a re-inject removes this gui (loader cleans up PollenixSplash): stop the sky loop with it
    gui.Destroying:Connect(function() if self.destroy then self.destroy() end end)

    -- not the whole screen: the intro plays in the menu's own window (1060 x 686, scaled like the menu,
    -- rounded like it), and the menu then appears in the same spot
    local screen = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    local card = make("CanvasGroup", { Size = UDim2.fromOffset(1060, 686), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        BackgroundColor3 = C.void, BorderSizePixel = 0, GroupTransparency = 1 }, gui)
    make("UICorner", { CornerRadius = UDim.new(0, 22) }, card)
    make("UIStroke", { Color = V.hex("39384D"), Thickness = 1 }, card)
    local fit = math.max(0.45, math.min(1, (screen.X - 24) / 1060, (screen.Y - 24) / 686))
    local cardScale = make("UIScale", { Scale = fit * 0.96 }, card)
    tw(card, 0.35, { GroupTransparency = 0 }); tw(cardScale, 0.45, { Scale = fit })
    local sky = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.void, BorderSizePixel = 0 }, card)
    local vp = Vector2.new(1060, 686)
    local s = math.min(vp.X / 1280, vp.Y / 720)
    local cx, cy = vp.X / 2, vp.Y * 0.44
    V.glow(sky, C.haze2, 0.05, { Size = UDim2.fromOffset(vp.X * 1.5, vp.Y * 1.35), Position = UDim2.fromOffset(cx, cy) })
    V.glow(sky, C.haze, 0.1, { Size = UDim2.fromOffset(720 * s, 560 * s), Position = UDim2.fromOffset(cx, cy) })
    V.glow(sky, V.hex("27154B"), 0.55, { Size = UDim2.fromOffset(vp.X * 0.7, vp.Y * 0.7), Position = UDim2.fromOffset(vp.X * 0.12, vp.Y * 0.9) })
    V.glow(sky, V.hex("1A245B"), 0.6, { Size = UDim2.fromOffset(vp.X * 0.7, vp.Y * 0.7), Position = UDim2.fromOffset(vp.X * 0.96, 0) })

    -- the ambient stars: one fixed pool, pulsing slowly and independently (nothing is created after this)
    local rng = Random.new()
    local stars = {}
    local glowId, sparkId = V.asset("glow.png"), V.asset("sparkle.png")
    local palette = { Color3.new(1, 1, 1), C.lav, V.hex("D9CCFF"), C.gold }
    local n = math.clamp(math.floor(vp.X * vp.Y / 16000), 60, 140)
    for i = 1, n do
        local big = i <= 10
        local size = big and rng:NextNumber(10, 18) * s or rng:NextNumber(1.2, 3.2) * math.max(0.8, s)
        local col = big and C.gold or palette[rng:NextInteger(1, #palette)]
        local x, y = rng:NextNumber(0, vp.X), rng:NextNumber(0, vp.Y)
        local st = { base = rng:NextNumber(0.05, 0.55), amp = rng:NextNumber(0.15, 0.4), speed = rng:NextNumber(0.35, 1.1), phase = rng:NextNumber(0, 6.28) }
        if big then
            st.halo = V.glow(sky, col, 0.6, { Size = UDim2.fromOffset(size * 4, size * 4), Position = UDim2.fromOffset(x, y) })
            if sparkId then
                st.dot = make("ImageLabel", { BackgroundTransparency = 1, Image = sparkId, ImageColor3 = V.hex("FFF2B6"), AnchorPoint = Vector2.new(0.5, 0.5),
                    Size = UDim2.fromOffset(size, size), Position = UDim2.fromOffset(x, y) }, sky)
            end
        elseif i % 7 == 0 and glowId then
            st.halo = V.glow(sky, col, 0.75, { Size = UDim2.fromOffset(size * 6, size * 6), Position = UDim2.fromOffset(x, y) })
        end
        if not st.dot then
            st.dot = make("Frame", { BackgroundColor3 = col, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(size, size), Position = UDim2.fromOffset(x, y) }, sky)
            make("UICorner", { CornerRadius = UDim.new(1, 0) }, st.dot)
        end
        stars[i] = st
    end

    -- shooting stars: a pool of three, flying from the upper right down to the left at ~43 degrees,
    -- gold and lavender in turn, never across the name / progress text
    local ANG = math.rad(43)
    local dir = Vector2.new(-math.cos(ANG), math.sin(ANG))         -- travel direction (screen y is down)
    local meteors = {}
    for i = 1, 3 do
        local m = { busy = false }
        m.trail = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
            Rotation = -43, Visible = false, ZIndex = 2 }, sky)
        make("UICorner", { CornerRadius = UDim.new(1, 0) }, m.trail)
        m.grad = make("UIGradient", {}, m.trail)
        m.head = V.glow(sky, Color3.new(1, 1, 1), 0.2, { Size = UDim2.fromOffset(16 * s, 16 * s), Visible = false, ZIndex = 3 })
        meteors[i] = m
    end
    local textBox = { x1 = cx - 190 * s, x2 = cx + 190 * s, y1 = cy + 95 * s, y2 = vp.Y * 0.9 }
    local function crossesText(a, b)
        for k = 0, 20 do
            local p = a:Lerp(b, k / 20)
            if p.X > textBox.x1 and p.X < textBox.x2 and p.Y > textBox.y1 and p.Y < textBox.y2 then return true end
        end
        return false
    end
    local gold = false
    local function launch(m)
        local len = rng:NextNumber(420, 560) * s
        local a, b
        for _ = 1, 8 do
            a = Vector2.new(rng:NextNumber(vp.X * 0.25, vp.X * 1.05), rng:NextNumber(-vp.Y * 0.05, vp.Y * 0.55))
            b = a + dir * len
            if not crossesText(a, b) then break end
            a = nil
        end
        if not a then return end
        gold = not gold
        local col = gold and V.hex("FFDC8C") or V.hex("C5AFFF")
        m.grad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.26, col),
            ColorSequenceKeypoint.new(1, gold and V.hex("EA98FF") or V.hex("825AFF")) })
        m.grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.35), NumberSequenceKeypoint.new(1, 1) })
        pcall(function() m.head.ImageColor3 = col end)
        m.busy, m.t0, m.life, m.a, m.b = true, os.clock(), rng:NextNumber(1.3, 1.7), a, b
        m.tail = rng:NextNumber(110, 170) * s
        m.trail.Size = UDim2.fromOffset(m.tail, math.max(1.5, 2.2 * s))
        m.trail.Visible, m.head.Visible = true, true
    end

    -- the stage: logo + name + progress laid out on the 1280 x 720 reference, scaled to fit
    local stage = make("Frame", { Size = UDim2.fromOffset(1280, 720), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        BackgroundTransparency = 1, ZIndex = 5 }, sky)
    make("UIScale", { Scale = s }, stage)
    local MCX, MCY, MS = 640, 720 * 0.44, 174
    local halo = V.glow(stage, V.hex("7D4CFF"), 1, { Size = UDim2.fromOffset(MS * 2.6, MS * 2.6), Position = UDim2.fromOffset(MCX, MCY + 10), ZIndex = 5 })
    local mark = V.mark(stage, MS, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(MCX, MCY), ZIndex = 6 })
    for _, k in ipairs({ "ml", "mr", "v", "spark" }) do
        local p = mark[k]
        for _, d in ipairs({ p, table.unpack(p:GetDescendants()) }) do pcall(function() d.ZIndex = 6 end) end
    end
    mark.v.ZIndex = 7; mark.spark.ZIndex = 8
    local sparkGlow = V.glow(stage, V.hex("FFCC78"), 1, { Size = UDim2.fromOffset(MS * 0.55, MS * 0.55), Position = UDim2.fromOffset(MCX, MCY - MS * 0.29), ZIndex = 7 })
    local name = make("TextLabel", { Size = UDim2.fromOffset(400, 64), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(MCX, MCY + MS / 2 + 34),
        BackgroundTransparency = 1, Text = "Vesper", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 56,
        TextTransparency = 1, ZIndex = 6 }, stage)
    -- progress: a narrow bar (24 % of the reference width) with the phase on the left, percent on the right
    local BW = 1280 * 0.24
    local prog = make("CanvasGroup", { Size = UDim2.fromOffset(BW, 40), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(MCX, 720 * 0.845),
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
    local phase = make("TextLabel", { Size = UDim2.new(1, -60, 0, 18), Position = UDim2.fromOffset(0, 14), BackgroundTransparency = 1, Text = "Good to see you again...",
        TextColor3 = V.hex("C3BFD8"), Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 }, prog)
    local pct = make("TextLabel", { Size = UDim2.new(0, 60, 0, 18), Position = UDim2.new(1, -60, 0, 14), BackgroundTransparency = 1, Text = "0%",
        TextColor3 = V.hex("E1DBFF"), Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 6 }, prog)
    -- skip: leaves only a small status chip (the load itself always runs to the end)
    local skipBtn = make("TextButton", { Size = UDim2.fromOffset(100, 30), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -22, 1, -18),
        BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.955, Text = "Skip intro", TextColor3 = V.hex("C2B9DE"),
        Font = Enum.Font.GothamMedium, TextSize = 12, AutoButtonColor = false, ZIndex = 20 }, card)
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
        name.Position = UDim2.fromOffset(MCX, MCY + MS / 2 + 42)
        tw(name, 0.45, { TextTransparency = 0, Position = UDim2.fromOffset(MCX, MCY + MS / 2 + 34) })
    end)
    seq[#seq + 1] = task.delay(0.83, function()
        if not self.alive then return end
        show(mark.spark, 0.3)
        tw(mark.spark, 0.55, { Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Back)
        fadeTo(sparkGlow, 0.4, 0.45)
    end)

    -- one RenderStepped for the sky: star pulses (every other frame) and the meteors
    local t0, frame, nextLaunch = os.clock(), 0, os.clock() + 0.3
    conns[#conns + 1] = RunService.RenderStepped:Connect(function()
        if not self.alive or self.leaving then return end
        local t = os.clock() - t0
        frame = frame + 1
        if frame % 2 == 0 then
            for _, st in ipairs(stars) do
                local a = st.base + st.amp * (0.5 + 0.5 * math.sin(t * st.speed + st.phase))
                alpha(st.dot, math.clamp(a, 0, 0.95))
                if st.halo then alpha(st.halo, math.clamp(0.55 + a * 0.45, 0, 1)) end
            end
        end
        local active = 0
        for _, m in ipairs(meteors) do
            if m.busy then
                local k = (os.clock() - m.t0) / m.life
                if k >= 1 then
                    m.busy = false; m.trail.Visible = false; m.head.Visible = false
                else
                    active = active + 1
                    local head = m.a:Lerp(m.b, k)
                    local fade = math.min(1, k / 0.15, (1 - k) / 0.3)
                    local c = head - dir * (m.tail / 2)
                    m.trail.Position = UDim2.fromOffset(c.X, c.Y)
                    m.trail.BackgroundTransparency = 1 - fade
                    m.head.Position = UDim2.fromOffset(head.X, head.Y)
                    alpha(m.head, 1 - fade * 0.85)
                end
            end
        end
        if os.clock() >= nextLaunch then
            local want = (rng:NextNumber() < 0.25) and 3 or 2
            if active < want then
                for _, m in ipairs(meteors) do if not m.busy then launch(m) break end end
            end
            nextLaunch = os.clock() + rng:NextNumber(0.45, 0.8)
        end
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
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        for _, th in ipairs(seq) do pcall(task.cancel, th) end
        pcall(function() gui:Destroy() end)
    end

    function self.skip()
        if not self.alive or chip then return end
        -- only the picture goes: a small chip keeps showing the load until it's done
        card.Visible = false
        local f = make("Frame", { Size = UDim2.fromOffset(260, 34), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24),
            BackgroundColor3 = C.nav, BorderSizePixel = 0 }, gui)
        make("UICorner", { CornerRadius = UDim.new(0, 10) }, f)
        make("UIStroke", { Color = C.line, Thickness = 1 }, f)
        local lbl = make("TextLabel", { Size = UDim2.new(1, -24, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, Text = "",
            TextColor3 = C.sub, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, f)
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
            self.progress(1, "Ready - have a sweet session")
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
                BackgroundColor3 = C.accent, Text = "Close", TextColor3 = V.hex("1B132E"), Font = Enum.Font.GothamBold, TextSize = 13,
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
