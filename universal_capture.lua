-- universal_capture.lua — Pollenix universal remote spy (works in any Roblox game)
-- Records every FireServer / InvokeServer the GAME makes (and server -> client events),
-- deduplicated, so you can play normally and get one clean list of what each action sends.
--
-- Run:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/universal_capture.lua"))()
-- Then do the actions you want captured (train, buy, quest, fight...).
-- A live summary is saved every few seconds to workspace/Pollenix_dumps/capture_<PlaceId>.txt
--
-- Console:
--   PXCAP.summary()  -- print + copy the summary to clipboard
--   PXCAP.mark("text")  -- put a marker in the log (e.g. PXCAP.mark("now push ups"))
--   PXCAP.clear()  PXCAP.pause()  PXCAP.resume()  PXCAP.stop()
-- Options (before running): getgenv().PXCAP_OPTS = { incoming = true, tools = true, maxVariants = 60 }
-- Calls are merged by SHAPE (numbers/positions ignored): one line per kind of call, with a counter
-- and the latest example. Tool equips/activations are logged too (they reach the server without a remote).

local env = (getgenv and getgenv()) or _G
if env.PXCAP and env.PXCAP.stop then pcall(env.PXCAP.stop) end
if not hookmetamethod or not getnamecallmethod then
    warn("[PXCAP] this executor has no hookmetamethod/getnamecallmethod — cannot spy remotes")
    return
end

local opts = env.PXCAP_OPTS or {}
local INCOMING = opts.incoming ~= false
local MAX_VARIANTS = opts.maxVariants or 60
local TOOLS = opts.tools ~= false
local IGNORE = { CharacterSoundEvent = true }

local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local t0 = os.clock()

local PXCAP = { paused = false, running = true, entries = {}, order = {}, perRemote = {}, total = 0, dirty = false, conns = {} }
env.PXCAP = PXCAP

