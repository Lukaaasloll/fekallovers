--[[  einstein_pf v2.1 — gamesense UI + team check + writememory-ready aspect ]]

if getgenv().__einstein_pf_loaded then
    pcall(getgenv().__einstein_pf_unload)
end
getgenv().__einstein_pf_loaded = true

-- auto-save a copy to executor workspace on load
task.spawn(function()
    local ok, src = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/einstein_pf.lua")
    end)
    if ok and src and #src > 1000 then
        local wf = rawget(getfenv(), "writefile")
        local mf = rawget(getfenv(), "makefolder")
        local ifolder = rawget(getfenv(), "isfolder")
        if wf then pcall(function()
            if mf and ifolder and not ifolder("einstein_pf") then mf("einstein_pf") end
            wf("einstein_pf/einstein_pf.lua", src)
            wf("einstein_pf/einstein_pf.txt", src)
        end) end
    end
end)

local Players  = game:GetService("Players")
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
    aspect_enabled=false, aspect_ratio="4:3", aspect_fov=90, aspect_stretch=true,
    skin_enabled=false, skin_preset="chrome", skin_viewmodel=true, skin_worldmodel=true,
    walkspeed=0, jumppower=50, jump_bypass=false,
    votekick_rejoin=false,
    fov_circle=false, fov_radius=100,
    ui_key=Enum.KeyCode.RightShift,
}

local conns, drawings_all, instances_all = {}, {}, {}
local function track(x) if typeof(x)=="RBXScriptConnection" then table.insert(conns,x) end return x end
local function trackDraw(d) table.insert(drawings_all,d); return d end
local function trackInst(i) table.insert(instances_all,i); return i end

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
local function getHead(m) return findMesh(m,HEAD_ID) end
local function getTorso(m) return findMesh(m,TORSO_ID) end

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

-- robust team check with fallbacks for mid-respawn
local function isAlly(model)
    if not cfg.team_check then return false end
    if not model then return false end
    local myTeam = LP.Team and LP.Team.Name or ""
    if myTeam == "" then return false end
    local helmet
    local folder = model:FindFirstChildWhichIsA("Folder")
    if folder then helmet = folder:FindFirstChildOfClass("MeshPart") end
    if not helmet then
        for _, p in ipairs(model:GetDescendants()) do
            if p:IsA("MeshPart") and p.BrickColor and
               (p.BrickColor == BrickColor.new("Black") or
                p.BrickColor == BrickColor.new("Dirt brown") or
                p.BrickColor == BrickColor.new("CGA brown") or
                p.BrickColor == BrickColor.new("Brown")) then
                helmet = p; break
            end
        end
    end
    if not helmet then return false end
    if helmet.BrickColor == BrickColor.new("Black") then
        return myTeam == "Phantoms"
    else
        return myTeam == "Ghosts"
    end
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
    params.FilterDescendantsInstances={LP.Character,Camera}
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
        if not isAlly(p) and not isDead(p) then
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

local AD={session_variance=0.70+math.random()*0.22}
math.randomseed(tick()*1e6+math.random(1,999999))
AD.session_variance=0.70+math.random()*0.22

local function launderHook(target,replacement)
    if not E.hookfunction then return target end
    local clean=E.clonefunction(target)
    local wrapped=E.newcclosure(function(...) return replacement(clean,...) end)
    E.hookfunction(target,wrapped)
    return clean
end

local realPrint,realWarn=print,warn
getgenv().print=function() end
getgenv().warn=function() end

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
    while getgenv().__einstein_pf_loaded do
        task.wait(1.5+math.random()*2.5)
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
    if isAlly(p) or isDead(p) then hide(); return end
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
    pcall(function() E.protect_gui(h); h.Parent=CoreGui end)
    if not h.Parent then h.Parent=model end
    h.Adornee=model
    trackInst(h); chams_cache[model]=h
    return h
