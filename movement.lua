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
    function M.tweenTo(goal, myGen)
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
                if M.stopped or (myGen and M._gen ~= myGen) then return end
                local dur = math.clamp((to - root.Position).Magnitude / M.speed, 0.05, maxSec or M.maxSeconds)
                local tw = TweenService:Create(root, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) * keepRot })
                M._tw = tw
                tw:Play()
                if myGen then
                    task.spawn(function()      -- a newer trip started: stop this flight where it is
                        while tw.PlaybackState == Enum.PlaybackState.Playing do
                            if M._gen ~= myGen then tw:Cancel(); break end
                            task.wait(0.1)
                        end
                    end)
                end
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
        return ok and not M.stopped and not (myGen and M._gen ~= myGen)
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
    pcall(function() rayP.CollisionGroup = "Players" end)   -- floors as the player collides with them
    local function ground(p)
        rayP.FilterDescendantsInstances = { Players.LocalPlayer.Character }
        local r = workspace:Raycast(p + Vector3.new(0, 30, 0), Vector3.new(0, -200, 0), rayP)
        return r and (r.Position + Vector3.new(0, 3, 0)) or p
    end
    local AGENT = { AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = true, WaypointSpacing = 8,
        Costs = { PollenixJump = 1 } }
    -- Jump-ups the pathfinder can't know about: it plans with Roblox's default jump (~7 studs), but in BSS you
    -- jump much higher (JumpPower 87 = ~19 studs). So it never jumped onto the Rose platform and took a long
    -- detour to Pine/Pumpkin/Cactus. A PathfindingLink tells it "from here you can jump up to there"; the
    -- follower jumps at the link (Action Custom). Ground (y4 ledge) -> Rose/West platform (y17), then the ramp.
    local JUMP_LINKS = {
        { Vector3.new(-247, 4.5, 226), Vector3.new(-264, 17.5, 226) },   -- up onto the Rose platform (-> Wedge ramp -> Pine)
    }
    local linksReady = false
    local function prepareLinks()
        if linksReady then return end
        linksReady = true
        local folder = Instance.new("Folder"); folder.Name = "PollenixPathLinks"; folder.Parent = workspace
        for _, L in ipairs(JUMP_LINKS) do
            local function anchor(pos)
                local p = Instance.new("Part")
                p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
                p.Transparency, p.Size, p.Position = 1, Vector3.new(1, 1, 1), pos
                p.Parent = folder
                local a = Instance.new("Attachment"); a.Parent = p
                return a
            end
            local link = Instance.new("PathfindingLink")
            link.Attachment0, link.Attachment1 = anchor(L[1]), anchor(L[2])
            link.IsBidirectional = false
            link.Label = "PollenixJump"
            link.Parent = folder
        end
    end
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
    -- walk to one point (the straight last bit): MoveTo, jump when blocked; false when stuck
    local function stepTo(pos, myGen)
        local root, hum = hrp(); if not (root and hum) then return false end
        hum:MoveTo(pos)
        local best, lastGain, t0 = ((root.Position - pos) * flat).Magnitude, os.clock(), os.clock()
        while ((root.Position - pos) * flat).Magnitude > 3.5 do
            if M.method ~= "Walk" or M.stopped or M._gen ~= myGen then return false end
            task.wait(0.05)
            root, hum = hrp(); if not (root and hum) then return false end
            local d = ((root.Position - pos) * flat).Magnitude
            if d < best - 0.5 then best = d; lastGain = os.clock() end
            if os.clock() - lastGain > 0.6 then hum.Jump = true end
            if os.clock() - lastGain > 2 or os.clock() - t0 > 15 then
                dbg("stuck at %s -> %s (%.1f left)", tostring(root.Position), tostring(pos), d); return false
            end
            if os.clock() - t0 > 6 then hum:MoveTo(pos); t0 = t0 + 6 end   -- MoveTo times out after 8 s
        end
        return true
    end
    -- follow a computed path "carrot style": always head for the waypoint a little ahead of the one we're
    -- nearest to (so overshooting at high walkspeed or sliding down a ramp doesn't matter), jump where the
    -- path says so or when we stop progressing; false (= re-plan) when we're knocked off the path or stuck
    local JUMP = Enum.PathWaypointAction.Jump
    local CUSTOM = Enum.PathWaypointAction.Custom
    local function follow(wps, myGen)
        local idx, lastIdx, lastIdxT = 1, 1, os.clock()
        local t0 = os.clock()
        while true do
            if M.method ~= "Walk" or M.stopped or M._gen ~= myGen then return false end
            local root, hum = hrp(); if not (root and hum) then return false end
            local p = root.Position
            local best, bi = math.huge, idx
            for i = idx, math.min(#wps, idx + 10) do
                local d = ((wps[i].Position - p) * flat).Magnitude
                if d < best then best, bi = d, i end
            end
            idx = bi
            local wp = wps[idx].Position
            if best > 14 or (wp.Y + 3) - p.Y > 20 then
                dbg("off the path at %s (nearest wp %d/%d %s)", tostring(p), idx, #wps, tostring(wp)); return false
            end
            if ((wps[#wps].Position - p) * flat).Magnitude < 4 and math.abs(wps[#wps].Position.Y + 3 - p.Y) < 20 then return true end
            local tgt = math.min(#wps, idx + 2)
            for i = idx + 1, tgt do if wps[i].Action == JUMP or wps[i].Action == CUSTOM then tgt = i; break end end
            local nxt = wps[math.min(#wps, idx + 1)]
            if nxt.Action == JUMP and ((nxt.Position - p) * flat).Magnitude < 7 then hum.Jump = true end
            if wps[idx].Action == CUSTOM and idx < #wps and best < 4 then
                -- at a jump link: run at the far end and jump (the follower picks up again on top)
                hum:MoveTo(wps[idx + 1].Position); hum.Jump = true
                local tj = os.clock()
                while os.clock() - tj < 1.6 and ((wps[idx + 1].Position - root.Position) * flat).Magnitude > 3 do
                    task.wait(0.05); if hum.FloorMaterial ~= Enum.Material.Air and os.clock() - tj > 0.4 then hum.Jump = true end
                end
                idx = idx + 1
            else
                hum:MoveTo(wps[tgt].Position)
            end
            if idx > lastIdx then lastIdx, lastIdxT = idx, os.clock() end
            local stall = os.clock() - lastIdxT
            if stall > 0.8 then hum.Jump = true end
            if stall > 3 or os.clock() - t0 > 120 then dbg("stuck on the path at %s (wp %d/%d)", tostring(p), idx, #wps); return false end
            task.wait(0.05)
        end
    end
    -- Red Cannon shortcut (Walk mode): the cannon by the hives shoots you onto Mountain Top in ~4 s
    -- (verified: lands at ~76,176,-188 every time). Used when walking to the cannon + the walk from the
    -- landing spot is clearly faster than walking the whole way. Fired with E like a player does.
    local CANNON_LAND = Vector3.new(76, 176, -188)
    local Cfg = nil
    pcall(function() Cfg = req("config") end)
    local function pathLen(wps)
        local L = 0
        for i = 2, #wps do L = L + (wps[i].Position - wps[i - 1].Position).Magnitude end
        return L
    end
    local function cannonPlatform()
        local t = workspace:FindFirstChild("Toys"); t = t and t:FindFirstChild("Red Cannon")
        return t and t:FindFirstChild("Platform")
    end
    local function tryCannon(target, myGen)
        if Cfg and Cfg.flags and Cfg.flags.walkCannon == false then return false end
        local root, hum = hrp(); if not (root and hum) then return false end
        local plat = cannonPlatform(); if not plat then return false end
        local from = root.Position
        if (target - CANNON_LAND).Magnitude > (target - from).Magnitude then return false end  -- not on the way
        local ws = math.max(16, hum.WalkSpeed)
        local direct = compute(from, ground(target))
        local dLen = direct and pathLen(direct) or (target - from).Magnitude * 1.6
        local toC = compute(from, ground(plat.Position)); if not toC then return false end
        local fromL = compute(CANNON_LAND + Vector3.new(0, 3, 0), ground(target)); if not fromL then return false end
        local tCannon = (pathLen(toC) + pathLen(fromL)) / ws + 5
        local tWalk = dLen / ws
        dbg("cannon? walk %.0fs vs cannon %.0fs", tWalk, tCannon)
        if tCannon > tWalk * 0.8 then return false end
        if #toC > 1 and not follow(toC, myGen) then return false end
        if not stepTo(plat.Position, myGen) then return false end
        hum:MoveTo(root.Position)
        task.wait(0.3)
        if M._gen ~= myGen or M.stopped then return false end
        local VIM = game:GetService("VirtualInputManager")
        pcall(function() VIM:SendKeyEvent(true, Enum.KeyCode.E, false, game); task.wait(0.1); VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game) end)
        local t0, flew = os.clock(), false
        while os.clock() - t0 < 9 do
            task.wait(0.1)
            root, hum = hrp(); if not (root and hum) then return false end
            if root.Position.Y > plat.Position.Y + 25 then flew = true end
            local st = hum:GetState()
            if flew and (st == Enum.HumanoidStateType.Running or st == Enum.HumanoidStateType.Landed) then break end
            if not flew and os.clock() - t0 > 2 then dbg("cannon didn't fire"); return false end
        end
        dbg("cannon landed at %s", tostring(root.Position))
        return flew
    end

    local function walkTo(goal, myGen)
        local root, hum = hrp(); if not (root and hum) then return false end
        local target = (typeof(goal) == "Vector3") and goal or goal.Position
        pcall(preparePass)
        pcall(prepareLinks)
        pcall(tryCannon, target, myGen)
        local t0 = os.clock()
        for _ = 1, 6 do                                    -- re-plan from where we are when knocked off / stuck
            if M.method ~= "Walk" or M.stopped or M._gen ~= myGen then return false end
            root = hrp(); if not root then return false end
            local wps, rest = plan(root.Position, target)
            local nl = 0
            for _, wp in ipairs(wps or {}) do if wp.Action == Enum.PathWaypointAction.Custom then nl = nl + 1 end end
            dbg("plan from %s to %s: %s wps (%d jump links), rest=%s", tostring(root.Position), tostring(target), wps and #wps or "no", nl, tostring(rest ~= nil))
            local ok = true
            if wps and #wps > 1 then ok = follow(wps, myGen) end
            if ok and (not wps or rest) then ok = stepTo(target, myGen) end   -- the last bit straight into the field
            if ok then
                root = hrp()
                return root ~= nil and math.abs(root.Position.Y - target.Y) < 25 and ((root.Position - target) * flat).Magnitude < 8
            end
            if os.clock() - t0 > M.maxSeconds * 4 then break end
        end
        return false
    end
    M._gen = 0
    function M.tweenTo(goal)
        if M.stopped then return false end
        M._gen = M._gen + 1
        local myGen = M._gen
        if M.log then pcall(M.log, "trip #" .. myGen .. " to " .. tostring(typeof(goal) == "Vector3" and goal or goal.Position) .. " from" .. (debug.traceback("", 2):gsub("\n", " | "):sub(1, 300))) end
        if M.method == "Walk" then
            local ok, done = pcall(walkTo, goal, myGen)
            if ok and done then return true end
            if M.stopped or M._gen ~= myGen then return false end
        end
        return tween(goal, myGen)
    end

    -- aliases (same travel everywhere)
    M.skimTo = M.tweenTo
    M.flyToField = M.tweenTo

    return M
end
