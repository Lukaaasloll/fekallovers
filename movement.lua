return function(req)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local M = {}
    M.speed, M.arriveEps, M.maxSeconds = 45, 2.5, 40
    M.hoverY = 4          -- float a little above the final target
    M.cruiseLift = 120    -- how high above the higher endpoint to cruise during long flights
    M.longMoveDist = 55   -- horizontal distance above which we fly an arc instead of going direct

    local function hrp()
        local c = Players.LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
    end

    -- NOCLIP: active ONLY during a tween (reference-counted so arc segments keep it on)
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
    local function noclipOff() if noclipConn then noclipConn:Disconnect(); noclipConn = nil end end
    local function acquire() if not M.noclip then return end active += 1; noclipOn() end
    local function release() if not M.noclip then return end active = math.max(0, active - 1); if active == 0 then noclipOff() end end

    function M.hopTo(p)
        local root = hrp(); if not root then return false end
        root.CFrame = CFrame.new(p) * (root.CFrame - root.CFrame.Position); return true
    end

    -- linear glide to an EXACT point (no hover added); CFrame set each frame overrides gravity
    local function glide(point)
        local t0 = os.clock()
        while true do
            local dt = RunService.RenderStepped:Wait()
            local r = hrp(); if not r then return end
            local cur = r.Position
            local to = point - cur; local dist = to.Magnitude
            if dist <= M.arriveEps then break end
            if os.clock() - t0 > M.maxSeconds then break end
            local step = math.min(M.speed * dt, dist)
            r.CFrame = CFrame.new(cur + to.Unit * step) * (r.CFrame - r.CFrame.Position)
        end
    end

    -- fly to a goal: for long hops, ascend -> cruise across at altitude -> descend (like the video)
    function M.tweenTo(goal)
        local root = hrp(); if not root then return false end
        acquire()
        local ok = pcall(function()
            local start = root.Position
            local flat = Vector3.new(goal.X - start.X, 0, goal.Z - start.Z)
            local horiz = flat.Magnitude
            if horiz > M.longMoveDist then
                local cruise = math.max(start.Y, goal.Y) + M.cruiseLift
                glide(Vector3.new(start.X, cruise, start.Z))          -- 1) straight up
                glide(Vector3.new(goal.X, cruise, goal.Z))            -- 2) across at altitude
                glide(goal + Vector3.new(0, M.hoverY, 0))             -- 3) drop onto target
            else
                glide(goal + Vector3.new(0, M.hoverY, 0))             -- short: go direct
            end
        end)
        release()
        return ok
    end

    -- fly straight to a field center at altitude (explicit, used by field travel)
    function M.flyToField(center)
        return M.tweenTo(center)
    end

    -- low direct glide (no arc) — for roaming inside a field / chasing tokens
    function M.skimTo(goal)
        local root = hrp(); if not root then return false end
        acquire()
        local ok = pcall(function() glide(goal + Vector3.new(0, M.hoverY, 0)) end)
        release()
        return ok
    end

    return M
end
