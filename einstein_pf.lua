--[[ einstein_pf v2.2 — sidebar menu, team metadata, camera aspect and ballistic guide ]]

if getgenv().__einstein_pf_loaded then
    pcall(getgenv().__einstein_pf_unload)
end
getgenv().__einstein_pf_loaded = true
local runtime={active=true,hooks={},errors={}}

local Players  = game:GetService("Players")
local Teams    = game:GetService("Teams")
local RS       = game:GetService("RunService")
local UIS      = game:GetService("UserInputService")
local Workspace= game:GetService("Workspace")
local HTTP     = game:GetService("HttpService")
local CoreGui  = game:GetService("CoreGui")
local Camera   = Workspace.CurrentCamera
local LP       = Players.LocalPlayer

local E = {
    newcclosure=rawget(getfenv(),"newcclosure") or function(f) return f end,
    hookfunction=rawget(getfenv(),"hookfunction") or rawget(getfenv(),"replaceclosure"),
    getgc=rawget(getfenv(),"getgc"),
    getrenv=rawget(getfenv(),"getrenv"),
    checkcaller=rawget(getfenv(),"checkcaller") or function() return false end,
    protect_gui=rawget(getfenv(),"protect_gui") or (syn and syn.protect_gui) or function() end,
    clonefunction=rawget(getfenv(),"clonefunction") or function(f) return f end,
    mousemoverel=rawget(getfenv(),"mousemoverel") or function() end,
    writefile=rawget(getfenv(),"writefile"),
    readfile=rawget(getfenv(),"readfile"),
    isfile=rawget(getfenv(),"isfile"),
    isfolder=rawget(getfenv(),"isfolder"),
    makefolder=rawget(getfenv(),"makefolder"),
}

local cfg = {
    aim_enabled=false, aim_wallcheck=false, aim_auto_switch=false,
    aim_fov=100, aim_smoothing=0.25, aim_max_dist=500, aim_max_dist_on=false,
    prediction_enabled=false, prediction_trail=true, prediction_manual=false,
    prediction_speed=2000, prediction_gravity=196.2, prediction_time=3,
    silent_enabled=false, silent_fov_deg=12, silent_visible=true,
    silent_hit_rate=0.78, silent_max_range=450, silent_min_shot_ms=55, silent_max_hs=4,
    norecoil=false, nospread=false,
    esp_enabled=false, esp_box=true, esp_name=true, esp_distance=true,
    esp_tracer=false, esp_head_dot=false, esp_health=true,
    esp_visibility=true, esp_max_dist=500, esp_use_fov=false,
    team_check=true,
    chams_enabled=false, chams_vis_col=Color3.fromRGB(80,255,120),
    chams_occ_col=Color3.fromRGB(255,70,70), chams_trans=0.5, chams_top=true,
    arrow_enabled=false, arrow_radius=180, arrow_col=Color3.fromRGB(255,180,60),
    radar_enabled=false, radar_size=180, radar_range=250, radar_anchor="top-right",
    hud_enabled=false, look_enabled=false, facing_enabled=false, weapon_esp=false, spec_enabled=false,
    hitmarker=false, hit_sound=true, dmg_numbers=false,
    bullets_enabled=false, bullets_only_me=true, bullets_life=0.45,
    grenades_enabled=false, grenade_blast=15, grenade_warn=25, grenade_sound=true,
    vm_enabled=false, vm_x=0, vm_y=0, vm_z=0, vm_pitch=0, vm_yaw=0, vm_roll=0,
    vm_scale=1, vm_trans=0,
    aspect_enabled=false, aspect_ratio="4:3", aspect_fov=90, aspect_stretch=true, aspect_lock_fov=false,
    skin_enabled=false, skin_preset="chrome", skin_viewmodel=true, skin_worldmodel=true,
    movement_enabled=false, walkspeed=16, jumppower=50, jump_bypass=false,
    votekick_rejoin=false,
    fov_circle=false, fov_radius=100,
    ui_key=Enum.KeyCode.RightShift,
}

local conns, drawings_all, instances_all = {}, {}, {}
local function track(x)
    if typeof(x)=="RBXScriptConnection" then
        if runtime.active then table.insert(conns,x) else x:Disconnect() end
    end
    return x
end
local function trackDraw(d) table.insert(drawings_all,d); return d end
local function trackInst(i) table.insert(instances_all,i); return i end
local function runFeature(name,callback,...)
    local ok,message=pcall(callback,...)
    if not ok and runtime.errors[name]~=tostring(message) then
        runtime.errors[name]=tostring(message)
        warn("[einstein_pf] "..name..": "..tostring(message))
    end
end

