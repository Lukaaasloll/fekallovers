-- inject_watch.lua — Pollenix inject watcher (works in any Roblox game)
-- Records what OTHER executor scripts do in the game, so their behavior can be rebuilt in our own code.
-- Run it FIRST, then inject the script you want to study and use its features.
--
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/inject_watch.lua"))()
--
-- What it logs (deduplicated by shape, with counts and the latest example):
--   EXEC   remotes fired by executor scripts (FireServer / InvokeServer) — the game's own calls are skipped
--   HTTP   game:HttpGet / request / http_request / syn.request — URL and method (not the downloaded code)
--   LOAD   loadstring — chunk name and size (not the source)
--   INPUT  VirtualInputManager / VirtualUser input, fireproximityprompt, firetouchinterest, fireclickdetector, firesignal
--   SET    properties written by executor scripts (WalkSpeed, JumpPower, Gravity, CFrame, Velocity, Anchored...)
--   CALL   Humanoid:MoveTo / EquipTool / ChangeState, TweenService:Create on your character, Teleports
--   GUI    menus created in CoreGui / gethui / PlayerGui with their visible texts (feature names)
--   GLOBAL new getgenv() globals
--   MOVE   movement summary: cruise speed, peak, teleports (instant jumps), height range
-- Saved every few seconds to workspace/Pollenix_dumps/watch_<PlaceId>.txt
-- Console: WATCH.mark("text")  WATCH.summary()  WATCH.clear()  WATCH.pause()  WATCH.resume()  WATCH.stop()
-- Options (before running): getgenv().WATCH_OPTS = { gameRemotes = false }  -- true = also log the game's own remotes

local env = (getgenv and getgenv()) or _G
if env.WATCH and env.WATCH.stop then pcall(env.WATCH.stop) end
local opts = env.WATCH_OPTS or {}
local GAME_REMOTES = opts.gameRemotes == true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local plr = Players.LocalPlayer
local t0 = os.clock()

local WATCH = { paused = false, running = true, entries = {}, order = {}, total = 0, dirty = false, conns = {}, hooks = {} }
env.WATCH = WATCH
local function on() return WATCH.running and not WATCH.paused end
local function cc() return checkcaller and checkcaller() end

