-- Quest-driven anomalies: use ready native runes, then play from replicated scene state.
return function(req) return function(ctx)
local Core,S,A,Move,Cfg,Combat,SID=ctx.Core,ctx.S,ctx.A,ctx.Move,ctx.Cfg,ctx.Combat,ctx.SID
local Plan,Speed,Pickup=req("anomalyplan"),req("walkspeed"),req("pickup")
local scope=req("lifecycle").new(function() return getgenv().AstraSID==SID and not Core.stopped end)
Core.anomalyScope=scope
local RS=game:GetService("ReplicatedStorage")
local player=game:GetService("Players").LocalPlayer
local runes,localRunes,events,entries,lastList={},{},nil,{},-1e9
local connected=false
local retry={}
local function eligible()
    return scope.current() and Core.farmOn and Core.running and Cfg.flags["qtask_Anomalies"]~=false
        and not Core.roboRound and not Core.converting and not Combat.busy and not Combat.antPlaying and S.alive()
end
local function folder(field)
    local happenings=workspace:FindFirstChild("Happenings")
    return happenings and happenings:FindFirstChild(Plan.folders[field])
end
local function catalogue()
    local result={}
    local models=runes.GetFolder()
    for _,model in ipairs(models and models:GetChildren() or {}) do
        local id=model:GetAttribute("ID");local entry=entries[id]
        if entry then
            local text,_,blocked=localRunes.GetButtonText(player,model)
            local combo=localRunes.FindCombo(player,model)
            local ready=not entry.Busy and not entry.Closed and not entry.Sunk and combo~=nil
                and text==runes.Config.TEXT_BUTTON and not blocked and (retry[id] or 0)<=os.clock()
                and (not Core.fieldOpen or Core.fieldOpen(entry.Field))
            result[#result+1]={id=id,field=entry.Field,model=model,entry=entry,ready=ready,reason=text}
        end
    end
    table.sort(result,function(a,b) return a.id<b.id end)
    return result
end
local function snapshot(kind,f)
    local nodes={}
    for _,model in ipairs(f:GetChildren()) do
        if kind=="SunflowerBeamsAnomaly" then
            local position=model:GetAttribute("Pos")
            if typeof(position)=="Vector3" then
                local velocity=model:GetAttribute("Vel");local at=model:GetAttribute("At")
                if typeof(velocity)=="Vector3" and type(at)=="number" then position+=velocity*math.clamp(workspace:GetServerTimeNow()-at,0,.3) end
                nodes[#nodes+1]={position=position,index=tonumber(model.Name:match("(%d+)$")),on=model:GetAttribute("On")==true,radius=model:GetAttribute("Radius")}
            end
        else
            local part=model:FindFirstChild(kind=="BambooMinigame" and "Platform" or "Top")
            if part and part:IsA("BasePart") then
                local position=part.Position
                if kind=="BambooMinigame" then position+=Vector3.new(0,part.Size.X*.5+3,0) end
                nodes[#nodes+1]={position=position,solid=model:GetAttribute("Solid")==true,locked=model:GetAttribute("Locked")==true,
                    up=model:GetAttribute("State")=="Up",tenacious=model:GetAttribute("Tenacious")==true,need=model:GetAttribute("Need"),meter=model:GetAttribute("Meter")}
            end
        end
    end
    return nodes,f:GetAttribute("Good")
end
local function safe(point)
    for _,hazard in ipairs(Combat.hazards or {}) do
        if hazard.untilT>os.clock() and (Vector3.new(point.X,0,point.Z)-Vector3.new(hazard.pos.X,0,hazard.pos.Z)).Magnitude<hazard.r+4 then return false end
    end
    return true
end
local function stillNeeded(goal)
    for _,g in ipairs(Core.anomalyGoals or {}) do
        if g.desc==goal.desc and g.source and goal.source and g.source.id==goal.source.id then return g end
    end
end
local function run(pick)
    local _,actor,hum=S.char();if not actor or not hum then return end
    local releaseMove,reservation=Move.reserve()
    if not releaseMove then return end
    local releaseSpeed=Speed.limit(hum,20)
    local operation={};Core.anomalyActive=operation
    Core.paused,Core.pauseWhat=true,"Quest anomaly"
    Core.anomalyQuest=pick.goal.source and table.clone(pick.goal.source) or nil
    if Core.anomalyQuest then Core.anomalyQuest.field=pick.field;Core.activeQuest=Core.anomalyQuest end
    local kind=Plan.folders[pick.field]
    local zones=workspace:FindFirstChild("FlowerZones");local field=zones and zones:FindFirstChild(pick.field)
    local before=pick.goal.source and pick.goal.source.have
    local began,lastJump,lastPickup,lastProgress,signature=os.clock(),-1e9,-1e9,os.clock(),nil
    local function active()
        local _,root=S.char()
        return eligible() and root==actor and Core.anomalyActive==operation and Core.pauseWhat=="Quest anomaly"
            and Move.reservation==reservation and stillNeeded(pick.goal)~=nil
    end
    local ok,why=pcall(function()
        if not field then return "Field unavailable" end
        if pick.rune then
            local rune=pick.rune
            Core.anomalyStatus="Reaching "..pick.field.." rune"
            local pos=rune.entry.CFrame.Position
            if not Move.tweenTo(pos) or not active() then return "Rune travel interrupted" end
            if localRunes.FindRune(player)~=rune.model or localRunes.GetButtonText(player,rune.model)~=runes.Config.TEXT_BUTTON then return "Rune eligibility changed" end
            -- This branch only presses an already-ready rune with a matching
            -- combo. Never change its shape, spend shards or rearrange bees.
            localRunes.Press(player,rune.model)
            retry[rune.id]=os.clock()+60
            local deadline=os.clock()+25
            repeat task.wait(.2) until not active() or folder(pick.field) or os.clock()>deadline
            if not active() or not folder(pick.field) then return "Rune did not start an anomaly" end
        end
        if not active() then return "Stopped" end
        local outside=math.abs(actor.Position.X-field.Position.X)>field.Size.X/2-2
            or math.abs(actor.Position.Z-field.Position.Z)>field.Size.Z/2-2
        if outside or actor.Position.Y<field.Position.Y-8 or (kind~="BambooMinigame" and math.abs(actor.Position.Y-field.Position.Y-3)>10) then
            if not Move.tweenTo(field.Position) or not active() then return "Field travel interrupted" end
        end
        pcall(A.useActive,"Sprinkler Builder")
        while active() and os.clock()-began<240 do
            local current=stillNeeded(pick.goal)
            if current and current.source then
                Core.anomalyQuest=table.clone(current.source);Core.anomalyQuest.field=pick.field;Core.activeQuest=Core.anomalyQuest
            end
            local f=folder(pick.field);if not f then return "Anomaly ended" end
            if actor.Position.Y<field.Position.Y-12 then return "Fell below the field" end
            local nodes,good=snapshot(kind,f)
            local parts={tostring(f:GetAttribute("Level")),tostring(f:GetAttribute("RosebudLevel")),tostring(f:GetAttribute("Meter")),tostring(f:GetAttribute("Score"))}
            for _,n in ipairs(nodes) do parts[#parts+1]=tostring(n.meter)..":"..tostring(n.solid)..":"..tostring(n.up) end
            local nextSignature=table.concat(parts,"|")
            if nextSignature~=signature then signature,lastProgress=nextSignature,os.clock() end
            if os.clock()-lastProgress>55 then return "No anomaly progress for 55 seconds; resuming normal farm" end
            local goal,action=Plan.point(kind,field,actor.Position,nodes,good,safe,pick.goal.tenacious)
            if goal and not Plan.pathClear(field,actor.Position,goal,kind=="SunflowerBeamsAnomaly" and nodes or nil,good,safe) then
                goal=nil;action="Waiting for a clear anomaly path"
            end
            Core.anomalyStatus=action or "Waiting for anomaly targets"
            if goal then
                hum:MoveTo(goal)
                if action=="Jump to Bamboo Shoot" and hum.FloorMaterial~=Enum.Material.Air and os.clock()-lastJump>1.2 then
                    hum.Jump=true;lastJump=os.clock()
                end
            else hum:Move(Vector3.zero,false) end
            pcall(A.collect)
            -- Native item drops may appear before the minigame ends. Only
            -- ground tokens beside us get a short, interruptible detour.
            if os.clock()-lastPickup>1 and math.abs(actor.Position.Y-field.Position.Y-3)<8 then
                lastPickup=os.clock()
                local collectibles=workspace:FindFirstChild("Collectibles")
                for _,part in ipairs(collectibles and collectibles:GetChildren() or {}) do
                    if part:IsA("BasePart") and part.Name=="C" and ctx.Tok.available(part)
                        and (part.Position-actor.Position).Magnitude<10 and safe(part.Position)
                        and Plan.pathClear(field,actor.Position,part.Position,kind=="SunflowerBeamsAnomaly" and nodes or nil,good,safe) then
                        Pickup.walk(part,{char=S.char,active=active,timeout=.8,dig=A.collect});break
                    end
                end
            end
            task.wait(.08)
        end
        return active() and "Anomaly time limit" or "Stopped or quest objective changed"
    end)
    local afterGoal=stillNeeded(pick.goal)
    local after=afterGoal and afterGoal.source and afterGoal.source.have
    Core.lastAnomaly={field=pick.field,before=before,after=after,progressed=before~=nil and after~=nil and after>before,reason=ok and why or tostring(why)}
    Core.anomalyStatus=Core.lastAnomaly.reason
    releaseSpeed();releaseMove()
    if Core.anomalyActive==operation then Core.anomalyActive,Core.anomalyQuest=nil,nil end
    if Core.pauseWhat=="Quest anomaly" then Core.paused,Core.pauseWhat=false,nil end
    if select(2,S.char())==actor and scope.current() then hum:Move(Vector3.zero,false) end
end
ctx.loop(function()
    runes=require(RS.Runes);localRunes=require(RS.LocalRunes);events=require(RS.Events)
    if not connected then
        connected=true
        scope.connect(RS.Events.RuneOwnEvent.OnClientEvent,function(action,list)
            if action=="List" and type(list)=="table" then
                table.clear(entries);for _,entry in ipairs(list) do entries[entry.ID]=entry end
            end
        end)
    end
    while scope.current() do
        local goals=Core.anomalyGoals or {}
        if #goals>0 and Cfg.flags["qtask_Anomalies"]~=false then
            if os.clock()-lastList>30 then lastList=os.clock();pcall(events.ClientCall,"RuneEvent","List") end
            local activeFields={};for field in pairs(Plan.folders) do activeFields[field]=folder(field)~=nil end
            local pick,blocked=Plan.choose(goals,activeFields,catalogue())
            if pick and eligible() and not Core.paused and not Move.travelGen then run(pick);task.wait(8)
            elseif not pick then Core.anomalyStatus=blocked
            elseif not Core.farmOn then Core.anomalyStatus="Ready; turn on Auto Farm to work on anomaly quests" end
        else Core.anomalyStatus="No remaining anomaly quest objective" end
        task.wait(2)
    end
    scope.close()
end)
end end