end
local function killChams(m) if chams_cache[m] then chams_cache[m]:Destroy(); chams_cache[m]=nil end end
local function updateChams_one(p)
    if not cfg.chams_enabled or isAlly(p) or isDead(p) then killChams(p); return end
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
local function updateArrow_one(p)
    if not cfg.arrow_enabled or isAlly(p) or isDead(p) then
        if arrow_cache[p] then arrow_cache[p].tri.Visible=false end; return
    end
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
        if not isAlly(p) and not isDead(p) then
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
    for _,p in ipairs(getPlayers()) do if not isDead(p) then if isAlly(p) then al=al+1 else en=en+1 end end end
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
        if not isAlly(p) and not isDead(p) and not hp_watched[p] then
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
local function findVM()
    for _,c in ipairs(Camera:GetChildren()) do
        if c:IsA("Model") and c:FindFirstChildWhichIsA("BasePart") then return c end
    end
end
local function snapshotVM(vm)
    if vm_originals[vm] then return end
    local snap={size={},trans={}}
    for _,p in ipairs(vm:GetDescendants()) do
        if p:IsA("BasePart") or p:IsA("MeshPart") then
            snap.size[p]=p.Size; snap.trans[p]=p.LocalTransparencyModifier
        end
    end
    vm_originals[vm]=snap
end
local function vm_tick()
    if not cfg.vm_enabled then return end
    local vm=findVM(); if not vm then return end
    snapshotVM(vm)
    local off=CFrame.new(cfg.vm_x,cfg.vm_y,cfg.vm_z)
        *CFrame.Angles(math.rad(cfg.vm_pitch),math.rad(cfg.vm_yaw),math.rad(cfg.vm_roll))
    local root=vm:FindFirstChild("Handle",true) or vm:FindFirstChildWhichIsA("BasePart",true)
    if root then root.CFrame=root.CFrame*off end
    for _,p in ipairs(vm:GetDescendants()) do
        if p:IsA("BasePart") or p:IsA("MeshPart") then
            p.LocalTransparencyModifier=cfg.vm_trans
            local os=vm_originals[vm].size[p]
            if os and cfg.vm_scale~=1 then p.Size=os*cfg.vm_scale end
        end
    end
end

-- ASPECT RATIO with writememory stretch framework
local RATIOS={["4:3"]=4/3,["5:4"]=5/4,["16:10"]=16/10,["21:9"]=21/9}
local aspect_gui,b_l,b_r,b_t,b_b
local aspect_was_on=false
local aspect_orig_fovmode=Camera.FieldOfViewMode
local aspect_orig_fov=Camera.FieldOfView
local aspect_orig_mem=nil
local STRETCH_MEM = { address = nil, type = "float", value_43 = 1.333 }  -- fill with friend's addr
local wm = rawget(getfenv(),"writememory")
local rmf = rawget(getfenv(),"readmemoryfloat") or rawget(getfenv(),"readmemory")
local wmf = rawget(getfenv(),"writememoryfloat") or wm

local function tryMemStretch(enable)
    if not STRETCH_MEM.address or not wm then return false end
    if enable then
        if not aspect_orig_mem and rmf then
            local ok,cur=pcall(rmf,STRETCH_MEM.address,STRETCH_MEM.type)
            if ok then aspect_orig_mem=cur end
        end
        pcall(function() wmf(STRETCH_MEM.address,STRETCH_MEM.value_43,STRETCH_MEM.type) end)
    else
        if aspect_orig_mem then
            pcall(function() wmf(STRETCH_MEM.address,aspect_orig_mem,STRETCH_MEM.type) end)
            aspect_orig_mem=nil
        end
    end
    return true
end

local function buildAspect()
    if aspect_gui and aspect_gui.Parent then return end
    aspect_gui=Instance.new("ScreenGui")
    aspect_gui.Name,aspect_gui.IgnoreGuiInset,aspect_gui.ResetOnSpawn,aspect_gui.DisplayOrder=
        "_"..randstr(8),true,false,2147483646
    pcall(function() E.protect_gui(aspect_gui); aspect_gui.Parent=CoreGui end)
    if not aspect_gui.Parent then aspect_gui.Parent=LP:WaitForChild("PlayerGui") end
    trackInst(aspect_gui)
    local function bar() local f=Instance.new("Frame",aspect_gui)
        f.BackgroundColor3,f.BorderSizePixel,f.ZIndex=Color3.new(0,0,0),0,1000; return f end
    b_l,b_r,b_t,b_b=bar(),bar(),bar(),bar()