---------------------------------------------------------------- formatting
local function fmt(v, depth, seen)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then return (#v > 100) and ("%q"):format(v:sub(1, 100) .. "...") or ("%q"):format(v)
    elseif t == "number" then
        if v == math.floor(v) and math.abs(v) < 1e15 then return ("%d"):format(v) end
        return ("%.3f"):format(v)
    elseif t == "boolean" or t == "nil" then return tostring(v)
    elseif t == "Vector3" then return ("Vector3.new(%.1f, %.1f, %.1f)"):format(v.X, v.Y, v.Z)
    elseif t == "Vector2" then return ("Vector2.new(%.0f, %.0f)"):format(v.X, v.Y)
    elseif t == "CFrame" then local p = v.Position return ("CFrame.new(%.1f, %.1f, %.1f)"):format(p.X, p.Y, p.Z)
    elseif t == "EnumItem" then return tostring(v)
    elseif t == "TweenInfo" then return ("TweenInfo(%.2fs, %s)"):format(v.Time, tostring(v.EasingStyle))
    elseif t == "Instance" then local ok, n = pcall(function() return v:GetFullName() end) return ok and n or "<" .. v.ClassName .. ">"
    elseif t == "table" then
        seen = seen or {}
        if seen[v] or depth > 3 then return "{...}" end
        seen[v] = true
        local parts, n = {}, 0
        for k, val in pairs(v) do
            n = n + 1
            if n > 20 then parts[#parts + 1] = "..." break end
            if type(k) == "number" then parts[#parts + 1] = fmt(val, depth + 1, seen)
            else parts[#parts + 1] = tostring(k) .. " = " .. fmt(val, depth + 1, seen) end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    elseif t == "function" then return "<function>"
    end
    return "<" .. t .. ">"
end
local function shape(v, depth)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then return #v <= 32 and ("%q"):format(v) or "str"
    elseif t == "boolean" or t == "nil" then return tostring(v)
    elseif t == "Instance" then return "<" .. v.ClassName .. ">"
    elseif t == "EnumItem" then return tostring(v)
    elseif t == "table" then
        if depth >= 2 then return "{..}" end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        if #keys > 30 then return "{big}" end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do
            parts[#parts + 1] = (type(k) == "number" and "" or (tostring(k) .. "=")) .. shape(v[k], depth + 1)
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return t
end
local function packArgs(...)
    local n = select("#", ...)
    local a, s, f = { ... }, {}, {}
    for i = 1, n do s[i] = shape(a[i]) f[i] = fmt(a[i]) end
    return table.concat(s, ","), table.concat(f, ", ")
end
local function clock() return ("%6.1fs"):format(os.clock() - t0) end

local function record(kind, what, shapeKey, example, extra)
    local key = kind .. "|" .. what .. "|" .. (shapeKey or "")
    local e = WATCH.entries[key]
    if example and #example > 600 then example = example:sub(1, 600) .. " ...(cut)" end
    if e then
        e.count = e.count + 1
        e.last = clock()
        e.example = example or e.example
        WATCH.dirty = true
        return
    end
    WATCH.entries[key] = { kind = kind, what = what, example = example or "", count = 1, first = clock(), last = clock(), extra = extra }
    WATCH.order[#WATCH.order + 1] = key
    WATCH.total = WATCH.total + 1
    WATCH.dirty = true
end
WATCH.record = record

local function callerName()
    if getcallingscript then
        local ok, s = pcall(getcallingscript)
        if ok and s then local ok2, n = pcall(function() return s:GetFullName() end) return ok2 and n or tostring(s) end
    end
    return nil
end

---------------------------------------------------------------- __namecall
local INPUT_METHODS = { SendKeyEvent = true, SendMouseButtonEvent = true, SendMouseWheelEvent = true, SendTextInputCharacterEvent = true,
    Button1Down = true, Button1Up = true, Button2Down = true, Button2Up = true, ClickButton1 = true, ClickButton2 = true,
    SetKeyDown = true, SetKeyUp = true, TypeKey = true, CaptureController = true }
local CALL_METHODS = { MoveTo = true, EquipTool = true, UnequipTools = true, ChangeState = true, SetStateEnabled = true,
    Teleport = true, TeleportToPlaceInstance = true, TeleportAsync = true, PivotTo = true, SetPrimaryPartCFrame = true,
    LoadAnimation = true, Kick = true }
local HTTP_METHODS = { HttpGet = true, HttpGetAsync = true, HttpPost = true, HttpPostAsync = true }

local function isMine(inst)
    local c = plr.Character
    return c and (inst == c or inst:IsDescendantOf(c)) or inst == plr
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    if WATCH.running and not WATCH.paused then
        local method = getnamecallmethod()
        local exec = cc()
        if method == "FireServer" or method == "InvokeServer" then
            if exec or GAME_REMOTES then
                local s, f = packArgs(...)
                local who = exec and callerName() or nil
                pcall(function()
                    if self.Name ~= "CharacterSoundEvent" then
                        record(exec and "EXEC" or "GAME", self:GetFullName() .. ":" .. method, s, "(" .. f .. ")", who)
                    end
                end)
            end
        elseif exec and HTTP_METHODS[method] then
            local url = ...
            pcall(record, "HTTP", method .. " " .. tostring(url), "", "")
        elseif exec and INPUT_METHODS[method] then
            local s, f = packArgs(...)
            pcall(function() record("INPUT", self.ClassName .. ":" .. method, s, "(" .. f .. ")") end)
        elseif exec and CALL_METHODS[method] then
            local s, f = packArgs(...)
            pcall(function() record("CALL", self.ClassName .. ":" .. method .. (isMine(self) and " (you)" or ""), s, self:GetFullName() .. "(" .. f .. ")") end)
        elseif exec and method == "Create" then
            local target, info, props = ...
            pcall(function()
                if typeof(target) == "Instance" and self.ClassName == "TweenService" then
                    local dist = ""
                    if typeof(props) == "table" and typeof(props.CFrame) == "CFrame" and target:IsA("BasePart") and info and info.Time > 0 then
                        local d = (props.CFrame.Position - target.Position).Magnitude
                        dist = (" %.0f studs in %.2fs = %.0f studs/s"):format(d, info.Time, d / info.Time)
                    end
                    record("CALL", "TweenService:Create " .. target.ClassName .. (isMine(target) and " (you)" or ""), shape(props),
                        target.Name .. " " .. fmt(info) .. " " .. fmt(props) .. dist)
                end
            end)
        end
    end
    return oldNamecall(self, ...)
end))

---------------------------------------------------------------- __newindex (property writes by executor scripts)
local WATCH_PROPS = { WalkSpeed = true, JumpPower = true, JumpHeight = true, HipHeight = true, PlatformStand = true, Sit = true,
    UseJumpPower = true, AutoRotate = true, Gravity = true, CFrame = true, Position = true, Velocity = true,
    AssemblyLinearVelocity = true, AssemblyAngularVelocity = true, Anchored = true, CanCollide = true, Health = true,
    FieldOfView = true, CameraType = true, CameraSubject = true }
if hookmetamethod then
    local oldNewindex
    oldNewindex = hookmetamethod(game, "__newindex", newcclosure(function(self, key, value)
        if WATCH.running and not WATCH.paused and WATCH_PROPS[key] and cc() then
            pcall(function()
                local cls = self.ClassName
                local where = cls
                if self:IsA("BasePart") then
                    if not isMine(self) then where = "BasePart (not you)" else where = self.Name .. " (you)" end
                    if key == "CanCollide" then where = isMine(self) and "your parts (noclip?)" or "map parts" end
                end
                record("SET", where .. "." .. key, typeof(value), fmt(value))
            end)
        end
        return oldNewindex(self, key, value)
    end))
end

---------------------------------------------------------------- hooked global functions
local function hookGlobal(name, tbl, wrapper)
    tbl = tbl or env
    local f = tbl[name]
    if type(f) ~= "function" or not hookfunction then return end
    local old
    local ok = pcall(function()
        old = hookfunction(f, newcclosure(function(...)
            if WATCH.running and not WATCH.paused then
                local r = { pcall(wrapper, ...) }
                local _ = r
            end
            return old(...)
        end))
    end)
    if ok then WATCH.hooks[#WATCH.hooks + 1] = name end
end

hookGlobal("loadstring", nil, function(src, chunk)
    record("LOAD", "loadstring " .. tostring(chunk or "?"), "", ("%d chars"):format(type(src) == "string" and #src or 0))
end)
local function httpWrap(name)
    return function(o)
        if type(o) == "table" then
            record("HTTP", name .. " " .. tostring(o.Method or "GET") .. " " .. tostring(o.Url), "",
                o.Body and ("body %d chars"):format(#tostring(o.Body)) or "")
        end
    end
end
hookGlobal("request", nil, httpWrap("request"))
hookGlobal("http_request", nil, httpWrap("http_request"))
if type(env.syn) == "table" then hookGlobal("request", env.syn, httpWrap("syn.request")) end
hookGlobal("fireproximityprompt", nil, function(p, ...) local s, f = packArgs(p, ...) record("INPUT", "fireproximityprompt", s, f) end)
hookGlobal("firetouchinterest", nil, function(a, b, s) record("INPUT", "firetouchinterest", "", fmt(a) .. " <-> " .. fmt(b) .. " state " .. tostring(s)) end)
hookGlobal("fireclickdetector", nil, function(cd, ...) record("INPUT", "fireclickdetector", "", fmt(cd)) end)
hookGlobal("firesignal", nil, function(sig, ...) local s, f = packArgs(...) record("INPUT", "firesignal " .. tostring(sig), s, f) end)
hookGlobal("setclipboard", nil, function(t) record("CALL", "setclipboard", "", ("%d chars"):format(#tostring(t))) end)

---------------------------------------------------------------- GUIs created by other scripts
local function guiTexts(g)
    local seen, out = {}, {}
    for _, d in ipairs(g:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) then
            local t = d.Text:gsub("\n", " "):gsub("<[^>]+>", "")
            if t ~= "" and #t < 60 and not seen[t] then seen[t] = true out[#out + 1] = t end
            if #out >= 120 then break end
        end
    end
    return table.concat(out, " | ")
end
local function watchGuiRoot(root)
    if not root then return end
    WATCH.conns[#WATCH.conns + 1] = root.ChildAdded:Connect(function(g)
        if not on() then return end
        if g.Name == "PollenixUniversal" or g.Name:find("^Pollenix") then return end
        task.wait(2.5)   -- let the menu build itself
        if g.Parent then
            record("GUI", root.Name .. "." .. g.Name .. " [" .. g.ClassName .. "]", "", guiTexts(g))
        end
    end)
end
pcall(function() watchGuiRoot(game:GetService("CoreGui")) end)
pcall(function() if gethui then local h = gethui() if h ~= game:GetService("CoreGui") then watchGuiRoot(h) end end end)
pcall(function() watchGuiRoot(plr:WaitForChild("PlayerGui", 5)) end)

---------------------------------------------------------------- new globals
local knownGlobals = {}
for k in pairs(env) do knownGlobals[k] = true end
task.spawn(function()
    while WATCH.running do
        task.wait(3)
        if on() then
            for k, v in pairs(env) do
                if not knownGlobals[k] then
                    knownGlobals[k] = true
                    local desc = type(v)
                    if type(v) == "table" then
                        local keys = {}
                        for kk in pairs(v) do keys[#keys + 1] = tostring(kk) if #keys >= 25 then break end end
                        table.sort(keys)
                        desc = "table: " .. table.concat(keys, ", ")
                    end
                    record("GLOBAL", tostring(k), "", desc)
                end
            end
        end
    end
end)

---------------------------------------------------------------- movement sampling
local MV = { samples = 0, moving = 0, sum = 0, peak = 0, teleports = 0, minY = math.huge, maxY = -math.huge, speeds = {}, last = nil, lastT = nil }
WATCH.conns[#WATCH.conns + 1] = RunService.Heartbeat:Connect(function()
    if not on() then return end
    local c = plr.Character
    local r = c and c:FindFirstChild("HumanoidRootPart")
    if not r then MV.last = nil return end
    local p, t = r.Position, os.clock()
    if MV.last then
        local dt = t - MV.lastT
        local d = (p - MV.last).Magnitude
        if dt > 0 then
            MV.samples = MV.samples + 1
            if d > 60 then
                MV.teleports = MV.teleports + 1
                record("MOVE", "teleport (instant jump > 60 studs)", "", ("%s -> %s (%.0f studs)"):format(fmt(MV.last), fmt(p), d))
            else
                local sp = d / dt
                if sp > 4 then
                    MV.moving = MV.moving + 1
                    MV.sum = MV.sum + sp
                    if sp > MV.peak then MV.peak = sp end
                    MV.speeds[#MV.speeds + 1] = sp
                    if #MV.speeds > 6000 then table.remove(MV.speeds, 1) end
                end
            end
        end
        if p.Y < MV.minY then MV.minY = p.Y end
        if p.Y > MV.maxY then MV.maxY = p.Y end
    end
    MV.last, MV.lastT = p, t
end)
local function moveSummary()
    if MV.moving == 0 then return "no movement recorded" end
    local s = {}
    for i, v in ipairs(MV.speeds) do s[i] = v end
    table.sort(s)
    local med = s[math.max(1, math.floor(#s / 2))]
    local p90 = s[math.max(1, math.floor(#s * 0.9))]
    return ("moving %.0f%% of the time | median %.0f studs/s | 90%% %.0f | peak %.0f | teleports %d | height %.0f .. %.0f"):format(
        MV.moving / math.max(1, MV.samples) * 100, med, p90, MV.peak, MV.teleports, MV.minY, MV.maxY)
end

---------------------------------------------------------------- output
local marks = 0
function WATCH.mark(text)
    marks = marks + 1
    local key = "MARK|" .. marks
    WATCH.entries[key] = { kind = "MARK", what = tostring(text), example = "", count = 1, first = clock(), last = clock() }
    WATCH.order[#WATCH.order + 1] = key
    WATCH.dirty = true
    print("[WATCH] mark: " .. tostring(text))
end

local gameName = "?"
pcall(function() gameName = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)

function WATCH.text()
    local out = {}
    out[#out + 1] = ("Pollenix inject watch — %s (PlaceId %d) — %s"):format(gameName, game.PlaceId, os.date("%Y-%m-%d %H:%M:%S"))
    out[#out + 1] = "Hooks: namecall, newindex" .. (#WATCH.hooks > 0 and (", " .. table.concat(WATCH.hooks, ", ")) or "")
    out[#out + 1] = "MOVE summary: " .. moveSummary()
    out[#out + 1] = ("%d kinds of actions. Format: [first seen] xCOUNT  KIND  what  latest example  <- calling script"):format(WATCH.total)
    out[#out + 1] = ""
    for _, key in ipairs(WATCH.order) do
        local e = WATCH.entries[key]
        if e.kind == "MARK" then
            out[#out + 1] = ""
            out[#out + 1] = ("------ %s  %s ------"):format(e.first, e.what)
        else
            out[#out + 1] = ("[%s] x%-5d %-6s %s  %s%s"):format(e.first, e.count, e.kind, e.what, e.example, e.extra and ("  <- " .. e.extra) or "")
        end
    end
    return table.concat(out, "\n")
end

local fileName = ("Pollenix_dumps/watch_%d.txt"):format(game.PlaceId)
local function save()
    pcall(function()
        if makefolder and isfolder and not isfolder("Pollenix_dumps") then makefolder("Pollenix_dumps") end
        writefile(fileName, WATCH.text())
    end)
end
function WATCH.summary()
    local s = WATCH.text()
    print(s)
    if setclipboard then pcall(setclipboard, s) end
    save()
    return s
end
function WATCH.clear() WATCH.entries, WATCH.order, WATCH.total = {}, {}, 0 WATCH.dirty = true end
function WATCH.pause() WATCH.paused = true end
function WATCH.resume() WATCH.paused = false end
function WATCH.stop()
    save()
    WATCH.running = false
    for _, c in ipairs(WATCH.conns) do pcall(function() c:Disconnect() end) end
end

task.spawn(function()
    local lastMove = 0
    while WATCH.running do
        task.wait(4)
        if WATCH.dirty or MV.moving ~= lastMove then WATCH.dirty = false lastMove = MV.moving save() end
    end
end)

print("[WATCH] inject watcher running — now inject the script you want to study. Log: workspace/" .. fileName)
pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Pollenix", Text = "Inject watcher running — inject the other script now", Duration = 6 })
end)
