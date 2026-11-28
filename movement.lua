return function(req)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local M = {}
    M.speed, M.arriveEps, M.hopThreshold, M.maxSeconds = 45, 3.0, 100000, 40
    M.hoverY = 3            -- how many studs to fly above the target (so we don't snag on the ground)
    local function hrp()
        local c = Players.LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
    end
    -- NOCLIP: active ONLY during a tween (like Macroware). Reference-counted so tween sequences keep noclip.
    M.noclip = true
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
    local function noclipOff()
        if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
    end
    local function acquire() if not M.noclip then return end active += 1; noclipOn() end
    local function release() if not M.noclip then return end active = math.max(0, active-1); if active == 0 then noclipOff() end end
    function M.hopTo(p)
        local root = hrp(); if not root then return false end
        root.CFrame = CFrame.new(p) * (root.CFrame - root.CFrame.Position); return true
    end
    function M.tweenTo(goal)
        local root = hrp(); if not root then return false end
        goal = goal + Vector3.new(0, M.hoverY, 0)   -- fly slightly above the target
        acquire()                                    -- noclip ON (only during the tween)
        local ok = pcall(function()
            local t0 = os.clock()
            while true do
                local dt = RunService.RenderStepped:Wait()
                local r = hrp(); if not r then break end
                local cur = r.Position
                local to = goal-cur; local dist = to.Magnitude
                if dist <= M.arriveEps then break end
                if os.clock()-t0 > M.maxSeconds then break end
                local step = math.min(M.speed*dt, dist)
                r.CFrame = CFrame.new(cur + to.Unit*step) * (r.CFrame - r.CFrame.Position)
            end
        end)
        release()                                    -- noclip OFF right after arrival
        return ok
    end
    return M
end
