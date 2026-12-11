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

    -- Movement Method "Walk": walk there like a player (Humanoid:MoveTo, jump when blocked).
    -- PathfindingService finds no path on the BSS map (verified: NoPath even between flat fields),
    -- so this walks straight; if it can't make progress (wall, cliff) it flies the rest.
    M.method = "Tween"
    local tween = M.tweenTo
    local function walkTo(goal)
        local root, hum = hrp(); if not (root and hum) then return false end
        local target = (typeof(goal) == "Vector3") and goal or goal.Position
        local flat = Vector3.new(1, 0, 1)
        local best = ((root.Position - target) * flat).Magnitude
        local lastGain, t0 = os.clock(), os.clock()
        hum:MoveTo(target)
        while ((root.Position - target) * flat).Magnitude > 4 do
            if M.method ~= "Walk" or M.stopped then return false end
            task.wait(0.1)
            root, hum = hrp(); if not (root and hum) then return false end
            local d = ((root.Position - target) * flat).Magnitude
            if d < best - 1 then best = d; lastGain = os.clock() end
            if os.clock() - lastGain > 0.8 then hum.Jump = true end            -- blocked: hop over it
            if os.clock() - lastGain > 3 or os.clock() - t0 > M.maxSeconds * 3 then return false end
            hum:MoveTo(target)                                               -- MoveTo times out after 8 s
        end
        return math.abs(root.Position.Y - target.Y) < 25
    end
    function M.tweenTo(goal)
        if M.stopped then return false end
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
