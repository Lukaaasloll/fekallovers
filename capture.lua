-- KittySense capture kit — remote spy for Bee Swarm Simulator
-- Run in your executor, then do ONE action in-game (take a quest, blend, start Robo Bear...).
-- It prints every FireServer/InvokeServer on ReplicatedStorage.Events with readable args.
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/capture.lua"))()
-- Controls (console):  KSCAP.pause()  KSCAP.resume()  KSCAP.clear()  KSCAP.dump()
-- If your executor supports writefile, a full log is saved to KittySense_capture.txt

local RS = game:GetService("ReplicatedStorage")
local Events = RS:FindFirstChild("Events")
if not Events then warn("[KSCAP] ReplicatedStorage.Events not found") return end

local KSCAP = { paused = false, log = {} }
getgenv().KSCAP = KSCAP

-- pretty-print any value, compactly, depth-limited
local function fmt(v, depth)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then return string.format("%q", v)
    elseif t == "number" or t == "boolean" or t == "nil" then return tostring(v)
    elseif t == "Vector3" then return ("Vector3(%.1f, %.1f, %.1f)"):format(v.X, v.Y, v.Z)
    elseif t == "CFrame" then local p = v.Position; return ("CFrame(%.1f, %.1f, %.1f)"):format(p.X, p.Y, p.Z)
    elseif t == "Instance" then return ("<%s %s>"):format(v.ClassName, v:GetFullName())
    elseif t == "table" then
        if depth > 3 then return "{...}" end
        local parts = {}
        for k, val in pairs(v) do
            parts[#parts + 1] = ("[%s]=%s"):format(tostring(k), fmt(val, depth + 1))
            if #parts >= 20 then parts[#parts + 1] = "..."; break end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    else return "<" .. t .. ">" end
end

local function record(kind, remote, args)
    if KSCAP.paused then return end
    local parts = {}
    for i = 1, #args do parts[i] = fmt(args[i]) end
    local line = ("[KSCAP] %s | %s(%s)"):format(kind, remote.Name, table.concat(parts, ", "))
    KSCAP.log[#KSCAP.log + 1] = line
    print(line)
    if writefile then pcall(function()
        local out = {}
        for _, l in ipairs(KSCAP.log) do out[#out + 1] = l end
        writefile("KittySense_capture.txt", table.concat(out, "\n"))
    end) end
end

-- hook __namecall to catch FireServer / InvokeServer
local mt = getrawmetatable(game)
local old = mt.__namecall
setreadonly(mt, false)
mt.__namecall = newcclosure(function(self, ...)
    local method = getnamecallmethod()
    if (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" and self:IsDescendantOf(Events) then
        local args = { ... }
        pcall(record, method, self, args)
    end
    return old(self, ...)
end)
setreadonly(mt, true)

function KSCAP.pause() KSCAP.paused = true; warn("[KSCAP] paused") end
function KSCAP.resume() KSCAP.paused = false; warn("[KSCAP] resumed") end
function KSCAP.clear() KSCAP.log = {}; warn("[KSCAP] cleared") end
function KSCAP.dump() for _, l in ipairs(KSCAP.log) do print(l) end end

warn("=== KittySense capture ready <3  — do ONE action in-game, then copy the [KSCAP] lines ===")
