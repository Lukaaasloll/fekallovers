-- Short, interruptible ground detours during field fights. Pickup is performed by walking over the token.
return function(req)
local Tok,Field=req("tokens"),req("fieldbounds")
local B={}
local priority={ ["Token Link"]=140,Smile=135,Rage=130,Focus=125,Melody=120,Inspire=115,
    Impale=110,["Precise Mark"]=105,["Mind Hack"]=100,Haste=95,Scratch=90 }
local function gap(a,b) return math.sqrt((a.X-b.X)^2+(a.Z-b.Z)^2) end
function B.pathSafe(field,from,to,boss,clear,walkable)
    if not Field.contains(field,to) or not clear(to) then return false end
    local dx,dz=to.X-from.X,to.Z-from.Z
    local length=dx*dx+dz*dz
    local t=length>0 and math.clamp(((boss.X-from.X)*dx+(boss.Z-from.Z)*dz)/length,0,1) or 0
    local closest=math.sqrt((from.X+dx*t-boss.X)^2+(from.Z+dz*t-boss.Z)^2)
    if closest<math.min(14,gap(from,boss))-.5 then return false end
    local escaped=clear(from)
    local steps=math.max(1,math.ceil(math.sqrt(length)/4))
    for i=1,steps do
        local p=Vector3.new(from.X+dx*i/steps,to.Y,from.Z+dz*i/steps)
        if clear(p) then escaped=true elseif escaped then return false end
    end
    return walkable(from,to)
end
function B.new(clock,player)
    local current,field,began,lastProgress,bestDistance
    local blocked=setmetatable({},{__mode="k"})
    local P={}
    local function ours(part)
        if not player then return true end
        local owner=part:FindFirstChild("Owner") or part:FindFirstChild("Player")
        local value
        if owner then
            local ok,result=pcall(function() return owner.Value end)
            if not ok then return false end
            value=result
        end
        return value==nil or value==0 or value=="" or value==false or value==player
            or value==player.UserId or value==player.Name or tostring(value)==tostring(player.UserId)
    end
    function P.pick(zone,me,boss,healthy,clear,walkable,parts)
        local now=clock()
        if field~=zone then current=nil;field=zone;table.clear(blocked) end
        if not healthy or not Field.onField(zone,me) or not clear(me) then current=nil;return end
        local function candidate(part)
            if not part.Parent or part.Name~="C" or not part:IsA("BasePart") or not Tok.available(part) or not ours(part)
                or (blocked[part] or 0)>now then return end
            local name=Tok.name(part)
            if not name or math.abs(part.Position.Y-zone.Position.Y)>8 or not Field.contains(zone,part.Position) then return end
            local distance=gap(me,part.Position)
            if distance>(Tok.items[name] and 18 or 36) or gap(boss,part.Position)>60 then return end
            local goal=Vector3.new(part.Position.X,zone.Position.Y+3,part.Position.Z)
            return goal,name,distance
        end
        if current then
            local goal,name,distance=candidate(current)
            if goal and B.pathSafe(zone,me,goal,boss,clear,walkable) then
                if distance<bestDistance-.5 then bestDistance,lastProgress=distance,now end
                if now-began<2.2 and now-lastProgress<.9 then return goal,name,current end
                blocked[current]=now+4
            end
            current=nil
        end
        local choices={}
        for _,part in ipairs(parts) do
            local p,n,d=candidate(part)
            if p then
                local value=(priority[n] or (Tok.items[n] and 5 or 20))*100-d
                choices[#choices+1]={part=part,goal=p,name=n,score=value,distance=d}
            end
        end
        table.sort(choices,function(a,b) return a.score>b.score end)
        for _,choice in ipairs(choices) do
            if B.pathSafe(zone,me,choice.goal,boss,clear,walkable) then
                current,began,lastProgress,bestDistance=choice.part,now,now,choice.distance
                return choice.goal,choice.name,choice.part
            end
        end
    end
    return P
end
return B
end
