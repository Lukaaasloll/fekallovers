-- Vesper: Christmas ornament collector for Tower Defense Simulator.
-- When an ornament drops on the map, your character WALKS to it (Roblox pathfinding, no teleport, no flying),
-- picks it up and walks back where it stood.
-- Load:  loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/tds_ornaments.lua"))()
-- Always on, nothing to switch. Loading it again replaces the running copy. It reloads itself after every teleport.
local VERSION = "v8"
local env = (getgenv and getgenv()) or _G
if type(env.VesperOrnaments) == "table" and env.VesperOrnaments.stop then pcall(env.VesperOrnaments.stop) end

if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
while not Players.LocalPlayer do task.wait(0.1) end      -- after a teleport the script can start before the player exists
local RS = game:GetService("ReplicatedStorage")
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
local logged, lastLine, lastAt = 0, nil, 0
local function log(msg)
    if logged > 3000 or not appendfile then return end
    if msg == lastLine and os.clock() - lastAt < 30 then return end   -- no spam of the same line
    lastLine, lastAt = msg, os.clock()
    logged = logged + 1
    pcall(appendfile, LOG, os.date("%H:%M:%S ") .. msg .. "\n")
end
pcall(function()   -- keep the log across servers (it restarts after 300 KB)
    local line = "\n" .. os.date("%Y-%m-%d %H:%M:%S ") .. "Vesper ornaments " .. VERSION .. " started in place " .. game.PlaceId .. "\n"
    if isfile and isfile(LOG) and appendfile and #readfile(LOG) < 300000 then appendfile(LOG, line) elseif writefile then writefile(LOG, line) end
end)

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
    label.Size = UDim2.fromOffset(200, 26)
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
    if l then l.Text = ("Vesper ornaments %s  ·  %d picked"):format(VERSION, S.got) end
end
status()

local function body()
    local me = Players.LocalPlayer
    if not me then                       -- leaving the server (teleport): this copy is done
        S.alive = false
        return
    end
    local c = me.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local r = c and c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then return h, r end
end

-- one step: walk to a point and wait until reached (or a short timeout)
-- stuck (a rock, a fence): jump; still stuck after two jumps: step sideways and try again
local function stepTo(h, r, pos, keepGoing)
    h:MoveTo(pos)
    local t0, lastPos, lastMove, jumps = os.clock(), r.Position, os.clock(), 0
    while os.clock() - t0 < 4 do
        if not keepGoing() then return false end
        local flat = Vector3.new(pos.X - r.Position.X, 0, pos.Z - r.Position.Z)
        if flat.Magnitude < 2.5 then return true end
        local moved = Vector3.new(r.Position.X - lastPos.X, 0, r.Position.Z - lastPos.Z).Magnitude
        if moved > 0.6 then
            lastPos, lastMove = r.Position, os.clock()
        elseif os.clock() - lastMove > 0.5 then
            jumps = jumps + 1
            log(("stuck at %s (try %d)"):format(tostring(Vector3.new(math.floor(r.Position.X), math.floor(r.Position.Y), math.floor(r.Position.Z))), jumps))
            if jumps <= 2 then
                h.Jump = true
            else
                local dir = flat.Unit
                local side = Vector3.new(-dir.Z, 0, dir.X) * ((jumps % 2 == 0) and 4 or -4)
                h:MoveTo(r.Position + side)
                task.wait(0.5)
                h.Jump = true
            end
            h:MoveTo(pos)
            lastPos, lastMove = r.Position, os.clock()
        end
        task.wait(0.05)
    end
    return true
end

-- nothing between us and the point (at waist height): walk straight, it's faster than a path
local function clearLine(r, pos)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { lp.Character, workspace.CurrentCamera }
    local from = r.Position - Vector3.new(0, 1, 0)
    local to = pos + Vector3.new(0, 1, 0)
    return workspace:Raycast(from, to - from, params) == nil
end

-- walk to a position: straight if clear, else along a computed path; keepGoing() can cancel it
local function walkTo(pos, keepGoing)
    local h, r = body()
    if not h then return false end
    if clearLine(r, pos) then
        S.method = "straight"
        return stepTo(h, r, pos, keepGoing)
    end
    local path = PFS:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
    local ok = pcall(function() path:ComputeAsync(r.Position, pos) end)
    local t0 = os.clock()
    S.method = (ok and path.Status == Enum.PathStatus.Success) and "path" or "no path"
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

local home, idleSince = nil, os.clock()
local function tick()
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
            local startDist, started, near = best, os.clock(), false
            local watchNear = task.spawn(function()
                while still() do
                    if (target.Position - r.Position).Magnitude < 7 then near = true end
                    task.wait(0.05)
                end
            end)
            walkTo(target.Position, still)
            if still() and (target.Position - r.Position).Magnitude < 5 and firetouchinterest then
                pcall(firetouchinterest, r, target, 0)       -- standing on it: make sure the touch registers
                pcall(firetouchinterest, r, target, 1)
            end
            local t0 = os.clock()
            while still() and os.clock() - t0 < 0.6 do task.wait(0.05) end
            pcall(task.cancel, watchNear)
            local took = os.clock() - started
            if still() then
                queue[target] = nil          -- didn't go away: skip it, don't get stuck
                S.missed = S.missed + 1
                log(("MISS stood next to it but it stayed (%s, %.0f studs, %.1fs, gap %.1f)"):format(S.method or "?", startDist, took, (target.Position - r.Position).Magnitude))
            elseif near then
                S.got = S.got + 1
                log(("got #%d (%s, %.0f studs, %.1fs)"):format(S.got, S.method or "?", startDist, took))
            else
                S.late = (S.late or 0) + 1
                log(("GONE before we got there (%s, %.0f studs, %.1fs) - late %d"):format(S.method or "?", startDist, took, S.late))
            end
            status()
            idleSince = os.clock()
        else
            if home and h and os.clock() - idleSince > 6 then   -- more drops usually follow: wait a bit before walking back
                local back = home
                home = nil
                walkTo(back, function() return S.alive and next(queue) == nil end)   -- a new ornament interrupts the walk back
            end
            task.wait(0.15)
        end
end

task.spawn(function()
    while S.alive do
        local ok, err = xpcall(tick, debug.traceback)
        if not ok then
            log("error: " .. tostring(err):gsub("\n", " | "))
            task.wait(1)            -- never let one error stop the collector
        end
    end
end)

function S.stop()
    S.alive, S.on = false, false
    for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
    if gui then pcall(function() gui:Destroy() end) end
end

log("watching for ornaments (mesh " .. MESH .. ")")
task.spawn(function()                     -- the event counter (top right), to see the real rate
    task.wait(5)
    pcall(function()
        for _, d in ipairs(lp.PlayerGui:GetDescendants()) do
            if d:IsA("TextLabel") and d.Parent and d.Parent.Name == "Christmas Incident" then
                log("counter " .. d.Text)
                local c = S.conns
                c[#c + 1] = d:GetPropertyChangedSignal("Text"):Connect(function() log("counter " .. d.Text) end)
                break
            end
        end
    end)
end)
