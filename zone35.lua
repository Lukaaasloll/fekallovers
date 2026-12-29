-- Floor positions checked against the live 35-bee entrance and its stepped platforms.
-- Keep short ledge transitions explicit: the navmesh cannot join these jumps.
return function()
local Z = {}
local function point(x,y,z,jump)
    return {Position=Vector3.new(x,y,z),Action=jump and Enum.PathWaypointAction.Jump or Enum.PathWaypointAction.Walk}
end
function Z.escape(from)
    if from.X>-320 and from.X<-185 and from.Z>365 and from.Z<440 and from.Y<65 then
        return Vector3.new(-218,14.04,348)
    end
end
function Z.route(from,goal)
    local pepper = goal.X < -438 and goal.X > -550 and goal.Z > 465 and goal.Z < 610 and goal.Y > 112
    local coconut = goal.X >= -320 and goal.X < -150 and goal.Z > 423 and goal.Z < 540 and goal.Y >= 60 and goal.Y < 110
    if not (pepper or coconut) then return end
    local inPepper = from.X < -438 and from.Y >= 115 and from.Z > 465
    if pepper and inPepper then return end
    local inside = from.Z >= 423 and from.X < -190 and from.X > -660 and from.Y >= 65
    local pts = {}
    local function add(...) pts[#pts+1]=point(...) end
    if not inside then
        if not (from.Y>=44 and from.X<-325 and from.Z>355 and from.Z<423) then
            add(-302,14.04,341)
            add(-310,29.10,341,true)
            add(-324,29.70,347)
            add(-332,42.65,347,true)
            add(-350,42.65,353)
            add(-350,47.04,360,true)
        end
        add(-360,47.04,378)
        add(-383,47.04,394)
        add(-405,47.04,408)
        add(-434,47.04,410)
        add(-431,56.50,418,true)
        add(-429,68.47,425,true)
        add(-395,68.47,447)
        add(-378,68.47,447)
        add(-371,78.43,447,true)
    elseif coconut and inPepper then
        add(-445,120.20,525)
        add(-433,107.95,525)
        add(-410,107.95,509)
        add(-410,94.55,500)
        add(-345,94.55,470)
        add(-345,78.43,463)
    elseif pepper and from.Y < 76 then
        if from.X > -316 then
            add(-311,68.47,447)
            add(-319,78.43,447,true)
        else
            add(-378,68.47,447)
            add(-371,78.43,447,true)
        end
    elseif coconut then return end
    if pepper then
        if from.Y < 91 or not inside then
            add(-345,78.43,463)
            add(-345,94.55,470,true)
        end
        if from.Y < 105 or not inside then
            add(-410,94.55,501)
            add(-410,107.95,509,true)
        end
        add(-434,107.95,525)
        add(-441,120.20,525,true)
        add(-450,120.20,530)
    else
        add(-317,78.43,447)
        add(-308,68.47,447)
    end
    local dense={}
    for i,wp in ipairs(pts) do
        local previous=i>1 and pts[i-1].Position
        if previous and wp.Action~=Enum.PathWaypointAction.Jump and math.abs(wp.Position.Y-previous.Y)<3 then
            local dx,dz=wp.Position.X-previous.X,wp.Position.Z-previous.Z
            local steps=math.ceil(math.sqrt(dx*dx+dz*dz)/6)
            for step=1,steps-1 do
                local t=step/steps
                dense[#dense+1]=point(previous.X+dx*t,previous.Y+(wp.Position.Y-previous.Y)*t,previous.Z+dz*t)
            end
        end
        dense[#dense+1]=wp
    end
    return dense
end
return Z
end
