-- On-foot Ant Challenge controller.
return function(req)
local P, S, A, Hive, Cfg = req("challengeplan"), req("state"), req("actions"), req("hive"), req("config")
local player = game:GetService("Players").LocalPlayer
local json = game:GetService("HttpService")
local path = "Pollenix_bridge/ant_"..player.Name..".json"
local history = {player=player.Name, rounds={}, total=0}
pcall(function()
    if not isfile(path) then return end
    local h=json:JSONDecode(readfile(path))
    if h.player==player.Name and type(h.rounds)=="table" and type(h.total)=="number" then history=h end
end)
local function finish(score,elapsed,outcome)
    history.total+=1
    if score then history.best=math.max(history.best or 0,score) end
    table.insert(history.rounds,1,{time=os.time(),score=score,seconds=math.floor(elapsed),outcome=outcome})
    if #history.rounds>20 then table.remove(history.rounds) end
    pcall(function() writefile(path,json:JSONEncode(history)) end)
end
local function part(parent,name)
    local obj=parent and parent:FindFirstChild(name)
    return obj and obj:IsA("BasePart") and obj or nil
end
local function padOf(toy)
    return toy and (part(toy,"Platform") or (toy:IsA("BasePart") and toy))
end
local function available(toy)
    local cost,amount,busy=toy:FindFirstChild("CostType"),toy:FindFirstChild("CostAmount"),toy:FindFirstChild("Busy")
    if not cost or cost.Value~="AntPass" or not amount or amount.Value~=1 then return false,"Check entry cost" end
    if not busy or busy.Value then return false,"Arena occupied" end
    return true
end
local function passes()
    local ok,st=pcall(A.getStats)
    if ok and st and st.Eggs then return tonumber(st.Eggs.AntPass) or 0 end
end
local function displayScore(toy)
    for _,v in ipairs(toy:GetDescendants()) do
        if v:IsA("TextLabel") then
            local text=v.Text:lower()
            local amount=text:match("^%s*score%s*:?%s*(%d+)%s*$")
            if not amount and v.Name:lower()=="score" then amount=text:match("^%s*(%d+)%s*$") end
            if amount then return tonumber(amount) end
        end
    end
