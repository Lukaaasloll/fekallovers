-- KittySense capture kit — full remote spy for Bee Swarm Simulator
-- Run it, then let the macro (or you) do EVERYTHING: farm, convert, quests, blender,
-- planters, challenges... It records every FireServer/InvokeServer on ReplicatedStorage.Events,
-- deduplicated so it won't spam. Then call KSCAP.summary() and send me the output.
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/capture.lua"))()
-- Console:  KSCAP.summary()  KSCAP.dump()  KSCAP.clear()  KSCAP.pause()  KSCAP.resume()
-- With writefile support, a live summary is saved to KittySense_capture.txt

local RS = game:GetService("ReplicatedStorage")
local Events = RS:FindFirstChild("Events")
if not Events then warn("[KSCAP] ReplicatedStorage.Events not found") return end

local KSCAP = { paused = false, seen = {}, order = {}, total = 0 }
getgenv().KSCAP = KSCAP

local function fmt(v, depth)
    depth = depth or 0
    local t = typeof(v)
    if t == "string" then return (#v > 60) and string.format("%q", v:sub(1, 60) .. "...") or string.format("%q", v)
    elseif t == "number" or t == "boolean" or t == "nil" then return tostring(v)
    elseif t == "Vector3" then return ("Vector3(%.1f,%.1f,%.1f)"):format(v.X, v.Y, v.Z)
    elseif t == "CFrame" then local p = v.Position; return ("CFrame(%.1f,%.1f,%.1f)"):format(p.X, p.Y, p.Z)
    elseif t == "Instance" then return ("<%s %s>"):format(v.ClassName, v.Name)
    elseif t == "table" then
        if depth > 3 then return "{...}" end
        local parts = {}
        for k, val in pairs(v) do
            parts[#parts + 1] = ("%s=%s"):format(tostring(k), fmt(val, depth + 1))
            if #parts >= 24 then parts[#parts + 1] = "..."; break end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    else return "<" .. t .. ">" end
end

-- a key that groups identical call shapes (remote + method + first arg if it's a string/enum)
local function keyOf(method, remote, args)
    local k = method .. ":" .. remote.Name
    local a1 = args[1]
    if typeof(a1) == "string" then k = k .. ":" .. a1
    elseif typeof(a1) == "table" and typeof(a1.Name) == "string" then k = k .. ":" .. a1.Name end
    return k
end

local function saveFile()
    if not writefile then return end
    pcall(function()
        local out = { ("KittySense capture — %d unique calls, %d total\n"):format(#KSCAP.order, KSCAP.total) }
        for _, k in ipairs(KSCAP.order) do
            local e = KSCAP.seen[k]
            out[#out + 1] = ("x%-5d %s | %s(%s)"):format(e.count, e.method, e.remote, e.example)
        end
        writefile("KittySense_capture.txt", table.concat(out, "\n"))
    end)
end

local function record(method, remote, args)
    if KSCAP.paused then return end
    KSCAP.total += 1
    local k = keyOf(method, remote, args)
    local e = KSCAP.seen[k]
    if e then
        e.count += 1
        return  -- duplicate: just count it, no printing, no disk write (keeps the game smooth)
    end
    local parts = {}
    for i = 1, #args do parts[i] = fmt(args[i]) end
    e = { count = 1, method = method, remote = remote.Name, example = table.concat(parts, ", ") }
    KSCAP.seen[k] = e
    KSCAP.order[#KSCAP.order + 1] = k
    print(("[KSCAP] NEW | %s(%s)"):format(remote.Name, e.example))
    saveFile()  -- only on a brand-new unique remote (rare), never on repeats
end

-- parent-walk WITHOUT namecalls (.Parent is a property, so no recursion into our hook)
local function inEvents(inst)
    local p = inst.Parent
    while p do if p == Events then return true end p = p.Parent end
    return false
end

-- hookmetamethod handles readonly + yielding correctly, so InvokeServer (items, blender,
-- quests) keeps working. This is the key fix over a manual newcclosure hook.
local old
old = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()
    if (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" and inEvents(self) then
        pcall(record, method, self, { ... })
    end
    return old(self, ...)
end)

function KSCAP.summary()
    print(("========== KittySense capture: %d unique remotes, %d total calls =========="):format(#KSCAP.order, KSCAP.total))
    for _, k in ipairs(KSCAP.order) do
        local e = KSCAP.seen[k]
        print(("x%-5d %s | %s(%s)"):format(e.count, e.method, e.remote, e.example))
    end
    print("=================================== end ===================================")
end
KSCAP.dump = KSCAP.summary
function KSCAP.clear() KSCAP.seen = {}; KSCAP.order = {}; KSCAP.total = 0; warn("[KSCAP] cleared") end
function KSCAP.pause() KSCAP.paused = true; warn("[KSCAP] paused") end
function KSCAP.resume() KSCAP.paused = false; warn("[KSCAP] resumed") end

warn("=== KittySense capture ready <3  — let the macro run everything, then call KSCAP.summary() ===")
