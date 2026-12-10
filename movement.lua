return function(req)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local TweenService = game:GetService("TweenService")
    local M = {}
    M.speed, M.maxSeconds = 70, 40     -- studs/s (measured Macroware avg)
    M.noclip = true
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

    function M.hopTo(p)
        local root = hrp(); if not root then return false end
        root.CFrame = CFrame.new(p) * (root.CFrame - root.CFrame.Position); return true
    end

    -- fly to a point: TweenService on HRP.CFrame + BodyVelocity to float (beecon technique)
    function M.tweenTo(goal)
        local root = hrp(); if not root then return false end
        local target = (typeof(goal) == "Vector3") and (goal + Vector3.new(0, STAND, 0)) or goal.Position
        acquire()
        local ok = pcall(function()
            local dist = (target - root.Position).Magnitude
            local dur = math.clamp(dist / M.speed, 0.05, M.maxSeconds)
            local bv = Instance.new("BodyVelocity")
            bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
            bv.Velocity = Vector3.zero
            bv.Name = "KSMove"
            bv.Parent = root
            local keepRot = root.CFrame - root.CFrame.Position
            local tw = TweenService:Create(root, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = CFrame.new(target) * keepRot })
            tw:Play()
            tw.Completed:Wait()
            bv:Destroy()
        end)
        release()
        return ok
    end

    -- Movement Method "Walk": walk there on the game's own path (PathfindingService) like a player;
    -- if no path is found or the walk gets stuck, fly the rest (the macro must never stall)
    M.method = "Tween"
    local PFS = game:GetService("PathfindingService")
    local tween = M.tweenTo
    local function walkTo(goal)
        local root, hum = hrp(); if not (root and hum) then return false end
        local target = (typeof(goal) == "Vector3") and goal or goal.Position
        local path = PFS:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 8 })
        local ok = pcall(function() path:ComputeAsync(root.Position, target) end)
        if not ok or path.Status ~= Enum.PathStatus.Success then return false end
        local t0 = os.clock()
        for _, wp in ipairs(path:GetWaypoints()) do
            if M.method ~= "Walk" then return false end
            if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
            hum:MoveTo(wp.Position)
            local w0 = os.clock()
            while (root.Position - wp.Position) * Vector3.new(1, 0, 1) ~= Vector3.zero
                and ((root.Position - wp.Position) * Vector3.new(1, 0, 1)).Magnitude > 3.5 do
                if os.clock() - w0 > 3 then return false end          -- stuck on something
                if os.clock() - t0 > M.maxSeconds * 3 then return false end
                task.wait(0.05)
                root = hrp(); if not root then return false end
            end
        end
        return (root.Position - target).Magnitude < 12
    end
    function M.tweenTo(goal)
        if M.method == "Walk" then
            local ok, done = pcall(walkTo, goal)
            if ok and done then return true end
        end
        return tween(goal)
    end

    -- aliases (same travel everywhere)
    M.skimTo = M.tweenTo
    M.flyToField = M.tweenTo

    return M
end