end
local previousPositions=setmetatable({}, {__mode="k"})
local function scan(zone,toy)
    local hazards,drops={},{}
    local folder=workspace:FindFirstChild("Collectibles")
    for _,v in ipairs(folder and folder:GetChildren() or {}) do
        if v.Name=="C" and v:IsA("BasePart") and v.Transparency<.95 and P.inside(zone,v.Position,4)
            and v:FindFirstChild("FrontDecal") and v:FindFirstChild("Sparkles") then
            drops[#drops+1]=v.Position
        end
    end
    local seen={}
    local function inspect(parts)
        for _,v in ipairs(parts) do
            if v:IsA("BasePart") and P.inside(zone,v.Position,-12) then
                if seen[v] then continue end
                seen[v]=true
                local n=(v.Name.." "..v.Parent.Name):lower()
                local mower=n:find("mower")
                local fire=n:find("flame") or n:find("fire") or v:FindFirstChildOfClass("Fire")
                if not fire then
                    for _,effect in ipairs(v:GetChildren()) do
                        if effect:IsA("ParticleEmitter") or effect:IsA("Attachment") then
                            local name=effect.Name:lower()
                            if name:find("flame") or name:find("fire") or effect:FindFirstChildOfClass("Fire") then
                                fire=true; break
                            end
                        end
                    end
                end
                if fire and workspace:FindFirstChild("Monsters") and v:IsDescendantOf(workspace.Monsters) then
                    continue -- A Fire Ant is a moving enemy, not a stationary trail.
                end
                local obstacles=toy:FindFirstChild("Obstacles")
                if not mower and not fire and obstacles and v:IsDescendantOf(obstacles) then fire=true end
                if mower or fire then
                    local t,old=os.clock(),previousPositions[v]
                    local velocity=v.AssemblyLinearVelocity
                    if old and t>old.t and t-old.t<.5 then
                        -- Tweened obstacles can have zero assembly velocity.
                        velocity=(v.Position-old.p)/(t-old.t)
                    end
                    previousPositions[v]={p=v.Position,t=t}
                    hazards[#hazards+1]={p=v.Position,v=velocity,fire=fire and not mower,
                        radius=math.clamp(math.max(v.Size.X,v.Size.Z)/2+5,fire and 9 or 6,16)}
                end
            end
        end
    end
    -- Also catch loose parts outside the toy, even when their parent is
    -- not Particles or Projectiles. Non-queryable effects need a second pass.
    if workspace.GetPartBoundsInBox then
        inspect(workspace:GetPartBoundsInBox(zone.CFrame,zone.Size+Vector3.new(24,36,24)))
    end
    inspect(toy:GetDescendants())
    for _,name in ipairs({"Particles","Projectiles","Flames"}) do
        local folder=workspace:FindFirstChild(name)
        if folder then inspect(folder:GetDescendants()) end
    end
    return hazards,drops
end

return function(C,on,monsters,fly,safe,mine)
    C.antHistory=history
    C.antStatus="Idle"
    local nextAnt=0
    local function active()
        local core=getgenv().Pollenix
        return on() and S.alive() and not (core and (core.roboRound or core.converting or core.paused))
    end
    local function enemies(zone,anyOwner)
        local found={}
        for _,m in ipairs(monsters()) do
            if P.ant(m.name)
                and P.inside(zone,m.root.Position,-6) and (anyOwner or mine(m)) then
                local elite=m.name:find("Giant") or m.name:find("Fire")
                found[#found+1]={p=m.root.Position,v=m.root.AssemblyLinearVelocity,elite=elite,
                    radius=elite and 12 or 8}
            end
        end
        return found
    end
    local function walk(zone,toy,group,prev)
        local here=S.position()
        local _,_,hum=S.char()
        if not here or not hum then return end
        local hazards,drops=scan(zone,toy)
        local goal=P.step(zone,here,group,hazards,drops,safe,prev)
        hum:MoveTo(goal)
        pcall(A.collect)
        return goal
    end
    local function permit(f,count,reserve)
        if reserve then
            return P.permit({antchallenge=true,antMode=f.antMode,antKeep=math.max(reserve,tonumber(f.antKeep) or 0)},C.antNeeded,count)
        end
        return P.permit(f,C.antNeeded,count)
    end
    local function antRun(toy,pad,zone,restore,reserve)
        local f=Cfg.flags
        C.antStatus="Going to Ant Challenge"
        if not fly(pad.Position) or not active() then return "Entry unavailable" end
        task.wait(.5)
        local here=S.position()
        if not here or (here-pad.Position).Magnitude>10 then return "Outside start pad" end
        if f.sparkstaff then
            local ok,tool=pcall(A.getCollector)
            if ok and type(tool)=="string" and tool~="" and tool~="Spark Staff" then
                restore.tool=tool
                pcall(A.equip,"Spark Staff","Tool")
            end
        end
        local count=passes()
        local allowed,why=permit(f,count,reserve)
        if not allowed or not active() then return why or "Cancelled" end
        local ready,reason=available(toy)
        if not ready then return reason end
        if #enemies(zone,true)>0 then return "Arena occupied" end
        local function cancelled()
            return not active() or not (reserve or f.antchallenge or f["qtask_Kill Ants"])
        end
        A.antChallenge()
        nextAnt=os.clock()+600
        C.antStatus="Waiting for entry"
        local deadline=os.clock()+30
        repeat
            task.wait(.25)
            if cancelled() then return "Cancelled" end
            here=S.position()
        until P.inside(zone,here,0) or os.clock()>=deadline
        if not P.inside(zone,here,0) then return "Entry not confirmed" end
        C.antPlaying=true
        local started,goal,nextScore=os.clock(),nil,0
        local planted,nextSprinkler={},0
        local equipped
        if Cfg.useSprinkler then
            local ok,stats=pcall(A.getStats)
            if ok and stats then equipped=stats.EquippedSprinkler end
        end
        C.antScore=nil
        local outcome="Time up"
        while os.clock()-started<305 do
            if not S.alive() then outcome="Defeated"; break end
            if cancelled() then outcome="Interrupted"; break end
            if not P.inside(zone,S.position(),-7) then outcome="Left arena"; break end
            if os.clock()>=nextScore then
                local score=displayScore(toy)
                if score then C.antScore=math.max(score,C.antScore or 0) end
                nextScore=os.clock()+1
            end
            local group=enemies(zone)
            C.antStatus=("In arena · %d s · %d ants"):format(math.floor(os.clock()-started),#group)
            goal=walk(zone,toy,group,goal)
            -- Place while already moving through the arena. Never steer
            -- toward a sprinkler spot or keep replacing the same builder.
            if equipped and Cfg.useSprinkler and os.clock()>=nextSprinkler then
                local here=S.position()
                local _,_,hum=S.char()
                if P.canPlace(zone,here,equipped,planted) and hum and hum.FloorMaterial~=Enum.Material.Air then
                    nextSprinkler=os.clock()+4
                    if pcall(A.placeSprinkler) then table.insert(planted,here) end
                end
            end
            task.wait(.18)
        end
        finish(C.antScore,os.clock()-started,outcome)
        if f.antAmulet and outcome~="Interrupted" then
            local mod=req("advance")
            -- Respawn can delay the offer. Keep checking for a short window.
            for _=1,24 do
                if not on() or not f.antAmulet or mod.checkAnt() then break end
                task.wait(.5)
            end
        end
        return outcome
    end
    -- One queued run, consumed by the combat loop, never saved as auto-play.
    local once
    function C.requestAntOnce(reserve)
        if once or C.busy or not active() or os.clock()<nextAnt then return false end
        once={reserve=math.max(0,math.ceil(reserve or 0)),expires=os.clock()+5}
        return true
    end
    function C.antChallenge()
        local f=Cfg.flags
        local reserve=once and os.clock()<once.expires and once.reserve
        once=nil
        if not (reserve or f.antchallenge or C.antNeeded) or os.clock()<nextAnt or not active() then return end
        nextAnt=os.clock()+20
        local allowed,why=permit(f,Hive.count("AntPass") or 0,reserve)
        if not allowed then C.antStatus=why; return end
        local toy=workspace:FindFirstChild("Toys") and workspace.Toys:FindFirstChild("Ant Challenge")
        local pad=padOf(toy)
        local zone=part(workspace:FindFirstChild("FlowerZones"),"Ant Field")
        if not pad or not zone then C.antStatus="Arena unavailable"; return end
        local ready,reason=available(toy)
        if not ready then C.antStatus=reason; return end
        if req("progression").beeCount()<20 then C.antStatus="Requires 20 bees"; return end
        if P.inside(zone,S.position(),0) or #enemies(zone,true)>0 then C.antStatus="Arena occupied"; return end
        C.busy=true
        local restore={}
        local ok,status=pcall(antRun,toy,pad,zone,restore,reserve)
        if restore.tool then pcall(A.equip,restore.tool,"Tool") end
        C.antPlaying,C.busy=false,false
        C.antStatus=ok and status or "Challenge interrupted"
        if not ok then C.lastError="Ant Challenge: "..tostring(status) end
        return true
    end
end
end
