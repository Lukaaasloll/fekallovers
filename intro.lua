-- intro.lua - dim the game, reveal Astra's star above its name, then gently pulse.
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
    local started=os.clock()
    local afterFinish
    local gui = make("ScreenGui", { Name = "AstraSplash", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
    pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not gui.Parent then gui.Parent = plr:WaitForChild("PlayerGui") end
    self.gui = gui
    -- a re-inject removes this gui (loader cleans up AstraSplash): stop the animation with it
    gui.Destroying:Connect(function() if self.destroy then self.destroy() end end)

    local backdrop=make("Frame",{Name="Backdrop",Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(0,0,0),
        BackgroundTransparency=1,BorderSizePixel=0,Active=true,ZIndex=1},gui)
    local dim=tw(backdrop,0.35,{BackgroundTransparency=0.28},Enum.EasingStyle.Sine)

    -- Match the menu footprint, including its compact layout.
    local screen = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    local width = V.window.X - ((screen.X - 24) / V.window.X < 0.72 and V.rail or 0)
    local height = V.window.Y
    local card = make("CanvasGroup", { Name="LoadingCard",Size = UDim2.fromOffset(width, height), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        BackgroundTransparency=1,BorderSizePixel = 0, GroupTransparency = 1,ZIndex=2 }, gui)
    local fit = math.max(0.45, math.min(1, (screen.X - 24) / width, (screen.Y - 24) / height))
    local cardScale = make("UIScale", { Scale = fit * 0.96 }, card)
    tw(card, 0.35, { GroupTransparency = 0 }); tw(cardScale, 0.45, { Scale = fit })
    local stage = make("Frame", { Size = UDim2.fromOffset(1280, 720), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 5 }, card)
    make("UIScale", { Scale = height / 720 }, stage)
    local brand=make("CanvasGroup",{Name="AstraBrand",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
        GroupTransparency=0,ZIndex=6},stage)
    local MCX, MCY, MS = 640, 230, 160
    local halo = V.glow(brand, C.accent, 1, { Size = UDim2.fromOffset(MS * 2.6, MS * 2.6), Position = UDim2.fromOffset(MCX, MCY + 10), ZIndex = 5 })
    local mark = V.mark(brand, MS, { Name="Star",AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(MCX, MCY), ZIndex = 6 })
    for _, k in ipairs({ "ml", "mr", "v", "spark" }) do
        local p = mark[k]
        for _, d in ipairs({ p, table.unpack(p:GetDescendants()) }) do pcall(function() d.ZIndex = 6 end) end
    end
    mark.v.ZIndex = 7; mark.spark.ZIndex = 8
    local markScale=make("UIScale",{Scale=0.84},mark.frame)
    mark.frame.Rotation=-7
    local nameY=MCY+MS/2+38
    local name = make("TextLabel", { Name="AstraName",Size=UDim2.fromOffset(400,90),AnchorPoint=Vector2.new(0.5,0),
        Position=UDim2.fromOffset(MCX,nameY),BackgroundTransparency=1,Text="Astra",TextColor3=Color3.new(1,1,1),
        TextStrokeColor3=C.lav,TextStrokeTransparency=0.88,
        Font=Enum.Font.BuilderSansBold,TextSize=64,TextTransparency=1,TextXAlignment=Enum.TextXAlignment.Center,ZIndex=6 },brand)
    -- One slow pulse keeps the star and name synchronized without flashing black.
    local pulse=TweenService:Create(brand,TweenInfo.new(1.15,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),
        {GroupTransparency=0.24})
    local logoLight=make("UIGradient",{Color=ColorSequence.new(C.lav,C.text),Offset=Vector2.new(-0.3,0)},mark.v)
    local spin=TweenService:Create(logoLight,TweenInfo.new(3.2,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),
        {Offset=Vector2.new(0.3,0)})
    spin:Play()
    -- progress: a narrow bar (centered under the wordmark) with the phase on the left, percent on the right
    local BW = 402
    local prog = make("CanvasGroup", { Size = UDim2.fromOffset(BW, 40), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 510),
        BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 6 }, stage)
    local track = make("Frame", { Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.83, BorderSizePixel = 0, ZIndex = 6 }, prog)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
    local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 7 }, track)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
    local fillGradient=make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, V.hex("8975C0")), ColorSequenceKeypoint.new(0.66, C.lav),
        ColorSequenceKeypoint.new(1, C.text) }),Offset=Vector2.new(-0.2,0) }, fill)
    local shine=TweenService:Create(fillGradient,TweenInfo.new(2.5,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),
        {Offset=Vector2.new(0.2,0)})
    shine:Play()
    local tip = make("Frame", { Size = UDim2.fromOffset(6, 6), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
        BackgroundColor3 = C.text, BorderSizePixel = 0, ZIndex = 8 }, fill)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, tip)
    local phase = make("TextLabel", { Size = UDim2.new(1, -60, 0, 24), Position = UDim2.fromOffset(0, 14), BackgroundTransparency = 1, Text = "Starting Astra",
        TextColor3 = C.sub, Font = Enum.Font.BuilderSansMedium, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 }, prog)
    local pct = make("TextLabel", { Size = UDim2.new(0, 60, 0, 24), Position = UDim2.new(1, -60, 0, 14), BackgroundTransparency = 1, Text = "0%",
        TextColor3 = C.text, Font = Enum.Font.BuilderSansMedium, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 6 }, prog)
    -- skip: leaves only a small status chip (the load itself always runs to the end)
    local skipBtn = make("TextButton", { Size = UDim2.fromOffset(100, 30), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -22, 1, -18),
        BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.955, Text = "Skip intro", TextColor3 = C.sub,
        Font = Enum.Font.BuilderSansMedium, TextSize = 14, AutoButtonColor = false, ZIndex = 20 }, card)
    make("UICorner", { CornerRadius = UDim.new(0, 7) }, skipBtn)
    local closeBtn   -- shown only on an error

    -- the small chip after Skip intro
    local chip
    local function chipText()
        if chip then chip.lbl.Text = phase.Text .. "   " .. pct.Text end
    end

    -- The hollow star resolves first; its wordmark follows with a short, soft reveal.
    for _, k in ipairs({ "ml", "mr", "v", "spark" }) do
        if mark[k]:IsA("ImageLabel") then mark[k].ImageTransparency = 1 end
    end
    local function show(layer, t)
        if layer:IsA("ImageLabel") then tw(layer, t, { ImageTransparency = 0 })
        else for _, d in ipairs(layer:GetDescendants()) do if d:IsA("Frame") then d.BackgroundTransparency = 1; tw(d, t, { BackgroundTransparency = 0 }) end end end
    end
    mark.spark.Size = UDim2.fromScale(0.8, 0.8)
    if not mark.image then for _, k in ipairs({ "ml", "mr", "v", "spark" }) do for _, d in ipairs(mark[k]:GetDescendants()) do if d:IsA("Frame") then d.BackgroundTransparency = 1 end end end end
    local seq = {}
    seq[#seq + 1] = task.delay(0.08, function()
        if not self.alive then return end
        show(mark.ml, 0.45); show(mark.mr, 0.45)
        tw(markScale,0.8,{Scale=1},Enum.EasingStyle.Sine)
        tw(mark.frame,0.8,{Rotation=0},Enum.EasingStyle.Sine)
        fadeTo(halo, 1.2, 0.7)
    end)
    seq[#seq + 1] = task.delay(0.2, function()
        if not self.alive then return end
        show(mark.v, 0.45)
    end)
    seq[#seq + 1] = task.delay(0.3, function() if self.alive then tw(prog, 0.45, { GroupTransparency = 0 }) end end)
    seq[#seq + 1] = task.delay(0.32, function()
        if not self.alive then return end
        name.Position = UDim2.fromOffset(MCX, nameY + 12)
        tw(name, 0.45, { TextTransparency = 0, Position = UDim2.fromOffset(MCX, nameY) })
    end)
    seq[#seq + 1] = task.delay(0.46, function()
        if not self.alive then return end
        show(mark.spark, 0.3)
        tw(mark.spark, 0.65, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Sine)
    end)
    seq[#seq+1]=task.delay(0.82,function()
        if self.alive and not chip and not self.leaving and not self.failed then pulse:Play() end
    end)

    local function stopMotion()
        spin:Cancel(); shine:Cancel(); pulse:Cancel()
    end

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
        stopMotion()
        dim:Cancel()
        for _, th in ipairs(seq) do pcall(task.cancel, th) end
        pcall(function() gui:Destroy() end)
        if self.done and afterFinish then
            local callback=afterFinish; afterFinish=nil
            callback()
        end
    end

    function self.skip()
        if not self.alive or chip then return end
        -- only the picture goes: a small chip keeps showing the load until it's done
        stopMotion()
        dim:Cancel()
        backdrop.Visible=false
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
    function self.finish(ok, why, onFinished)
        if not self.alive then if ok and onFinished then onFinished() end; return end
        if ok then
            afterFinish=onFinished
            self.done = true
            self.progress(1, "Ready")
            -- Cached loads still show the reveal; Skip always removes the dim immediately.
            local hold=chip and 0.1 or math.max(0.35,2-(os.clock()-started))
            task.delay(hold, function()
                if not self.alive then return end
                self.leaving = true
                stopMotion()
                tw(card, 0.4, { GroupTransparency = 1 })
                tw(backdrop,0.4,{BackgroundTransparency=1},Enum.EasingStyle.Sine)
                if chip then tw(chip.frame, 0.3, { BackgroundTransparency = 1 }); chip.lbl.Visible = false end
                skipBtn.Visible = false
                task.delay(0.45, self.destroy)
            end)
        else
            self.failed=true
            stopMotion()
            brand.GroupTransparency=0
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
