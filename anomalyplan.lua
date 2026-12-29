-- Quest dependencies and ground / platform goals from replicated anomaly state.
return function(req)
local Field=req("fieldbounds")
local P={}
P.folders={["Bamboo Field"]="BambooMinigame",["Sunflower Field"]="SunflowerBeamsAnomaly",["Rose Field"]="BrambleAnomaly"}
local function gap(a,b) return math.sqrt((a.X-b.X)^2+(a.Z-b.Z)^2) end
function P.goal(description,source)
    local text=description:lower()
    local field=text:find("bamboo shoot",1,true) and "Bamboo Field"
        or text:find("sunflower beam",1,true) and "Sunflower Field"
        or (text:find("bramble",1,true) or text:find("rosebud",1,true)) and "Rose Field"
    if not field and not (text:find("activate",1,true) and text:find("anomal",1,true)) then return end
    return {field=field,activation=field==nil,tenacious=text:find("tenacious",1,true)~=nil,desc=description,source=source}
end
function P.choose(goals,active,runes)
    -- A running minigame can progress collection / level tasks, but cannot
    -- satisfy a new activation. Never pretend those are the same objective.
    for _,goal in ipairs(goals) do
        if goal.field and active[goal.field] then return {goal=goal,field=goal.field,existing=true} end
    end
    local blocked,seen={},{}
    local function note(reason)
        if not seen[reason] then seen[reason]=true;blocked[#blocked+1]=reason end
    end
    for _,goal in ipairs(goals) do
        local matched=false
        for _,rune in ipairs(runes) do
            if P.folders[rune.field] and (not goal.field or goal.field==rune.field) then
                matched=true
                if rune.ready and not active[rune.field] then return {goal=goal,field=rune.field,rune=rune} end
                note(rune.field..": "..tostring(rune.reason or "unavailable"))
            end
        end
        if goal.field and not matched then note(goal.field..": no available rune") end
    end
    return nil,#blocked>0 and table.concat(blocked,"; ") or "No available rune for the remaining quest objectives"
end
function P.point(kind,field,me,nodes,good,safe,tenacious)
    local best,score,action
    local function consider(position,value,what)
        if not Field.contains(field,position,2) then return end
        local p=Vector3.new(position.X,position.Y,position.Z)
        if not safe(p) then return end
        if not score or value>score then best,score,action=p,value,what end
    end
    if kind=="BambooMinigame" then
        for _,n in ipairs(nodes) do
            if not n.locked and not n.solid and n.position.Y<=me.Y+8 then
                consider(Vector3.new(n.position.X,me.Y,n.position.Z),1000+(n.meter or 0)/math.max(1,n.need or 1)*30-gap(me,n.position),"Grow Bamboo Shoot")
            end
        end
        if not best then
            for _,n in ipairs(nodes) do
                local rise=n.position.Y-me.Y
                if n.solid and rise>=-5 and rise<=26 then
                    consider(n.position,rise*5-gap(me,n.position),rise>2 and "Jump to Bamboo Shoot" or "Stand on Bamboo Shoot")
                end
            end
        end
    elseif kind=="BrambleAnomaly" then
        for _,n in ipairs(nodes) do
            if n.up then
                consider(Vector3.new(n.position.X,field.Position.Y+3,n.position.Z),
                    (tenacious and n.tenacious and 1000 or 0)+(n.meter or 0)/math.max(1,n.need or 1)*30-gap(me,n.position),"Gather pollen beside "..(n.tenacious and "Tenacious Bramble" or "Bramble"))
            end
        end
    elseif kind=="SunflowerBeamsAnomaly" then
        local function clear(p)
            if not safe(p) then return false end
            for _,n in ipairs(nodes) do
                if n.index~=good and n.on and gap(p,n.position)<(n.radius or 13.5)+3 then return false end
            end
            return true
        end
        for _,n in ipairs(nodes) do
            if n.index==good and n.on then
                -- Stay in the white circle while leaving room for red circles.
                for i=0,12 do
                    local a=i*math.pi/6
                    local radius=i==0 and 0 or math.max(0,(n.radius or 13.5)-5)
                    local p=Vector3.new(n.position.X+math.cos(a)*radius,field.Position.Y+3,n.position.Z+math.sin(a)*radius)
                    if clear(p) then consider(p,100-gap(me,p),"Gather in white Sunflower Beam") end
                end
            end
        end
        if not best then
            local p=Field.recover(field,me,clear)
            if p then consider(p,-100,"Avoid red Sunflower Beams") end
        end
    end
    return best,action
end
function P.pathClear(field,from,to,nodes,good,safe)
    local distance=gap(from,to)
    local steps=math.max(1,math.ceil(distance/3))
    local escaped=false
    for i=0,steps do
        local t=i/steps;local p=Vector3.new(from.X+(to.X-from.X)*t,to.Y,from.Z+(to.Z-from.Z)*t)
        local clear=safe(p)
        for _,n in ipairs(nodes or {}) do if n.index~=good and n.on and gap(p,n.position)<(n.radius or 13.5)+3 then clear=false end end
        if clear then escaped=true elseif escaped or i==steps then return false end
    end
    return Field.contains(field,to,2)
end
return P
end
