-- Vesper: Christmas ornament collector for Tower Defense Simulator.
-- When an ornament drops on the map, your character WALKS to it (Roblox pathfinding, no teleport, no flying),
-- picks it up and stays where it picked the last one.
-- Load (always the newest commit):
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/tds_load.lua"))()
-- Always on, nothing to switch. Loading it again replaces the running copy. It reloads itself after every teleport.
local VERSION = "v16"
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
-- raw.githubusercontent.com caches "main" for ~5 minutes, so the next server asks GitHub for the newest commit first
local LOADER = [[pcall(function()
    local sha
    pcall(function() sha = game:GetService("HttpService"):JSONDecode(game:HttpGet("https://api.github.com/repos/Lukaaasloll/fekallovers/commits/main")).sha end)
    loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/" .. (sha or "main") .. "/tds_ornaments.lua"))()
end)]]
local qot = queue_on_teleport or (syn and syn.queue_on_teleport)
if qot and not env.VesperOrnamentsQueued then
    env.VesperOrnamentsQueued = true
    pcall(qot, LOADER)
end

local LOG = "Vesper_ornaments_" .. lp.Name .. ".txt"     -- one log per account (several accounts can run it)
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

-- The server announces every dropped ornament: RemoteEvent ("ItemPickup", "Spawn", id, pos, replicator, landPos, ...),
-- then ("ItemPickup", "Pickup", id) once you walked into it and ("ItemPickup", "Despawn", id). Nothing is sent back:
-- the server only checks that your character is next to it, so the character has to walk there.
local queue = {}        -- id -> { pos = Vector3, alt = Vector3?, t = os.clock() }
local status            -- the status line is built below; declared here so the pickup handler can update it
local remote = RS:WaitForChild("RemoteEvent", 30)
if remote then
    S.conns[#S.conns + 1] = remote.OnClientEvent:Connect(function(kind, action, id, a, _, b)
        if kind ~= "ItemPickup" or id == nil then return end
        if action == "Spawn" then
            local land = typeof(b) == "Vector3" and b or nil
            local at = typeof(a) == "Vector3" and a or nil
            if land or at then
                queue[id] = { pos = land or at, alt = land and at or nil, t = os.clock() }
                log(("drop %s at %s"):format(tostring(id), tostring(land or at)))
            end
        elseif action == "Pickup" then
            local e = queue[id]
            if e and not e.picked then
                e.picked = true
                S.got = S.got + 1
                log(("got #%d (%.1fs after the drop)"):format(S.got, os.clock() - e.t))
                status()
            end
        elseif action == "Despawn" then
            queue[id] = nil
        end
    end)
else
    log("RemoteEvent not found")
end

-- small status line
local gui
pcall(function()
    gui = Instance.new("ScreenGui")
    gui.Name = "VesperOrnaments"
    gui.ResetOnSpawn = false
    local label = Instance.new("TextLabel")
    label.Name = "Status"
    label.Size = UDim2.fromOffset(330, 26)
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
local lastOrn = 0
local function writeOrn()               -- for Vesper Hub: ornaments per account and per hour
    if not writefile or os.clock() - lastOrn < 2 then return end
    lastOrn = os.clock()
    pcall(function()
        local me = Players.LocalPlayer
        if not me then return end
        if isfolder and not isfolder("Pollenix_bridge") then makefolder("Pollenix_bridge") end
        writefile("Pollenix_bridge/orn_" .. me.Name .. ".json", game:GetService("HttpService"):JSONEncode({
            player = me.Name, version = VERSION, total = S.total, startTotal = S.startTotal, got = S.got,
            missed = S.missed, place = game.PlaceId, job = game.JobId, t = os.time(),
        }))
    end)
end
function status()
    writeOrn()
    if not gui then return end
    local l = gui:FindFirstChild("Status")
    if l then
        if S.total then
            l.Text = ("Vesper ornaments %s  ·  +%s this match  ·  %s total"):format(VERSION, tostring(S.total - (S.startTotal or S.total)), tostring(S.total))
        else
            l.Text = ("Vesper ornaments %s  ·  %d picked"):format(VERSION, S.got)
        end
    end
end
status()
task.spawn(function()                     -- keep the Hub's file fresh between pickups
    while S.alive do
        lastOrn = 0
        writeOrn()
        task.wait(15)
    end
end)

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
        if flat.Magnitude < 2 then return true end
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

local idleSince = os.clock()
-- Several ornaments on the map: walk from one straight to the next. Reaching one is enough, the server's
-- confirmation comes a moment later; one not confirmed within 1.5 s gets a second visit, then it is skipped.
local function tick()
    local h, r = body()
    local target, tid, best = nil, nil, math.huge
    local now = os.clock()
    for id, e in pairs(queue) do
        if e.picked or now - e.t > 120 then
            queue[id] = nil
        elseif e.visits and e.visits >= 2 and now - (e.visitedAt or 0) > 1.5 then
            if not e.skip then
                e.skip = true
                S.missed = S.missed + 1
                log(("MISS at %s (visited twice, not taken)"):format(tostring(e.pos)))
            end
        elseif r and not e.skip and not (e.visitedAt and now - e.visitedAt < 1.5) then
            local d = (e.pos - r.Position).Magnitude
            if d < best then target, tid, best = e, id, d end
        end
    end
    if S.on and h and target then
        local function still() return S.alive and S.on and queue[tid] == target and not target.picked end
        local started = os.clock()
        local goal = (target.visits == 1 and target.alt) or target.pos   -- second visit: where it dropped instead
        walkTo(goal, still)
        target.visits = (target.visits or 0) + 1
        target.visitedAt = os.clock()
        if still() then
            log(("reached %s (%s, %.0f studs, %.1fs)"):format(tostring(tid), S.method or "?", best, os.clock() - started))
        end
        idleSince = os.clock()
    else
        task.wait(0.1)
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

log("listening for ornament drops (ItemPickup)")
task.spawn(function()                     -- the event counter (top right), to see the real rate
    task.wait(5)
    pcall(function()
        for _, d in ipairs(lp.PlayerGui:GetDescendants()) do
            if d:IsA("TextLabel") and d.Parent and d.Parent.Name == "Christmas Incident" then
                local function read()
                    local n = tonumber((d.Text:gsub("[^%d]", "")))
                    if n and n > 0 then
                        S.startTotal = S.startTotal or n
                        S.total = n
                        status()
                    end
                    log("counter " .. d.Text)
                end
                read()
                local c = S.conns
                c[#c + 1] = d:GetPropertyChangedSignal("Text"):Connect(read)
                break
            end
        end
    end)
end)
