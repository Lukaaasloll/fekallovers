-- Vesper: Christmas ornament collector for Tower Defense Simulator.
-- When an ornament drops on the map, your character WALKS to it (Roblox pathfinding, no teleport, no flying),
-- picks it up and walks back where it stood.
-- Load:  loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/tds_ornaments.lua"))()
-- F6 turns it on/off. Loading it again replaces the running copy. It reloads itself after every teleport.
local env = (getgenv and getgenv()) or _G
if type(env.VesperOrnaments) == "table" and env.VesperOrnaments.stop then pcall(env.VesperOrnaments.stop) end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local PFS = game:GetService("PathfindingService")
local lp = Players.LocalPlayer

local S = { on = true, got = 0, missed = 0, alive = true, conns = {} }
env.VesperOrnaments = S

-- keep running in the next server too (lobby -> match -> lobby)
local SRC = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/tds_ornaments.lua"
local qot = queue_on_teleport or (syn and syn.queue_on_teleport)
if qot and not env.VesperOrnamentsQueued then
    env.VesperOrnamentsQueued = true
    pcall(qot, ('pcall(function() loadstring(game:HttpGet(%q))() end)'):format(SRC))
end

-- the dropped ornament uses the mesh of the game's own pickup model
local MESH = "rbxassetid://130604309349596"
pcall(function()
    local m = RS:WaitForChild("Assets", 10):WaitForChild("ItemPickups", 10):WaitForChild("Models", 10):FindFirstChild("Ornament")
    if m and m.MeshId ~= "" then MESH = m.MeshId end
end)

local LOG = "Vesper_ornaments_log.txt"
local logged = 0
local function log(msg)
    if logged > 200 or not appendfile then return end
    logged = logged + 1
    pcall(appendfile, LOG, os.date("%H:%M:%S ") .. msg .. "\n")
end
pcall(function() if writefile then writefile(LOG, os.date("%Y-%m-%d %H:%M:%S ") .. "Vesper ornaments started in place " .. game.PlaceId .. "\n") end end)

local function isOrnament(d)
    if not (d:IsA("MeshPart") and d.MeshId == MESH) then return false end
    if not d:IsDescendantOf(workspace) or d.Size.Magnitude > 4 then return false end   -- the big enemy ornaments are not pickups
    local model = d:FindFirstAncestorOfClass("Model")
    if model and model:FindFirstChildOfClass("Humanoid") then return false end
    return true
end

local queue = {}
local function consider(d)
    if S.alive and isOrnament(d) then
        if not queue[d] then log(("seen %s @ %s"):format(d:GetFullName(), tostring(d.Position))) end
        queue[d] = os.clock()
    end
end
for _, d in ipairs(workspace:GetDescendants()) do consider(d) end
S.conns[#S.conns + 1] = workspace.DescendantAdded:Connect(function(d)
    if d:IsA("MeshPart") then task.defer(consider, d) end
end)

-- small status line
local gui
pcall(function()
    gui = Instance.new("ScreenGui")
    gui.Name = "VesperOrnaments"
    gui.ResetOnSpawn = false
    local label = Instance.new("TextLabel")
    label.Name = "Status"
    label.Size = UDim2.fromOffset(250, 26)
    label.Position = UDim2.new(0, 12, 1, -120)
    label.BackgroundColor3 = Color3.fromRGB(18, 18, 29)
    label.BackgroundTransparency = 0.15
    label.TextColor3 = Color3.fromRGB(230, 225, 255)
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 14
    label.Parent = gui
    Instance.new("UICorner", label).CornerRadius = UDim.new(0, 8)
    gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
local function status()
    if not gui then return end
    local l = gui:FindFirstChild("Status")
    if l then l.Text = ("Vesper ornaments: %s  ·  %d picked  (F6)"):format(S.on and "ON" or "OFF", S.got) end
end
status()
S.conns[#S.conns + 1] = UIS.InputBegan:Connect(function(input, typing)
    if not typing and input.KeyCode == Enum.KeyCode.F6 then
        S.on = not S.on
        status()
    end
end)

local function body()
    local c = lp.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local r = c and c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then return h, r end
end

-- one step: walk to a point and wait until reached (or a short timeout)
local function stepTo(h, r, pos, keepGoing)
    h:MoveTo(pos)
    local t0 = os.clock()
    while os.clock() - t0 < 3 do
        if not keepGoing() then return false end
        local flat = Vector3.new(pos.X - r.Position.X, 0, pos.Z - r.Position.Z)
        if flat.Magnitude < 2.5 then return true end
        task.wait(0.05)
    end
    return true
end

-- walk to a position along a computed path; keepGoing() can cancel it
local function walkTo(pos, keepGoing)
    local h, r = body()
    if not h then return false end
    local path = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
    local ok = pcall(function() path:ComputeAsync(r.Position, pos) end)
    local t0 = os.clock()
    if ok and path.Status == Enum.PathStatus.Success then
        for _, wp in ipairs(path:GetWaypoints()) do
            if not keepGoing() or os.clock() - t0 > 25 then return false end
            if wp.Action == Enum.PathWaypointAction.Jump then h.Jump = true end
            stepTo(h, r, wp.Position, keepGoing)
        end
    else
        stepTo(h, r, pos, keepGoing)          -- no path found: walk straight at it
    end
    return true
end

task.spawn(function()
    local home, idleSince = nil, os.clock()
    while S.alive do
        local h, r = body()
        local target, best = nil, math.huge
        for p in pairs(queue) do
            if not p.Parent or not p:IsDescendantOf(workspace) then
                queue[p] = nil
            elseif r then
                local d = (p.Position - r.Position).Magnitude
                if d < best then target, best = p, d end
            end
        end
        if S.on and h and target then
            home = home or r.Position
            local function still() return S.alive and S.on and target.Parent ~= nil and target:IsDescendantOf(workspace) end
            walkTo(target.Position, still)
            if still() and (target.Position - r.Position).Magnitude < 5 and firetouchinterest then
                pcall(firetouchinterest, r, target, 0)       -- standing on it: make sure the touch registers
                pcall(firetouchinterest, r, target, 1)
            end
            local t0 = os.clock()
            while still() and os.clock() - t0 < 1 do task.wait(0.05) end
            if still() then
                queue[target] = nil          -- didn't go away: skip it, don't get stuck
                S.missed = S.missed + 1
                log("could not pick up " .. target:GetFullName())
            else
                S.got = S.got + 1
                log("picked up #" .. S.got)
            end
            status()
            idleSince = os.clock()
        else
            if home and h and os.clock() - idleSince > 3 then
                local back = home
                home = nil
                walkTo(back, function() return S.alive and next(queue) == nil end)   -- a new ornament interrupts the walk back
            end
            task.wait(0.15)
        end
    end
end)

function S.stop()
    S.alive, S.on = false, false
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    if gui then pcall(function() gui:Destroy() end) end
end

log("watching for ornaments (mesh " .. MESH .. ")")
