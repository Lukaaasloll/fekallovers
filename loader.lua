-- Pollenix | Bee Swarm Simulator macro loader (fetches modules from GitHub)
-- Run in your executor:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/loader.lua"))()
-- getgenv().PollenixBase = ".../fekallovers/<commit>/" loads an exact commit (skips GitHub's 5-min cache)
-- same commit as the hub resolved (raw "main" is cached by GitHub for minutes: modules came from an old version)
local BASE = (getgenv and (getgenv().PollenixBase or (getgenv().PollenixHub and getgenv().PollenixHub.base)))
    or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
-- re-inject safety: stop the previous copy (its loops check PollenixSID) and remove its GUI
pcall(function()
    local old = getgenv().Pollenix
    if old and old.stop then old.stop() end
    local root = (gethui and gethui()) or game:GetService("CoreGui")
    for _, n in ipairs({ "Pollenix", "KittySense", "PollenixSplash" }) do
        local g = root:FindFirstChild(n); if g then g:Destroy() end
        local pg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild(n); if pg then pg:Destroy() end
    end
end)
local MYSID = tostring(os.clock()) .. "-" .. tostring(math.random(1, 1e9))
getgenv().PollenixSID = MYSID
-- Two loads at the same time (autoexec + a manual/bridge load, a teleport) used to BOTH run: every module
-- reads PollenixSID when it loads, so the older load picked up the newer ID halfway and kept farming
-- invisibly next to the new one (Stop / Auto Farm off then did nothing, two copies moved the character).
-- Now a load that's been overtaken stops right there.
local superseded = false
local function current() return getgenv().PollenixSID == MYSID end
local Modules, Loaded, Loading, Failed, Done = {}, {}, {}, {}, {}
local function logLoad(msg)
    warn("[Pollenix] " .. msg)
    pcall(function()
        local p = "Pollenix_bridge/load_errors.txt"
        local old = (isfile and isfile(p)) and readfile(p) or ""
        writefile(p, old .. os.date("%H:%M:%S ") .. msg .. "\n")
    end)
end
-- every module runs ONCE per load. Before: a module that errored half-way (or was asked for again while it
-- was still loading) got loaded a second time - its first copy's loops kept running next to the second
-- (verified: two "core" copies with the same load ID, the hidden one kept farming after Auto Farm OFF).
local function req(name)
    if Done[name] then return Loaded[name] end
    if Failed[name] then error(Failed[name], 0) end
    if Loading[name] then
        if Loading[name] == coroutine.running() then error("[Pollenix] circular require: " .. name, 0) end
        while Loading[name] and not Done[name] and not Failed[name] do task.wait(0.05) end
        if Failed[name] then error(Failed[name], 0) end
        return Loaded[name]
    end
    Loading[name] = coroutine.running()
    local ok, res = pcall(function()
        if not Modules[name] then
            local src = game:HttpGet(BASE .. name .. ".lua")
            Modules[name] = loadstring(src, name)()   -- each module = function(req) -> table
        end
        if not current() then superseded = true; error("[Pollenix] a newer load started - this one stops", 0) end
        return Modules[name](req)
    end)
    Loading[name] = nil
    if not ok then
        Failed[name] = tostring(res)
        if not superseded then logLoad("module " .. name .. " failed: " .. tostring(res)) end
        error(res, 0)
    end
    Loaded[name] = res; Done[name] = true
    return res
end

----------------------------------------------------------------------
-- animated splash while the modules load
----------------------------------------------------------------------
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local plr = Players.LocalPlayer

local function hex(h) return Color3.fromRGB(tonumber(h:sub(1,2),16), tonumber(h:sub(3,4),16), tonumber(h:sub(5,6),16)) end
-- bg, row, text, sub, accent, accent2 (same palettes as the menu themes)
local SPLASH = {
    ["Pollenix"]      = {"1C1620","2C222F","F8EDE0","C1B0BF","FFC354","EDB968"},
    ["Matcha"]        = {"1B1F1C","232925","E6EAE4","8F988F","9CC3A5","7FA388"},
    ["Lavender mist"] = {"1D1E26","25262F","E7E6EE","9493A6","B4A7E6","9A8FCB"},
    ["Dusty rose"]    = {"1E1A20","262027","EDE6EA","9E929A","D9A5B8","B98A9C"},
    ["Honey milk"]    = {"1F1B17","29231D","EEE7DD","A39788","E8C48A","C2A06E"},
    ["Ocean calm"]    = {"171D20","1F272B","E3EBEC","8E9EA2","8CC7C9","70A7A9"},
    ["Peach cream"]   = {"1E1B1B","282323","EFE7E3","A3958F","F0B49A","CC9580"},
    ["Sky dusk"]      = {"181B24","20242F","E4E8F0","8F97A8","9DB7E8","7F98C8"},
    ["Mono soft"]     = {"1A1A1B","232324","ECECEE","99999E","D9D9DC","B4B4B8"},
    ["Mint frost"]    = {"191E1E","212828","E5EDEA","90A19B","A6DCC6","86BBA5"},
}
local themeName = "Pollenix"
pcall(function()
    local Cfg = req("config")
    -- same rule as the menu: everyone moves to the plum + honey look once, a theme picked after that sticks
    if Cfg.flags and Cfg.flags.themeV == 2 and SPLASH[Cfg.flags.theme or ""] then themeName = Cfg.flags.theme end
end)
local c = {}
for i, k in ipairs({ "bg", "row", "text", "sub", "accent", "accent2" }) do c[k] = hex(SPLASH[themeName][i]) end

local function make(class, props, parent)
    local x = Instance.new(class)
    for k, v in pairs(props or {}) do x[k] = v end
    if parent then x.Parent = parent end
    return x
end
local function tw(obj, t, props, style, dir)
    local a = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
    a:Play(); return a
end

local splash = make("ScreenGui", { Name = "PollenixSplash", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
pcall(function() splash.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not splash.Parent then splash.Parent = plr:WaitForChild("PlayerGui") end

local dim = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0 }, splash)
local card = make("CanvasGroup", { Size = UDim2.fromOffset(340, 190), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
    BackgroundColor3 = c.bg, BorderSizePixel = 0, GroupTransparency = 1 }, splash)
make("UICorner", { CornerRadius = UDim.new(0, 18) }, card)
make("UIStroke", { Color = c.row, Thickness = 1 }, card)
local scale = make("UIScale", { Scale = 0.82 }, card)

-- floating pollen grains drifting up behind the content
local grains = {}
for i = 1, 14 do
    local s = math.random(3, 6)
    local g = make("Frame", { Size = UDim2.fromOffset(s, s), BackgroundColor3 = (i % 2 == 0) and c.accent or c.accent2,
        BackgroundTransparency = 0.55, BorderSizePixel = 0, Position = UDim2.new(math.random(), 0, 1.1, 0) }, card)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, g)
    grains[i] = g
end
local alive = true
task.spawn(function()
    while alive do
        for _, g in ipairs(grains) do
            if g.Position.Y.Scale >= 1.05 or g.Position.Y.Scale <= -0.05 then
                g.Position = UDim2.new(math.random(), 0, 1.08, 0)
                local dur = math.random(28, 55) / 10
                tw(g, dur, { Position = UDim2.new(g.Position.X.Scale + (math.random() - 0.5) * 0.15, 0, -0.08, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
            end
        end
        task.wait(0.25)
    end
end)

-- the Pollenix logo (three honey hexagons, like the menu's top bar): bobs gently, the cells light up in turn
local function hexFill(parent, cx, cy, r, color)
    local cell = make("Frame", { Size = UDim2.fromOffset(r * 2, r * 2), Position = UDim2.fromOffset(cx, cy), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1 }, parent)
    for _, rot in ipairs({ 0, 60, 120 }) do
        make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(r * math.sqrt(3), r),
            Rotation = rot, BackgroundColor3 = color, BorderSizePixel = 0 }, cell)
    end
    return cell
end
local logo = make("Frame", { Size = UDim2.fromOffset(44, 44), Position = UDim2.new(0.5, 0, 0, 40), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1 }, card)
local cells = { hexFill(logo, 22, 11, 10, c.accent), hexFill(logo, 12.6, 28, 10, c.accent), hexFill(logo, 31.4, 28, 10, c.accent) }
local t0 = os.clock()
local spin = RunService.RenderStepped:Connect(function()
    local t = os.clock() - t0
    logo.Position = UDim2.new(0.5, 0, 0, 40 + math.sin(t * 2.4) * 3)
    for i, cell in ipairs(cells) do
        local a = 0.5 + 0.5 * math.sin(t * 3 - i * 2.1)       -- 0..1, one after another
        for _, b in ipairs(cell:GetChildren()) do b.BackgroundTransparency = 0.45 * (1 - a) end
    end
end)

-- name typed in letter by letter
local title = make("TextLabel", { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 70), BackgroundTransparency = 1,
    Text = "", TextColor3 = c.text, Font = Enum.Font.GothamBold, TextSize = 24 }, card)
local status = make("TextLabel", { Size = UDim2.new(1, -40, 0, 18), Position = UDim2.fromOffset(20, 108), BackgroundTransparency = 1,
    Text = "Waking the bees...", TextColor3 = c.sub, Font = Enum.Font.GothamMedium, TextSize = 13, TextTransparency = 1 }, card)

-- progress bar with a moving sheen
local track = make("Frame", { Size = UDim2.new(1, -60, 0, 6), Position = UDim2.fromOffset(30, 142), BackgroundColor3 = c.row, BorderSizePixel = 0 }, card)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = c.accent, BorderSizePixel = 0, ClipsDescendants = true }, track)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
make("UIGradient", { Color = ColorSequence.new(c.accent2, c.accent) }, fill)
local sheen = make("Frame", { Size = UDim2.new(0.35, 0, 1, 0), Position = UDim2.fromScale(-0.4, 0), BackgroundColor3 = Color3.new(1, 1, 1),
    BackgroundTransparency = 0.7, BorderSizePixel = 0 }, fill)
