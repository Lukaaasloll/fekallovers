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

-- Score straight walk segments, including the closest approach to the chick.
-- Turn early at walls instead of backing up until the boss pins us.
local turns = {0, 25,-25, 50,-50, 75,-75, 100,-100, 125,-125, 150,-150, 180}
function M.step(arena, p, boss, velocity, safe)
    local dx,dz = p.X-boss.X,p.Z-boss.Z
    local dist = math.sqrt(dx*dx+dz*dz)
    local vx,vz = velocity.X,velocity.Z
    local speed = math.sqrt(vx*vx+vz*vz)
    if speed < 1 then vx,vz = 0,0 end
    local lead = math.min(0.16,6/math.max(1,speed))
    local bx,bz = boss.X+vx*lead,boss.Z+vz*lead
    local angle = math.atan2(dz,dx)
    -- A stationary chick still attacks. Sidestep at the same radius while it
    -- is stopped, then immediately mirror its heading when it starts moving.
    if speed < 1 and math.abs(dist-M.gap) <= 5 then
        local side = arena.side or 1
        for _,sign in ipairs({side,-side}) do
            local a = angle + math.rad(32)*sign
            local x,z = bx+math.cos(a)*M.gap,bz+math.sin(a)*M.gap
            local q = V(x,arena.y,z)
            if x>=arena.x0 and x<=arena.x1 and z>=arena.z0 and z<=arena.z1
                and safe(q) and safe(V((p.X+x)/2,arena.y,(p.Z+z)/2)) then
                arena.side = sign
                return q
            end
        end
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
    return best or arena.entry
end
return M
end
