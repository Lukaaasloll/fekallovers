-- astra.lua - Astra colours, star mark, and shared intro/menu assets.
-- Images are the repo's own files in assets/astra/, cached in the executor workspace and shown with
-- getcustomasset (no Roblox asset ids). Without getcustomasset everything falls back to plain frames.
return function(req)
local V = {}

local function hex(h) return Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16)) end
V.hex = hex
V.C = {
    void = hex("010107"), haze = hex("271948"), haze2 = hex("130E28"),
    panel = hex("12121C"), nav = hex("181823"), card = hex("1B1B28"), line = hex("30303E"),
    text = hex("F5F4FF"), sub = hex("A19FB6"), accent = hex("B49AFF"), honey = hex("FFCD79"), live = hex("77DBC5"),
    wingA = hex("B69AFF"), wingB = hex("7540E7"), lav = hex("C9B8FF"), gold = hex("FFD58A"),
}

local BASE = (getgenv and (getgenv().AstraBase or (getgenv().AstraHub and getgenv().AstraHub.base)))
    or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
local DIR = "Astra_assets/astra1/"     -- bump the folder name when an image changes
local cache = {}
-- content id for one of the images, or nil (no getcustomasset / download failed)
function V.asset(name)
    if cache[name] ~= nil then return cache[name] or nil end
    local id = false
    pcall(function()
        if not (getcustomasset and writefile and isfile) then return end
        local path = DIR .. name
        if not isfile(path) then
            pcall(function() if makefolder then makefolder("Astra_assets"); makefolder("Astra_assets/astra1") end end)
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

-- Sweep light over the existing wave texture without a render-step loop.
function V.wave(img, page, window, gui, cfg)
    local shade = hex("AA9DDF")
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

-- A single 8 x 12 atlas shared by the splash and the menu. Inset each tile
-- by one texel so filtering cannot pull in pixels from the next frame.
function V.veil(window, gui, transparency, cfg)
    local veil = make("ImageLabel", {
        Name = "Veil", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
        ImageTransparency = transparency, ImageRectSize = Vector2.new(126, 79), ZIndex = 0,
    }, window)
    make("UICorner", { CornerRadius = UDim.new(0, 19) }, veil)
    task.spawn(function()
        local id = V.asset("veil.jpg")
        if not veil.Parent then return end
        if not id then veil:Destroy(); return end
        veil.Image = id
        -- The client can rescale the entire sheet to 1024 px wide. Derive
        -- both strides from the loaded size, keeping fractional tile edges.
        local dx, dy = 128, 1024 * 152 / 1920
        local function measure()
            if not veil.IsLoaded then return end
            local ok, size = pcall(function() return veil.ContentImageSize end)
            if ok and size.X > 0 and size.Y > 0 then
                dx, dy = size.X / 8, size.Y / 12
                veil.ImageRectSize = Vector2.new(dx - 2, dy - 2)
            end
        end
        veil:GetPropertyChangedSignal("IsLoaded"):Connect(measure)
        measure()
        local thread
        local function stop()
            if thread and coroutine.status(thread) == "suspended" then task.cancel(thread) end
            thread = nil
        end
        local function sync()
            if not (window.Visible and gui.Enabled and veil.Parent) then stop(); return end
            if thread then return end
            thread = task.spawn(function()
                while veil.Parent do
                    if cfg and cfg.flags.savecpu then task.wait(1); continue end
                    local i = math.floor(os.clock() * 12) % 96
                    veil.ImageRectOffset = Vector2.new(1 + i % 8 * dx, 1 + math.floor(i / 8) * dy)
                    task.wait(1 / 12)
                end
            end)
        end
        local enabled = gui:GetPropertyChangedSignal("Enabled"):Connect(sync)
        local visible = window:GetPropertyChangedSignal("Visible"):Connect(sync)
        veil.Destroying:Connect(function()
            enabled:Disconnect()
            visible:Disconnect()
            stop()
        end)
        sync()
    end)
    return veil
end

-- The five-point star uses four layers so the intro can assemble the mark.
-- Returns { frame = holder, ml = , mr = , v = , spark = , image = true/false }
function V.starPoints()
    local points = {}
    for i = 0, 9 do
        local angle, radius = i * math.pi / 5, i % 2 == 0 and 42 or 18
        points[#points + 1] = {50 + math.sin(angle) * radius, 52 - math.cos(angle) * radius}
    end
    return points
end
function V.mark(parent, size, props)
    local holder = make("Frame", { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Name = "AstraMark" }, parent)
    for k, v in pairs(props or {}) do holder[k] = v end
    local out = { frame = holder, image = true }
    local ids = { ml = V.asset("star_left.png"), mr = V.asset("star_right.png"), v = V.asset("star_core.png"), spark = V.asset("star_spark.png") }
    if ids.ml and ids.mr and ids.v and ids.spark then
        for _, n in ipairs({ "ml", "mr", "v", "spark" }) do
            out[n] = make("ImageLabel", { Name = n, Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundTransparency = 1, Image = ids[n], ScaleType = Enum.ScaleType.Fit }, holder)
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
    local sp = layer("spark")
    for _, rot in ipairs({ 0, 90 }) do
        make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(84 * s, 18 * s), Size = UDim2.fromOffset(3 * s, 16 * s),
            Rotation = rot, BackgroundColor3 = V.C.gold, BorderSizePixel = 0 }, sp)
    end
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
