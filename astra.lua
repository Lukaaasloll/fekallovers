-- astra.lua - Astra colours, star mark, and shared intro/menu assets.
-- Images are the repo's own files in assets/astra/, cached in the executor workspace and shown with
-- getcustomasset (no Roblox asset ids). Without getcustomasset everything falls back to plain frames.
return function(req)
local V = {}

local function hex(h) return Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16)) end
V.hex = hex
V.C = {
    void = hex("07080B"), haze = hex("22202D"), haze2 = hex("101116"),
    panel = hex("0C0D12"), nav = hex("12131A"), card = hex("171820"), line = hex("35333F"),
    text = hex("F0EFF7"), sub = hex("A09CAA"), accent = hex("B9AAE8"), honey = hex("F3CC8F"), live = hex("8DE7D0"),
    wingA = hex("E2D9F5"), wingB = hex("9B87C8"), lav = hex("CDC1EC"), gold = hex("B9AAE8"),
}

local BASE = (getgenv and (getgenv().AstraBase or (getgenv().AstraHub and getgenv().AstraHub.base)))
    or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
local DIR = "Astra_assets/astra5/"     -- bump the folder name when an image changes
local cache = {}
-- content id for one of the images, or nil (no getcustomasset / download failed)
function V.asset(name)
    if cache[name] ~= nil then return cache[name] or nil end
    local id = false
    pcall(function()
        if not (getcustomasset and writefile and isfile) then return end
        local path = DIR .. name
        if not isfile(path) then
            pcall(function() if makefolder then makefolder("Astra_assets"); makefolder("Astra_assets/astra5") end end)
            local body = game:HttpGet(BASE .. "assets/astra/" .. name)
            if type(body) ~= "string" or #body < 64 or body:sub(1, 1) == "<" or body:find("^404") then return end
            writefile(path, body)
        end
        local cid = getcustomasset(path)
        if type(cid) == "string" and #cid > 0 then id = cid end
    end)
    cache[name] = id
    return id or nil
end

local function make(class, props, parent)
    local x = Instance.new(class)
    for k, v in pairs(props or {}) do x[k] = v end
    if parent then x.Parent = parent end
    return x
end
V.make = make

V.window = Vector2.new(896, 570)
V.rail = 183

-- Group control refreshes by the enclosing page, even for nested sections.
function V.refreshers()
    local groups = {}
    local function add(row, update)
        local page = row:FindFirstAncestorWhichIsA("ScrollingFrame")
        if not page then return end
        groups[page] = groups[page] or {}
        groups[page][row] = update
    end
    local function run(page)
        if not page or not page.Visible or not groups[page] then return end
        for row, update in pairs(groups[page]) do
            if row.Parent then pcall(update) else groups[page][row]=nil end
        end
    end
    return add,run
end