end
local function updateAspect()
    if not cfg.aspect_enabled then
        if aspect_was_on then
            pcall(function()
                Camera.FieldOfViewMode=aspect_orig_fovmode
                Camera.FieldOfView=aspect_orig_fov
            end)
            tryMemStretch(false)
            aspect_was_on=false
        end
        if aspect_gui then for _,b in ipairs({b_l,b_r,b_t,b_b}) do if b then b.Visible=false end end end
        return
    end
    buildAspect()
    if not aspect_was_on then
        aspect_was_on=true
        aspect_orig_fovmode=Camera.FieldOfViewMode
        aspect_orig_fov=Camera.FieldOfView
        cfg.vm_enabled=true
        cfg.vm_x,cfg.vm_y,cfg.vm_z=-1.3,0,0
        cfg.vm_pitch,cfg.vm_yaw,cfg.vm_roll=0,0,0
        cfg.vm_scale,cfg.vm_trans=1,0
        if not tryMemStretch(true) then
            pcall(function() Camera.FieldOfViewMode=cfg.aspect_stretch and Enum.FieldOfViewMode.MaxAxis or Enum.FieldOfViewMode.Vertical end)
        end
    end
    local vp=Camera.ViewportSize
    local target=RATIOS[cfg.aspect_ratio] or (4/3)
    local actual=vp.X/vp.Y
    b_l.Visible,b_r.Visible,b_t.Visible,b_b.Visible=false,false,false,false
    if actual>target then
        local pad=(vp.X-vp.Y*target)/2
        b_l.Size,b_l.Position=UDim2.new(0,pad,1,0),UDim2.new(0,0,0,0)
        b_r.Size,b_r.Position=UDim2.new(0,pad,1,0),UDim2.new(1,-pad,0,0)
        b_l.Visible,b_r.Visible=true,true
    elseif actual<target then
        local pad=(vp.Y-vp.X/target)/2
        b_t.Size,b_t.Position=UDim2.new(1,0,0,pad),UDim2.new(0,0,0,0)
        b_b.Size,b_b.Position=UDim2.new(1,0,0,pad),UDim2.new(0,0,1,-pad)
        b_t.Visible,b_b.Visible=true,true
    end
    if Camera.FieldOfView>55 and math.abs(Camera.FieldOfView-cfg.aspect_fov)>0.5 then
        Camera.FieldOfView=cfg.aspect_fov
    end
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

local function getLocalChr() local _,m=getLocalRootPos(); return m end
local function startPlayerMods()
    track(RS.Heartbeat:Connect(function()
        local chr=getLocalChr(); if not chr then return end
        local hum=chr:FindFirstChildOfClass("Humanoid"); if not hum then return end
        hum.JumpPower=cfg.jumppower
        if cfg.walkspeed>0 and hum.MoveDirection.Magnitude>0 then
            chr:TranslateBy(hum.MoveDirection*cfg.walkspeed)
        end
    end))
    local lastJump=0
    track(UIS.InputBegan:Connect(function(input,gp)
        if gp or not cfg.jump_bypass then return end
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
    if not dvk then return end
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
    pcall(aim_tick); pcall(vm_tick)
end))
track(RS.Heartbeat:Connect(function()
    pcall(watchHP)
    local seen={}
    for _,p in ipairs(getPlayers()) do
        seen[p]=true
        pcall(updateESP_one,p); pcall(updateChams_one,p); pcall(updateArrow_one,p)
    end
    for p in pairs(esp_cache) do if not seen[p] then killESP(p) end end
    for m in pairs(chams_cache) do if not seen[m] then killChams(m) end end
    pcall(updateRadar); pcall(updateHUD); pcall(updateSpecs); pcall(updateFOVCircle)
    pcall(updateHitmarker); pcall(updateTracers); pcall(updateGrenades)
    pcall(updateAspect); pcall(skin_tick)
end))
startPlayerMods()

-- GAMESENSE UI
local GS={
    bg_outer=Color3.fromRGB(23,23,23), bg_inner=Color3.fromRGB(16,16,16),
    bg_group=Color3.fromRGB(19,19,19), border=Color3.fromRGB(38,38,38),
    border_lt=Color3.fromRGB(55,55,55), text_br=Color3.fromRGB(220,220,220),
    text=Color3.fromRGB(170,170,170), text_dim=Color3.fromRGB(100,100,100),
    accent=Color3.fromRGB(230,200,80), off=Color3.fromRGB(40,40,40),
    tab_on=Color3.fromRGB(28,28,28), tab_off=Color3.fromRGB(16,16,16),
}

