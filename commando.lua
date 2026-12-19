-- Commando Chick only. Keep the same horizontal offset as the chick moves.
return function()
local M = {gap = 20}
local V = Vector3.new

function M.arena()
    local spawners = workspace:FindFirstChild("MonsterSpawners")
    local spawner = spawners and spawners:FindFirstChild("Commando Chick")
    local ref = spawner and spawner:FindFirstChild("Territory")
    local territory = ref and ref.Value
    -- The territory includes the walls and most of the air above the floor.
    -- Measured inside faces: X 475.9..563.2, Z 117.5..204.4. Leave room to turn.
    local center = territory and territory.Position or V(534.9,75.6,165.8)
    local y = territory and center.Y - territory.Size.Y/2 + 3 or 46.5
    return {x0=center.X-54, x1=center.X+23, z0=center.Z-43, z1=center.Z+33,
        y=y, entry=V(center.X-46,y,center.Z)}
end

function M.outside(p, arena)
    return p.X < arena.x0-9 or p.X > arena.x1+9 or p.Z < arena.z0-9 or p.Z > arena.z1+9
        or p.Y < arena.y-10 or p.Y > arena.y+38
end

-- Check the local gate on every visit. The wall is removed per player.
function M.vinesClosed()
    local toys = workspace:FindFirstChild("Toys")
    local vines = toys and toys:FindFirstChild("Vines")
    local wall = vines and vines:FindFirstChild("Inviswall", true)
    return wall and wall:IsA("BasePart") and wall.CanCollide or false
end

-- The arena is disconnected from the navigation mesh even with the vines
-- cleared. Line up inside the doorway first, then descend the centre lane.
function M.walkExit(p, goal)
    if p.X < 368 or p.X > 575 or p.Z < 105 or p.Z > 220 then return end
    local arena = M.arena()
    local inside = not M.outside(p, arena)
    local function lane(q)
        return q.X >= 368 and q.X < 476 and math.abs(q.Z-166) < 14 and q.Y > 24 and q.Y < 74
    end
    if (not inside and not lane(p)) or lane(goal) or not M.outside(goal,arena) then return end
    local route = {}
    if inside and p.X > 476 then table.insert(route, arena.entry) end
    for _,step in ipairs({{469,52},{447,47},{423,42},{402,37},{381,35},{351,33}}) do
        if p.X > step[1]+2 then table.insert(route,V(step[1],step[2],166)) end
    end
    return route
end

-- Score straight walk segments, including the closest approach to the chick.
-- Turn early at walls instead of backing up until the boss pins us.
local turns = {0, 25,-25, 50,-50, 75,-75, 100,-100, 125,-125, 150,-150, 180}
-- Return horizontal velocity in studs/s, not a destination to sprint toward.
function M.step(arena, p, boss, velocity, safe, emote)
    if emote == "Hide" then return V(0,0,0) end
    local dx,dz = p.X-boss.X,p.Z-boss.Z
    local dist = math.sqrt(dx*dx+dz*dz)
    local vx,vz = velocity.X,velocity.Z
    local speed = math.sqrt(vx*vx+vz*vz)
    if speed < 1 then vx,vz = 0,0 end
    local lead = math.min(0.16,6/math.max(1,speed))
    local bx,bz = boss.X+vx*lead,boss.Z+vz*lead
    local angle = math.atan2(dz,dx)
    -- Ignore small replication errors. Match both heading and speed unless
    -- we need to recover spacing, turn at a wall or avoid a warning disk.
    local tx,tz = p.X+vx*lead,p.Z+vz*lead
    -- A stationary chick needs no turning room. After Hide the player
    -- can already be at the right distance but inside the wall margin.
    local margin = speed < 1 and 0 or 7
    if math.abs(dist-M.gap) <= 1.5
        and math.min(tx-arena.x0,arena.x1-tx,tz-arena.z0,arena.z1-tz) >= margin
        and safe(V(tx,arena.y,tz)) and safe(V((p.X+tx)/2,arena.y,(p.Z+tz)/2)) then
        return V(vx,0,vz)
    end
    local best, score
    for _, turn in ipairs(turns) do
        local a = angle + math.rad(turn)
        local x,z = bx+math.cos(a)*M.gap,bz+math.sin(a)*M.gap
        local room = math.min(x-arena.x0,arena.x1-x,z-arena.z0,arena.z1-z)
        if room >= 0 then
            local goal = V(x,arena.y,z)
            local wx,wz = x-p.X,z-p.Z
            local t = math.clamp(-(dx*wx+dz*wz)/math.max(0.01,wx*wx+wz*wz),0,1)
            local clearance = math.sqrt((dx+t*wx)^2+(dz+t*wz)^2)
            local penalty = math.abs(turn) + math.max(0,7-room)*6
                + math.max(0,math.min(13,dist)-clearance)*40
            if not safe(goal) then penalty += 1000 end
            if not safe(V(p.X+wx*0.5,arena.y,p.Z+wz*0.5)) then penalty += 120 end
            if not score or penalty < score then best,score = goal,penalty end
            if penalty == 0 then break end
        end
    end
    local goal = best or arena.entry
    return V((goal.X-p.X)/lead,0,(goal.Z-p.Z)/lead)
end

function M.input(v, walkSpeed)
    if walkSpeed <= 0 then return V(0,0,0) end
    local scale = math.max(walkSpeed,math.sqrt(v.X*v.X+v.Z*v.Z))
    return V(v.X/scale,0,v.Z/scale)
end

-- Some clients overwrite directional input before physics advances. Measure
-- actual displacement, then use short walking targets for this fight only.
function M.drive(state, arena, hum, p, velocity, now)
    local speed = hum.WalkSpeed
    local input = M.input(velocity, speed)
    local vx,vz = input.X*speed, input.Z*speed
    if vx*vx+vz*vz < 1 then
        -- Includes Hide. Cancel a pending MoveTo immediately and never
        -- count intentional stillness toward the stall timer.
        state.origin, state.nextStep = nil, nil
        hum:Move(V(0,0,0), false)
        return "still"
    end
    local origin = state.origin
    if not origin or (p.X-origin.X)^2+(p.Z-origin.Z)^2 >= 0.75^2 then
        state.origin, state.moved = p, now
    elseif now-state.moved >= 0.35 then
        state.walk = true
    end
    if not state.walk then
        hum:Move(input, false)
        return "direction"
    end
    local stride = 0.14
    local x = math.clamp(p.X+vx*stride, arena.x0, arena.x1)
    local z = math.clamp(p.Z+vz*stride, arena.z0, arena.z1)
    -- MoveTo may report arrival without taking a step for a nearby goal.
    -- Only count time spent asking for a meaningful displacement.
    if (x-p.X)^2+(z-p.Z)^2 < 1.5^2 then
        state.moved = now
    elseif now-state.moved >= 2 then
        hum:Move(V(0,0,0), false)
        return "stalled"
    end
    -- Bound each stride by the requested velocity and arena footprint.
    -- Re-aim immediately on a reversal, even before the next regular step.
    if not state.nextStep or now >= state.nextStep or vx*state.vx+vz*state.vz <= 0 then
        hum:MoveTo(V(x,arena.y,z))
        state.nextStep, state.vx, state.vz = now+stride, vx, vz
    end
    return "walk"
end
return M
end