-- Sweep light over the constellation artwork without a render-step loop.
function V.wave(img, page, window, gui, cfg)
    local shade = hex("C2BBD1")
    local gradient = make("UIGradient", {
        Name = "VKeep", Offset = Vector2.new(-0.12, 0),
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, shade), ColorSequenceKeypoint.new(0.60, shade),
            ColorSequenceKeypoint.new(0.78, hex("FFFFFF")), ColorSequenceKeypoint.new(1, shade),
        }),
        -- Keep the left edge invisible even at the leftmost offset.
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.13, 1),
            NumberSequenceKeypoint.new(0.53, 0.65), NumberSequenceKeypoint.new(0.68, 0),
            NumberSequenceKeypoint.new(1, 0),
        }),
    }, img)
    local sweep = game:GetService("TweenService"):Create(gradient,
        TweenInfo.new(5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
        {Offset = Vector2.new(0.12, 0)})
    local running = false
    local function sync()
        local visible = gui.Enabled and window.Visible and page.Visible and not cfg.flags.savecpu
            and img.AbsolutePosition.Y + img.AbsoluteSize.Y > page.AbsolutePosition.Y
        if visible == running then return end
        running = visible
        if visible then sweep:Play() else sweep:Pause() end
    end
    local connections = {
        gui:GetPropertyChangedSignal("Enabled"):Connect(sync),
        window:GetPropertyChangedSignal("Visible"):Connect(sync),
        page:GetPropertyChangedSignal("Visible"):Connect(sync),
        page:GetPropertyChangedSignal("CanvasPosition"):Connect(sync),
    }
    img.Destroying:Connect(function()
        for _, connection in ipairs(connections) do connection:Disconnect() end
        sweep:Destroy()
    end)
    sync()
    return sync
end

-- A short last section may never reach the top edge of its scroll view.
function V.activeSection(keys, anchors, page)
    if page.CanvasPosition.Y <= 0 then return nil end
    if page.CanvasPosition.Y + page.AbsoluteWindowSize.Y >= page.AbsoluteCanvasSize.Y - 1 then
        return keys[#keys]
    end
    local edge = page.AbsolutePosition.Y + page.AbsoluteWindowSize.Y * 0.14
    for i = #keys, 1, -1 do
        local anchor = anchors[keys[i]]
        if anchor.AbsolutePosition.Y <= edge then return keys[i] end
    end
end

-- Keep exact names above prefixes and substrings, even for "autofarm".
-- A context match also accepts "planters harvest" or "harvest planters".
function V.search(entries, query, limit)
    local function compact(s) return (s:lower():gsub("[%s_%-]", "")) end
    local q = compact(query)
    if q == "" then return {} end
    local words = {}
    for word in query:lower():gmatch("[^%s_%-]+") do words[#words + 1] = word end
    local buckets = {{}, {}, {}, {}}
    for _, h in ipairs(entries) do
        local name = compact(h.text)
        local pos = name:find(q, 1, true)
        local rank
        if name == q then rank = 1
        elseif pos == 1 then rank = 2
        elseif pos then rank = 3
        elseif #words > 1 then
            local path = compact(h.page .. " / " .. (h.group or ""))
            local matches, inName = true, false
            for _, word in ipairs(words) do
                if name:find(word, 1, true) then inName = true
                elseif not path:find(word, 1, true) then matches = false; break end
            end
            if matches and inName then rank = 4 end
        end
        if rank then table.insert(buckets[rank], h) end
    end
    local results, seen = {}, {}
    for _, bucket in ipairs(buckets) do
        for _, h in ipairs(bucket) do
            local key = h.page .. "|" .. (h.group or "") .. "|" .. compact(h.text)
            if not seen[key] then
                seen[key] = true
                results[#results + 1] = h
                if #results >= limit then return results end
            end
        end
    end
    return results
end

-- Native stars replace the old animated texture sheet. Hidden windows and
-- performance mode pause the six twinkles; destroying the GUI releases them.
function V.veil(window, gui, transparency, cfg)
    local veil=make("Frame",{Name="AstraSky",BackgroundColor3=V.C.haze2,
        BackgroundTransparency=transparency or 0.3,Size=UDim2.fromScale(1,1),
        BorderSizePixel=0,ClipsDescendants=true,ZIndex=0},window)
    make("UICorner",{CornerRadius=UDim.new(0,19)},veil)
    make("UIGradient",{Color=ColorSequence.new(V.C.haze,V.C.void),Rotation=24},veil)
    local tweens={}
    for i=1,28 do
        local x,y=(i*37%97)/100,(i*53%89)/100
        local size=i%5==0 and 3 or 2
        local dot=make("Frame",{Name="Star",Position=UDim2.fromScale(x,y),Size=UDim2.fromOffset(size,size),
            BackgroundColor3=i%5==0 and V.C.text or V.C.sub,BackgroundTransparency=0.76,
            BorderSizePixel=0,ZIndex=0},veil)
        make("UICorner",{CornerRadius=UDim.new(1,0)},dot)
        if i%5==0 or i==28 then
            tweens[#tweens+1]=game:GetService("TweenService"):Create(dot,
                TweenInfo.new(2.4+i%4,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),
                {BackgroundTransparency=0.18})
        end
    end
    local running=false
    local function sync()
        local visible=veil.Parent~=nil and window.Visible and gui.Enabled
            and not (cfg and cfg.flags and cfg.flags.savecpu)
        if visible==running then return end
        running=visible
        for _,tween in ipairs(tweens) do if visible then tween:Play() else tween:Pause() end end
    end
    local enabled=gui:GetPropertyChangedSignal("Enabled"):Connect(sync)
    local visible=window:GetPropertyChangedSignal("Visible"):Connect(sync)
    veil.Destroying:Connect(function()
        enabled:Disconnect(); visible:Disconnect()
        for _,tween in ipairs(tweens) do tween:Destroy() end
    end)
    task.spawn(function()
        while veil.Parent do sync(); task.wait(1) end
    end)
    sync()
    return veil,sync
end

-- The hollow four-point star uses four layers so the intro can reveal its light.
-- Returns { frame = holder, ml = , mr = , v = , spark = , image = true/false }
function V.starPoints()
    local points = {}
    for i = 0, 7 do
        local angle, radius = i * math.pi / 4, i % 2 == 0 and 42 or 16
        points[#points + 1] = {50 + math.sin(angle) * radius, 52 - math.cos(angle) * radius}
    end
    return points
end
function V.mark(parent, size, props)
    local holder = make("Frame", { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Name = "AstraMark" }, parent)
    for k, v in pairs(props or {}) do holder[k] = v end
    local out = { frame = holder, image = true }
    local id = V.asset("star_mark.png")
    if id then
        -- Keep the intro layer API while showing the complete glass ribbon image.
        -- Splitting the bitmap made tiny seams visible during the reveal.
        for _, name in ipairs({"ml","mr","v","spark"}) do
            local props = {Name=name,Size=UDim2.fromScale(1,1),Position=UDim2.fromScale(0.5,0.5),
                AnchorPoint=Vector2.new(0.5,0.5),BackgroundTransparency=1}
            if name=="v" then props.Image=id; props.ScaleType=Enum.ScaleType.Fit end
            out[name]=make(name=="v" and "ImageLabel" or "Frame",props,holder)
        end
        return out
    end
    -- The fallback draws the same star using native GUI lines.
    out.image = false
    local s = size / 100
    local function layer(n) local f = make("Frame", { Name = n, Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1 }, holder); out[n] = f; return f end
    local function bar(p, x1, y1, x2, y2, w, c1, c2)
        local dx, dy = x2 - x1, y2 - y1
        local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((x1 + x2) / 2 * s, (y1 + y2) / 2 * s),
            Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) * s, w * s), Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, p)
        make("UIGradient", { Color = ColorSequence.new(c1, c2), Rotation = 0 }, f)
        return f
    end
    local layers = {ml=layer("ml"), mr=layer("mr"), v=layer("v")}
    local points = V.starPoints()
    for i, point in ipairs(points) do
        local nextPoint = points[i % #points + 1]
        local middle = (point[1] + nextPoint[1]) / 2
        local target = middle < 41 and layers.ml or middle > 59 and layers.mr or layers.v
        bar(target, point[1], point[2], nextPoint[1], nextPoint[2], 4.5, Color3.new(1, 1, 1), V.C.accent)
    end
    layer("spark")
    return out
end

-- a soft round glow (image when we have it, else a faint round frame)
function V.glow(parent, color, transparency, props)
    local id = V.asset("glow.png")
    local g
    if id then
        g = make("ImageLabel", { BackgroundTransparency = 1, Image = id, ImageColor3 = color, ImageTransparency = transparency or 0.3,
            AnchorPoint = Vector2.new(0.5, 0.5) }, parent)
    else
        g = make("Frame", { BackgroundColor3 = color, BackgroundTransparency = math.max(0.75, transparency or 0.3), BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5) }, parent)
        make("UICorner", { CornerRadius = UDim.new(1, 0) }, g)
    end
    for k, v in pairs(props or {}) do g[k] = v end
    return g
end

return V
end