local gui=Instance.new("ScreenGui")
gui.Name,gui.ResetOnSpawn,gui.IgnoreGuiInset="_"..randstr(12),false,true
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
pcall(function() E.protect_gui(gui); gui.Parent=CoreGui end)
if not gui.Parent then gui.Parent=LP:WaitForChild("PlayerGui") end
trackInst(gui)

local function mk(c,props,parent)
    local i=Instance.new(c); for k,v in pairs(props) do i[k]=v end
    if parent then i.Parent=parent end; return i
end

local root=mk("Frame",{Size=UDim2.new(0,600,0,460),Position=UDim2.new(0,60,0,60),
    BackgroundColor3=GS.bg_outer,BorderSizePixel=0,Active=true},gui)
mk("UIStroke",{Color=GS.border_lt,Thickness=1},root)
mk("Frame",{Position=UDim2.new(0,0,0,0),Size=UDim2.new(1,0,0,1),
    BackgroundColor3=GS.accent,BorderSizePixel=0},root)
local header=mk("Frame",{Position=UDim2.new(0,0,0,1),Size=UDim2.new(1,0,0,22),
    BackgroundColor3=GS.bg_inner,BorderSizePixel=0},root)
mk("TextLabel",{Size=UDim2.new(1,-16,1,0),Position=UDim2.new(0,8,0,0),
    BackgroundTransparency=1,Text="einstein ~ phantom forces v2",
    TextColor3=GS.accent,TextSize=11,Font=Enum.Font.Code,TextXAlignment=Enum.TextXAlignment.Left},header)
mk("Frame",{Position=UDim2.new(0,0,0,23),Size=UDim2.new(1,0,0,1),BackgroundColor3=GS.border,BorderSizePixel=0},root)

do
    local dragging,start,startPos
    track(header.InputBegan:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            dragging,start,startPos=true,input.Position,root.Position
        end
    end))
    track(header.InputEnded:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            dragging=false
        end
    end))
    track(UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then
            local d=input.Position-start
            root.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+d.X,startPos.Y.Scale,startPos.Y.Offset+d.Y)
        end
    end))
end

local tabrow=mk("Frame",{Position=UDim2.new(0,0,0,24),Size=UDim2.new(1,0,0,22),
    BackgroundColor3=GS.bg_inner,BorderSizePixel=0},root)
mk("UIListLayout",{FillDirection=Enum.FillDirection.Horizontal,SortOrder=Enum.SortOrder.LayoutOrder},tabrow)
mk("Frame",{Position=UDim2.new(0,0,0,46),Size=UDim2.new(1,0,0,1),BackgroundColor3=GS.border,BorderSizePixel=0},root)
local content=mk("Frame",{Position=UDim2.new(0,10,0,56),Size=UDim2.new(1,-20,1,-66),BackgroundTransparency=1},root)

local pages,currentPage={},nil

local function newTab(name)
    local btn=mk("TextButton",{Size=UDim2.new(0,68,1,0),BackgroundColor3=GS.tab_off,
        BorderSizePixel=0,Text=name,TextColor3=GS.text_dim,TextSize=11,
        Font=Enum.Font.Code,AutoButtonColor=false},tabrow)
    local ind=mk("Frame",{Position=UDim2.new(0,0,1,0),Size=UDim2.new(1,0,0,1),
        BackgroundColor3=GS.accent,BorderSizePixel=0,Visible=false},btn)
    local page=mk("Frame",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Visible=false},content)
    local leftCol=mk("Frame",{Size=UDim2.new(0.5,-5,1,0),Position=UDim2.new(0,0,0,0),BackgroundTransparency=1},page)
    mk("UIListLayout",{Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder},leftCol)
    local rightCol=mk("Frame",{Size=UDim2.new(0.5,-5,1,0),Position=UDim2.new(0.5,5,0,0),BackgroundTransparency=1},page)
    mk("UIListLayout",{Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder},rightCol)
    track(btn.MouseButton1Click:Connect(function()
        if currentPage then
            currentPage.page.Visible=false
            currentPage.btn.BackgroundColor3=GS.tab_off
            currentPage.btn.TextColor3=GS.text_dim
            currentPage.ind.Visible=false
        end
        page.Visible=true
        btn.BackgroundColor3=GS.tab_on
        btn.TextColor3=GS.accent
        ind.Visible=true
        currentPage={page=page,btn=btn,ind=ind}
    end))
    local tab={page=page,btn=btn,ind=ind,left=leftCol,right=rightCol}
    pages[name]=tab; return tab
