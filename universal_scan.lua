-- universal_scan.lua — Pollenix universal game dumper (works in any Roblox game)
-- Dumps everything useful for building a script: game info, every remote, interactables
-- (ProximityPrompts / ClickDetectors / touch parts), NPCs & mobs, your player data,
-- class counts and the trees of all main services. Saves a file and copies it to clipboard.
--
-- Run:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/universal_scan.lua"))()
--
-- Optional settings (set BEFORE running):
--   getgenv().UDUMP = { maxDepth = 6, maxChildren = 40, maxLines = 80000, clipboard = true }
--   maxDepth    = how deep the service trees go
--   maxChildren = max different child kinds shown per folder (same name+class are merged as "xN")
--   maxLines    = hard cap on report size

local env = (getgenv and getgenv()) or _G
local cfg = env.UDUMP or {}
local MAX_DEPTH = cfg.maxDepth or 6
local MAX_CHILDREN = cfg.maxChildren or 40
local MAX_LINES = cfg.maxLines or 80000
local USE_CLIPBOARD = cfg.clipboard ~= false

local Players = game:GetService("Players")
local plr = Players.LocalPlayer

local out, lines, ops, truncated = {}, 0, 0, false
local function add(s)
    if lines >= MAX_LINES then truncated = true return end
    lines = lines + 1
    out[lines] = tostring(s)
end
local function sect(s) add("") add("==== " .. s .. " ====") end
local function yield()
    ops = ops + 1
    if ops % 500 == 0 then task.wait() end
end

---------------------------------------------------------------- formatting
local function r(n) return math.floor(n + 0.5) end
local function fmt(v)
    local t = typeof(v)
    if t == "Vector3" then return ("%d,%d,%d"):format(r(v.X), r(v.Y), r(v.Z))
    elseif t == "Vector2" then return ("%d,%d"):format(r(v.X), r(v.Y))
    elseif t == "CFrame" then local p = v.Position return ("CF(%d,%d,%d)"):format(r(p.X), r(p.Y), r(p.Z))
    elseif t == "Color3" then return ("rgb(%d,%d,%d)"):format(r(v.R * 255), r(v.G * 255), r(v.B * 255))
    elseif t == "BrickColor" then return v.Name
    elseif t == "Instance" then local ok, n = pcall(function() return v:GetFullName() end) return ok and n or "?"
    elseif t == "string" then
        local s = v:gsub("\n", " | ")
        if #s > 140 then s = s:sub(1, 140) .. "..." end
        return '"' .. s .. '"'
    elseif t == "number" then
        if v == math.floor(v) then return tostring(v) end
        return ("%.2f"):format(v)
    end
    return tostring(v)
end