make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1) }) }, sheen)
task.spawn(function()
    while alive do
        sheen.Position = UDim2.fromScale(-0.4, 0)
        tw(sheen, 1.1, { Position = UDim2.fromScale(1.1, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(1.6)
    end
end)
local pct = make("TextLabel", { Size = UDim2.new(1, -60, 0, 16), Position = UDim2.fromOffset(30, 154), BackgroundTransparency = 1,
    Text = "0%", TextColor3 = c.sub, Font = Enum.Font.GothamMedium, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, TextTransparency = 1 }, card)

-- entrance
tw(dim, 0.4, { BackgroundTransparency = 0.6 })
tw(card, 0.45, { GroupTransparency = 0 })
tw(scale, 0.55, { Scale = 1 }, Enum.EasingStyle.Back)
task.spawn(function()
    local name = "Pollenix"
    for i = 1, #name do title.Text = name:sub(1, i); task.wait(0.05) end
end)
task.delay(0.25, function() tw(status, 0.4, { TextTransparency = 0 }); tw(pct, 0.4, { TextTransparency = 0 }) end)

local function progress(p, text)
    if text then status.Text = text end
    pct.Text = string.format("%d%%", math.floor(p * 100 + 0.5))
    tw(fill, 0.35, { Size = UDim2.fromScale(p, 1) })
end

----------------------------------------------------------------------
-- load everything (each step = one bar segment)
----------------------------------------------------------------------
local STEPS = {
    { "config",   "Reading your config..." },
    { "map",      "Mapping the fields..." },
    { "state",    "Checking your backpack..." },
    { "actions",  "Teaching the bees tricks..." },
    { "movement", "Warming up wings..." },
    { "patterns", "Drawing farm patterns..." },
    { "tokens",   "Sorting tokens..." },
    { "hive",     "Visiting the hive..." },
    { "combat",   "Sharpening stingers..." },
    { "events",   "Watching the sky..." },
    { "stickers", "Peeling stickers..." },
    { "progression", "Planning the route..." },
    { "route", "Reading the route..." },
    { "itemgoals", "Reading recipes..." },
    { "advance", "Checking the hive..." },
    { "core",     "Starting the farm brain..." },
    { "sessionstats", "Counting honey..." },
    { "webhook",  "Connecting webhook..." },
    { "serverhop","Scouting servers..." },
    { "ui",       "Painting the menu..." },
}
local Core
local okUI = false
for i, s in ipairs(STEPS) do
    if superseded or not current() then superseded = true; break end
    progress((i - 1) / #STEPS, s[2])
    local ok = pcall(function()
        if s[1] == "ui" then req("ui"); okUI = true else req(s[1]) end
    end)
    if s[1] == "core" then Core = Loaded.core end
    if not ok and s[1] == "core" then status.Text = "Couldn't load core - check console (F9)" end
    task.wait(0.06)
end
progress(1, okUI and "Ready" or "Loaded without menu")
task.wait(0.55)

if superseded or not current() then
    pcall(function() splash:Destroy() end)
    pcall(function() if Core then Core.stop() end end)
    return
end
if Core then Core.Stickers = Loaded.stickers; Core.Progression = Loaded.progression; Core.Route = Loaded.route end
getgenv().Pollenix = Core       -- console control: Pollenix.start() / Pollenix.stop()
getgenv().KittySense = Core     -- old name still works
getgenv().PollenixCfg = Loaded.config   -- console access to settings (PollenixCfg.flags...)
getgenv().PollenixMods = Loaded          -- every loaded module (diagnostics: PollenixMods.hive, .movement, ...)

-- API for the SSB Discord bot (its bridge jobs call PollenixSSB.handle)
if Core then
    local function fmt(n)
        n = tonumber(n) or 0
        for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
            if n >= u[1] then return ("%.2f%s"):format(n / u[1], u[2]) end
        end
        return tostring(math.floor(n))
    end
    getgenv().PollenixSSB = {
        game = "Bee Swarm Simulator",
        handle = function(cmd, arg)
            local Cfg, Combat = Loaded.config, Core.Combat or {}
            if cmd == "status" then
                local st = {}
                pcall(function() st = require(game:GetService("ReplicatedStorage").ClientStatCache):Get() end)
                local now = "idle"
                if Combat.busy then now = "fighting " .. tostring(Combat.fightName or "a monster")
                elseif Core.roboRound then now = "Robo Bear round"
                elseif Core.converting then now = "converting honey"
                elseif Core.running then now = "farming " .. tostring(Combat.fieldOverride or Core.questField or Core._boostField or Cfg.field or "") end
                local lines = {
                    "Now: " .. now,
                    "Honey: " .. fmt(st.Honey),
                    "Farm " .. (Core.running and "running" or "stopped") .. ", field " .. tostring(Cfg.field),
                }
                local e = Core.lastError
                if Combat.lastError and (not e or Combat.lastError > e) then e = Combat.lastError end
                if e then lines[#lines + 1] = "Last error: " .. e:sub(1, 120) end
                if Core.Route and Core.Route.status and Cfg.flags and Cfg.flags.routeRun then lines[#lines + 1] = "Route: " .. tostring(Core.Route.status) end
                return { ok = true, game = "Bee Swarm Simulator", lines = lines }
            elseif cmd == "farm" then
                Core.toggle(arg == true)
                return { ok = true, text = "Farm " .. (arg == true and "started" or "stopped") }
            elseif cmd == "stats" then
                local St = Loaded.sessionstats
                if not St then return { ok = false, text = "Stats are not loaded" } end
                return { ok = true, game = "Bee Swarm Simulator", lines = St.lines() }
            end
            return { ok = false, text = "This command does not apply to Bee Swarm Simulator" }
        end,
    }
end

-- SSB commands for THIS account (the bot can run several accounts): the bot drops
-- Pollenix_bridge/ssb_cmd_<name>.json = { id, cmd, arg }; this account answers in ssb_res_<id>.json.
-- Only the fixed PollenixSSB.handle commands - no code comes from the bot. Works without the file bridge.
if getgenv().PollenixSSB then
    local SSB = getgenv().PollenixSSB
    local HS = game:GetService("HttpService")
    local me = plr.Name
    local file = "Pollenix_bridge/ssb_cmd_" .. me .. ".json"
    task.spawn(function()
        while getgenv().PollenixSID == MYSID do
            local ok, body = pcall(function() return isfile(file) and readfile(file) end)
            if ok and body and #body > 0 then
                pcall(delfile, file)
                local okJ, job = pcall(function() return HS:JSONDecode(body) end)
                if okJ and type(job) == "table" and job.id then
                    local okH, res = pcall(SSB.handle, tostring(job.cmd), job.arg)
                    res = okH and res or { ok = false, text = "error: " .. tostring(res) }
                    res.game, res.account = res.game or SSB.game, me
                    pcall(writefile, "Pollenix_bridge/ssb_res_" .. tostring(job.id):gsub("[^%w_]", "") .. ".json", HS:JSONEncode(res))
                end
            end
            task.wait(1)
        end
    end)
end

-- menu pops in under the fading splash
if okUI then
    pcall(function()
        local root = (gethui and gethui()) or game:GetService("CoreGui")
        local gui = root:FindFirstChild("Pollenix") or plr.PlayerGui:FindFirstChild("Pollenix")
        local win = gui and gui:FindFirstChildWhichIsA("Frame")
        if win then
            local s = make("UIScale", { Scale = 0.9 }, win)
            tw(s, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
        end
    end)
end

-- exit
alive = false
tw(scale, 0.35, { Scale = 0.9 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
tw(card, 0.35, { GroupTransparency = 1 })
tw(dim, 0.4, { BackgroundTransparency = 1 })
task.delay(0.45, function() spin:Disconnect(); splash:Destroy() end)

if okUI then
    warn("=== Pollenix loaded  (press the key right of L to hide/show menu) ===")
else
    warn("=== Pollenix booted (menu failed to load). Use Pollenix.start() / Pollenix.stop() ===")
end
return Core