end

local function newGroup(tab,title,side)
    local parent=(side=="right") and tab.right or tab.left
    local group=mk("Frame",{Size=UDim2.new(1,0,0,0),BackgroundColor3=GS.bg_group,
        BorderSizePixel=0,AutomaticSize=Enum.AutomaticSize.Y},parent)
    mk("UIStroke",{Color=GS.border,Thickness=1},group)
    mk("UIPadding",{PaddingTop=UDim.new(0,14),PaddingBottom=UDim.new(0,8),
        PaddingLeft=UDim.new(0,8),PaddingRight=UDim.new(0,8)},group)
    mk("TextLabel",{Position=UDim2.new(0,6,0,-5),Size=UDim2.new(0,0,0,10),
        AutomaticSize=Enum.AutomaticSize.X,BackgroundColor3=GS.bg_outer,BorderSizePixel=0,
        Text=" "..title:lower().." ",TextColor3=GS.text,TextSize=10,Font=Enum.Font.Code,
        TextXAlignment=Enum.TextXAlignment.Left},group)
    local inner=mk("Frame",{Size=UDim2.new(1,0,0,0),BackgroundTransparency=1,
        AutomaticSize=Enum.AutomaticSize.Y},group)
    mk("UIListLayout",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder},inner)
    return inner
end

local function addToggle(parent,label,key)
    local row=mk("Frame",{Size=UDim2.new(1,0,0,14),BackgroundTransparency=1},parent)
    local box=mk("Frame",{Size=UDim2.new(0,9,0,9),Position=UDim2.new(0,0,0.5,-4),
        BackgroundColor3=cfg[key] and GS.accent or GS.off,BorderSizePixel=0},row)
    mk("UIStroke",{Color=GS.border_lt,Thickness=1},box)
    local lab=mk("TextLabel",{Position=UDim2.new(0,16,0,0),Size=UDim2.new(1,-16,1,0),
        BackgroundTransparency=1,Text=label,
        TextColor3=cfg[key] and GS.text_br or GS.text,TextSize=11,
        Font=Enum.Font.Code,TextXAlignment=Enum.TextXAlignment.Left},row)
    local btn=mk("TextButton",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text="",AutoButtonColor=false},row)
    track(btn.MouseButton1Click:Connect(function()
        cfg[key]=not cfg[key]
        box.BackgroundColor3=cfg[key] and GS.accent or GS.off
        lab.TextColor3=cfg[key] and GS.text_br or GS.text
    end))
end

local function addSlider(parent,label,key,min,max,step)
    local row=mk("Frame",{Size=UDim2.new(1,0,0,24),BackgroundTransparency=1},parent)
    local lab=mk("TextLabel",{Size=UDim2.new(1,-42,0,11),Position=UDim2.new(0,0,0,0),
        BackgroundTransparency=1,Text=label,TextColor3=GS.text,TextSize=11,
        Font=Enum.Font.Code,TextXAlignment=Enum.TextXAlignment.Left},row)
    local val=mk("TextLabel",{Size=UDim2.new(0,42,0,11),Position=UDim2.new(1,-42,0,0),
        BackgroundTransparency=1,
        Text=(step and step>=1) and tostring(math.floor(cfg[key])) or string.format("%.2f",cfg[key]),
        TextColor3=GS.accent,TextSize=11,Font=Enum.Font.Code,TextXAlignment=Enum.TextXAlignment.Right},row)
    local bar=mk("Frame",{Size=UDim2.new(1,0,0,3),Position=UDim2.new(0,0,0,16),
        BackgroundColor3=GS.off,BorderSizePixel=0},row)
    local fill=mk("Frame",{Size=UDim2.new((cfg[key]-min)/(max-min),0,1,0),
        BackgroundColor3=GS.accent,BorderSizePixel=0},bar)
    local dragging=false
    local function set(x)
        local rel=math.clamp((x-bar.AbsolutePosition.X)/bar.AbsoluteSize.X,0,1)
        local v=min+(max-min)*rel
        if step then v=math.floor(v/step+0.5)*step end
        cfg[key]=v
        fill.Size=UDim2.new(rel,0,1,0)
        if step and step>=1 then val.Text=tostring(math.floor(v))
        else val.Text=string.format("%.2f",v) end
    end
    track(bar.InputBegan:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 then dragging=true; set(input.Position.X) end
    end))
    track(bar.InputEnded:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 then dragging=false end
    end))
    track(UIS.InputChanged:Connect(function(input)
        if dragging and input.UserInputType==Enum.UserInputType.MouseMovement then set(input.Position.X) end
    end))