local function randstr(n)
    local s,chars="","abcdefghijklmnopqrstuvwxyz"
    for _=1,n do s=s..chars:sub(math.random(1,#chars),math.random(1,#chars)) end
    return s
end
local function newDraw(class,props)
    local d=Drawing.new(class)
    for k,v in pairs(props or {}) do d[k]=v end
    return trackDraw(d)
end
local function sc_center() local vp=Camera.ViewportSize; return Vector2.new(vp.X/2,vp.Y/2) end
local function w2s(pos) local v,on=Camera:WorldToViewportPoint(pos); return Vector2.new(v.X,v.Y),on,v.Z end

-- Read available client interfaces without changing engine flags or actor state.
local PF={nextScan=0,owners=setmetatable({},{__mode="k"}),parts=setmetatable({},{__mode="k"})}
local function refreshPFModules()
    if tick()<PF.nextScan then return end
    PF.nextScan=tick()+5
    local names={weapon="WeaponControllerInterface",replication="ReplicationInterface",settings="PublicSettings",character="CharacterInterface"}
    if E.getrenv then
        local ok,environment=pcall(E.getrenv)
        local sharedRequire=ok and environment and environment.shared and environment.shared.require
        if type(sharedRequire)=="function" then
            for key,name in pairs(names) do
                if not PF[key] then
                    local loaded,value=pcall(sharedRequire,name)
                    if loaded and type(value)=="table" then PF[key]=value end
                end
            end
        end
    end
    if PF.weapon and PF.replication and PF.settings and PF.character then return end
    if not E.getgc then return end
    local ok,objects=pcall(E.getgc,true)
    if not ok or type(objects)~="table" then return end
    for _,object in pairs(objects) do
        if type(object)=="table" then
            if type(rawget(object,"getActiveWeaponController"))=="function" or type(rawget(object,"getController"))=="function" then PF.weapon=object end
            if type(rawget(object,"operateOnAllEntries"))=="function" then PF.replication=object end
            if typeof(rawget(object,"bulletAcceleration"))=="Vector3" then PF.settings=object end
            if type(rawget(object,"getCharacterObject"))=="function" then PF.character=object end
        end
    end
end
local function refreshPlayerMetadata()
    refreshPFModules()
    if not PF.replication then return end
    local owners,parts=setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"})
    local ok=pcall(PF.replication.operateOnAllEntries,function(player,entry)
        local third=entry._alive and entry._thirdPersonObject
        if third and third._characterModel then
            owners[third._characterModel]=player
            parts[third._characterModel]=third._characterModelHash
        end
    end)
    if ok then PF.owners,PF.parts=owners,parts else PF.replication=nil end
end

local HEAD_ID="rbxassetid://6179256256"
local TORSO_ID="rbxassetid://4049240078"
local function findMesh(model,meshId)
    if not model then return nil end
    for _,p in ipairs(model:GetChildren()) do
        if p:IsA("BasePart") then
            local m=p:FindFirstChildOfClass("SpecialMesh")
            if m and m.MeshId==meshId then return p end
        end
    end
end
local function getHead(m) return m and ((PF.parts[m] and PF.parts[m].Head) or m:FindFirstChild("Head") or findMesh(m,HEAD_ID)) end
local function getTorso(m) return m and ((PF.parts[m] and PF.parts[m].Torso) or m:FindFirstChild("Torso") or findMesh(m,TORSO_ID)) end

local function getPlayers()
    local list={}
    local pf=Workspace:FindFirstChild("Players")
    if not pf then return list end
    for _,team in ipairs(pf:GetChildren()) do
        for _,m in ipairs(team:GetChildren()) do
            if m:IsA("Model") then table.insert(list,m) end
        end
    end
    return list
end

-- Use team metadata rather than clothing colors; unknown models stay unmarked.
local function getModelTeam(model)
    if not model then return nil end
    local owner=PF.owners[model] or Players:GetPlayerFromCharacter(model)
    if owner then return owner.Team end
    local root=Workspace:FindFirstChild("Players")
    local folder=model.Parent
    if not root or not folder or folder.Parent~=root then return nil end
    local match
    for _,team in ipairs(Teams:GetTeams()) do
        if folder.Name==team.Name or folder.Name==team.TeamColor.Name then
            if match and match~=team then return nil end
            match=team
        end
    end
    return match
end
local function isAlly(model)
    local team=getModelTeam(model)
    return LP.Team~=nil and team~=nil and team==LP.Team
end
local function isEnemy(model)
    if not model or model==LP.Character then return false end
    if not cfg.team_check then return true end
    local team=getModelTeam(model)
    return LP.Team~=nil and team~=nil and team~=LP.Team
end

local function isDead(model)
    local dead=Workspace:FindFirstChild("Ignore")
    dead=dead and dead:FindFirstChild("DeadBody")
    return dead and model:IsDescendantOf(dead)
end
local function isVisible(part)
    if not part then return false end
    local origin=Camera.CFrame.Position
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances=LP.Character and {LP.Character,Camera} or {Camera}
    params.IgnoreWater=true
    local hit=Workspace:Raycast(origin,part.Position-origin,params)
    if not hit then return true end
    return hit.Instance:IsDescendantOf(part.Parent)
end
local function getWeaponModel(model)
    for _,c in ipairs(model:GetChildren()) do
        if c:IsA("Model") and c:FindFirstChildWhichIsA("BasePart") then return c end
    end
end
local function getLocalRootPos()
    if PF.character then
        local ok,character=pcall(PF.character.getCharacterObject)
        if ok and character and character._rootPart then return character._rootPart.Position,character._characterModel end
    end
    if LP.Character then
        local root=LP.Character:FindFirstChild("HumanoidRootPart") or LP.Character:FindFirstChild("Head")
        if root then return root.Position,LP.Character end
    end
    local pf=Workspace:FindFirstChild("Players")
    if pf then
        for _,team in ipairs(pf:GetChildren()) do
            for _,m in ipairs(team:GetChildren()) do
                if m:IsA("Model") and m.Name==LP.Name then
                    local root=m:FindFirstChild("HumanoidRootPart") or m:FindFirstChildWhichIsA("BasePart")
                    if root then return root.Position,m end
                end
            end
        end
    end
    return Camera.CFrame.Position,nil
end
local function fovFromCenter(pos)
    local s,on=w2s(pos); if not on then return math.huge end
    return (s-sc_center()).Magnitude
end
local function getClosestTarget(fov_px,respect_wall,respect_dist,max_dist)
    local best,bestD=nil,fov_px
    for _,p in ipairs(getPlayers()) do
        if isEnemy(p) and not isDead(p) then
            local head=getHead(p)
            if head then
                local d2c=(head.Position-Camera.CFrame.Position).Magnitude
                if not respect_dist or d2c<=(max_dist or math.huge) then
                    local d2center=fovFromCenter(head.Position)
                    if d2center<bestD then
                        if not respect_wall or isVisible(head) then
                            best,bestD=head,d2center
                        end
                    end
                end
            end
        end
    end
    return best
end

-- Constant-velocity target interception with constant projectile acceleration.
local function solveIntercept(origin,target,velocity,speed,acceleration,maxTime,alongAcceleration)
    if speed<=0 or speed~=speed or speed==math.huge or maxTime<=0 or maxTime~=maxTime or maxTime==math.huge then return nil end
    alongAcceleration=alongAcceleration or 0
    if alongAcceleration<0 then maxTime=math.min(maxTime,-speed/alongAcceleration) end
    local displacement=target-origin
    if displacement.Magnitude<0.001 then return nil end
    local function errorAt(time)
        local offset=displacement+velocity*time-acceleration*(0.5*time*time)
        local distance=speed*time+0.5*alongAcceleration*time*time
        return offset:Dot(offset)-distance*distance
    end
    local left=0
    for step=1,256 do
        local right=maxTime*step/256
        if errorAt(right)<=0 then
            for _=1,36 do
                local middle=(left+right)/2
                if errorAt(middle)>0 then left=middle else right=middle end
            end
            local time=(left+right)/2
            local offset=displacement+velocity*time-acceleration*(0.5*time*time)
            local direction=offset.Unit
            return origin+offset,direction*speed,time,acceleration+direction*alongAcceleration
        end
        left=right
    end
    return nil
end

local prediction_status="Off"
local cachedWeaponStats,nextWeaponRead=nil,0
local function readActiveWeapon(interface)
    local getter=interface.getActiveWeaponController or interface.getController
    if type(getter)~="function" then return nil end
    local controller=getter()
    if type(controller)~="table" or type(controller.getActiveWeapon)~="function" then return nil end
    local weapon=controller:getActiveWeapon()
    if type(weapon)=="table" and type(weapon.getWeaponStat)=="function" then return weapon end
end
local function getPredictionStats()
    if cfg.prediction_manual then
        return {speed=cfg.prediction_speed,acceleration=Vector3.new(0,-cfg.prediction_gravity,0),name="Manual",source="manual values"}
    end
    local now=tick()
    if now<nextWeaponRead then return cachedWeaponStats end
    nextWeaponRead=now+0.2
    refreshPFModules()
    cachedWeaponStats=nil
    if not PF.weapon then return nil end
    local ok,weapon=pcall(readActiveWeapon,PF.weapon)
    if not ok then PF.weapon=nil; return nil end
    if not weapon then return nil end
    local success,speed=pcall(function() return weapon:getWeaponStat("bulletspeed") end)
    if not success or type(speed)~="number" or speed<=0 or speed~=speed or speed>=math.huge then return nil end
    local projectileAcceleration=PF.settings and PF.settings.bulletAcceleration
    local acceleration=projectileAcceleration or Vector3.new(0,-Workspace.Gravity,0)
    local _,stat=pcall(function() return weapon:getWeaponStat("bulletaccel") end)
    if typeof(stat)=="Vector3" then acceleration=stat end
    local along=type(stat)=="number" and stat or (weapon._weaponData and weapon._weaponData.bulletaccel) or 0
    if type(along)~="number" or along~=along or math.abs(along)==math.huge then along=0 end
    local barrel=weapon._barrelPart
    if typeof(barrel)~="Instance" or not barrel:IsA("BasePart") then barrel=nil end
    cachedWeaponStats={speed=speed,acceleration=acceleration,along=along,barrel=barrel,name=tostring(weapon._weaponName or "Equipped weapon"),
        source=(projectileAcceleration or typeof(stat)=="Vector3") and "game acceleration" or "world gravity fallback"}
    return cachedWeaponStats
end
local velocitySamples=setmetatable({},{__mode="k"})
local function sampleVelocity(part)
    local now,position=tick(),part.Position
    local previous=velocitySamples[part]
    local velocity=part.AssemblyLinearVelocity
    if previous then
        local elapsed=now-previous.time
        local delta=position-previous.position
        if elapsed>0.001 and elapsed<0.3 and delta.Magnitude<math.max(8,elapsed*300) then
            velocity=previous.velocity:Lerp(delta/elapsed,1-math.exp(-elapsed*18))
        else velocity=Vector3.zero end
    end
    velocitySamples[part]={time=now,position=position,velocity=velocity}
    return velocity
end
local prediction_drawings
local function hidePrediction()
    if not prediction_drawings then return end
    prediction_drawings.marker.Visible=false
    prediction_drawings.lead.Visible=false
    prediction_drawings.label.Visible=false
    for _,line in ipairs(prediction_drawings.path) do line.Visible=false end
end
local function updatePrediction()
    hidePrediction()
    if not cfg.prediction_enabled then prediction_status="Off"; return end
    local stats=getPredictionStats()
    if not stats then prediction_status="Weapon data unavailable; use manual values"; return end
    prediction_status=string.format("%s · %.0f studs/s · %s",stats.name,stats.speed,stats.source)
    local target=getClosestTarget(cfg.aim_fov,true,cfg.aim_max_dist_on,cfg.aim_max_dist)
    if not target then return end
    local origin=stats.barrel and stats.barrel.Parent and stats.barrel.Position or Camera.CFrame.Position
    local aimPoint,launch,flightTime,acceleration=solveIntercept(origin,target.Position,sampleVelocity(target),stats.speed,stats.acceleration,cfg.prediction_time,stats.along)
    if not aimPoint then prediction_status="No intercept within the selected flight time"; return end
    if not prediction_drawings then
        local color=Color3.fromRGB(191,160,174)
        prediction_drawings={
            marker=newDraw("Circle",{Radius=6,Thickness=2,Filled=false,NumSides=24,Visible=false,Color=color}),
            lead=newDraw("Line",{Thickness=1,Visible=false,Color=color}),
            label=newDraw("Text",{Size=12,Center=true,Outline=true,Visible=false,Color=color,Font=Drawing.Fonts.Plex}),path={}}
    end
    local drawings=prediction_drawings
    local screen,on=w2s(aimPoint)
    local headScreen,headOn=w2s(target.Position)
    if on then
        drawings.marker.Position,drawings.marker.Visible=screen,true
        drawings.label.Position,drawings.label.Text,drawings.label.Visible=screen+Vector2.new(0,10),string.format("%.2fs",flightTime),true
        if headOn then drawings.lead.From,drawings.lead.To,drawings.lead.Visible=headScreen,screen,true end
    end
    if not cfg.prediction_trail then return end
    local parameters=RaycastParams.new()
    parameters.FilterType=Enum.RaycastFilterType.Exclude
    parameters.FilterDescendantsInstances=LP.Character and {Camera,LP.Character} or {Camera}
    parameters.IgnoreWater=true
    local previous=origin
    for segment=1,24 do
        local time=flightTime*segment/24
        local point=origin+launch*time+acceleration*(0.5*time*time)
        local hit=Workspace:Raycast(previous,point-previous,parameters)
        if hit then point=hit.Position end
        local a,aOn=w2s(previous)
        local b,bOn=w2s(point)
        local line=drawings.path[segment]
        if not line then
            line=newDraw("Line",{Thickness=1,Visible=false,Color=Color3.fromRGB(191,160,174)})
            drawings.path[segment]=line
        end
        line.From,line.To,line.Visible=a,b,aOn and bOn
        previous=point
        if hit then break end
    end
end

local AD={session_variance=0.70+math.random()*0.22}
math.randomseed(tick()*1e6+math.random(1,999999))
AD.session_variance=0.70+math.random()*0.22

local function launderHook(target,replacement)
    if not E.hookfunction then return target end
    local clean
    local wrapped=E.newcclosure(function(...)
        if not runtime.active then return clean(...) end
        return replacement(clean,...)
    end)
    clean=E.hookfunction(target,wrapped)
    table.insert(runtime.hooks,{target=target,original=clean})
    return clean
end

local realPrint=print

local shot_state={last_ms=0,consec_hs=0,engaged_at=0,last_tgt=nil,dropout_until=0}

local function should_redirect(targetHead,torsoFallback,origin,rayDir)
    local now=tick()*1000
    if (now-shot_state.last_ms)<cfg.silent_min_shot_ms then return nil end
    local dist=(targetHead.Position-origin).Magnitude
    if dist>cfg.silent_max_range then return nil end
    if cfg.silent_visible and not isVisible(targetHead) then return nil end
    local tgtDir=(targetHead.Position-origin).Unit
    local angle=math.deg(math.acos(math.clamp(rayDir.Unit:Dot(tgtDir),-1,1)))
    if angle>cfg.silent_fov_deg then return nil end
    local effective=cfg.silent_hit_rate*AD.session_variance
    if math.random()>effective then shot_state.last_ms=now; return nil end
    local aimPart=targetHead
    if shot_state.consec_hs>=cfg.silent_max_hs and torsoFallback then
        aimPart=torsoFallback; shot_state.consec_hs=0
    else
        shot_state.consec_hs=shot_state.consec_hs+1
    end
    shot_state.last_ms=now
    return aimPart
end

local function humanized_move(target2D,mouse2D,baseSens,targetId)
    local now=tick()*1000
    if shot_state.last_tgt~=targetId then
        shot_state.engaged_at=now+math.random(90,180)
        shot_state.last_tgt=targetId
    end
    if now<shot_state.engaged_at then return 0,0 end
    if now<shot_state.dropout_until then return 0,0 end
    if math.random()<0.03 then shot_state.dropout_until=now+120; return 0,0 end
    local jitter=1+((math.random()*2-1)*0.15)
    local sens=baseSens*jitter
    local delta=target2D-mouse2D
    if delta.Magnitude<1.2 then return 0,0 end
    local micro=Vector2.new((math.random()*2-1)*0.6,(math.random()*2-1)*0.6)
    local mv=delta*sens+micro
    return mv.X,mv.Y
end

if E.hookfunction then
    launderHook(Workspace.Raycast,function(orig,self,origin,dir,params,...)
        if cfg.silent_enabled and not E.checkcaller() then
            local tgt=getClosestTarget(math.huge,false,false)
            if tgt then
                local torso=getTorso(tgt.Parent)
                local redirect=should_redirect(tgt,torso,origin,dir)
                if redirect then
                    local fp=RaycastParams.new()
                    fp.FilterType=Enum.RaycastFilterType.Include
                    fp.FilterDescendantsInstances={redirect.Parent}
                    return orig(self,origin,(redirect.Position-origin).Unit*5000,fp)
                end
            end
        end
        return orig(self,origin,dir,params,...)
    end)
end

local function zeroGunTables()
    if not E.getgc then return end
    for _,v in pairs(E.getgc(true)) do
        if type(v)=="table" then
            pcall(function()
                if cfg.norecoil then
                    if rawget(v,"camkick") and typeof(v.camkick)=="Vector3" then v.camkick=Vector3.new() end
                    if rawget(v,"aimcamkick") and typeof(v.aimcamkick)=="Vector3" then v.aimcamkick=Vector3.new() end
                    if rawget(v,"transkick") and typeof(v.transkick)=="Vector3" then v.transkick=Vector3.new() end
                    if rawget(v,"aimtranskick") and typeof(v.aimtranskick)=="Vector3" then v.aimtranskick=Vector3.new() end
                end
                if cfg.nospread then
                    if rawget(v,"hipfirespread")~=nil then v.hipfirespread=0 end
                    if rawget(v,"hipfirespreadrecover")~=nil then v.hipfirespreadrecover=0 end
                    if rawget(v,"hipfirestability")~=nil then v.hipfirestability=0 end
                end
            end)
        end
    end
end
task.spawn(function()
    while runtime.active do
        task.wait(1.5+math.random()*2.5)
        if not runtime.active then break end
        if cfg.norecoil or cfg.nospread then pcall(zeroGunTables) end
    end
end)

local aim_rmb_held=false
local aim_target=nil
track(UIS.InputBegan:Connect(function(input,gp)
    if gp then return end
    if input.UserInputType==Enum.UserInputType.MouseButton2 and cfg.aim_enabled then
        aim_rmb_held=true
        aim_target=getClosestTarget(cfg.aim_fov,cfg.aim_wallcheck,cfg.aim_max_dist_on,cfg.aim_max_dist)
    end
end))
track(UIS.InputEnded:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton2 then
        aim_rmb_held=false; aim_target=nil
        shot_state.last_tgt=nil
    end
end))

local function aim_tick()
    if not cfg.aim_enabled or not aim_rmb_held then return end
    if not aim_target or not aim_target.Parent or isDead(aim_target.Parent) then
        if cfg.aim_auto_switch then
            aim_target=getClosestTarget(cfg.aim_fov,cfg.aim_wallcheck,cfg.aim_max_dist_on,cfg.aim_max_dist)
            if not aim_target then aim_rmb_held=false; return end
        else
            aim_rmb_held=false; return
        end
    end
    if cfg.aim_wallcheck and not isVisible(aim_target) then return end
    local pt,on=w2s(aim_target.Position)
    if not on then return end
    local dx,dy=humanized_move(Vector2.new(pt.X,pt.Y),UIS:GetMouseLocation(),cfg.aim_smoothing,aim_target)
    if dx~=0 or dy~=0 then E.mousemoverel(dx,dy) end
end

local esp_cache={}
local function makeESP(p)
    if esp_cache[p] then return esp_cache[p] end
    local o={
        box_out=newDraw("Square",{Thickness=3,Filled=false,Visible=false,Color=Color3.new(0,0,0)}),
        box=newDraw("Square",{Thickness=1,Filled=false,Visible=false,Color=Color3.new(1,1,1)}),
        name=newDraw("Text",{Size=13,Center=true,Outline=true,Visible=false,Color=Color3.new(1,1,1),Font=Drawing.Fonts.Plex}),
        dist=newDraw("Text",{Size=12,Center=true,Outline=true,Visible=false,Color=Color3.new(1,1,1),Font=Drawing.Fonts.Plex}),
        hp=newDraw("Line",{Thickness=3,Visible=false}),
        hpbg=newDraw("Line",{Thickness=5,Visible=false,Color=Color3.new(0,0,0)}),
        tracer=newDraw("Line",{Thickness=1,Visible=false,Color=Color3.new(1,1,1)}),
        headDot=newDraw("Circle",{Radius=3,Thickness=1,Filled=true,NumSides=12,Visible=false,Color=Color3.new(1,1,1)}),
        weapon=newDraw("Text",{Size=11,Center=true,Outline=true,Visible=false,Color=Color3.fromRGB(220,220,230),Font=Drawing.Fonts.Plex}),
        lookTxt=newDraw("Text",{Size=13,Center=true,Outline=true,Visible=false,Color=Color3.fromRGB(255,60,60),Font=Drawing.Fonts.Plex}),
        faceLn=newDraw("Line",{Thickness=2,Visible=false,Color=Color3.fromRGB(255,220,90)}),
    }
    esp_cache[p]=o; return o
end
local function killESP(p)
    local o=esp_cache[p]; if not o then return end
    for _,d in pairs(o) do pcall(function() d.Visible=false d:Remove() end) end
    esp_cache[p]=nil
end

local function updateESP_one(p)
    local o=esp_cache[p]
    local function hide() if o then for _,d in pairs(o) do d.Visible=false end end end
    if not cfg.esp_enabled then hide(); return end
    if not isEnemy(p) or isDead(p) then hide(); return end
    local head,torso=getHead(p),getTorso(p)
    if not head or not torso then hide(); return end
    local dist=(torso.Position-Camera.CFrame.Position).Magnitude
    if dist>cfg.esp_max_dist then hide(); return end
    o=makeESP(p)
    local topS,topOn=w2s(head.Position+Vector3.new(0,0.6,0))
    local botS,botOn=w2s(torso.Position+Vector3.new(0,-2.8,0))
    if not topOn and not botOn then hide(); return end
    if cfg.esp_use_fov and (Vector2.new(topS.X,topS.Y)-sc_center()).Magnitude>cfg.fov_radius then
        hide(); return
    end
    local h=math.abs(topS.Y-botS.Y)
    local w=h*0.55
    local x=((topS.X+botS.X)*0.5)-w*0.5
    local y=math.min(topS.Y,botS.Y)
    local vis=isVisible(head)
    local col=cfg.esp_visibility and (vis and Color3.fromRGB(80,255,120) or Color3.fromRGB(255,70,70)) or Color3.new(1,1,1)
    if cfg.esp_box then
        o.box_out.Size,o.box_out.Position,o.box_out.Visible=Vector2.new(w,h),Vector2.new(x,y),true
        o.box.Size,o.box.Position,o.box.Color,o.box.Visible=Vector2.new(w,h),Vector2.new(x,y),col,true
    else o.box_out.Visible,o.box.Visible=false,false end
    if cfg.esp_name then
        local bb=head:FindFirstChildOfClass("BillboardGui")
        local tl=bb and bb:FindFirstChildOfClass("TextLabel")
        o.name.Text=tl and tl.Text or "?"
        o.name.Position,o.name.Visible=Vector2.new(x+w*0.5,y-14),true
    else o.name.Visible=false end
    if cfg.esp_distance then
        o.dist.Text=string.format("[%dm]",dist)
        o.dist.Position,o.dist.Visible=Vector2.new(x+w*0.5,y+h+1),true
    else o.dist.Visible=false end
    if cfg.esp_health then
        local hum=p:FindFirstChildOfClass("Humanoid")
        local hp_pct=hum and math.clamp(hum.Health/math.max(hum.MaxHealth,1),0,1) or 1
        o.hpbg.From,o.hpbg.To,o.hpbg.Visible=Vector2.new(x-5,y),Vector2.new(x-5,y+h),true
        o.hp.From=Vector2.new(x-5,y+h)
        o.hp.To=Vector2.new(x-5,y+h-h*hp_pct)
        o.hp.Color=Color3.fromHSV(0.33*hp_pct,1,1)
        o.hp.Visible=true
    else o.hp.Visible,o.hpbg.Visible=false,false end
    if cfg.esp_tracer then
        o.tracer.From=Vector2.new(Camera.ViewportSize.X/2,Camera.ViewportSize.Y)
        o.tracer.To,o.tracer.Color,o.tracer.Visible=botS,col,true
    else o.tracer.Visible=false end
    if cfg.esp_head_dot and topOn then
        o.headDot.Position,o.headDot.Radius,o.headDot.Color,o.headDot.Visible=topS,math.max(1.5,h/20),col,true
    else o.headDot.Visible=false end
    if cfg.weapon_esp then
        local wep=getWeaponModel(p)
        o.weapon.Text=wep and wep.Name or ""
        o.weapon.Position,o.weapon.Visible=Vector2.new(x+w*0.5,y+h+15),wep~=nil
    else o.weapon.Visible=false end
    if cfg.look_enabled then
        local lv=torso.CFrame.LookVector
        local toMe=(Camera.CFrame.Position-torso.Position).Unit
        if lv:Dot(toMe)>0.96 then
            o.lookTxt.Text,o.lookTxt.Position,o.lookTxt.Visible="[!]",Vector2.new(x+w*0.5,y-32),true
        else o.lookTxt.Visible=false end
    else o.lookTxt.Visible=false end
    if cfg.facing_enabled then
        local tip=torso.Position+torso.CFrame.LookVector*3
        local tipS,tipOn=w2s(tip)
        local cS=Vector2.new((topS.X+botS.X)*0.5,(topS.Y+botS.Y)*0.5)
        if tipOn then
            o.faceLn.From,o.faceLn.To,o.faceLn.Visible=cS,Vector2.new(tipS.X,tipS.Y),true
        else o.faceLn.Visible=false end
    else o.faceLn.Visible=false end
end

local chams_cache={}
local function makeChams(model)
    if chams_cache[model] then return chams_cache[model] end
    local h=Instance.new("Highlight")
    h.Name="_"..randstr(8)
    h.Parent=model
    h.Adornee=model
    trackInst(h); chams_cache[model]=h
    return h
end
local function killChams(m) if chams_cache[m] then chams_cache[m]:Destroy(); chams_cache[m]=nil end end
local function updateChams_one(p)
    if not cfg.chams_enabled or not isEnemy(p) or isDead(p) then killChams(p); return end
    local head=getHead(p); if not head then killChams(p); return end
    local h=makeChams(p)
    local vis=isVisible(head)
    h.FillColor=vis and cfg.chams_vis_col or cfg.chams_occ_col
    h.FillTransparency=cfg.chams_trans
    h.OutlineColor=Color3.new(0,0,0)
    h.OutlineTransparency=0
    h.DepthMode=cfg.chams_top and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
end

local arrow_cache={}
local function killArrow(p)
    local arrow=arrow_cache[p]
    if not arrow then return end
    pcall(function() arrow.tri.Visible=false; arrow.tri:Remove() end)
    local index=table.find(drawings_all,arrow.tri)
    if index then table.remove(drawings_all,index) end
    arrow_cache[p]=nil
end
local function updateArrow_one(p)
    if arrow_cache[p] then arrow_cache[p].tri.Visible=false end
    if not cfg.arrow_enabled or not isEnemy(p) or isDead(p) then return end
    local torso=getTorso(p); if not torso then return end
    local _,on,depth=w2s(torso.Position)
    if on and depth>0 then
        if arrow_cache[p] then arrow_cache[p].tri.Visible=false end; return
    end
    if not arrow_cache[p] then
        arrow_cache[p]={tri=newDraw("Triangle",{Thickness=1,Filled=true,Visible=false})}
    end
    local a=arrow_cache[p]
    local relCF=Camera.CFrame:PointToObjectSpace(torso.Position)
    local angle=math.atan2(relCF.X,-relCF.Z)
    if depth<0 then angle=angle+math.pi end
    local dir=Vector2.new(math.sin(angle),-math.cos(angle))
    local tip=sc_center()+dir*cfg.arrow_radius
    local perp=Vector2.new(-dir.Y,dir.X)*14*0.6
    local back=tip-dir*14
    a.tri.PointA,a.tri.PointB,a.tri.PointC=tip,back+perp,back-perp
    a.tri.Color,a.tri.Visible=cfg.arrow_col,true
end

local radar_gui,radar_frame,radar_dots=nil,nil,{}
local function buildRadar()
    if radar_gui and radar_gui.Parent then return end
    radar_gui=Instance.new("ScreenGui")
    radar_gui.Name="_"..randstr(10)
    radar_gui.ResetOnSpawn,radar_gui.IgnoreGuiInset,radar_gui.DisplayOrder=false,true,10
    pcall(function() E.protect_gui(radar_gui); radar_gui.Parent=CoreGui end)
    if not radar_gui.Parent then radar_gui.Parent=LP:WaitForChild("PlayerGui") end
    trackInst(radar_gui)
    radar_frame=Instance.new("Frame",radar_gui)
    radar_frame.BackgroundColor3,radar_frame.BackgroundTransparency,radar_frame.BorderSizePixel=
        Color3.fromRGB(10,10,15),0.4,0
    Instance.new("UIStroke",radar_frame).Color=Color3.fromRGB(80,80,95)
    local c=Instance.new("Frame",radar_frame)
    c.Name,c.Size,c.Position,c.BackgroundColor3,c.BorderSizePixel="center",UDim2.new(0,6,0,6),UDim2.new(0.5,-3,0.5,-3),Color3.fromRGB(100,255,100),0
    Instance.new("UICorner",c).CornerRadius=UDim.new(1,0)
end
local function updateRadar()
    if not cfg.radar_enabled then if radar_frame then radar_frame.Visible=false end; return end
    buildRadar(); radar_frame.Visible=true
    local sz=cfg.radar_size; radar_frame.Size=UDim2.new(0,sz,0,sz)
    if cfg.radar_anchor=="top-right" then radar_frame.Position=UDim2.new(1,-sz-12,0,12)
    elseif cfg.radar_anchor=="top-left" then radar_frame.Position=UDim2.new(0,12,0,12)
    elseif cfg.radar_anchor=="bottom-right" then radar_frame.Position=UDim2.new(1,-sz-12,1,-sz-12)
    else radar_frame.Position=UDim2.new(0,12,1,-sz-12) end
    local half,range=sz/2,cfg.radar_range
    local active={}
    for _,p in ipairs(getPlayers()) do
        if isEnemy(p) and not isDead(p) then
            local torso=getTorso(p)
            if torso then
                local rel=Camera.CFrame:PointToObjectSpace(torso.Position)
                if Vector2.new(rel.X,-rel.Z).Magnitude<=range then active[p]=rel end
            end
        end
    end
    for p,dot in pairs(radar_dots) do if not active[p] then dot:Destroy(); radar_dots[p]=nil end end
    for p,rel in pairs(active) do
        local dot=radar_dots[p]
        if not dot then
            dot=Instance.new("Frame",radar_frame)
            dot.Size,dot.BorderSizePixel=UDim2.new(0,5,0,5),0
            Instance.new("UICorner",dot).CornerRadius=UDim.new(1,0)
            radar_dots[p]=dot
        end
        local x=(rel.X/range)*half; local y=(-rel.Z/range)*half
        dot.Position=UDim2.new(0.5,x-2,0.5,-y-2)
        if math.abs(rel.Y)<3 then dot.BackgroundColor3=Color3.fromRGB(255,80,80)
        elseif rel.Y>0 then dot.BackgroundColor3=Color3.fromRGB(255,200,80)
        else dot.BackgroundColor3=Color3.fromRGB(80,160,255) end
    end
end

local hud_text,spec_text,fov_circle
local fps_samples,last_ft={},tick()
local function updateHUD()
    if not cfg.hud_enabled then if hud_text then hud_text.Visible=false end; return end
    if not hud_text then
        hud_text=newDraw("Text",{Size=13,Outline=true,Visible=true,Color=Color3.fromRGB(230,230,240),Font=Drawing.Fonts.Plex,Position=Vector2.new(12,12)})
    end
    local now=tick(); local dt=now-last_ft; last_ft=now
    if dt>0 then table.insert(fps_samples,1/dt); if #fps_samples>60 then table.remove(fps_samples,1) end end
    local sum=0; for _,v in ipairs(fps_samples) do sum=sum+v end
    local fps=math.floor(sum/math.max(1,#fps_samples))
    local ping=math.floor((LP:GetNetworkPing() or 0)*1000)
    local en,al=0,0
    for _,p in ipairs(getPlayers()) do
        if not isDead(p) then
            if isAlly(p) then al=al+1 elseif isEnemy(p) then en=en+1 end
        end
    end
    hud_text.Text=string.format("fps: %d  ping: %dms\nenemies: %d  friends: %d",fps,ping,en,al)
    hud_text.Visible=true
end
local function updateSpecs()
    if not cfg.spec_enabled then if spec_text then spec_text.Visible=false end; return end
    if not spec_text then
        spec_text=newDraw("Text",{Size=12,Outline=true,Visible=false,Color=Color3.fromRGB(255,160,80),Font=Drawing.Fonts.Plex})
    end
    local names={}
    for _,plr in ipairs(Players:GetPlayers()) do
        if plr~=LP and plr.Character and plr.Character.Parent and plr.Character.Parent.Name=="DeadBody" then
            table.insert(names,plr.Name)
        end
    end
    if #names>0 then
        spec_text.Text="Spectators ("..#names.."):\n"..table.concat(names,"\n")
        spec_text.Position=Vector2.new(12,Camera.ViewportSize.Y-40-(#names*15))
        spec_text.Visible=true
    else spec_text.Visible=false end
end
local function updateFOVCircle()
    if not fov_circle then
        fov_circle=newDraw("Circle",{Thickness=1,Filled=false,NumSides=60,Color=Color3.new(1,1,1),Transparency=1,Visible=false})
    end
    fov_circle.Position=sc_center(); fov_circle.Radius=cfg.fov_radius; fov_circle.Visible=cfg.fov_circle
end

local hit_lines,hit_until,hit_hs={},0,false
local dmg_items={}
local function buildHitmarker()
    if #hit_lines>0 then return end
    for i=1,4 do hit_lines[i]=newDraw("Line",{Thickness=2,Visible=false}) end
end
local function fireHitmarker(isHS,worldPos,amount)
    buildHitmarker()
    hit_until=tick()+0.15; hit_hs=isHS
    if cfg.hit_sound then
        local s=Instance.new("Sound")
        s.SoundId,s.Volume,s.Parent="rbxassetid://3744371091",0.7,Camera
        s:Play(); task.delay(1,function() s:Destroy() end)
    end
    if cfg.dmg_numbers and worldPos and amount then
        local t=newDraw("Text",{Size=18,Center=true,Outline=true,Visible=true,
            Color=isHS and Color3.fromRGB(255,80,80) or Color3.fromRGB(255,240,100),Font=Drawing.Fonts.Plex})
        t.Text="-"..math.floor(amount+0.5)
        table.insert(dmg_items,{t=t,pos=worldPos,born=tick(),hs=isHS})
    end
end
local function updateHitmarker()
    buildHitmarker()
    local col=hit_hs and Color3.fromRGB(255,60,60) or Color3.fromRGB(255,255,255)
    if tick()<hit_until then
        local ctr=sc_center(); local g,s=3,10
        hit_lines[1].From,hit_lines[1].To=ctr+Vector2.new(-g-s,-g-s),ctr+Vector2.new(-g,-g)
        hit_lines[2].From,hit_lines[2].To=ctr+Vector2.new(g+s,-g-s),ctr+Vector2.new(g,-g)
        hit_lines[3].From,hit_lines[3].To=ctr+Vector2.new(-g-s,g+s),ctr+Vector2.new(-g,g)
        hit_lines[4].From,hit_lines[4].To=ctr+Vector2.new(g+s,g+s),ctr+Vector2.new(g,g)
        for i=1,4 do hit_lines[i].Color,hit_lines[i].Visible=col,true end
    else for i=1,4 do hit_lines[i].Visible=false end end
    local now=tick()
    for i=#dmg_items,1,-1 do
        local d=dmg_items[i]; local age=now-d.born
        if age>1.0 then d.t:Remove(); table.remove(dmg_items,i)
        else
            local prog=age/1.0
            local pt,on=w2s(d.pos+Vector3.new(0,2*prog,0))
            if on then d.t.Position,d.t.Transparency,d.t.Visible=pt,1-prog,true
            else d.t.Visible=false end
        end
    end
end

local hp_watched=setmetatable({},{__mode="k"})
local function watchHP()
    for _,p in ipairs(getPlayers()) do
        if isEnemy(p) and not isDead(p) and not hp_watched[p] then
            local hum=p:FindFirstChildOfClass("Humanoid")
            if hum then
                hp_watched[p]=true
                local lastHP=hum.Health
                track(hum.HealthChanged:Connect(function(newHP)
                    local delta=lastHP-newHP; lastHP=newHP
                    if delta>0.5 and cfg.hitmarker then
                        local torso=getTorso(p)
                        if torso then
                            local look=Camera.CFrame.LookVector
                            local toT=(torso.Position-Camera.CFrame.Position).Unit
                            if look:Dot(toT)>0.85 then
                                local head=getHead(p); local isHS=false
                                if head then
                                    local pars=RaycastParams.new()
                                    pars.FilterType=Enum.RaycastFilterType.Include
                                    pars.FilterDescendantsInstances={p}
                                    local hit=Workspace:Raycast(Camera.CFrame.Position,toT*500,pars)
                                    isHS=hit and hit.Instance==head
                                end
                                fireHitmarker(isHS,head and head.Position,delta)
                            end
                        end
                    end
                end))
            end
        end
    end
end

local tracers={}
local function isBullet(inst)
    if inst:IsA("Beam") then return true end
    if inst:IsA("BasePart") and not inst:FindFirstAncestorWhichIsA("Model") then
        local s=inst.Size; if s.X<0.15 and s.Y<0.15 and s.Z>4 then return true end
    end
    return false
end
local function getBulletVec(inst)
    if inst:IsA("Beam") then
        local a0,a1=inst.Attachment0,inst.Attachment1
        if not (a0 and a1) then return end
        return a0.WorldPosition,a1.WorldPosition-a0.WorldPosition
    elseif inst:IsA("BasePart") then
        local half=inst.Size.Z/2
        local tail=inst.CFrame.Position-inst.CFrame.LookVector*half
        local tip=inst.CFrame.Position+inst.CFrame.LookVector*half
        return tail,tip-tail
    end
end
track(Workspace.DescendantAdded:Connect(function(inst)
    if not cfg.bullets_enabled or not isBullet(inst) then return end
    task.defer(function()
        if not runtime.active then return end
        local origin,dir=getBulletVec(inst); if not origin then return end
        local me=getLocalRootPos()
        if (origin-me).Magnitude<15 then return end
        local aimed=true
        if cfg.bullets_only_me then
            local toMe=(me-origin).Unit
            local cos=toMe:Dot(dir.Unit)
            aimed=math.deg(math.acos(math.clamp(cos,-1,1)))<=25
            if not aimed then return end
        end
        local line=newDraw("Line",{Thickness=1,Visible=true,
            Color=aimed and Color3.fromRGB(255,60,60) or Color3.fromRGB(200,200,100)})
        table.insert(tracers,{line=line,origin=origin,endp=origin+dir,born=tick()})
    end)
end))
local function updateTracers()
    local now=tick()
    for i=#tracers,1,-1 do
        local t=tracers[i]; local age=now-t.born
        if age>cfg.bullets_life then t.line:Remove(); table.remove(tracers,i)
        else
            local fade=1-(age/cfg.bullets_life)
            local sO,onO=w2s(t.origin); local sE,onE=w2s(t.endp)
            if onO or onE then t.line.From,t.line.To,t.line.Transparency,t.line.Visible=sO,sE,fade,true
            else t.line.Visible=false end
        end
    end
end

local GRENADE_HINTS={"grenade","frag","flash","smoke","m67","m84","molotov"}
local function looksLikeGrenade(inst)
    if not inst:IsA("BasePart") then return false end
    if inst.Size.Magnitude>4 then return false end
    if inst:FindFirstAncestorWhichIsA("Humanoid") then return false end
    local n=inst.Name:lower()
    for _,h in ipairs(GRENADE_HINTS) do if n:find(h) then return true,h end end
    return false
end
local tracked_g={}
local function makeGD()
    return {
        marker=newDraw("Circle",{Radius=12,Thickness=2,Filled=false,NumSides=20,Visible=true}),
        label=newDraw("Text",{Size=14,Center=true,Outline=true,Visible=true,Font=Drawing.Fonts.Plex}),
        eta=newDraw("Text",{Size=13,Center=true,Outline=true,Visible=true,Font=Drawing.Fonts.Plex}),
        dist=newDraw("Text",{Size=12,Center=true,Outline=true,Visible=true,Font=Drawing.Fonts.Plex}),
        traj={},
    }
end
local function killGD(d) d.marker:Remove() d.label:Remove() d.eta:Remove() d.dist:Remove()
    for _,l in ipairs(d.traj) do l:Remove() end end
local function predictTraj(part,steps,stepT)
    local pos,vel=part.Position,part.AssemblyLinearVelocity
    local grav=Vector3.new(0,-Workspace.Gravity,0)
    local pts={pos}
    for _=1,steps do vel=vel+grav*stepT; pos=pos+vel*stepT; table.insert(pts,pos) end
    return pts
end
local function updateGrenades()
    if not cfg.grenades_enabled then
        for p,t in pairs(tracked_g) do killGD(t.d); tracked_g[p]=nil end; return
    end
    for _,inst in ipairs(Workspace:GetDescendants()) do
        if not tracked_g[inst] then
            local ok,kind=looksLikeGrenade(inst)
            if ok then tracked_g[inst]={d=makeGD(),kind=kind or "Grenade",born=tick(),beeped=false} end
        end
    end
    local me=getLocalRootPos()
    for part,t in pairs(tracked_g) do
        if not part or not part.Parent then killGD(t.d); tracked_g[part]=nil
        else
            local dist=(part.Position-me).Magnitude
            local pt,on=w2s(part.Position)
            local age=tick()-t.born; local eta=math.max(0,3.0-age)
            local col,stat
            if dist<=cfg.grenade_blast then col,stat=Color3.fromRGB(255,60,60),"DANGER"
            elseif dist<=cfg.grenade_warn then col,stat=Color3.fromRGB(255,180,60),"WARN"
            else col,stat=Color3.fromRGB(80,255,120),"SAFE" end
            if not on or dist>500 then
                t.d.marker.Visible,t.d.label.Visible,t.d.eta.Visible,t.d.dist.Visible=false,false,false,false
                for _,l in ipairs(t.d.traj) do l.Visible=false end
            else
                t.d.marker.Position,t.d.marker.Color,t.d.marker.Radius=pt,col,math.clamp(200/math.max(dist,1),6,18)
                t.d.marker.Visible=true
                t.d.label.Position,t.d.label.Color,t.d.label.Text,t.d.label.Visible=
                    pt+Vector2.new(0,-t.d.marker.Radius-12),col,t.kind:upper().." ["..stat.."]",true
                t.d.eta.Position,t.d.eta.Color,t.d.eta.Text,t.d.eta.Visible=
                    pt+Vector2.new(0,t.d.marker.Radius+2),col,string.format("%.1fs",eta),true
                t.d.dist.Position,t.d.dist.Color,t.d.dist.Text,t.d.dist.Visible=
                    pt+Vector2.new(0,t.d.marker.Radius+16),col,math.floor(dist).."m",true
                if part.AssemblyLinearVelocity.Magnitude>0.5 then
                    local pts=predictTraj(part,20,0.08)
                    while #t.d.traj<#pts-1 do table.insert(t.d.traj,newDraw("Line",{Thickness=1,Visible=false})) end
                    for i=1,#pts-1 do
                        local a,aOn=w2s(pts[i]); local b,bOn=w2s(pts[i+1])
                        if aOn and bOn then
                            t.d.traj[i].From,t.d.traj[i].To,t.d.traj[i].Color=a,b,col
                            t.d.traj[i].Transparency,t.d.traj[i].Visible=1-(i/#pts)*0.7,true
                        else t.d.traj[i].Visible=false end
                    end
                end
                if cfg.grenade_sound and not t.beeped and dist<=cfg.grenade_warn then
                    local s=Instance.new("Sound")
                    s.SoundId,s.Volume,s.Parent="rbxassetid://4612375233",1,Camera
                    s:Play(); task.delay(2,function() s:Destroy() end)
                    t.beeped=true
                end
            end
            if age>4.5 then killGD(t.d); tracked_g[part]=nil end
        end
    end
end

local vm_originals=setmetatable({},{__mode="k"})
local function safeViewmodel(model)
    if model==LP.Character or model:FindFirstChildOfClass("Humanoid") then return false end
    for _,part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            if part.CanCollide then return false end
            for _,connected in ipairs(part:GetConnectedParts(true)) do
                if not connected:IsDescendantOf(model) then return false end
            end
        end
    end
    return true
end
local function findVM()
    if not Camera then return nil end
    for _,model in ipairs(Camera:GetChildren()) do
        if model:IsA("Model") and model:FindFirstChildWhichIsA("BasePart",true) and safeViewmodel(model) then return model end
    end
end
local function snapshotVM(vm)
    if vm_originals[vm] then return end
    local snapshot={size={},trans={}}
    for _,part in ipairs(vm:GetDescendants()) do
        if part:IsA("BasePart") then
            snapshot.size[part]=part.Size
            snapshot.trans[part]=part.LocalTransparencyModifier
        end
    end
    vm_originals[vm]=snapshot
end
local function restoreVM()
    for model,snapshot in pairs(vm_originals) do
        if model.Parent then
            if snapshot.appliedPivot and model:GetPivot()==snapshot.appliedPivot and safeViewmodel(model) then model:PivotTo(snapshot.basePivot) end
            for part,size in pairs(snapshot.size) do
                if part.Parent then part.Size=size; part.LocalTransparencyModifier=snapshot.trans[part] end
            end
        end
        snapshot.appliedPivot=nil
    end
end
local function vm_tick()
    restoreVM()
    if not cfg.vm_enabled then return end
    local vm=findVM(); if not vm then return end
    snapshotVM(vm)
    local snapshot=vm_originals[vm]
    local offset=CFrame.new(cfg.vm_x,cfg.vm_y,cfg.vm_z)
        *CFrame.Angles(math.rad(cfg.vm_pitch),math.rad(cfg.vm_yaw),math.rad(cfg.vm_roll))
    snapshot.basePivot=vm:GetPivot()
    vm:PivotTo(snapshot.basePivot*offset)
    snapshot.appliedPivot=vm:GetPivot()
    for part,size in pairs(snapshot.size) do
        if part.Parent then part.Size=size*cfg.vm_scale; part.LocalTransparencyModifier=cfg.vm_trans end
    end
end

-- Aspect changes affect only the camera. Never move a character or viewmodel here.
local RATIOS={["4:3"]=4/3,["5:4"]=5/4,["16:10"]=16/10,["21:9"]=21/9}
local aspect_gui,b_l,b_r,b_t,b_b
local aspect_state,aspect_status=nil,"Off"
local function hideAspectBars()
    for _,bar in ipairs({b_l,b_r,b_t,b_b}) do if bar then bar.Visible=false end end
end
local function restoreAspect()
    if aspect_state then
        local state=aspect_state
        pcall(function()
            state.camera.FieldOfViewMode=state.mode
            if state.fovChanged then state.camera.FieldOfView=state.fov end
            if state.stretch~=nil then state.camera.ViewStretch=state.stretch end
        end)
        aspect_state=nil
    end
    hideAspectBars()
    aspect_status="Off"
end
local function buildAspect()
    if aspect_gui and aspect_gui.Parent then return end
    aspect_gui=Instance.new("ScreenGui")
    aspect_gui.Name,aspect_gui.IgnoreGuiInset,aspect_gui.ResetOnSpawn,aspect_gui.DisplayOrder=
        "_"..randstr(8),true,false,1
    pcall(function() E.protect_gui(aspect_gui); aspect_gui.Parent=CoreGui end)
    if not aspect_gui.Parent then aspect_gui.Parent=LP:WaitForChild("PlayerGui") end
    trackInst(aspect_gui)
    local function bar()
        local frame=Instance.new("Frame",aspect_gui)
        frame.BackgroundColor3,frame.BorderSizePixel=Color3.new(0,0,0),0
        return frame
    end
    b_l,b_r,b_t,b_b=bar(),bar(),bar(),bar()
end
local function aspectPadding(width,height,target)
    if width<=0 or height<=0 then return 0,0 end
    if width/height>target then return (width-height*target)/2,0 end
    return 0,(height-width/target)/2
end
local function updateAspect()
    local camera=Workspace.CurrentCamera
    if not cfg.aspect_enabled or not camera then restoreAspect(); return end
    if aspect_state and aspect_state.camera~=camera then restoreAspect() end
    if not aspect_state then
        local supported,value=pcall(function() return camera.ViewStretch end)
        aspect_state={camera=camera,mode=camera.FieldOfViewMode,fov=camera.FieldOfView,
            stretch=supported and type(value)=="number" and value or nil}
    end
    local viewport=camera.ViewportSize
    if viewport.X<=0 or viewport.Y<=0 then return end
    local target=RATIOS[cfg.aspect_ratio] or RATIOS["4:3"]
    hideAspectBars()
    camera.FieldOfViewMode=Enum.FieldOfViewMode.Vertical
    if cfg.aspect_lock_fov and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        camera.FieldOfView=cfg.aspect_fov
        aspect_state.fovChanged=true
    elseif not cfg.aspect_lock_fov and aspect_state.fovChanged then
        camera.FieldOfView=aspect_state.fov
        aspect_state.fovChanged=false
    end
    if cfg.aspect_stretch and aspect_state.stretch~=nil then
        local applied=pcall(function() camera.ViewStretch=math.clamp((viewport.X/viewport.Y)/target,0.5,2) end)
        if applied then aspect_status="Stretch · "..cfg.aspect_ratio; return end
    end
    if aspect_state.stretch~=nil then camera.ViewStretch=aspect_state.stretch end
    buildAspect()
    local horizontal,vertical=aspectPadding(viewport.X,viewport.Y,target)
    b_l.Size,b_l.Position=UDim2.new(0,horizontal,1,0),UDim2.new()
    b_r.Size,b_r.Position=UDim2.new(0,horizontal,1,0),UDim2.new(1,-horizontal,0,0)
    b_t.Size,b_t.Position=UDim2.new(1,0,0,vertical),UDim2.new()
    b_b.Size,b_b.Position=UDim2.new(1,0,0,vertical),UDim2.new(0,0,1,-vertical)
    b_l.Visible,b_r.Visible=horizontal>0,horizontal>0
    b_t.Visible,b_b.Visible=vertical>0,vertical>0
    aspect_status=cfg.aspect_stretch and "Stretch unavailable · letterbox" or "Letterbox · "..cfg.aspect_ratio
end

local SKIN_PRESETS={
    chrome=function(p) p.Material=Enum.Material.Metal; p.Color=Color3.fromRGB(220,220,230); p.Reflectance=0.95 end,
    gold=function(p) p.Material=Enum.Material.Metal; p.Color=Color3.fromRGB(255,200,40); p.Reflectance=0.75 end,
    obsidian=function(p) p.Material=Enum.Material.Slate; p.Color=Color3.fromRGB(15,15,20); p.Reflectance=0.3 end,
    neon_pink=function(p) p.Material=Enum.Material.Neon; p.Color=Color3.fromRGB(255,50,180); p.Reflectance=0 end,
    neon_cyan=function(p) p.Material=Enum.Material.Neon; p.Color=Color3.fromRGB(50,220,255); p.Reflectance=0 end,
    acid=function(p) p.Material=Enum.Material.Neon; p.Color=Color3.fromRGB(150,255,0); p.Reflectance=0 end,
    carbon=function(p) p.Material=Enum.Material.DiamondPlate; p.Color=Color3.fromRGB(25,25,28); p.Reflectance=0.1 end,
    diamond=function(p) p.Material=Enum.Material.ForceField; p.Color=Color3.fromRGB(220,240,255); p.Reflectance=1 end,
    ghost=function(p) p.Transparency=0.5; p.Material=Enum.Material.Glass; p.Reflectance=0.1 end,
    rainbow=function(p) p.Material=Enum.Material.Neon
        p.Color=Color3.fromHSV((tick()*0.5+p.Position.X*0.01)%1,1,1); p.Reflectance=0 end,
}
local SKIN_SKIP={"sight","scope","lens","glass","screen","laser","led"}
local function shouldSkipSkin(p)
    local n=p.Name:lower()
    for _,b in ipairs(SKIN_SKIP) do if n:find(b) then return true end end
    return false
end
local skin_originals=setmetatable({},{__mode="k"})
local function rememberSkin(p)
    if skin_originals[p] then return end
    skin_originals[p]={Material=p.Material,Color=p.Color,Reflectance=p.Reflectance,Transparency=p.Transparency}
end
local function skin_tick()
    if not cfg.skin_enabled then return end
    local fn=SKIN_PRESETS[cfg.skin_preset]; if not fn then return end
    local models={}
    if cfg.skin_viewmodel then local v=findVM(); if v then table.insert(models,v) end end
    if cfg.skin_worldmodel then
        local _,selfModel=getLocalRootPos()
        if selfModel then local w=getWeaponModel(selfModel); if w then table.insert(models,w) end end
    end
    for _,m in ipairs(models) do
        for _,p in ipairs(m:GetDescendants()) do
            if (p:IsA("BasePart") or p:IsA("MeshPart")) and not shouldSkipSkin(p) then
                rememberSkin(p); fn(p)
            end
        end
    end
end

local function getLocalChr() return LP.Character end
local movement_originals=setmetatable({},{__mode="k"})
local function restoreMovement()
    for humanoid,original in pairs(movement_originals) do
        if humanoid.Parent then
            humanoid.WalkSpeed=original.speed
            humanoid.JumpPower=original.jump
        end
        movement_originals[humanoid]=nil
    end
end
local function startPlayerMods()
    track(RS.Heartbeat:Connect(function()
        if not cfg.movement_enabled then restoreMovement(); return end
        local chr=getLocalChr(); if not chr then return end
        local hum=chr:FindFirstChildOfClass("Humanoid"); if not hum then return end
        if not movement_originals[hum] then movement_originals[hum]={speed=hum.WalkSpeed,jump=hum.JumpPower} end
        hum.JumpPower=cfg.jumppower
        hum.WalkSpeed=cfg.walkspeed
    end))
    track(LP.CharacterRemoving:Connect(function() restoreMovement(); restoreVM() end))
    local lastJump=0
    track(UIS.InputBegan:Connect(function(input,gp)
        if gp or not cfg.movement_enabled or not cfg.jump_bypass then return end
        if input.KeyCode==Enum.KeyCode.Space then
            local now=tick()
            if (now-lastJump)<0.8681 then
                local chr=getLocalChr()
                local hum=chr and chr:FindFirstChildOfClass("Humanoid")
                if hum then hum.Jump=true end
            end
            lastJump=now
        end
    end))
end

task.spawn(function()
    local pg=LP:WaitForChild("PlayerGui")
    local chat=pg:WaitForChild("ChatScreenGui",30); if not chat then return end
    local dvk=chat:FindFirstChild("Main") and chat.Main:WaitForChild("DisplayVoteKick",30)
    if not dvk or not runtime.active then return end
    track(dvk:GetPropertyChangedSignal("Visible"):Connect(function()
        if not cfg.votekick_rejoin or not dvk.Visible then return end
        local text=dvk:FindFirstChild("TextTitle") and dvk.TextTitle.Text or ""
        local words={}; for w in text:gmatch("%S+") do table.insert(words,w) end
        if words[2]==LP.Name then
            LP:Kick("Vote-kicked, rejoining...")
            game:GetService("TeleportService"):Teleport(game.PlaceId)
        end
    end))
end)

track(RS.RenderStepped:Connect(function()
    runFeature("Aim",aim_tick); runFeature("Viewmodel",vm_tick)
end))
local renderStepName="einstein_camera_"..randstr(8)
RS:BindToRenderStep(renderStepName,Enum.RenderPriority.Last.Value,function()
    Camera=Workspace.CurrentCamera
    if not Camera then return end
    runFeature("Aspect",updateAspect)
    runFeature("Prediction",updatePrediction)
end)
track(RS.Heartbeat:Connect(function()
    runFeature("Player metadata",refreshPlayerMetadata)
    runFeature("Health",watchHP)
    local seen={}
    for _,p in ipairs(getPlayers()) do
        seen[p]=true
        runFeature("ESP",updateESP_one,p); runFeature("Highlights",updateChams_one,p); runFeature("Arrows",updateArrow_one,p)
    end
    for p in pairs(esp_cache) do if not seen[p] then killESP(p) end end
    for m in pairs(chams_cache) do if not seen[m] then killChams(m) end end
    for p in pairs(arrow_cache) do if not seen[p] then killArrow(p) end end
    runFeature("Radar",updateRadar); runFeature("HUD",updateHUD); runFeature("Spectators",updateSpecs); runFeature("FOV circle",updateFOVCircle)
    runFeature("Hitmarker",updateHitmarker); runFeature("Tracers",updateTracers); runFeature("Grenades",updateGrenades)
    runFeature("Skins",skin_tick)
end))
startPlayerMods()

-- Sidebar menu, inspired by the supplied dark charcoal and muted pink reference.
local GS={
    bg_outer=Color3.fromRGB(17,17,20), bg_inner=Color3.fromRGB(21,21,25),
    bg_group=Color3.fromRGB(29,29,34), border=Color3.fromRGB(43,43,50),
    border_lt=Color3.fromRGB(57,57,65), text_br=Color3.fromRGB(239,235,239),
    text=Color3.fromRGB(180,176,185), text_dim=Color3.fromRGB(125,121,133),
    accent=Color3.fromRGB(191,160,174), off=Color3.fromRGB(46,45,53),
    tab_on=Color3.fromRGB(191,160,174), tab_off=Color3.fromRGB(21,21,25),
}

local gui=Instance.new("ScreenGui")
gui.Name,gui.ResetOnSpawn,gui.IgnoreGuiInset="_"..randstr(12),false,true
gui.DisplayOrder=20
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
pcall(function() E.protect_gui(gui); gui.Parent=CoreGui end)
if not gui.Parent then gui.Parent=LP:WaitForChild("PlayerGui") end
trackInst(gui)

local function mk(class,props,parent)
    local object=Instance.new(class)
    for key,value in pairs(props) do object[key]=value end
    if parent then object.Parent=parent end
    return object
end
local function round(object,radius)
    mk("UICorner",{CornerRadius=UDim.new(0,radius or 8)},object)
end
local function outline(object,color)
    mk("UIStroke",{Color=color or GS.border,Thickness=1},object)
end

local menuWidth,menuHeight=820,590
local root=mk("Frame",{Name="EinsteinMenu",Size=UDim2.fromOffset(menuWidth,menuHeight),
    AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.5),
    BackgroundColor3=GS.bg_outer,BorderSizePixel=0,ClipsDescendants=true},gui)
round(root,14); outline(root)
local menuScale=mk("UIScale",{Scale=1},root)
local function fitMenu()
    Camera=Workspace.CurrentCamera
    if not Camera then return end
    local viewport=Camera.ViewportSize
    menuScale.Scale=math.clamp(math.min((viewport.X-24)/menuWidth,(viewport.Y-24)/menuHeight),0.1,1)
    root.Position=UDim2.fromScale(0.5,0.5)
end
local viewportConnection
local function bindMenuCamera()
    if viewportConnection then viewportConnection:Disconnect() end
    Camera=Workspace.CurrentCamera
    if Camera then viewportConnection=track(Camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitMenu)) end
    fitMenu()
end
track(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindMenuCamera))
bindMenuCamera()

local sidebar=mk("Frame",{Size=UDim2.new(0,164,1,0),BackgroundColor3=GS.bg_inner,BorderSizePixel=0},root)
mk("Frame",{Size=UDim2.new(0,1,1,0),Position=UDim2.new(1,-1,0,0),BackgroundColor3=GS.border,BorderSizePixel=0},sidebar)
mk("TextLabel",{Position=UDim2.fromOffset(20,21),Size=UDim2.fromOffset(124,24),BackgroundTransparency=1,
    Text="einstein",TextColor3=GS.text_br,TextSize=21,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left},sidebar)
mk("TextLabel",{Position=UDim2.fromOffset(20,49),Size=UDim2.fromOffset(124,16),BackgroundTransparency=1,
    Text="PHANTOM FORCES",TextColor3=GS.text_dim,TextSize=10,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},sidebar)
local navigation=mk("ScrollingFrame",{Name="Navigation",Position=UDim2.fromOffset(12,89),Size=UDim2.new(1,-24,1,-164),
    BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=2,ScrollBarImageColor3=GS.border_lt,
    CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y},sidebar)
mk("UIListLayout",{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder},navigation)
mk("Frame",{Position=UDim2.new(0,18,1,-66),Size=UDim2.new(1,-36,0,1),BackgroundColor3=GS.border,BorderSizePixel=0},sidebar)
local statusLabel=mk("TextLabel",{Position=UDim2.new(0,20,1,-55),Size=UDim2.new(1,-38,0,19),BackgroundTransparency=1,
    Text="Ready",TextColor3=GS.accent,TextSize=11,Font=Enum.Font.Gotham,TextTruncate=Enum.TextTruncate.AtEnd,
    TextXAlignment=Enum.TextXAlignment.Left},sidebar)
local keyHint=mk("TextLabel",{Position=UDim2.new(0,20,1,-32),Size=UDim2.new(1,-38,0,16),BackgroundTransparency=1,
    Text="RightShift to toggle",TextColor3=GS.text_dim,TextSize=10,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},sidebar)

local header=mk("Frame",{Name="Header",Position=UDim2.fromOffset(164,0),Size=UDim2.new(1,-164,0,76),BackgroundTransparency=1,Active=true},root)
local pageTitle=mk("TextLabel",{Position=UDim2.fromOffset(22,16),Size=UDim2.fromOffset(250,24),BackgroundTransparency=1,
    Text="Aim",TextColor3=GS.text_br,TextSize=20,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left},header)
mk("TextLabel",{Position=UDim2.fromOffset(22,45),Size=UDim2.fromOffset(260,15),BackgroundTransparency=1,
    Text="Customize your settings",TextColor3=GS.text_dim,TextSize=11,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},header)
local search=mk("TextBox",{Name="Search",Position=UDim2.new(1,-238,0,23),Size=UDim2.fromOffset(188,30),
    BackgroundColor3=GS.bg_group,BorderSizePixel=0,Text="",PlaceholderText="Search this page...",ClearTextOnFocus=false,
    TextColor3=GS.text_br,PlaceholderColor3=GS.text_dim,TextSize=11,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},header)
round(search,7); outline(search)
mk("UIPadding",{PaddingLeft=UDim.new(0,11),PaddingRight=UDim.new(0,9)},search)
local menuInput={stepName="einstein_menu_"..randstr(8)}
function menuInput.updateCursor()
    if not menuInput.savedMouse then
        menuInput.savedMouse={behavior=UIS.MouseBehavior,icon=UIS.MouseIconEnabled}
    end
    UIS.MouseBehavior=Enum.MouseBehavior.Default
    UIS.MouseIconEnabled=true
end
function menuInput.restoreCursor()
    local saved=menuInput.savedMouse
    if not saved then return end
    UIS.MouseBehavior=saved.behavior
    UIS.MouseIconEnabled=saved.icon
    menuInput.savedMouse=nil
end
local function setMenuVisible(visible)
    root.Visible,gui.Enabled=visible,visible
    if visible then
        menuInput.updateCursor()
    else
        menuInput.restoreCursor()
        local focused=UIS:GetFocusedTextBox()
        if focused and focused:IsDescendantOf(root) then focused:ReleaseFocus() end
    end
end
local close=mk("TextButton",{Name="Close",Position=UDim2.new(1,-48,0,18),Size=UDim2.fromOffset(40,40),
    BackgroundTransparency=1,Text="×",TextColor3=GS.text_br,TextSize=26,Font=Enum.Font.Gotham,
    AutoButtonColor=false,Active=true,Selectable=true,Modal=true,ZIndex=10},header)
track(close.Activated:Connect(function() setMenuVisible(false) end))
RS:BindToRenderStep(menuInput.stepName,Enum.RenderPriority.Last.Value+1,function()
    if not runtime.active then return end
    if root.Visible and gui.Enabled then
        runFeature("Menu cursor",menuInput.updateCursor)
    else
        runFeature("Menu cursor",menuInput.restoreCursor)
    end
end)
setMenuVisible(true)
local content=mk("Frame",{Name="Pages",Position=UDim2.fromOffset(184,76),Size=UDim2.new(1,-204,1,-96),BackgroundTransparency=1},root)

do
    local dragging,dragInput,start,startPosition
    track(header.InputBegan:Connect(function(input)
        local kind=input.UserInputType
        if kind==Enum.UserInputType.MouseButton1 or kind==Enum.UserInputType.Touch then
            for _,control in ipairs({search,close}) do
                local position,size=control.AbsolutePosition,control.AbsoluteSize
                if input.Position.X>=position.X and input.Position.X<=position.X+size.X
                    and input.Position.Y>=position.Y and input.Position.Y<=position.Y+size.Y then return end
            end
            dragging,dragInput,start,startPosition=true,input,input.Position,root.Position
        end
    end))
    track(UIS.InputEnded:Connect(function(input)
        if input==dragInput then dragging=false; dragInput=nil end
    end))
    track(UIS.InputChanged:Connect(function(input)
        if not dragging or not root.Visible then return end
        if input.UserInputType~=Enum.UserInputType.MouseMovement and input~=dragInput then return end
        local delta=input.Position-start
        local viewport=Camera.ViewportSize
        local halfWidth=menuWidth*menuScale.Scale/2
        local halfHeight=menuHeight*menuScale.Scale/2
        local centerX=startPosition.X.Scale*viewport.X+startPosition.X.Offset+delta.X
        local centerY=startPosition.Y.Scale*viewport.Y+startPosition.Y.Offset+delta.Y
        root.Position=UDim2.fromOffset(math.clamp(centerX,halfWidth,viewport.X-halfWidth),
            math.clamp(centerY,halfHeight,viewport.Y-halfHeight))
    end))
end

local pages,currentPage={},nil
local controlRefreshers,searchGroups={},{}
local function refreshControls()
    for _,refresh in ipairs(controlRefreshers) do refresh() end
    keyHint.Text=cfg.ui_key.Name.." to toggle"
end
local function applySearch()
    local query=search.Text:lower():match("^%s*(.-)%s*$")
    for _,group in ipairs(searchGroups) do
        local matchGroup=query=="" or group.title:find(query,1,true)~=nil
        local count=0
        for _,entry in ipairs(group.entries) do
            entry.row.Visible=matchGroup or entry.label:find(query,1,true)~=nil
            if entry.row.Visible then count=count+1 end
        end
        group.frame.Visible=count>0
    end
end
track(search:GetPropertyChangedSignal("Text"):Connect(applySearch))
local tabLabels={AIM="Aim",WEAPON="Weapon",ESP="Visuals",["ESP+"]="Radar & HUD",HIT="Hit feedback",
    VISUAL="Viewmodel",SKINS="Skins",PLAYER="Movement",CFG="Configs"}
local function selectPage(tab)
    if currentPage then
        currentPage.page.Visible=false
        currentPage.btn.BackgroundTransparency=1
        currentPage.btn.TextColor3=GS.text
        currentPage.ind.Visible=false
    end
    currentPage=tab
    tab.page.Visible=true
    tab.btn.BackgroundTransparency=0
    tab.btn.TextColor3=GS.bg_outer
    tab.ind.Visible=true
    pageTitle.Text=tab.label
    search.Text=""
    applySearch()
end
local function newTab(name)
    local label=tabLabels[name] or name
    local btn=mk("TextButton",{Name=name,Size=UDim2.new(1,-2,0,36),BackgroundColor3=GS.accent,
        BackgroundTransparency=1,BorderSizePixel=0,Text="     "..label,TextColor3=GS.text,TextSize=12,
        Font=Enum.Font.GothamMedium,TextXAlignment=Enum.TextXAlignment.Left,AutoButtonColor=false},navigation)
    round(btn,9)
    local indicator=mk("Frame",{Size=UDim2.fromOffset(4,4),Position=UDim2.new(1,-16,0.5,-2),
        BackgroundColor3=GS.bg_outer,BorderSizePixel=0,Visible=false},btn)
    round(indicator,4)
    local page=mk("Frame",{Name=name,Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Visible=false},content)
    local function column(position)
        local frame=mk("ScrollingFrame",{Position=position,Size=UDim2.new(0.5,-7,1,0),BackgroundTransparency=1,
            BorderSizePixel=0,ScrollBarThickness=3,ScrollBarImageColor3=GS.border_lt,
            CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y},page)
        mk("UIPadding",{PaddingTop=UDim.new(0,1),PaddingLeft=UDim.new(0,1),
            PaddingRight=UDim.new(0,6),PaddingBottom=UDim.new(0,8)},frame)
        mk("UIListLayout",{Padding=UDim.new(0,14),SortOrder=Enum.SortOrder.LayoutOrder},frame)
        return frame
    end
    local tab={page=page,btn=btn,ind=indicator,label=label,left=column(UDim2.new()),right=column(UDim2.new(0.5,7,0,0))}
    pages[name]=tab
    track(btn.MouseButton1Click:Connect(function() selectPage(tab) end))
    return tab
end
local function newGroup(tab,title,side)
    local parent=side=="right" and tab.right or tab.left
    local group=mk("Frame",{Name=title,Size=UDim2.new(1,0,0,0),BackgroundColor3=GS.bg_group,
        BorderSizePixel=0,AutomaticSize=Enum.AutomaticSize.Y},parent)
    round(group,10); outline(group)
    mk("UIPadding",{PaddingTop=UDim.new(0,14),PaddingBottom=UDim.new(0,14),
        PaddingLeft=UDim.new(0,14),PaddingRight=UDim.new(0,14)},group)
    mk("UIListLayout",{Padding=UDim.new(0,12),SortOrder=Enum.SortOrder.LayoutOrder},group)
    mk("TextLabel",{Size=UDim2.new(1,0,0,17),BackgroundTransparency=1,Text=title:sub(1,1)..title:sub(2):lower(),
        TextColor3=GS.text_br,TextSize=12,Font=Enum.Font.GothamMedium,TextXAlignment=Enum.TextXAlignment.Left},group)
    local inner=mk("Frame",{Size=UDim2.new(1,0,0,0),BackgroundTransparency=1,AutomaticSize=Enum.AutomaticSize.Y},group)
    mk("UIListLayout",{Padding=UDim.new(0,9),SortOrder=Enum.SortOrder.LayoutOrder},inner)
    table.insert(searchGroups,{inner=inner,frame=group,title=title:lower(),entries={}})
    return inner
end
local function searchable(parent,row,label)
    for _,group in ipairs(searchGroups) do
        if group.inner==parent then table.insert(group.entries,{row=row,label=label:lower()}); break end
    end
end
local function addToggle(parent,label,key)
    local row=mk("TextButton",{Name=key,Size=UDim2.new(1,0,0,25),BackgroundTransparency=1,Text="",AutoButtonColor=false},parent)
    local labelObject=mk("TextLabel",{Size=UDim2.new(1,-48,1,0),BackgroundTransparency=1,Text=label,
        TextColor3=GS.text,TextSize=11,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},row)
    local switch=mk("Frame",{Size=UDim2.fromOffset(32,18),Position=UDim2.new(1,-32,0.5,-9),BorderSizePixel=0},row)
    round(switch,12)
    local knob=mk("Frame",{Size=UDim2.fromOffset(12,12),BorderSizePixel=0},switch)
    round(knob,12)
    local function refresh()
        switch.BackgroundColor3=cfg[key] and GS.accent or GS.off
        knob.BackgroundColor3=cfg[key] and GS.bg_outer or GS.text_dim
        knob.Position=UDim2.fromOffset(cfg[key] and 17 or 3,3)
        labelObject.TextColor3=cfg[key] and GS.text_br or GS.text
    end
    table.insert(controlRefreshers,refresh); refresh()
    searchable(parent,row,label)
    track(row.MouseButton1Click:Connect(function() cfg[key]=not cfg[key]; refresh() end))
end
local function addSlider(parent,label,key,min,max,step)
    local row=mk("Frame",{Name=key,Size=UDim2.new(1,0,0,42),BackgroundTransparency=1},parent)
    mk("TextLabel",{Size=UDim2.new(1,-54,0,17),BackgroundTransparency=1,Text=label,
        TextColor3=GS.text,TextSize=11,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},row)
    local valueLabel=mk("TextLabel",{Size=UDim2.fromOffset(54,17),Position=UDim2.new(1,-54,0,0),BackgroundTransparency=1,
        TextColor3=GS.accent,TextSize=11,Font=Enum.Font.GothamMedium,TextXAlignment=Enum.TextXAlignment.Right},row)
    local hitbox=mk("TextButton",{Name="SliderInput",Size=UDim2.new(1,0,0,22),Position=UDim2.fromOffset(0,20),
        BackgroundTransparency=1,Text="",AutoButtonColor=false},row)
    local bar=mk("Frame",{Size=UDim2.new(1,0,0,4),Position=UDim2.fromOffset(0,9),BackgroundColor3=GS.off,BorderSizePixel=0},hitbox)
    round(bar,4)
    local fill=mk("Frame",{Size=UDim2.new(),BackgroundColor3=GS.accent,BorderSizePixel=0},bar)
    round(fill,4)
    local thumb=mk("Frame",{Size=UDim2.fromOffset(8,8),AnchorPoint=Vector2.new(0.5,0.5),
        BackgroundColor3=GS.text_br,BorderSizePixel=0},bar)
    round(thumb,8)
    local function refresh()
        cfg[key]=math.clamp(cfg[key],min,max)
        local fraction=(cfg[key]-min)/(max-min)
        fill.Size=UDim2.new(fraction,0,1,0)
        thumb.Position=UDim2.new(fraction,0,0.5,0)
        valueLabel.Text=step and step>=1 and tostring(math.floor(cfg[key]+0.5)) or string.format("%.2f",cfg[key])
    end
    table.insert(controlRefreshers,refresh); refresh()
    searchable(parent,row,label)
    local dragInput
    local function set(x)
        if bar.AbsoluteSize.X<=0 then return end
        local fraction=math.clamp((x-bar.AbsolutePosition.X)/bar.AbsoluteSize.X,0,1)
        local value=min+(max-min)*fraction
        if step then value=min+math.floor((value-min)/step+0.5)*step end
        cfg[key]=math.clamp(value,min,max); refresh()
    end
    track(hitbox.InputBegan:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            dragInput=input; set(input.Position.X)
        end
    end))
    track(UIS.InputEnded:Connect(function(input) if input==dragInput then dragInput=nil end end))
    track(UIS.InputChanged:Connect(function(input)
        if dragInput and root.Visible and (input.UserInputType==Enum.UserInputType.MouseMovement or input==dragInput) then set(input.Position.X) end
    end))
end
local function addButton(parent,label,onClick)
    local button=mk("TextButton",{Name=label,Size=UDim2.new(1,0,0,30),BackgroundColor3=GS.off,
        BorderSizePixel=0,Text=label,TextColor3=GS.text_br,TextSize=11,Font=Enum.Font.Gotham,AutoButtonColor=false},parent)
    round(button,6)
    searchable(parent,button,label)
    track(button.MouseEnter:Connect(function() button.BackgroundColor3=GS.border_lt end))
    track(button.MouseLeave:Connect(function() button.BackgroundColor3=GS.off end))
    track(button.MouseButton1Click:Connect(function()
        local ok=pcall(onClick)
        if gui.Parent then
            if ok then refreshControls() else statusLabel.Text="Action failed" end
        end
    end))
end

local function serializeConfig()
    local data={}
    for key,value in pairs(cfg) do
        if typeof(value)=="Color3" then data[key]={kind="Color3",r=value.R,g=value.G,b=value.B}
        elseif typeof(value)=="EnumItem" then data[key]={kind="KeyCode",name=value.Name}
        else data[key]=value end
    end
    return data
end
local function applySavedConfig(data)
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<math.huge end
    for key,current in pairs(cfg) do
        local value=data[key]
        if typeof(current)=="Color3" then
            if type(value)=="table" and value.kind=="Color3" and finite(value.r) and finite(value.g) and finite(value.b)
                and value.r>=0 and value.r<=1 and value.g>=0 and value.g<=1 and value.b>=0 and value.b<=1 then
                cfg[key]=Color3.new(value.r,value.g,value.b)
            end
        elseif typeof(current)=="EnumItem" then
            if type(value)=="table" and value.kind=="KeyCode" and type(value.name)=="string" then
                local ok,item=pcall(function() return Enum.KeyCode[value.name] end)
                if ok and item then cfg[key]=item end
            end
        elseif type(value)==type(current) then
            if type(value)~="number" or finite(value) then cfg[key]=value end
        end
    end
    -- Saved configurations never silently reactivate movement changes on spawn.
    cfg.movement_enabled=false
end

local tAim=newTab("AIM")
local gAb=newGroup(tAim,"AIMBOT","left")
addToggle(gAb,"aimbot (rmb)","aim_enabled")
addToggle(gAb,"wall check","aim_wallcheck")
addToggle(gAb,"auto switch","aim_auto_switch")
addToggle(gAb,"use max dist","aim_max_dist_on")
addSlider(gAb,"fov","aim_fov",20,400,5)
addSlider(gAb,"smoothing","aim_smoothing",0.05,1,0.05)
addSlider(gAb,"max distance","aim_max_dist",50,1000,10)

local gSi=newGroup(tAim,"SILENT AIM","right")
addToggle(gSi,"enabled","silent_enabled")
addToggle(gSi,"visible only","silent_visible")
addSlider(gSi,"silent fov (deg)","silent_fov_deg",3,90,1)
addSlider(gSi,"hit rate","silent_hit_rate",0.2,1,0.05)
addSlider(gSi,"max range","silent_max_range",50,1000,10)

local gPrediction=newGroup(tAim,"PREDICTION GUIDE","right")
addToggle(gPrediction,"Lead marker","prediction_enabled")
addToggle(gPrediction,"Bullet path preview","prediction_trail")
addToggle(gPrediction,"Use manual weapon values","prediction_manual")
addSlider(gPrediction,"Speed (studs/sec)","prediction_speed",100,10000,25)
addSlider(gPrediction,"Gravity (studs/sec²)","prediction_gravity",0,500,0.1)
addSlider(gPrediction,"Max flight time (sec)","prediction_time",0.25,5,0.05)
local predictionInfo=mk("TextLabel",{Name="PredictionStatus",Size=UDim2.new(1,0,0,40),BackgroundTransparency=1,
    Text="Off",TextColor3=GS.text_dim,TextSize=10,Font=Enum.Font.Gotham,TextWrapped=true,
    TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top},gPrediction)

local tWep=newTab("WEAPON")
local gR=newGroup(tWep,"RECOIL CONTROL","left")
addToggle(gR,"no recoil","norecoil")
addToggle(gR,"no spread","nospread")

local tESP=newTab("ESP")
local gE1=newGroup(tESP,"GENERAL","left")
addToggle(gE1,"enabled","esp_enabled")
addToggle(gE1,"team check","team_check")
addToggle(gE1,"visibility color","esp_visibility")
addToggle(gE1,"use fov circle","esp_use_fov")
addSlider(gE1,"max distance","esp_max_dist",50,1000,10)

local gE2=newGroup(tESP,"OVERLAY","right")
addToggle(gE2,"box","esp_box")
addToggle(gE2,"name","esp_name")
addToggle(gE2,"distance","esp_distance")
addToggle(gE2,"tracer","esp_tracer")
addToggle(gE2,"head dot","esp_head_dot")
addToggle(gE2,"health bar","esp_health")

local gE3=newGroup(tESP,"CHAMS","left")
addToggle(gE3,"enabled","chams_enabled")
addToggle(gE3,"through walls","chams_top")
addSlider(gE3,"transparency","chams_trans",0,1,0.05)

local tESP2=newTab("ESP+")
local gX1=newGroup(tESP2,"RADAR","left")
addToggle(gX1,"enabled","radar_enabled")
addSlider(gX1,"size","radar_size",100,320,10)
addSlider(gX1,"range","radar_range",50,1000,25)

local gX2=newGroup(tESP2,"ENEMY INFO","right")
addToggle(gX2,"weapon esp","weapon_esp")
addToggle(gX2,"look-at-me","look_enabled")
addToggle(gX2,"facing arrow","facing_enabled")
addToggle(gX2,"spectator warn","spec_enabled")

local gX3=newGroup(tESP2,"HUD & ARROWS","left")
addToggle(gX3,"off-screen arrows","arrow_enabled")
addToggle(gX3,"hud stats","hud_enabled")
addToggle(gX3,"fov circle","fov_circle")
addSlider(gX3,"fov radius","fov_radius",30,400,1)

local tHit=newTab("HIT")
local gH1=newGroup(tHit,"HIT FEEDBACK","left")
addToggle(gH1,"hitmarker","hitmarker")
addToggle(gH1,"hit sound","hit_sound")
addToggle(gH1,"damage numbers","dmg_numbers")

local gH2=newGroup(tHit,"BULLET TRACERS","right")
addToggle(gH2,"enabled","bullets_enabled")
addToggle(gH2,"only aimed at me","bullets_only_me")

local gH3=newGroup(tHit,"GRENADES","left")
addToggle(gH3,"tracker","grenades_enabled")
addToggle(gH3,"warn sound","grenade_sound")
addSlider(gH3,"blast radius","grenade_blast",5,30,1)
addSlider(gH3,"warn radius","grenade_warn",10,50,1)

local tVis=newTab("VISUAL")
local gV1=newGroup(tVis,"VIEWMODEL","left")
addToggle(gV1,"enabled","vm_enabled")
addSlider(gV1,"offset x","vm_x",-3,3,0.05)
addSlider(gV1,"offset y","vm_y",-3,3,0.05)
addSlider(gV1,"offset z","vm_z",-3,3,0.05)
addSlider(gV1,"roll","vm_roll",-180,180,1)
addSlider(gV1,"scale","vm_scale",0.3,2.5,0.05)
addSlider(gV1,"transparency","vm_trans",0,1,0.05)

local gV2=newGroup(tVis,"VIEWMODEL PRESETS","right")
addButton(gV2,"centered",function() cfg.vm_x=-1.3 cfg.vm_y=0 cfg.vm_z=0 cfg.vm_pitch=0 cfg.vm_yaw=0 cfg.vm_roll=0 cfg.vm_scale=1 cfg.vm_trans=0 end)
addButton(gV2,"low",function() cfg.vm_x=0 cfg.vm_y=-0.8 cfg.vm_z=0 cfg.vm_pitch=-3 cfg.vm_yaw=0 cfg.vm_roll=0 cfg.vm_scale=1 cfg.vm_trans=0 end)
addButton(gV2,"invisible",function() cfg.vm_trans=1 end)
addButton(gV2,"default",function() cfg.vm_x=0 cfg.vm_y=0 cfg.vm_z=0 cfg.vm_pitch=0 cfg.vm_yaw=0 cfg.vm_roll=0 cfg.vm_scale=1 cfg.vm_trans=0 end)

local gV3=newGroup(tVis,"ASPECT RATIO","right")
addToggle(gV3,"enabled","aspect_enabled")
addToggle(gV3,"Stretch view (otherwise bars)","aspect_stretch")
addToggle(gV3,"Lock FOV outside ADS","aspect_lock_fov")
addSlider(gV3,"fov lock","aspect_fov",40,110,1)
for _,r in ipairs({"4:3","5:4","16:10","21:9"}) do
    addButton(gV3,r,function() cfg.aspect_ratio=r end)
end
local aspectInfo=mk("TextLabel",{Name="AspectStatus",Size=UDim2.new(1,0,0,30),BackgroundTransparency=1,
    Text="Off",TextColor3=GS.text_dim,TextSize=10,Font=Enum.Font.Gotham,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left},gV3)

local tSkin=newTab("SKINS")
local gS1=newGroup(tSkin,"CONFIG","left")
addToggle(gS1,"enabled","skin_enabled")
addToggle(gS1,"viewmodel","skin_viewmodel")
addToggle(gS1,"world model","skin_worldmodel")

local gS2=newGroup(tSkin,"PRESETS","right")
for name in pairs(SKIN_PRESETS) do
    addButton(gS2,name,function() cfg.skin_preset=name end)
end

local tPlr=newTab("PLAYER")
local gP1=newGroup(tPlr,"MOVEMENT","left")
addToggle(gP1,"Enable movement changes","movement_enabled")
addSlider(gP1,"Walk speed (studs/sec)","walkspeed",8,60,1)
addSlider(gP1,"jump power","jumppower",30,100,1)
addToggle(gP1,"jump delay bypass","jump_bypass")

local gP2=newGroup(tPlr,"PROTECTION","right")
addToggle(gP2,"votekick rejoin","votekick_rejoin")

local tCfg=newTab("CFG")
local gC1=newGroup(tCfg,"CONFIG","left")
addButton(gC1,"save config",function()
    if not E.writefile then statusLabel.Text="File saving unavailable"; return end
    local ok=pcall(function()
        if E.makefolder and (not E.isfolder or not E.isfolder("einstein_pf")) then E.makefolder("einstein_pf") end
        E.writefile("einstein_pf/config.json",HTTP:JSONEncode(serializeConfig()))
    end)
    statusLabel.Text=ok and "Config saved" or "Save failed"
end)
addButton(gC1,"load config",function()
    if not E.readfile or not E.isfile or not E.isfile("einstein_pf/config.json") then statusLabel.Text="No saved config"; return end
    local ok,data=pcall(function() return HTTP:JSONDecode(E.readfile("einstein_pf/config.json")) end)
    if ok and type(data)=="table" then
        applySavedConfig(data)
        statusLabel.Text="Config loaded"
    else statusLabel.Text="Invalid config" end
end)
addButton(gC1,"unload",function() pcall(getgenv().__einstein_pf_unload) end)

selectPage(pages["AIM"])
local lastInfoUpdate=0
track(RS.Heartbeat:Connect(function()
    if tick()-lastInfoUpdate<0.2 then return end
    lastInfoUpdate=tick()
    predictionInfo.Text=prediction_status
    aspectInfo.Text=aspect_status
    if next(runtime.errors) then statusLabel.Text="Feature error; check console" end
end))

track(UIS.InputBegan:Connect(function(input)
    -- Dismissal must still work when the game or the search box processes input.
    if input.KeyCode==cfg.ui_key then
        if root.Visible then setMenuVisible(false)
        elseif not UIS:GetFocusedTextBox() then setMenuVisible(true) end
    elseif input.KeyCode==Enum.KeyCode.Escape and root.Visible then
        setMenuVisible(false)
    end
end))

getgenv().__einstein_pf_unload=function()
    if not runtime.active then return end
    runtime.active=false
    getgenv().__einstein_pf_loaded=false
    RS:UnbindFromRenderStep(renderStepName)
    RS:UnbindFromRenderStep(menuInput.stepName)
    for _,c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    pcall(setMenuVisible,false)
    pcall(restoreMovement); pcall(restoreVM); pcall(restoreAspect)
    for index=#runtime.hooks,1,-1 do
        local hook=runtime.hooks[index]
        pcall(E.hookfunction,hook.target,hook.original)
    end
    for _,d in ipairs(drawings_all) do pcall(function() d.Visible=false d:Remove() end) end
    for _,i in ipairs(instances_all) do pcall(function() i:Destroy() end) end
end

realPrint("[einstein_pf v2.2] loaded — RightShift toggles UI")
