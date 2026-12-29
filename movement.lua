return function(req)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local TweenService = game:GetService("TweenService")
    local M = {}
    local owner,lastGoal,reservation
    local Retry=req("route_retry").new(os.clock)
    local Mountain=req("mountainroute")
    local Portal = req("hubportal")
    local Commando = req("commando")
    local Report = req("nightreport")
    -- M.blocker (set by the core): true while a boss fight owns the character - ordinary trips (farm,
    -- planters, dispensers...) then don't start / abort, so they can't cancel the fight's flight
    local function blocked()
        local b=M.blocker
        local combat=owner and owner.thread==coroutine.running() and owner.kind=="combat"
        return not combat and ((reservation and reservation.thread~=coroutine.running()) or b and b())
    end
    function M.reserve()
        if M.stopped or owner or reservation or blocked() then return end
        local lease={thread=coroutine.running()}
        reservation=lease;M.reservation=lease
        return function()
            if reservation==lease then reservation=nil;M.reservation=nil end
        end,lease
    end
    function M.routeStatus() if lastGoal then return Retry.status(lastGoal) end end
    function M.resetRoutes() Retry.clear() end
    -- movement trace: the last 40 lines always in memory; a problem (cancelled / stuck / error / a trip storm)
    -- writes them to Pollenix_bridge/move_issues<account>.txt, so a stuck walk leaves its story behind
    local ring, issueLog, lastDump, tripTimes = {}, {}, 0, {}
    local BAD = { "cancelled", "error", "stuck", "failed", "off the path", "didn't", "storm" }
    function M.rec(s)
        s = os.date("%H:%M:%S ") .. tostring(s)
        ring[#ring + 1] = s; if #ring > 40 then table.remove(ring, 1) end
        if M.log then pcall(M.log, s) end
        local bad = false
        for _, k in ipairs(BAD) do if s:find(k, 1, true) then bad = true break end end
        if bad and os.clock() - lastDump > 20 and writefile then
            lastDump = os.clock()
            issueLog[#issueLog + 1] = "---- " .. s
            for _, l in ipairs(ring) do issueLog[#issueLog + 1] = l end
            while #issueLog > 400 do table.remove(issueLog, 1) end
            local tag = (getgenv and getgenv().AstraAcctTag) or ""
            pcall(writefile, "Pollenix_bridge/move_issues" .. tag .. ".txt", table.concat(issueLog, "\n"))
        end
    end
    M.speed, M.maxSeconds = 70, 40     -- studs/s (measured Macroware avg)
    M.noclip = true
    M.tweenAtPlayerSpeed = false
    local STAND = 3

    local function hrp()
        local c = Players.LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
    end

    -- NOCLIP: automatic — ON while flying, OFF on arrival so you stand on the surface.
    local noclipConn, noclipCharacter
    local active, originalCollision = {}, {}
    local function restoreCollision()
        for part, collide in pairs(originalCollision) do
            if part.Parent then pcall(function() part.CanCollide = collide end) end
            originalCollision[part] = nil
        end
    end
    local function noclipOn()
        if noclipConn then return end
        noclipConn = RunService.Stepped:Connect(function()
            local c = Players.LocalPlayer.Character
            local ownsCharacter = false
            for lease in pairs(active) do
                if lease.character == c then ownsCharacter = true; break end
            end
            if not M.noclip or not c or not ownsCharacter then
                restoreCollision(); noclipCharacter = nil
                return
            end
            if noclipCharacter ~= c then restoreCollision(); noclipCharacter = c end
            for _, p in ipairs(c:GetDescendants()) do
                if p:IsA("BasePart") then
                    if originalCollision[p] == nil then originalCollision[p] = p.CanCollide end
                    if p.CanCollide then p.CanCollide = false end
                end
            end
        end)
    end
    local function noclipOff()
        if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
        restoreCollision(); noclipCharacter = nil
    end
    local function acquire()
        if not M.noclip then return nil end
        noclipOn()
        local lease = {character = Players.LocalPlayer.Character}
        active[lease] = true
        return lease
    end
    local function release(lease)
        -- A stopped flight can return after a new one starts. Release only its own lease,
        -- including when the noclip setting has been switched off during the flight.
        if not lease or not active[lease] then return end
        active[lease] = nil
        if not next(active) then noclipOff() end
    end

    -- Stop Everything: block every trip and cancel the one in progress
    M.stopped, M._tw = false, nil
    function M.halt(on)
        M.stopped = on and true or false
        if on then
            reservation=nil;M.reservation=nil
            owner=nil;M.owner=nil;lastGoal=nil
            M._gen = (M._gen or 0) + 1
            pcall(function() if M._tw then M._tw:Cancel() end end)
            M._tw = nil
            local root = hrp(); local bv = root and root:FindFirstChild("KSMove"); if bv then bv:Destroy() end
            table.clear(active); noclipOff()
        end
    end

    function M.hopTo(p)
        if M.stopped or blocked() or owner then return false end
        local root = hrp(); if not root then return false end
        root.CFrame = CFrame.new(p) * (root.CFrame - root.CFrame.Position); return true
    end

    M.overTerrain = true    -- always on (no menu switch - asked)
    -- Two straight tweens: reach the actual field, then continue to the destination.
    local function mountainPoint()
        local fields=workspace and workspace:FindFirstChild("FlowerZones")
        local field=fields and fields:FindFirstChild("Mountain Top Field")
        return (field and field.Position or Vector3.new(77.685,173.5,-165.431))+Vector3.new(0,STAND,0)
    end
    M.crossesTunnel = Mountain.crosses

    -- fly to a point: TweenService on HRP.CFrame + BodyVelocity to float (beecon technique)
    function M.tweenTo(goal, myGen, direct)
        if M.stopped then return false end
        local root = hrp(); if not root then return false end
        local target = direct and goal or (typeof(goal) == "Vector3") and (goal + Vector3.new(0, STAND, 0)) or goal.Position
        local bv, cancelled
        local function interrupted()
            return M.stopped or (myGen and M._gen ~= myGen)
                or hrp() ~= root
                or (direct and (cancelled or not root.Parent or (direct.active and not direct.active())))
        end
        local lease = acquire()
        local ok = pcall(function()
            bv = Instance.new("BodyVelocity")
            bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
            bv.Velocity = Vector3.zero
            bv.Name = "KSMove"
            bv.Parent = root
            local keepRot = root.CFrame - root.CFrame.Position
            local function segment(to, maxSec)
                if interrupted() then cancelled = true; return end
                local speed = M.speed
                if M.tweenAtPlayerSpeed then
                    local _, humanoid = hrp()
                    speed = humanoid and humanoid.WalkSpeed
                    if type(speed) ~= "number" or speed <= 0 or speed ~= speed or speed == math.huge then cancelled = true; return end
                end
                local dur = math.max((to - root.Position).Magnitude / speed, 0.05)
                if not M.tweenAtPlayerSpeed then dur = math.min(dur, maxSec or M.maxSeconds) end
                local tw = TweenService:Create(root, TweenInfo.new(dur, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) * keepRot })
                M._tw = tw
                tw:Play()
                if myGen then
                    task.spawn(function()      -- a newer trip started: stop this flight where it is
                        while tw.PlaybackState == Enum.PlaybackState.Playing do
                            if interrupted() then cancelled = true; tw:Cancel(); break end
                            task.wait(0.1)
                        end
                    end)
                end
                local state = tw.Completed:Wait()
                if state ~= Enum.PlaybackState.Completed then cancelled = true end
                if M._tw == tw then M._tw = nil end
            end
            local function leg(to, maxSec)
                if cancelled or interrupted() then cancelled=true; return end
                local path=Portal.route(root.Position,to,false)
                if not path then cancelled=true; return end
                if #path>1 then M.rec("Detour around Sticker Hub") end
                for _,p in ipairs(path) do
                    segment(p,maxSec)
                    if cancelled then return end
                end
            end
            local mountainPath=not direct and Mountain.route(root.Position,target,mountainPoint())
            if direct then
                -- One continuous trip, even when the crab requires a shrine waypoint.
                if direct.via then
                    if (root.Position-direct.via).Magnitude>1 then leg(direct.via) end
                    local untilTime=os.clock()+(direct.pause or 0)
                    while os.clock()<untilTime do
                        if interrupted() then cancelled=true; return end
                        task.wait(0.05)
                    end
                end
                leg(target)
            elseif mountainPath and #mountainPath>1 then
                M.rec("10/15 bee travel: Mountain Top Field, then destination")
                for _,p in ipairs(mountainPath) do
                    leg(p)
                    if cancelled then break end
                end
            else
                leg(target)
            end
        end)
        if bv then pcall(function() bv:Destroy() end) end
        release(lease)
        return ok and not cancelled and not interrupted()
    end

    -- Movement Method "Walk": walk there like a player, AROUND the map (PathfindingService + Humanoid:MoveTo).
    -- Why paths used to fail (NoPath everywhere, verified in game): every field sits in an invisible box of
    -- CanCollide parts (40-stud walls + a lid) that only bees/monsters collide with - the player's collision
    -- group passes through them, but the pathfinder saw closed boxes. Those parts get a PathfindingModifier
    -- with PassThrough (client side, changes nothing else). Some field interiors are still off the navmesh:
    -- then we walk the path to the last reachable point on the way and the rest straight in.
    -- Combat starts before the menu. Use the account's method from the first
    -- trip so a Walk account never approaches Commando through closed vines.
    local Cfg = req("config")
    local Zone35 = req("zone35")
    M.method = (Cfg.flags and Cfg.flags.moveMethod) or "Tween"
    M.tweenAtPlayerSpeed = Cfg.flags and Cfg.flags.tweenAtPlayerSpeed == true or false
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
            if not col and not p:FindFirstChild("AstraPass") then
                local m = Instance.new("PathfindingModifier"); m.Name = "AstraPass"; m.PassThrough = true; m.Parent = p
            end
        end
        for _, d in ipairs(workspace:GetDescendants()) do pcall(mark, d) end
        workspace.DescendantAdded:Connect(function(d) pcall(mark, d) end)
    end
    local rayP = RaycastParams.new(); rayP.FilterType = Enum.RaycastFilterType.Exclude; rayP.RespectCanCollide = true
    pcall(function() rayP.CollisionGroup = "Players" end)   -- floors as the player collides with them
    local function ground(p)
        rayP.FilterDescendantsInstances = { Players.LocalPlayer.Character }
        -- the floor right at the point first (from 30 above it hit the hive's roof/decor and the walk ended
        -- on top of the hive), only then from high above
        local r = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), rayP)
            or workspace:Raycast(p + Vector3.new(0, 30, 0), Vector3.new(0, -200, 0), rayP)
        return r and (r.Position + Vector3.new(0, 3, 0)) or p
    end
    local AGENT = { AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = true, WaypointSpacing = 8 }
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
    local function dbg(...) local ok, s = pcall(string.format, ...); M.rec(ok and s or tostring((...))) end
    -- walk to one point (the straight last bit): MoveTo, jump when blocked; false when stuck
    local function stepTo(pos, myGen, arrival)
        arrival=arrival or 3.5
        if M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() then return false end
        local root, hum = hrp(); if not (root and hum) or hum.Health <= 0 then return false end
        local actor = root
        if Portal.crosses(root.Position,pos) then hum:Move(Vector3.zero,false); return false end
        hum:MoveTo(pos)
        local best, lastGain, t0 = ((root.Position - pos) * flat).Magnitude, os.clock(), os.clock()
        local refresh = t0 + 6
        while ((root.Position - pos) * flat).Magnitude > arrival do
            if M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() then return false end
            task.wait(0.05)
            root, hum = hrp(); if not (root and hum) then return false end
            if root ~= actor or hum.Health <= 0 or M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() then return false end
            local d = ((root.Position - pos) * flat).Magnitude
            if Portal.crosses(root.Position,pos) then hum:Move(Vector3.zero,false); return false end
            if d < best - 0.5 then best = d; lastGain = os.clock() end
            if os.clock() - lastGain > 0.6 then hum.Jump = true end
            if os.clock() - lastGain > 2 or os.clock() - t0 > 15 then
                dbg("stuck at %s -> %s (%.1f left)", tostring(root.Position), tostring(pos), d)
                return false, os.clock()-lastGain
            end
            if os.clock() >= refresh then hum:MoveTo(pos); refresh = os.clock() + 6 end
        end
        return true
    end
    -- follow a computed path "carrot style": always head for the waypoint a little ahead of the one we're
    -- nearest to (so overshooting at high walkspeed or sliding down a ramp doesn't matter), jump where the
    -- path says so or when we stop progressing; false (= re-plan) when we're knocked off the path or stuck
    local JUMP = Enum.PathWaypointAction.Jump
    local CUSTOM = Enum.PathWaypointAction.Custom
    -- On stacked ramps (Pineapple), a point on another floor can be closer
    -- in XZ. Keep the height penalty except along the current jump's landing
    -- segment. A high jump off Rose can put the player 34 studs above it.
    function M.walkWaypoint(wps, idx, p, jump, airborne, reachable)
        local best, bi, bestFlat = math.huge, idx, math.huge
        local landing = jump and wps[jump].Position.Y
        -- Automatic jumps over a lip on Mountain Top have no Jump waypoint.
        -- Only relax the height penalty directly above the same flat stretch.
        local floor = wps[idx].Position.Y
        local flatArc = airborne and not jump and p.Y > floor + STAND and p.Y <= floor + STAND + 22
        for i = idx, math.min(#wps, idx + 10) do
            local q = wps[i].Position
            local dx, dz = q.X - p.X, q.Z - p.Z
            local d = math.sqrt(dx * dx + dz * dz)
            local dy = math.abs(q.Y + STAND - p.Y)
            if landing and i > jump and (wps[i].Action == JUMP or wps[i].Action == CUSTOM
                or math.abs(q.Y - landing) > 7) then break end
            local onArc = landing and i >= jump and i <= idx + 3 and q.Y + STAND <= p.Y
            flatArc = flatArc and i <= idx + 3 and math.abs(q.Y - floor) <= 2
                and wps[i].Action ~= JUMP and wps[i].Action ~= CUSTOM
            if flatArc and d <= 7 then onArc = true end
            local score = d + (i > idx and not onArc and dy > 7 and (dy - 7) * 4 or 0)
            if score < best then
                if i > idx and reachable and not reachable(i) then break end
                best, bi, bestFlat = score, i, d
            end
        end
        return bi, bestFlat
    end
    -- Waypoints are on the floor. The travel helper already adds STAND once.
    -- Stop the previous MoveTo so it cannot pull us off a narrow stair on arrival.
    local function walkHop(point, myGen)
        local root, hum = hrp()
        if not (root and hum) or Portal.crosses(root.Position, point) then return false end
        hum:Move(Vector3.zero, false)
        hum.Jump = false
        local ok, arrived = pcall(tween, point, myGen)
        if not ok or not arrived or M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() then
            return false
        end
        local current = hrp()
        if not current or current ~= root then return false end
        local p = current.Position
        return ((p - point) * flat).Magnitude < 3 and math.abs(p.Y - point.Y - STAND) < 3
    end
    -- Check body width before skipping path points. A clear centre ray alone can
    -- send a shoulder into a fence or the inside of a corner.
    local function clearWalk(a, b)
        if Portal.crosses(a,b) then return false end
        local delta = b-a
        local length = math.sqrt(delta.X*delta.X+delta.Z*delta.Z)
        if length < 0.1 then return true end
        rayP.FilterDescendantsInstances = {Players.LocalPlayer.Character}
        local side = Vector3.new(-delta.Z/length*1.5,0,delta.X/length*1.5)
        for _, offset in ipairs({Vector3.zero,side,side*-1}) do
            if workspace:Raycast(a+offset,delta,rayP) then return false end
        end
        return true
    end
    local function turns(wps, i)
        if i <= 1 or i >= #wps then return false end
        local a,b = wps[i].Position-wps[i-1].Position,wps[i+1].Position-wps[i].Position
        local length = math.sqrt((a.X*a.X+a.Z*a.Z)*(b.X*b.X+b.Z*b.Z))
        return length > 0.01 and (a.X*b.X+a.Z*b.Z)/length < 0.98
    end
    local function follow(wps, myGen, deadline)
        local actor = hrp()
        local idx, lastIdx, lastGain = 1, 1, os.clock()
        local bestRemaining = math.huge
        local passedCorners = {}
        local remaining = {[#wps]=0}
        for i = #wps-1,1,-1 do remaining[i] = remaining[i+1]+(wps[i+1].Position-wps[i].Position).Magnitude end
        local jump, jumpAt
        local t0 = os.clock()
        deadline = deadline or t0+120
        while true do
            if M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() then return false end
            local root, hum = hrp(); if not (root and hum) then return false end
            if root ~= actor or hum.Health <= 0 then return false end
            local p = root.Position
            local airborne = hum.FloorMaterial == Enum.Material.Air
            if jump and os.clock() - jumpAt > (airborne and 1.6 or 0.15) then jump = nil end
            local visibility = {}
            local function reachable(i)
                if airborne then return true end
                if visibility[i] == nil then visibility[i] = clearWalk(p,wps[i].Position+Vector3.new(0,STAND,0)) end
                return visibility[i]
            end
            local best
            idx, best = M.walkWaypoint(wps, idx, p, airborne and jump, airborne, reachable)
            local wp = wps[idx].Position
            -- a fresh plan can start a bit away from us (the pathfinder snaps the start onto its mesh: 14 studs
            -- by the steps at x47-62 z164, and both re-plans gave up at once): walk to its first points first
            local slack = (idx <= 2 and os.clock() - t0 < 4) and 26 or 14
            if best > slack or (wp.Y + 3) - p.Y > 20 then
                dbg("off the path at %s (nearest wp %d/%d %s)", tostring(p), idx, #wps, tostring(wp)); return false
            end
            local toEnd = ((wps[#wps].Position - p) * flat).Magnitude
            if toEnd < 4 and math.abs(wps[#wps].Position.Y + 3 - p.Y) < 8 then
                hum:MoveTo(p)                      -- stop right here (no leftover walking/jumping onto the hive)
                return true
            end
            local tgt = math.min(#wps, idx + 1)
            -- Reach a bend before turning; nearest-waypoint scoring switches
            -- to the corner halfway along the incoming segment.
            local bend = turns(wps,idx)
            if not airborne and bend then
                local incoming = wps[idx].Position-wps[idx-1].Position
                local beyond = p-wps[idx].Position
                local crossed = best < 4 and incoming.X*beyond.X+incoming.Z*beyond.Z >= 0
                if (best <= 1.25 or crossed) and reachable(tgt) then passedCorners[idx] = true end
            end
            if not airborne and bend and not passedCorners[idx] then
                tgt = idx
            elseif tgt < #wps and not turns(wps,tgt) and math.abs(wps[tgt+1].Position.Y-wps[idx].Position.Y)<2
                and wps[tgt].Action ~= JUMP and wps[tgt].Action ~= CUSTOM
                and wps[tgt+1].Action ~= JUMP and wps[tgt+1].Action ~= CUSTOM
                and reachable(tgt+1) then
                tgt += 1
            end
            for i = idx + 1, tgt do if wps[i].Action == JUMP or wps[i].Action == CUSTOM then tgt = i; break end end
            local nxt = wps[math.min(#wps, idx + 1)]
            if Portal.crosses(p,wps[tgt].Position) then tgt=math.min(#wps,idx+1) end
            if Portal.crosses(p,nxt.Position) or Portal.crosses(p,wps[tgt].Position) then
                hum:Move(Vector3.zero,false)
                return false
            end
            local nd = ((nxt.Position - p) * flat).Magnitude
            local up = nxt.Position.Y + 3 - p.Y
            if idx < #wps and ((nxt.Action == JUMP and up > 2.5 and nd < 5) or (up > 4 and nd < 3)) then
                -- a jump up a step (the gap between the two blue Pineapple ramps: the physics jump took off 7
                -- studs early at walk speed 60, fell short and we walked back down along the wall) or a
                -- climb (a ladder: the next point is straight above, MoveTo there doesn't push into the
                -- ladder, so the character just stood under it - told by the user): hop onto it
                dbg("hop %s at %s -> wp %d (%.1f up)", nxt.Action == JUMP and "the step" or "the climb", tostring(p), idx + 1, up)
                local j = idx + 1
                -- a ladder: go on up to the last point of the climb
                while j < #wps and ((wps[j + 1].Position - wps[j].Position) * flat).Magnitude < 3 and wps[j + 1].Position.Y > wps[j].Position.Y + 1 do j = j + 1 end
                if not walkHop(wps[j].Position, myGen) then return false end
                jump = nil
                idx = j; lastIdx, lastGain, bestRemaining = j, os.clock(), math.huge
                continue
            end
            if nxt.Action == JUMP and nd < 7 and idx < #wps and not airborne then
                jump, jumpAt = idx + 1, os.clock()
                hum.Jump = true
            end
            if wps[idx].Action == CUSTOM and idx < #wps and best < 4 then
                -- at a jump link: run at the far end and jump (the follower picks up again on top)
                hum:MoveTo(wps[idx + 1].Position); hum.Jump = true
                local tj = os.clock()
                while os.clock() - tj < 1.6 and ((wps[idx + 1].Position - root.Position) * flat).Magnitude > 3 do
                    task.wait(0.05)
                    if M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() or hrp() ~= root then return false end
                    if hum.FloorMaterial ~= Enum.Material.Air and os.clock() - tj > 0.4 then hum.Jump = true end
                end
                if ((wps[idx + 1].Position - root.Position) * flat).Magnitude > 3 then return false end
                idx = idx + 1
                lastIdx, lastGain, bestRemaining = idx, os.clock(), math.huge
                continue
            else
                hum:MoveTo(wps[tgt].Position)
            end
            local left = ((wps[tgt].Position-p)*flat).Magnitude+remaining[tgt]
            if idx > lastIdx or left < bestRemaining-0.5 then
                lastIdx, lastGain, bestRemaining = idx, os.clock(), left
            end
            local stall = os.clock() - lastGain
            if stall > 0.8 and stall < 1 and toEnd > 8 and not airborne then hum.Jump = true end
            if (stall > 1.8 and not airborne) or stall > 3 or os.clock() >= deadline then
                dbg("stuck on the path at %s (wp %d/%d)", tostring(p), idx, #wps)
                return false, stall
            end
            task.wait(0.05)
        end
    end
    -- Red Cannon shortcut (Walk mode): the cannon by the hives shoots you onto Mountain Top in ~4 s
    -- (verified: lands at ~76,176,-188 every time). Used when walking to the cannon + the walk from the
    -- landing spot is clearly faster than walking the whole way. Fired with E like a player does.
    local CANNON_LAND = Vector3.new(76, 176, -188)
    local function pathLen(wps)
        local L = 0
        for i = 2, #wps do L = L + (wps[i].Position - wps[i - 1].Position).Magnitude end
        return L
    end
    local function cannonPlatform()
        local t = workspace:FindFirstChild("Toys"); t = t and t:FindFirstChild("Red Cannon")
        return t and t:FindFirstChild("Platform")
    end
    local shortcutRetryAt = 0
    local function tryCannon(target, myGen)
        if os.clock() < shortcutRetryAt then return false end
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
        if M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() or hrp() ~= root then return false end
        -- after landing on Mountain Top we glide towards the target (verified: the cannon flight itself can't be
        -- steered - it always lands on Mountain Top; the glider does ~70 studs/s and ~2.9 studs per stud of height)
        local afterLand = pathLen(fromL) / ws
        local glideOK = not (Cfg and Cfg.flags and Cfg.flags.walkGlide == false)
        if glideOK and CANNON_LAND.Y - target.Y > 40 then
            local flatD = ((target - CANNON_LAND) * flat).Magnitude
            local range = (CANNON_LAND.Y - target.Y) * 2.9
            local glided = math.min(flatD, range)
            afterLand = math.min(afterLand, glided / 70 + 2 + math.max(0, flatD - glided) * 1.3 / ws)
        end
        local tCannon = pathLen(toC) / ws + 4 + afterLand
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
            if not flew and os.clock() - t0 > 2 then
                shortcutRetryAt = os.clock() + 300
                dbg("cannon didn't fire; walking directly for 5 min")
                return false
            end
        end
        dbg("cannon landed at %s", tostring(root.Position))
        return flew
    end

    -- To Pine Tree / Pumpkin / Cactus (the 15-bee plateau) from down below: through the Rose field like a player
    -- - jump up onto the Rose platform, walk to the ramp (Wedge) and up. The pathfinder can't plan that jump
    -- (it assumes a ~7-stud jump, BSS gives ~19) and walked round through Spider instead.
    local ROSE_GROUND = Vector3.new(-251, 4.5, 226)     -- edge of the little ledge right by the Rose platform wall
    local ROSE_TOP    = Vector3.new(-268, 17.5, 226)    -- on the platform (floor y 17, wall at x ~ -257)
    local RAMP_FOOT   = Vector3.new(-325, 17.5, 72)     -- bottom of the ramp up to Pine Tree
    local function onPlateau(v) return v.Y > 50 and v.Y < 90 and v.X > -430 and v.X < -100 and v.Z > -270 and v.Z < -30 end
    -- This shortcut only helps when climbing from the low side near the hives.
    -- From Spider the detour back to the Rose wall adds over 300 studs.
    function M.roseApproach(from, target)
        return onPlateau(target) and from.Y <= 16 and from.Z >= RAMP_FOOT.Z
    end
    local sidestep
    local function walkPath(to, myGen)
        local actor=hrp()
        for attempt = 1, 3 do
            local root = hrp(); if not root then return false end
            if root~=actor or M._gen~=myGen or M.stopped or blocked() then return false end
            if ((root.Position - to) * flat).Magnitude < 4 then return true end
            local beganAt=root.Position
            local wps = compute(root.Position, to)
            if hrp()~=actor or M._gen~=myGen or M.stopped or blocked() then return false end
            if wps and follow(wps, myGen) then return true end
            if hrp()~=actor or M._gen~=myGen or M.stopped or blocked() then return false end
            if attempt<3 and ((actor.Position-beganAt)*flat).Magnitude<3 then
                sidestep(to,myGen,attempt%2==1 and 1 or -1)
            end
        end
        return false
    end
    local function viaRose(target, myGen)
        local root, hum = hrp(); if not (root and hum) then return false end
        if not M.roseApproach(root.Position,target) then return false end
        -- the jump needs ~13 studs (ledge y 4.5 -> platform y 17): JumpPower 55 (no boots, the alt) gives 7.9 -
        -- it jumped at the wall for 9 s, failed and walked round anyway. Height = JumpPower^2 / (2 x gravity)
        local jh = hum.UseJumpPower and (hum.JumpPower ^ 2) / (2 * workspace.Gravity) or hum.JumpHeight
        if jh < 13 then return false end
        dbg("via Rose -> ramp")
        if not walkPath(ROSE_GROUND, myGen) then return false end
        -- The approach can land on the low ground (16 studs below Rose).
        -- Do not repeat a jump that falls short at the current jump power.
        for _ = 1, 2 do
            if M._gen ~= myGen or M.stopped or M.method ~= "Walk" or blocked() then return false end
            root, hum = hrp(); if not (root and hum) then return false end
            if root.Position.Y > 16 then break end
            hum:MoveTo(ROSE_GROUND); task.wait(0.25)
            if M._gen ~= myGen or M.stopped or M.method ~= "Walk" or blocked() then return false end
            local marginal = root.Position.Y + jh < 20
            -- a full jump: hum.Jump only gave ~8 studs here, ChangeState(Jumping) the full ~15 (verified)
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
            local t0 = os.clock()
            while os.clock() - t0 < 0.5 do
                task.wait(0.03)
                if M._gen ~= myGen or M.stopped or M.method ~= "Walk" or blocked() then return false end
                root = hrp(); if root and root.Position.Y > 17 + 3 then break end   -- above the platform floor
            end
            hum:MoveTo(ROSE_TOP)
            task.wait(0.9)
            if marginal then break end
        end
        root = hrp(); if not root or root.Position.Y < 16 then dbg("Rose jump failed"); return false end
        return walkPath(RAMP_FOOT, myGen)
    end

    -- Closing the glider over a field can leave us 80 studs above it.
    -- Give the character time to land before computing a route on the wrong floor.
    function M.waitForLanding(gen)
        local deadline = os.clock() + 2.5
        while M._gen == gen and M.method == "Walk" and not M.stopped and not blocked() do
            local root, hum = hrp()
            if not root or not hum or hum.Health <= 0 then return false end
            if hum.FloorMaterial ~= Enum.Material.Air then return true end
            if os.clock() >= deadline then return false end
            task.wait(0.05)
        end
        return false
    end

    -- Glide down instead of walking when the target is far below (Mountain Top -> hive etc.): run towards it,
    -- over the edge, open the glider (parachute remote + Space, like a player) and steer straight at the target.
    -- Measured with your glider: ~70 studs/s forward, sinks ~24 studs/s => ~2.9 studs forward per stud of height.
    local function glideDown(target, myGen, minDrop)
        local root, hum = hrp(); if not (root and hum) then return false end
        local drop = root.Position.Y - target.Y
        if drop < (minDrop or 100) then return false end   -- from lower hills (Stump: 92) the glide kept landing on ledges = slower than walking
        if Cfg and Cfg.flags and Cfg.flags.walkGlide == false then return false end
        local A; pcall(function() A = req("actions") end)
        local VIM = game:GetService("VirtualInputManager")
        dbg("glide: %.0f studs above the target", drop)
        local t0, fallAt, opened, lastP, lastMoveT = os.clock(), nil, false, root.Position, os.clock()
        local launched = false
        while os.clock() - t0 < 30 do
            if M._gen ~= myGen or M.stopped or M.method ~= "Walk" or blocked() then break end
            root, hum = hrp(); if not (root and hum) then break end
            local p = root.Position
            local d = (target - p) * flat
            if d.Magnitude < 10 then break end
            if Portal.crosses(p,target) or Portal.crosses(p,p+d.Unit*50) then break end
            local st = hum:GetState()
            if not opened then
                hum:MoveTo(p + d.Unit * 50)                           -- run at it (off the edge)
                if (p - lastP).Magnitude > 2 then lastP, lastMoveT = p, os.clock()
                elseif os.clock() - lastMoveT > 0.8 then hum.Jump = true; lastMoveT = os.clock() end
                if st == Enum.HumanoidStateType.Freefall then fallAt = fallAt or os.clock() else fallAt = nil end
                if fallAt and os.clock() - fallAt > 0.2 and p.Y > target.Y + 25 then
                    pcall(function() if A and A.parachute then A.parachute("Open") end end)
                    pcall(function()
                        VIM:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
                        task.delay(0.2, function() VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game) end)
                    end)
                    opened, launched = true, true
                    dbg("glider open at %s", tostring(p))
                end
                if os.clock() - t0 > 15 and not launched then dbg("no edge to glide from"); return false end
            else
                hum:Move(d.Unit, false)                               -- steer at the target
                if (st == Enum.HumanoidStateType.Running or st == Enum.HumanoidStateType.Landed) and os.clock() - fallAt > 0.6 then
                    hum:Move(Vector3.zero, false)
                    pcall(function() if A and A.parachute then A.parachute("Close") end end)
                    if p.Y - target.Y > 40 and os.clock() - t0 < 25 then
                        opened, fallAt, lastP, lastMoveT = false, nil, p, os.clock()   -- landed on a ledge: run on, glide again
                        dbg("landed on a ledge at %s, again", tostring(p))
                        launched = true
                    else
                        break
                    end
                end
            end
            task.wait(0.05)
        end
        root, hum = hrp()
        if hum and M._gen == myGen and not blocked() then hum:Move(Vector3.zero, false) end
        pcall(function() if A and A.parachute then A.parachute("Close") end end)
        dbg("glide ended at %s", tostring(root and root.Position))
        return launched
    end

    local function ownsWalk(gen)
        return M.method == "Walk" and not M.stopped and M._gen == gen and not blocked()
    end
    -- Back away from a wall at an angle. Check both the passage and the
    -- floor before moving, then let the pathfinder plan from the new spot.
    sidestep = function(target, gen, side)
        local root, hum = hrp()
        if not (root and hum) or hum.FloorMaterial == Enum.Material.Air or not ownsWalk(gen) then return end
        local p = root.Position
        local dx, dz = target.X-p.X, target.Z-p.Z
        local length = math.sqrt(dx*dx+dz*dz)
        if length < 1 then return end
        rayP.FilterDescendantsInstances = {Players.LocalPlayer.Character}
        hum:Move(Vector3.zero, false)
        for _,sign in ipairs({side,-side}) do
            local delta = Vector3.new((-dx*2-dz*5*sign)/length,0,(-dz*2+dx*5*sign)/length)
            local q = p+delta
            if Portal.crosses(p,q) or workspace:Raycast(p,delta,rayP) then continue end
            local floor = workspace:Raycast(q,Vector3.new(0,-6,0),rayP)
            if not floor or math.abs(floor.Position.Y+STAND-p.Y)>2 then continue end
            hum:MoveTo(q)
            local untilTime = os.clock()+0.55
            repeat
                task.wait(0.05)
                if not ownsWalk(gen) or hrp() ~= root then return end
            until ((root.Position-p)*flat).Magnitude >= 3 or os.clock() >= untilTime
            hum:Move(Vector3.zero,false)
            if ((root.Position-p)*flat).Magnitude >= 3 then return end
        end
    end

    local function walkTo(goal, myGen)
        local root, hum = hrp(); if not (root and hum) or hum.Health <= 0 then return false end
        local actor = root
        local target = (typeof(goal) == "Vector3") and goal or goal.Position
        pcall(preparePass)
        -- Replanning in the middle of a failed jump can snap the start onto
        -- the top of the wall. Settle before asking for another ground route.
        if hum.FloorMaterial == Enum.Material.Air then
            hum.Jump = false
            if not M.waitForLanding(myGen) or hrp() ~= actor then return false, "landing" end
        end
        local ledges = Zone35 and Zone35.route and Zone35.route(root.Position,target)
        if ledges then
            dbg("35 bee route: %d floor points",#ledges)
            local escape=Zone35.escape and Zone35.escape(root.Position)
            if escape and not stepTo(escape,myGen,4.5) then return false,"35 bee walk-off" end
            if escape then hum:Move(Vector3.zero,false) end
            if not M.waitForLanding(myGen) or hrp()~=actor then return false,"landing" end
            if not walkPath(ledges[1].Position,myGen) or hrp() ~= actor then return false, "35 bee approach" end
            if not follow(ledges,myGen) or hrp() ~= actor then return false, "35 bee steps" end
        end
        local glided, launched = pcall(glideDown, target, myGen)
        if glided and launched and not M.waitForLanding(myGen) then return false, "landing" end
        if not ownsWalk(myGen) or hrp() ~= actor then return false end
        local okVia, usedRose = pcall(viaRose, target, myGen)
        if not ownsWalk(myGen) or hrp() ~= actor then return false end
        if not (okVia and usedRose) then
            local okC, shot = pcall(tryCannon, target, myGen)
            if okC and shot then
                pcall(glideDown, target, myGen, 40)
                if not M.waitForLanding(myGen) then return false, "landing" end
            end
        end
        if not ownsWalk(myGen) or hrp() ~= actor then return false end
        local t0 = os.clock()
        local noGain = 0
        local recoverySeconds
        local function finish(reached)
            if recoverySeconds and ownsWalk(myGen) and Report and Report.record then
                Report.record("walk","routes",reached and "recovered" or "failed")
                Report.record("walk","routes","seconds",recoverySeconds)
            end
            return reached
        end
        for attempt = 1, 6 do
            if M.method ~= "Walk" or M.stopped or M._gen ~= myGen or blocked() then
                dbg("walk cancelled (method=%s stopped=%s gen=%s/%s blocked=%s)", tostring(M.method), tostring(M.stopped), tostring(M._gen), tostring(myGen), tostring(blocked()))
                return false
            end
            root = hrp(); if not root or root ~= actor then return false end
            local beganAt = root.Position
            local wps, rest = plan(root.Position, target)
            if not ownsWalk(myGen) or hrp() ~= actor then return false end
            local nl = 0
            for _, wp in ipairs(wps or {}) do if wp.Action == Enum.PathWaypointAction.Custom then nl = nl + 1 end end
            dbg("plan from %s to %s: %s wps (%d jump links), rest=%s", tostring(root.Position), tostring(target), wps and #wps or "no", nl, tostring(rest ~= nil))
            local ok, stalled = true, nil
            if wps and #wps > 1 then ok, stalled = follow(wps, myGen,t0+M.maxSeconds*2) end
            if ok and (not wps or rest) then ok, stalled = stepTo(target, myGen) end
            if not ownsWalk(myGen) then return false end
            root = hrp()
            if not root or root ~= actor then return false end
            if ok and math.abs(root.Position.Y - target.Y) < 10 and ((root.Position - target) * flat).Magnitude < 8 then
                return finish(true)
            end
            -- Only charge stalled time and corrective movement, not the
            -- remaining walk to a distant destination after a good replan.
            recoverySeconds = (recoverySeconds or 0) + (stalled or 0)
            -- Detours can legitimately increase distance to the destination.
            -- Count failed attempts that leave us in the same place instead.
            if (root.Position-beganAt).Magnitude < 3 then noGain += 1 else noGain = 0 end
            local _, currentHum = hrp()
            if currentHum then currentHum:Move(Vector3.zero,false) end
            if noGain >= 3 then dbg("walk stuck at %s, stopping",tostring(root.Position)); break end
            if attempt == 6 or os.clock() - t0 > M.maxSeconds * 2 then break end
            if (root.Position-beganAt).Magnitude < 3 then
                local began=os.clock()
                sidestep(target,myGen,attempt%2==1 and 1 or -1)
                recoverySeconds+=os.clock()-began
            end
        end
        return finish(false)
    end
    M._gen = 0
    -- A cancelled trip can finish after its replacement has started. Only
    -- the current trip may clear the travel marker used by StatMonitor.
    local function travel(goal, gen, walk)
        if walk then
            local failure
            local root=hrp()
            local actor=root
            local dest=typeof(goal)=="Vector3" and goal or goal.Position
            if not root or Portal.inside(dest) then return false end
            local exit = Commando.walkExit(root.Position, dest)
            if exit then
                if Commando.vinesClosed() then return false end
                for _, point in ipairs(exit) do
                    if not stepTo(point,gen) then return false end
                end
                root = hrp()
                if not root then return false end
            end
            local path=Portal.route(root.Position,dest,true)
            if path and not Portal.inside(root.Position) then
                for i,p in ipairs(path) do
                    if M.stopped or M._gen~=gen or blocked() then return false end
                    local ok,done,reason=pcall(walkTo,p,gen)
                    if not ok then dbg("walk error: %s",tostring(done)) end
                    if not ok or not done then failure=ok and reason or tostring(done);break end
                    if i==#path then return true end
                end
            end
            if ownsWalk(gen) and hrp()==actor then
                local _,hum=hrp()
                if hum then hum:Move(Vector3.zero,false) end
            end
            return false,failure
        end
        return tween(goal, gen)
    end
    local function runTrip(goal, gen, walk, direct)
        M.travelGen = gen
        local ok, done, reason
        if direct then ok, done, reason = pcall(tween, goal, gen, direct)
        else ok, done, reason = pcall(travel, goal, gen, walk) end
        if M.travelGen == gen then M.travelGen = nil end
        if not ok then error(done, 0) end
        return done,reason
    end
    local function beginTrip(goal,kind,walk,direct)
        if M.stopped then return false,"stopped" end
        if kind~="combat" and blocked() then return false,"combat owns movement" end
        local priority=kind=="combat" and 2 or 1
        if owner and priority<=owner.priority then return false,"movement busy" end
        local root=hrp()
        if not root then return false,"no character" end
        local target=typeof(goal)=="Vector3" and goal or goal.Position
        lastGoal=target
        if walk then
            local remaining=Retry.wait(target,root.Position)
            if remaining>0 then return false,"route cooldown" end
        end
        local lease={thread=coroutine.running(),kind=kind,priority=priority}
        local previous=owner
        owner=lease;M.owner=kind
        M._gen = M._gen + 1
        local myGen = M._gen
        if previous then pcall(function() if M._tw then M._tw:Cancel() end end) end
        -- more than 8 trips in 10 s = something keeps restarting the trip (seen at the Rose wall on the way to
        -- Cactus: a new trip every 0.5 s, the walk never got anywhere)
        local now = os.clock()
        tripTimes[#tripTimes + 1] = now
        while tripTimes[1] and now - tripTimes[1] > 10 do table.remove(tripTimes, 1) end
        M.rec("trip #" .. myGen .. " to " .. tostring(typeof(goal) == "Vector3" and goal or goal.Position) .. " from" .. (debug.traceback("", 2):gsub("\n", " | "):sub(1, 300)))
        if #tripTimes > 8 then M.rec(("trip storm: %d trips in 10 s"):format(#tripTimes)) end
        local beganAt=root.Position
        local ok,done,reason=pcall(runTrip,goal,myGen,walk,direct)
        local current=owner==lease and M._gen==myGen and not M.stopped and hrp()==root
        if walk and current and not blocked() then
            if ok and done then Retry.success(target)
            else Retry.failure(target,beganAt,ok and (reason or "Walking route did not finish") or done) end
        end
        if owner==lease then owner=nil;M.owner=nil end
        if not ok then error(done,0) end
        return done,reason
    end
    function M.tweenTo(goal)
        return beginTrip(goal,"travel",M.method=="Walk")
    end

    -- aliases (same travel everywhere)
    M.skimTo = M.tweenTo
    M.flyToField = M.tweenTo
    -- always fly, whatever the Movement Method (boss fights: spawners/targets sit in the air, e.g. the Coconut
    -- Crab spawner 25 studs over its field - walking there got stuck at the cliff)
    function M.fly(goal)
        return beginTrip(goal,"travel",false)
    end
    function M.flyFor(goal)
        return beginTrip(goal,"combat",false)
    end

    -- A fight's own walk: Walk accounts walk to the boss / mob field (Red Cannon and the glider included, like
    -- every walk) instead of flying there (owner, 27.12). The blocker that keeps ordinary trips away while a
    -- fight owns the character must not stop this one.
    function M.walkFor(goal)
        local ok,res,reason=pcall(beginTrip,goal,"combat",M.method=="Walk")
        if not ok then return false,tostring(res) end
        if not res then return false,reason end
        return ok and res
    end

    -- Boss travel only. Both points are exact HRP positions, without the field standing offset.
    function M.flyDirect(goal, via, active, pause)
        return beginTrip(goal,"combat",false,{via=via,active=active,pause=pause})
    end

    return M
end
