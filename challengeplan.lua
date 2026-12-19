-- Pure rules shared by the quest reader and movement controller.
return function()
local P = {}
local function lower(s) return tostring(s or ""):lower() end
function P.ant(name)
    return lower(name):find("%f[%a]ant%f[%A]") ~= nil
end
function P.antTask(desc)
    local d = lower(desc)
    if d:find("ant challenge",1,true) then return true end
    return d:find("defeat",1,true) and not d:find("ant pass",1,true) and d:find("%f[%a]ants?%f[%A]")~=nil
end
function P.permit(f, needed, passes)
    if not (f.antchallenge or (needed and f["qtask_Kill Ants"])) then return false,"Off" end
    if f.antMode=="Quest Only" and not needed then return false,"Waiting for a quest" end
    if not passes then return false,"Checking passes" end
    if passes <= math.max(0,math.ceil(tonumber(f.antKeep) or 0)) then return false,"Keeping pass reserve" end
    return true
end
function P.inside(z,p,margin)
    return p and math.abs(p.Y-z.Position.Y)<18 and math.abs(p.X-z.Position.X)<=z.Size.X/2-margin
        and math.abs(p.Z-z.Position.Z)<=z.Size.Z/2-margin
end
local function dist(a,b)
    return math.sqrt((a.X-b.X)^2+(a.Z-b.Z)^2)
end
local capacities={["Basic Sprinkler"]=1,["Silver Soakers"]=2,["Golden Gushers"]=3,
    ["Diamond Drenchers"]=4,["Supreme Saturator"]=1,["The Supreme Saturator"]=1}
function P.sprinklerCapacity(equipment)
    return capacities[equipment] or 0
end
function P.canPlace(zone,here,equipment,placed)
    if #placed >= P.sprinklerCapacity(equipment) or not P.inside(zone,here,6) then return false end
    for _,p in ipairs(placed) do
        if dist(here,p)<24 then return false end
    end
    return true
end
-- Score short walks, checking the path as well as the destination against
-- predicted positions. A token must never outweigh a collision.
function P.step(zone,here,enemies,hazards,drops,safe,previous)
    local center=zone.Position
    local best,score,target,priority
    for _,m in ipairs(enemies) do
        local d=dist(here,m.p)
        local rank=d-(m.elite and 14 or 0)
        if not priority or rank<priority then target,priority=m,rank end
    end
    local function consider(p,bonus)
        if not P.inside(zone,p,4) then return end
        local dx,dz=p.X-here.X,p.Z-here.Z
        local cost=dist(p,here)*0.14-(bonus or 0)
        if previous then cost+=math.min(8,dist(p,previous)*0.25) end
        if target then
            cost+=math.abs(dist(p,target.p)-17)*0.85
        else
            cost+=dist(p,center)*0.09
        end
        if not safe(p,3) then cost+=5000 end
        local mid=Vector3.new(here.X+dx*.5,here.Y,here.Z+dz*.5)
        if not safe(mid,2) then cost+=1200 end
        local seconds=math.clamp(dist(p,here)/32,.12,.65)
        for _,list in ipairs({enemies,hazards}) do
            for _,m in ipairs(list) do
                local x,z=here.X-m.p.X,here.Z-m.p.Z
                local vx=dx-(m.v and m.v.X or 0)*seconds
                local vz=dz-(m.v and m.v.Z or 0)*seconds
                local t=math.clamp(-(x*vx+z*vz)/math.max(1,vx*vx+vz*vz),0,1)
                local near=math.sqrt((x+vx*t)^2+(z+vz*t)^2)
                local finish=math.sqrt((x+vx)^2+(z+vz)^2)
                local r=m.radius or 9
                -- Never trade a fire crossing for a token or a better angle.
                -- When fire appears underfoot, allow only outward movement.
                if m.fire then
                    local start=math.sqrt(x*x+z*z)
                    if start>=r and near<r then return end
                    if start<r and (near<start-0.01 or finish<=start) then return end
                end
                cost+=math.max(0,r-near)*80+math.max(0,r+2-finish)*140
                -- Leave time to react at the destination before the next scan.
                if list==hazards and m.v then
                    local rx,rz=x+vx,z+vz
                    local after=math.clamp((rx*m.v.X+rz*m.v.Z)/math.max(1,m.v.X^2+m.v.Z^2),0,.35)
                    local clearance=math.sqrt((rx-after*m.v.X)^2+(rz-after*m.v.Z)^2)
                    cost+=math.max(0,r+2-clearance)*120
                end
            end
        end
        if not score or cost<score then best,score=p,cost end
    end
    for _,d in ipairs(drops) do
        if dist(here,d)<30 then consider(Vector3.new(d.X,here.Y,d.Z),13) end
    end
    for _,radius in ipairs({9,18}) do
        for i=0,15 do
            local a=i*math.pi/8
            consider(Vector3.new(here.X+math.cos(a)*radius,here.Y,here.Z+math.sin(a)*radius))
        end
    end
    return best or here
end
return P
end
