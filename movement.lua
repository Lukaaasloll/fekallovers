return function(req)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local M = {}
    M.speed, M.arriveEps, M.maxSeconds = 70, 2.5, 40   -- 70 studs/s = measured Macroware avg
    M.noclip = true
    local STAND = 3   -- land at standing height so the character rests on the surface (not a user setting)

    local function hrp()
        local c = Players.LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
    end

    -- NOCLIP: automatic — ON only while flying, OFF on arrival so you stand on the surface.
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

    -- fly straight to a standable point (per-frame CFrame, noclip on during flight, off on arrival)
    function M.tweenTo(goal)
        local root = hrp(); if not root then return false end
        goal = goal + Vector3.new(0, STAND, 0)
        acquire()
        local ok = pcall(function()
            local t0 = os.clock()
            while true do
                local dt = RunService.RenderStepped:Wait()
                local r = hrp(); if not r then break end
                local cur = r.Position
                local to = goal - cur; local dist = to.Magnitude
                if dist <= M.arriveEps then break end
                if os.clock() - t0 > M.maxSeconds then break end
                local step = math.min(M.speed * dt, dist)
                r.CFrame = CFrame.new(cur + to.Unit * step) * (r.CFrame - r.CFrame.Position)
            end
        end)
        release()   -- land: noclip off so the character rests on the surface
        return ok
    end

    -- aliases (same direct flight everywhere)
    M.skimTo = M.tweenTo
    M.flyToField = M.tweenTo

    return M
end
