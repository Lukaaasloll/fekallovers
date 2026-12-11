return function(req)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local TweenService = game:GetService("TweenService")
    local M = {}
    M.speed, M.maxSeconds = 70, 40     -- studs/s (measured Macroware avg)
    M.noclip = true
    M.skyRoute, M.skyMin, M.skyHeight = false, 180, 45  -- "Fly High On Long Trips" (off: straight line)
    local STAND = 3

    local function hrp()
        local c = Players.LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
    end

    -- NOCLIP: automatic — ON while flying, OFF on arrival so you stand on the surface.
    local noclipConn, active = nil, 0
    local function noclipOn()
        if noclipConn then return end
        noclipConn = RunService.Stepped:Connect(function()
            local c = Players.LocalPlayer.Character
            if c then
                for _, p in ipairs(c:GetDescendants()) do
                    if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
                end
            end
        end)
    end
    local function noclipOff() if noclipConn then noclipConn:Disconnect(); noclipConn = nil end end
    local function acquire() if not M.noclip then return end active += 1; noclipOn() end
    local function release() if not M.noclip then return end active = math.max(0, active - 1); if active == 0 then noclipOff() end end

    -- Stop Everything: block every trip and cancel the one in progress
    M.stopped, M._tw = false, nil
    function M.halt(on)
        M.stopped = on and true or false
        if on then
            pcall(function() if M._tw then M._tw:Cancel() end end)
            local root = hrp(); local bv = root and root:FindFirstChild("KSMove"); if bv then bv:Destroy() end
            active = 0; noclipOff()
        end
    end

    function M.hopTo(p)
        if M.stopped then return false end
        local root = hrp(); if not root then return false end
        root.CFrame = CFrame.new(p) * (root.CFrame - root.CFrame.Position); return true
    end

    -- fly to a point: TweenService on HRP.CFrame + BodyVelocity to float (beecon technique)
    function M.tweenTo(goal)
        if M.stopped then return false end
        local root = hrp(); if not root then return false end
        local target = (typeof(goal) == "Vector3") and (goal + Vector3.new(0, STAND, 0)) or goal.Position
        acquire()
        local ok = pcall(function()
            local bv = Instance.new("BodyVelocity")
            bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
            bv.Velocity = Vector3.zero
            bv.Name = "KSMove"
            bv.Parent = root
            local keepRot = root.CFrame - root.CFrame.Position
            local function leg(to, maxSec)
                if M.stopped then return end
                local dur = math.clamp((to - root.Position).Magnitude / M.speed, 0.05, maxSec or M.maxSeconds)
                local tw = TweenService:Create(root, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) * keepRot })
                M._tw = tw
                tw:Play()
                tw.Completed:Wait()
                M._tw = nil
            end
            -- long trips go up into the sky, across, and down (like Macroware) instead of straight
            -- through hills and buildings
            local flat = ((target - root.Position) * Vector3.new(1, 0, 1)).Magnitude
            if M.skyRoute and flat > M.skyMin then
                local y = math.max(root.Position.Y, target.Y) + M.skyHeight
                leg(Vector3.new(root.Position.X, y, root.Position.Z), 4)
                leg(Vector3.new(target.X, y, target.Z))
                leg(target, 4)
            else
                leg(target)
            end
            bv:Destroy()
        end)
        release()
        return ok and not M.stopped
    end

    -- Movement Method "Walk": walk there like a player, AROUND the map (PathfindingService + Humanoid:MoveTo).
    -- Why paths used to fail (NoPath everywhere, verified in game): every field sits in an invisible box of
    -- CanCollide parts (40-stud walls + a lid) that only bees/monsters collide with - the player's collision
    -- group passes through them, but the pathfinder saw closed boxes. Those parts get a PathfindingModifier
    -- with PassThrough (client side, changes nothing else). Some field interiors are still off the navmesh:
    -- then we walk the path to the last reachable point on the way and the rest straight in.
    M.method = "Tween"
    local tween = M.tweenTo
    local PFS = game:GetService("PathfindingService")
    local PS = game:GetService("PhysicsService")
    local passReady = false
    local function preparePass()
        if passReady then return end
        passReady = true
        local root = hrp(); local myGroup = (root and root.CollisionGroup) or "Default"
        local cache = {}
        local function mark(p)
            if not (p:IsA("BasePart") and p.CanCollide) then return end
            local c = Players.LocalPlayer.Character
            if c and p:IsDescendantOf(c) then return end
            local g = p.CollisionGroup
            local col = cache[g]
            if col == nil then
                local ok, r = pcall(function() return PS:CollisionGroupsAreCollidable(g, myGroup) end)
                col = (not ok) or r; cache[g] = col
            end
            if not col and not p:FindFirstChild("PollenixPass") then
                local m = Instance.new("PathfindingModifier"); m.Name = "PollenixPass"; m.PassThrough = true; m.Parent = p
            end
        end
        for _, d in ipairs(workspace:GetDescendants()) do pcall(mark, d) end
        workspace.DescendantAdded:Connect(function(d) pcall(mark, d) end)
    end
    local rayP = RaycastParams.new(); rayP.FilterType = Enum.RaycastFilterType.Exclude; rayP.RespectCanCollide = true
    local function ground(p)
        rayP.FilterDescendantsInstances = { Players.LocalPlayer.Character }
        local r = workspace:Raycast(p + Vector3.new(0, 30, 0), Vector3.new(0, -200, 0), rayP)
        return r and (r.Position + Vector3.new(0, 3, 0)) or p
    end
    local AGENT = { AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = true, WaypointSpacing = 8 }
    local function compute(a, b)
        local path = PFS:CreatePath(AGENT)
        local ok = pcall(function() path:ComputeAsync(a, b) end)
        if ok and path.Status == Enum.PathStatus.Success then return path:GetWaypoints() end
    end
    -- path to the target, or to the reachable point closest to it on the straight line (+ the rest straight)
    local function plan(from, target)
        local g = ground(target)
        local wps = compute(from, g)
        if wps then return wps, nil end
        for i = 9, 1, -1 do
            local mid = ground(from:Lerp(target, i / 10))
            wps = compute(from, mid)
            if wps then return wps, g end
        end
        return nil, g
    end
    local flat = Vector3.new(1, 0, 1)
    local function dbg(...) if M.log then pcall(M.log, string.format(...)) end end
    -- walk to one point: MoveTo, jump when told or blocked; false when stuck
    local function stepTo(pos, jump)
        local root, hum = hrp(); if not (root and hum) then return false end
        if jump then hum.Jump = true end
        hum:MoveTo(pos)
        local best, lastGain, t0 = ((root.Position - pos) * flat).Magnitude, os.clock(), os.clock()
        while ((root.Position - pos) * flat).Magnitude > 3.5 do
            if M.method ~= "Walk" or M.stopped then return false end
            task.wait(0.05)
            root, hum = hrp(); if not (root and hum) then return false end
            local d = ((root.Position - pos) * flat).Magnitude
            if pos.Y - root.Position.Y > 9 then dbg("fell off at %s (wanted y %.0f)", tostring(root.Position), pos.Y); return false end
            if d < best - 0.5 then best = d; lastGain = os.clock() end
            if os.clock() - lastGain > 0.6 then hum.Jump = true end
            if os.clock() - lastGain > 2 or os.clock() - t0 > 15 then
                dbg("stuck at %s -> %s (%.1f left)", tostring(root.Position), tostring(pos), d); return false
            end
            if os.clock() - t0 > 6 then hum:MoveTo(pos); t0 = t0 + 6 end   -- MoveTo times out after 8 s
        end
        return true
    end
    local function walkTo(goal)
        local root, hum = hrp(); if not (root and hum) then return false end
        local target = (typeof(goal) == "Vector3") and goal or goal.Position
        pcall(preparePass)
        local t0 = os.clock()
        for _ = 1, 4 do                                    -- re-plan from where we are if we get stuck
            if M.method ~= "Walk" or M.stopped then return false end
            root = hrp(); if not root then return false end
            local wps, rest = plan(root.Position, target)
            dbg("plan from %s: %s wps, rest=%s", tostring(root.Position), wps and #wps or "no", tostring(rest ~= nil))
            local stuck = false
            if wps then
                for i = 2, #wps do
                    local wp = wps[i]
                    if not stepTo(wp.Position, wp.Action == Enum.PathWaypointAction.Jump) then stuck = true; break end
                end
            end
            if not stuck then
                if not wps or rest then
                    if not stepTo(target, false) then stuck = true end   -- the last bit straight into the field
                end
                if not stuck then
                    root = hrp()
                    return root and math.abs(root.Position.Y - target.Y) < 25 and ((root.Position - target) * flat).Magnitude < 8
                end
            end
            if os.clock() - t0 > M.maxSeconds * 3 then break end
        end
        return false
    end
    function M.tweenTo(goal)
        if M.stopped then return false end
        if M.method == "Walk" then
            local ok, done = pcall(walkTo, goal)
            if ok and done then return true end
            if M.stopped then return false end
        end
        return tween(goal)
    end

    -- aliases (same travel everywhere)
    M.skimTo = M.tweenTo
    M.flyToField = M.tweenTo

    return M
end