end

local function addButton(parent,label,onClick)
    local btn=mk("TextButton",{Size=UDim2.new(1,0,0,16),BackgroundColor3=GS.bg_inner,
        BorderSizePixel=0,Text=label:lower(),TextColor3=GS.text,TextSize=11,
        Font=Enum.Font.Code,AutoButtonColor=false},parent)
    mk("UIStroke",{Color=GS.border_lt,Thickness=1},btn)
    track(btn.MouseEnter:Connect(function() btn.BackgroundColor3=GS.tab_on; btn.TextColor3=GS.accent end))
    track(btn.MouseLeave:Connect(function() btn.BackgroundColor3=GS.bg_inner; btn.TextColor3=GS.text end))
    track(btn.MouseButton1Click:Connect(onClick))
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
addToggle(gV3,"stretch (maxaxis)","aspect_stretch")
addSlider(gV3,"fov lock","aspect_fov",40,110,1)
for _,r in ipairs({"4:3","5:4","16:10","21:9"}) do
    addButton(gV3,r,function() cfg.aspect_ratio=r end)
end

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
addSlider(gP1,"walkspeed","walkspeed",0,0.17,0.01)
addSlider(gP1,"jump power","jumppower",30,100,1)
addToggle(gP1,"jump delay bypass","jump_bypass")

local gP2=newGroup(tPlr,"PROTECTION","right")
addToggle(gP2,"votekick rejoin","votekick_rejoin")

local tCfg=newTab("CFG")
local gC1=newGroup(tCfg,"CONFIG","left")
addButton(gC1,"save config",function()
    if not E.writefile then return end
    if E.makefolder and not E.isfolder("einstein_pf") then pcall(E.makefolder,"einstein_pf") end
    pcall(E.writefile,"einstein_pf/config.json",HTTP:JSONEncode(cfg))
end)
addButton(gC1,"load config",function()
    if not E.readfile or not E.isfile or not E.isfile("einstein_pf/config.json") then return end
    local ok,data=pcall(function() return HTTP:JSONDecode(E.readfile("einstein_pf/config.json")) end)
    if ok and type(data)=="table" then
        for k,v in pairs(data) do if cfg[k]~=nil and type(cfg[k])==type(v) then cfg[k]=v end end
    end
end)
addButton(gC1,"unload",function() pcall(getgenv().__einstein_pf_unload) end)

pages["AIM"].btn.BackgroundColor3=GS.tab_on
pages["AIM"].btn.TextColor3=GS.accent
pages["AIM"].ind.Visible=true
pages["AIM"].page.Visible=true
currentPage={page=pages["AIM"].page,btn=pages["AIM"].btn,ind=pages["AIM"].ind}

track(UIS.InputBegan:Connect(function(input,gp)
    if gp then return end
    if input.KeyCode==cfg.ui_key then root.Visible=not root.Visible end
end))

getgenv().__einstein_pf_unload=function()
    getgenv().__einstein_pf_loaded=false
    for _,c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for _,d in ipairs(drawings_all) do pcall(function() d.Visible=false d:Remove() end) end
    for _,i in ipairs(instances_all) do pcall(function() i:Destroy() end) end
    getgenv().print,getgenv().warn=realPrint,realWarn
end

realPrint("[einstein_pf v2.1] loaded — RightShift toggles UI")