local function attrs(inst)
    local t = {}
    pcall(function()
        for k, v in pairs(inst:GetAttributes()) do t[#t + 1] = k .. "=" .. fmt(v) end
    end)
    table.sort(t)
    return #t > 0 and (" {" .. table.concat(t, ", ") .. "}") or ""
end

local function pivotOf(inst)
    local ok, cf = pcall(function() return inst:GetPivot() end)
    return ok and cf and cf.Position or nil
end

local function detail(i)
    local s = ""
    pcall(function()
        if i:IsA("ValueBase") then
            s = " val=" .. fmt(i.Value)
        elseif i:IsA("TextLabel") or i:IsA("TextButton") or i:IsA("TextBox") then
            if i.Text ~= "" then s = " text=" .. fmt(i.Text) end
        elseif i:IsA("ImageLabel") or i:IsA("ImageButton") then
            if i.Image ~= "" then s = " img=" .. i.Image end
        elseif i:IsA("BasePart") then
            s = " pos=" .. fmt(i.Position) .. " size=" .. fmt(i.Size)
            if i.Transparency >= 1 then s = s .. " invisible" end
            if not i.CanCollide then s = s .. " nocollide" end
        elseif i:IsA("Model") then
            local p = pivotOf(i)
            if p then s = " pos=" .. fmt(p) end
        elseif i:IsA("ProximityPrompt") then
            s = (" action=%s object=%s key=%s hold=%s dist=%s"):format(fmt(i.ActionText), fmt(i.ObjectText),
                tostring(i.KeyboardKeyCode.Name), fmt(i.HoldDuration), fmt(i.MaxActivationDistance))
        elseif i:IsA("ClickDetector") then
            s = " dist=" .. fmt(i.MaxActivationDistance)
        elseif i:IsA("Humanoid") then
            s = (" hp=%s/%s ws=%s jp=%s"):format(fmt(i.Health), fmt(i.MaxHealth), fmt(i.WalkSpeed),
                fmt(i.UseJumpPower and i.JumpPower or i.JumpHeight))
        elseif i:IsA("Sound") then
            s = " id=" .. i.SoundId
        elseif i:IsA("Decal") or i:IsA("Texture") then
            s = " tex=" .. i.Texture
        elseif i:IsA("Animation") then
            s = " anim=" .. i.AnimationId
        elseif i:IsA("Tool") then
            s = " tip=" .. fmt(i.ToolTip)
        elseif i:IsA("GuiObject") and not i.Visible then
            s = " hidden"
        end
    end)
    return s .. attrs(i)
end

---------------------------------------------------------------- tree dump
-- children with the same name+class are merged ("Coin [Part] x250") and only the first is expanded
local function tree(root, maxDepth)
    if not root then return end
    local okKids, rootKids = pcall(function() return root:GetChildren() end)
    if not okKids then add(tostring(root) .. " (no access)") return end
    add(root:GetFullName() .. " [" .. root.ClassName .. "] (" .. #rootKids .. ")" .. detail(root))
    local function walk(inst, depth)
        if truncated then return end
        local ok, kids = pcall(function() return inst:GetChildren() end)
        if not ok then return end
        local groups, order = {}, {}
        for _, c in ipairs(kids) do
            local key = c.Name .. "\0" .. c.ClassName
            local g = groups[key]
            if not g then
                g = { first = c, n = 0 }
                groups[key] = g
                order[#order + 1] = key
            end
            g.n = g.n + 1
        end
        local pad = ("  "):rep(depth)
        for idx, key in ipairs(order) do
            if truncated then return end
            if idx > MAX_CHILDREN then
                add(pad .. "... +" .. (#order - MAX_CHILDREN) .. " more kinds")
                break
            end
            local g = groups[key]
            local c = g.first
            local nk = #c:GetChildren()
            add(("%s%s [%s]%s (%d)%s"):format(pad, c.Name, c.ClassName, g.n > 1 and (" x" .. g.n) or "", nk, detail(c)))
            yield()
            if nk > 0 and depth < maxDepth then walk(c, depth + 1) end
        end
    end
    walk(root, 1)
end

local function svc(name)
    local ok, s = pcall(function() return game:GetService(name) end)
    return ok and s or nil
end

---------------------------------------------------------------- 1. game info
local startClock = os.clock()
local gameName = "?"
pcall(function() gameName = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
local executor = "?"
pcall(function() if identifyexecutor then executor = table.concat({ identifyexecutor() }, " ") end end)

add("Pollenix universal scan — " .. os.date("%Y-%m-%d %H:%M:%S"))
sect("GAME")
add("Name: " .. gameName)
add("PlaceId: " .. game.PlaceId .. "   GameId: " .. game.GameId .. "   PlaceVersion: " .. game.PlaceVersion)
add("JobId: " .. game.JobId)
add("Players: " .. #Players:GetPlayers() .. "/" .. Players.MaxPlayers)
add("Executor: " .. executor)
add("You: " .. plr.Name .. " (" .. plr.UserId .. ")" .. (plr.Team and (" team=" .. plr.Team.Name) or ""))
local myRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
if myRoot then add("Your position: " .. fmt(myRoot.Position)) end

---------------------------------------------------------------- one pass over everything
local scanServices = { "Workspace", "ReplicatedStorage", "ReplicatedFirst", "StarterGui", "StarterPack",
    "StarterPlayer", "Lighting", "SoundService", "Teams", "Chat", "TextChatService", "Players" }

local remotes, bindables, prompts, clicks, touches, npcs, tools, modules, spawns = {}, {}, {}, {}, {}, {}, {}, {}, {}
local classCount, total = {}, 0
local charSet = {}
for _, p in ipairs(Players:GetPlayers()) do if p.Character then charSet[p.Character] = true end end

local function inCharacter(i)
    local m = i:FindFirstAncestorOfClass("Model")
    while m do
        if charSet[m] then return true end
        m = m:FindFirstAncestorOfClass("Model")
    end
    return false
end

for _, name in ipairs(scanServices) do
    local s = svc(name)
    if s then
        local ok, all = pcall(function() return s:GetDescendants() end)
        if ok then
            for _, i in ipairs(all) do
                total = total + 1
                if total % 3000 == 0 then task.wait() end
                local cls = i.ClassName
                if name == "Workspace" then classCount[cls] = (classCount[cls] or 0) + 1 end
                if cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent" then
                    remotes[#remotes + 1] = i
                elseif cls == "BindableEvent" or cls == "BindableFunction" then
                    bindables[#bindables + 1] = i
                elseif cls == "ProximityPrompt" then
                    prompts[#prompts + 1] = i
                elseif cls == "ClickDetector" then
                    clicks[#clicks + 1] = i
                elseif cls == "TouchTransmitter" and name == "Workspace" then
                    touches[#touches + 1] = i
                elseif cls == "Humanoid" and name == "Workspace" and i.Parent and not charSet[i.Parent] then
                    npcs[#npcs + 1] = i
                elseif cls == "Tool" then
                    tools[#tools + 1] = i
                elseif cls == "ModuleScript" and (name == "ReplicatedStorage" or name == "ReplicatedFirst") then
                    modules[#modules + 1] = i
                elseif cls == "SpawnLocation" then
                    spawns[#spawns + 1] = i
                end
            end
        end
    end
end

local function posOf(i)
    local p = i.Parent
    if not p then return "" end
    if p:IsA("BasePart") then return " @" .. fmt(p.Position) end
    if p:IsA("Attachment") then return " @" .. fmt(p.WorldPosition) end
    local pv = pivotOf(p)
    return pv and (" @" .. fmt(pv)) or ""
end

---------------------------------------------------------------- 2. remotes
sect("REMOTES (" .. #remotes .. ")")
table.sort(remotes, function(a, b) return a:GetFullName() < b:GetFullName() end)
for _, i in ipairs(remotes) do add(i.ClassName .. "  " .. i:GetFullName() .. attrs(i)) yield() end

sect("BINDABLES (" .. #bindables .. ")")
for _, i in ipairs(bindables) do add(i.ClassName .. "  " .. i:GetFullName()) yield() end

---------------------------------------------------------------- 3. interactables
sect("PROXIMITY PROMPTS (" .. #prompts .. ")")
for _, i in ipairs(prompts) do add(i:GetFullName() .. posOf(i) .. detail(i)) yield() end

sect("CLICK DETECTORS (" .. #clicks .. ")")
for _, i in ipairs(clicks) do add(i:GetFullName() .. posOf(i) .. detail(i)) yield() end

sect("TOUCH PARTS (" .. #touches .. ", merged by name)")
do
    local byName, order = {}, {}
    for _, i in ipairs(touches) do
        local p = i.Parent
        if p and not inCharacter(p) then
            local key = p.Name .. " in " .. (p.Parent and p.Parent:GetFullName() or "?")
            if not byName[key] then byName[key] = { n = 0, first = p } order[#order + 1] = key end
            byName[key].n = byName[key].n + 1
        end
    end
    for _, k in ipairs(order) do
        local g = byName[k]
        add(k .. (g.n > 1 and (" x" .. g.n) or "") .. posOf(g.first.Parent and g.first or g.first) .. (g.first:IsA("BasePart") and (" @" .. fmt(g.first.Position)) or ""))
        yield()
    end
end

sect("SPAWN LOCATIONS (" .. #spawns .. ")")
for _, i in ipairs(spawns) do add(i:GetFullName() .. " @" .. fmt(i.Position)) end

---------------------------------------------------------------- 4. NPCs / mobs
sect("NPCS / MOBS (" .. #npcs .. ", humanoids that aren't players)")
do
    local byName, order = {}, {}
    for _, h in ipairs(npcs) do
        local m = h.Parent
        local key = m.Name .. " in " .. (m.Parent and m.Parent:GetFullName() or "?")
        if not byName[key] then byName[key] = { n = 0, h = h } order[#order + 1] = key end
        byName[key].n = byName[key].n + 1
    end
    for _, k in ipairs(order) do
        local g = byName[k]
        local p = pivotOf(g.h.Parent)
        add(k .. (g.n > 1 and (" x" .. g.n) or "") .. (p and (" @" .. fmt(p)) or "") .. detail(g.h) .. attrs(g.h.Parent))
        yield()
    end
end

---------------------------------------------------------------- 5. local player
sect("LOCAL PLAYER")
add("Attributes:" .. attrs(plr))
local function dumpValues(root, prefix, depth)
    if depth > 6 then return end
    for _, c in ipairs(root:GetChildren()) do
        if c:IsA("ValueBase") then
            add(prefix .. c.Name .. " [" .. c.ClassName .. "] = " .. fmt(c.Value) .. attrs(c))
        elseif not c:IsA("PlayerGui") and not c:IsA("PlayerScripts") and not c:IsA("Backpack") and not c:IsA("GuiBase")
            and c ~= plr.Character then
            add(prefix .. c.Name .. " [" .. c.ClassName .. "]" .. attrs(c))
        end
        yield()
        if c:IsA("Folder") or c:IsA("Configuration") or c:IsA("ValueBase") then
            dumpValues(c, prefix .. "  ", depth + 1)
        end
    end
end
add("Children / data values:")
dumpValues(plr, "  ", 1)

local bp = plr:FindFirstChildOfClass("Backpack")
if bp then
    local names = {}
    for _, t in ipairs(bp:GetChildren()) do names[#names + 1] = t.Name end
    add("Backpack: " .. (#names > 0 and table.concat(names, ", ") or "(empty)"))
end

if plr.Character then
    sect("YOUR CHARACTER")
    tree(plr.Character, 2)
end

---------------------------------------------------------------- 6. tools / modules
sect("TOOLS (" .. #tools .. ")")
for _, i in ipairs(tools) do add(i:GetFullName() .. detail(i)) yield() end

sect("MODULE SCRIPTS in ReplicatedStorage/First (" .. #modules .. ")")
for _, i in ipairs(modules) do add(i:GetFullName()) yield() end

---------------------------------------------------------------- 7. workspace class counts
sect("WORKSPACE CLASS COUNTS (" .. total .. " instances scanned in all services)")
do
    local arr = {}
    for k, v in pairs(classCount) do arr[#arr + 1] = { k, v } end
    table.sort(arr, function(a, b) return a[2] > b[2] end)
    for n = 1, math.min(40, #arr) do add(("%7d  %s"):format(arr[n][2], arr[n][1])) end
end

---------------------------------------------------------------- 8. service trees
local treeDepth = {
    { "ReplicatedStorage", MAX_DEPTH },
    { "ReplicatedFirst", MAX_DEPTH },
    { "Workspace", math.min(MAX_DEPTH, 4) },
    { "StarterGui", MAX_DEPTH },
    { "StarterPack", 3 },
    { "StarterPlayer", 4 },
    { "Lighting", 2 },
    { "Teams", 2 },
    { "SoundService", 2 },
}
for _, t in ipairs(treeDepth) do
    local s = svc(t[1])
    if s then
        sect("TREE: " .. t[1])
        tree(s, t[2])
    end
end

local pg = plr:FindFirstChildOfClass("PlayerGui")
if pg then
    sect("TREE: PlayerGui (your live screen GUI)")
    tree(pg, MAX_DEPTH)
end

---------------------------------------------------------------- 9. executor extras
if getnilinstances then
    sect("NIL INSTANCES (parented to nil)")
    pcall(function()
        local byKey, order = {}, {}
        for _, i in ipairs(getnilinstances()) do
            local key = i.Name .. " [" .. i.ClassName .. "]"
            if not byKey[key] then byKey[key] = 0 order[#order + 1] = key end
            byKey[key] = byKey[key] + 1
        end
        for n, k in ipairs(order) do
            if n > 300 then add("... +" .. (#order - 300) .. " more") break end
            add(k .. (byKey[k] > 1 and (" x" .. byKey[k]) or ""))
        end
    end)
end

if getloadedmodules then
    pcall(function() add("") add("Loaded modules: " .. #getloadedmodules()) end)
end

---------------------------------------------------------------- save
if truncated then add("") add("!!! report cut at " .. MAX_LINES .. " lines (raise getgenv().UDUMP.maxLines)") end
add("")
add(("Done in %.1f s, %d lines"):format(os.clock() - startClock, lines))

local report = table.concat(out, "\n")
local safeName = gameName:gsub("[^%w%-_ ]", ""):gsub("%s+", "_"):sub(1, 40)
if safeName == "" then safeName = "game" end
local fileName = ("Pollenix_dumps/%s_%d_%s.txt"):format(safeName, game.PlaceId, os.date("%Y%m%d_%H%M%S"))

local saved = false
pcall(function()
    if makefolder and isfolder and not isfolder("Pollenix_dumps") then makefolder("Pollenix_dumps") end
    writefile(fileName, report)
    saved = true
end)
if not saved then
    fileName = ("Pollenix_scan_%d.txt"):format(game.PlaceId)
    saved = pcall(writefile, fileName, report)
end

local clipped = false
if USE_CLIPBOARD and setclipboard and #report < 4000000 then
    clipped = pcall(setclipboard, report)
end

print(("[Pollenix] universal scan done: %d lines, %d remotes, %d prompts, %d NPCs%s%s"):format(
    lines, #remotes, #prompts, #npcs,
    saved and (" — saved to workspace/" .. fileName) or " — could not save file",
    clipped and " — copied to clipboard" or ""))