---------------------------------------------------------------- formatting
local function fmt(v, depth, seen)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then
        return (#v > 80) and ("%q"):format(v:sub(1, 80) .. "...") or ("%q"):format(v)
    elseif t == "number" then
        if v == math.floor(v) and math.abs(v) < 1e15 then return ("%d"):format(v) end
        return tostring(v)
    elseif t == "boolean" or t == "nil" then return tostring(v)
    elseif t == "Vector3" then return ("Vector3.new(%.1f, %.1f, %.1f)"):format(v.X, v.Y, v.Z)
    elseif t == "Vector2" then return ("Vector2.new(%.1f, %.1f)"):format(v.X, v.Y)
    elseif t == "CFrame" then local p = v.Position return ("CFrame.new(%.1f, %.1f, %.1f)"):format(p.X, p.Y, p.Z)
    elseif t == "Color3" then return ("Color3.fromRGB(%d, %d, %d)"):format(v.R * 255, v.G * 255, v.B * 255)
    elseif t == "EnumItem" then return tostring(v)
    elseif t == "Instance" then
        local ok, n = pcall(function() return v:GetFullName() end)
        return ok and n or ("<" .. v.ClassName .. ">")
    elseif t == "table" then
        seen = seen or {}
        if seen[v] or depth > 4 then return "{...}" end
        seen[v] = true
        local parts, n = {}, 0
        local isArray = #v > 0
        for k, val in pairs(v) do
            n = n + 1
            if n > 30 then parts[#parts + 1] = "..." break end
            if isArray and type(k) == "number" then
                parts[#parts + 1] = fmt(val, depth + 1, seen)
            else
                local key = (type(k) == "string" and k:match("^[%a_][%w_]*$")) and k or ("[" .. fmt(k, depth + 1, seen) .. "]")
                parts[#parts + 1] = key .. " = " .. fmt(val, depth + 1, seen)
            end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return "<" .. t .. ">"
end

local function fmtArgs(args, n)
    local parts = {}
    for i = 1, n do parts[i] = fmt(args[i]) end
    return table.concat(parts, ", ")
end

-- "shape" of a call: numbers / vectors / ids are replaced by their type, short strings are kept
-- (they are usually command names like "Add_MS_Request" or "Left"), so spam with changing values
-- becomes ONE entry with a counter and the latest example.
local function shape(v, depth)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then return #v <= 32 and ("%q"):format(v) or "str"
    elseif t == "boolean" or t == "nil" then return tostring(v)
    elseif t == "Instance" then return "<" .. v.ClassName .. ">"
    elseif t == "table" then
        if depth >= 2 then return "{..}" end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        if #keys > 40 then return "{big}" end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do
            if type(k) == "number" then parts[#parts + 1] = shape(v[k], depth + 1)
            else parts[#parts + 1] = tostring(k) .. "=" .. shape(v[k], depth + 1) end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return t   -- number, Vector3, CFrame...
end
local function shapeArgs(args, n)
    local parts = {}
    for i = 1, n do parts[i] = shape(args[i]) end
    return table.concat(parts, ",")
end

local function clock() return ("%6.1fs"):format(os.clock() - t0) end

---------------------------------------------------------------- recording
local function record(kind, remote, method, args, n, scriptName)
    local path = typeof(remote) == "Instance" and remote:GetFullName() or tostring(remote)
    local key = kind .. "|" .. path .. "|" .. shapeArgs(args, n)
    local e = PXCAP.entries[key]
    local argStr = fmtArgs(args, n)
    if #argStr > 700 then argStr = argStr:sub(1, 700) .. " ...(cut)" end
    if e then
        e.count = e.count + 1
        e.last = clock()
        e.args = argStr          -- keep the latest example
        PXCAP.dirty = true
        return
    end
    local pr = PXCAP.perRemote[kind .. path] or 0
    if pr >= MAX_VARIANTS then
        local capKey = kind .. "|" .. path .. "|<more shapes>"
        local c = PXCAP.entries[capKey]
        if c then c.count = c.count + 1 c.args = argStr else
            PXCAP.entries[capKey] = { kind = kind, path = path, method = method, args = argStr, count = 1, first = clock(), last = clock(), more = true }
            PXCAP.order[#PXCAP.order + 1] = capKey
        end
        return
    end
    PXCAP.perRemote[kind .. path] = pr + 1
    PXCAP.entries[key] = { kind = kind, path = path, method = method, args = argStr, count = 1, first = clock(), last = clock(), script = scriptName }
    PXCAP.order[#PXCAP.order + 1] = key
    PXCAP.total = PXCAP.total + 1
    PXCAP.dirty = true
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    if PXCAP.running and not PXCAP.paused then
        local method = getnamecallmethod()
        if method == "FireServer" or method == "InvokeServer" then
            local n, args = select("#", ...), { ... }
            pcall(function()
                local cls = self.ClassName
                if (cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent")
                    and not IGNORE[self.Name] and not (checkcaller and checkcaller()) then
                    local scriptName
                    if getcallingscript then
                        local s = getcallingscript()
                        scriptName = s and s:GetFullName() or nil
                    end
                    record("OUT", self, method, args, n, scriptName)
                end
            end)
        end
    end
    return oldNamecall(self, ...)
end))

---------------------------------------------------------------- incoming (server -> client)
if INCOMING then
    local function watch(r)
        if r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent") then
            if IGNORE[r.Name] then return end
            PXCAP.conns[#PXCAP.conns + 1] = r.OnClientEvent:Connect(function(...)
                if PXCAP.running and not PXCAP.paused then
                    local n = select("#", ...)
                    pcall(record, "IN", r, "OnClientEvent", { ... }, n, nil)
                end
            end)
        end
    end
    local RS = game:GetService("ReplicatedStorage")
    for _, d in ipairs(RS:GetDescendants()) do watch(d) end
    PXCAP.conns[#PXCAP.conns + 1] = RS.DescendantAdded:Connect(watch)
end

---------------------------------------------------------------- tools (Equipped / Activated replicate without remotes)
if TOOLS then
    local hooked = {}
    local function hookTool(tool)
        if hooked[tool] or not tool:IsA("Tool") then return end
        hooked[tool] = true
        PXCAP.conns[#PXCAP.conns + 1] = tool.Equipped:Connect(function()
            if PXCAP.running and not PXCAP.paused then record("TOOL", tool.Name, "Equipped", {}, 0) end
        end)
        PXCAP.conns[#PXCAP.conns + 1] = tool.Activated:Connect(function()
            if PXCAP.running and not PXCAP.paused then record("TOOL", tool.Name, "Activated", {}, 0) end
        end)
    end
    local function scan(container)
        if not container then return end
        for _, t in ipairs(container:GetChildren()) do hookTool(t) end
        PXCAP.conns[#PXCAP.conns + 1] = container.ChildAdded:Connect(hookTool)
    end
    scan(plr:FindFirstChildOfClass("Backpack"))
    scan(plr.Character)
    PXCAP.conns[#PXCAP.conns + 1] = plr.CharacterAdded:Connect(function(ch)
        scan(ch)
        task.wait(1)
        scan(plr:FindFirstChildOfClass("Backpack"))
    end)
end

---------------------------------------------------------------- output
local marks = {}
function PXCAP.mark(text)
    local key = "MARK|" .. #marks + 1
    marks[#marks + 1] = text
    PXCAP.entries[key] = { kind = "MARK", path = tostring(text), method = "", args = "", count = 1, first = clock(), last = clock() }
    PXCAP.order[#PXCAP.order + 1] = key
    PXCAP.dirty = true
    print("[PXCAP] mark: " .. tostring(text))
end

local gameName = "?"
pcall(function() gameName = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)

function PXCAP.text()
    local out = {}
    out[#out + 1] = ("Pollenix remote capture — %s (PlaceId %d) — %s"):format(gameName, game.PlaceId, os.date("%Y-%m-%d %H:%M:%S"))
    out[#out + 1] = ("%d kinds of calls. Format: [first seen] xCOUNT  OUT/IN/TOOL  path:Method(latest example)  <- calling script"):format(PXCAP.total)
    out[#out + 1] = ""
    for _, key in ipairs(PXCAP.order) do
        local e = PXCAP.entries[key]
        if e.kind == "MARK" then
            out[#out + 1] = ""
            out[#out + 1] = ("------ %s  %s ------"):format(e.first, e.path)
        else
            out[#out + 1] = ("[%s] x%-5d %-3s %s:%s(%s)%s"):format(e.first, e.count, e.kind, e.path, e.method, e.args,
                e.script and ("  <- " .. e.script) or "")
        end
    end
    return table.concat(out, "\n")
end

local fileName = ("Pollenix_dumps/capture_%d.txt"):format(game.PlaceId)
local function save()
    pcall(function()
        if makefolder and isfolder and not isfolder("Pollenix_dumps") then makefolder("Pollenix_dumps") end
        writefile(fileName, PXCAP.text())
    end)
end

function PXCAP.summary()
    local s = PXCAP.text()
    print(s)
    if setclipboard then pcall(setclipboard, s) end
    save()
    return s
end
function PXCAP.clear()
    PXCAP.entries, PXCAP.order, PXCAP.perRemote, PXCAP.total = {}, {}, {}, 0
    PXCAP.dirty = true
end
function PXCAP.pause() PXCAP.paused = true end
function PXCAP.resume() PXCAP.paused = false end
function PXCAP.stop()
    PXCAP.running = false
    for _, c in ipairs(PXCAP.conns) do pcall(function() c:Disconnect() end) end
    save()
end

task.spawn(function()
    while PXCAP.running do
        task.wait(4)
        if PXCAP.dirty then PXCAP.dirty = false save() end
    end
end)

print("[PXCAP] remote spy running — play normally, the log saves to workspace/" .. fileName)
pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Pollenix", Text = "Remote spy running", Duration = 5 })
end)
