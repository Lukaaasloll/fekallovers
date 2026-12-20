-- Vesper / Tower Defense Simulator. No shared theme or input state with other games.
local UI = {}
function UI.window(a)
local function make(class, parent, props)
    local o = Instance.new(class)
    for k,v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function rgb(hex) return Color3.fromHex(hex) end
local bg,rail,panel,raised = rgb("10101D"),rgb("161524"),rgb("1D1C2D"),rgb("29273D")
local ink,muted,accent,mint = rgb("F3F1FF"),rgb("ACA9C4"),rgb("BEABFF"),rgb("73E1C1")
local colors = {Coins=rgb("FFD17D"), Gems=rgb("7ED8FF"), Event=rgb("D4B4FF")}
local off = UDim2.fromOffset
local function round(o,n) make("UICorner",o,{CornerRadius=UDim.new(0,n)}) end
local function rect(parent,x,y,w,h,color,r,kind)
    local o = make(kind or "Frame",parent,{Position=off(x,y),Size=off(w,h),BackgroundColor3=color,BorderSizePixel=0})
    if r then round(o,r) end
    if kind=="TextButton" then o.Text="" o.AutoButtonColor=false end
    return o
end
local function gradient(o,a,b,angle)
    make("UIGradient",o,{Color=ColorSequence.new(a,b),Rotation=angle or 0})
end
local function text(parent,x,y,w,h,s,size,color,bold,center)
    return make("TextLabel",parent,{Text=s,Position=off(x,y),Size=off(w,h),BackgroundTransparency=1,
        Font=bold and Enum.Font.GothamBold or Enum.Font.GothamMedium, TextSize=size, TextColor3=color or ink,
        TextXAlignment=center and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd})
end
local function button(parent,x,y,w,h,s,fn,primary)
    local b = rect(parent,x,y,w,h,primary and accent or raised,8,"TextButton")
    b.Text=s
    b.Font=Enum.Font.GothamBold
    b.TextSize=13
    b.TextColor3=primary and bg or ink
    b.AutoButtonColor=true
    b.Activated:Connect(function() fn(b) end)
    return b
end
local function wrap(o)
    o.TextWrapped=true
    o.TextTruncate=Enum.TextTruncate.None
    return o
end

-- Original geometric currency marks, drawn once with native frames.
local function icon(card,key,tint)
    local function mark(x,y,w,h,r,rot,col)
        local m=rect(card,x,y,w,h,col or tint,r)
        m.Rotation=rot or 0
    end
    if key=="Coins" then
        for i=0,2 do mark(15,27-i*6,27,6,3,0,tint:Lerp(bg,i==2 and 0 or 0.32)) end
        mark(30,14,17,17,9)
        mark(37,18,3,9,2,0,rgb("B47D33"))
    elseif key=="Gems" then
        mark(18,13,19,19,4,45)
        mark(23,16,10,10,2,45,rgb("C8F6FF"))
        mark(39,10,5,5,1,45)
    else
        for angle=0,120,60 do mark(16,21,24,3,2,angle) end
        mark(24,18,8,8,2,45)
        mark(41,9,4,4,1,45)
    end
end

    local UIS=game:GetService("UserInputService")
    local player=game:GetService("Players").LocalPlayer
    local W,H=758,482
    local gui=make("ScreenGui",nil,{Name="PollenixTDS",ResetOnSpawn=false,IgnoreGuiInset=true,
        DisplayOrder=80,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
    pcall(function() gui.Parent=(gethui and gethui()) or game:GetService("CoreGui") end)
    if not gui.Parent then gui.Parent=player:WaitForChild("PlayerGui") end
    local win=rect(gui,0,0,W,H,bg,17)
    win.Name="VesperTDS"
    win.Active=true
    win.AnchorPoint=Vector2.new(.5,.5)
    win.Position=UDim2.fromScale(.5,.5)
    make("UIStroke",win,{Color=rgb("3A3751"),Thickness=1})
    local scale=make("UIScale",win,{Scale=1})
    local links={}
    local function connect(signal,fn) table.insert(links,signal:Connect(fn)) end
    local function resize()
        local v=gui.AbsoluteSize
        scale.Scale=math.clamp(math.min((v.X-24)/W,(v.Y-24)/H),.35,1)
        win.Position=UDim2.fromScale(.5,.5)
    end
    resize()
    connect(gui:GetPropertyChangedSignal("AbsoluteSize"),resize)
    local bar=rect(win,0,0,166,H,rail,17)
    rect(bar,148,0,18,H,rail)
    rect(bar,165,0,1,H,rgb("302E45"))
    for i,angle in ipairs({21,-21,21,-21}) do
        local m=rect(bar,17+(i-1)*7,23,5,21,(i==2 or i==3) and ink or accent,2)
        m.Rotation=angle
    end
    rect(bar,27,17,6,6,rgb("FFDB99"),1).Rotation=45
    text(bar,52,16,107,30,"Vesper",21,ink,true)
    text(bar,18,56,143,18,"TOWER DEFENSE",11,muted,true)
    local header=rect(win,166,0,W-166,63,bg)
    header.BackgroundTransparency=1
    header.Active=true
    local title=text(header,22,10,300,42,"Overview",21,ink,true)
    local phase=text(header,315,14,177,34,"",12,mint,true)
    phase.TextXAlignment=Enum.TextXAlignment.Right
    local restore=button(gui,14,100,86,32,"Vesper",function(b) b.Visible=false win.Visible=true end,true)
    restore.Visible=false
    button(header,505,16,30,30,"−",function() win.Visible=false restore.Visible=true end)
    button(header,540,16,30,30,"×",a.close)
    local function pointer(i)
        return i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch
    end
    local drag,origin,start
    header.InputBegan:Connect(function(i)
        if pointer(i) then drag,origin,start=i,i.Position,win.AbsolutePosition+win.AbsoluteSize/2 end
    end)
    connect(UIS.InputChanged,function(i)
        if drag and (i==drag or i.UserInputType==Enum.UserInputType.MouseMovement) then
            local delta=i.Position-origin
            local v=gui.AbsoluteSize
            local half=win.AbsoluteSize/2
            win.Position=off(math.clamp(start.X+delta.X,half.X,math.max(half.X,v.X-half.X)),
                math.clamp(start.Y+delta.Y,half.Y,math.max(half.Y,v.Y-half.Y)))
        end
    end)
    connect(UIS.InputEnded,function(i) if i==drag or i.UserInputType==Enum.UserInputType.MouseButton1 then drag=nil end end)
    connect(UIS.InputBegan,function(i,used)
        if not used and not UIS:GetFocusedTextBox() and i.KeyCode==Enum.KeyCode.Semicolon then
            win.Visible=not win.Visible
            restore.Visible=false
        end
    end)
    local pages,nav,redraw={},{},{}
    local function selectPage(name)
        title.Text=name
        for k,p in pairs(pages) do
            p.Visible=k==name
            nav[k].BackgroundTransparency=k==name and 0 or 1
            nav[k].TextColor3=k==name and ink or muted
            nav[k].Mark.Visible=k==name
        end
    end
    local width=544
    local page,y
    local function tab(name,i)
        local b=button(bar,10,95+(i-1)*45,145,38,"     "..name,function() selectPage(name) end)
        b.TextXAlignment=Enum.TextXAlignment.Left
        b.BackgroundColor3=rgb("353050")
        local mark=rect(b,0,8,3,22,accent,2)
        mark.Name="Mark"
        nav[name]=b
        page=make("ScrollingFrame",win,{Name=name,Position=off(188,63),Size=off(556,401),BackgroundTransparency=1,
            BorderSizePixel=0,ScrollBarThickness=3,ScrollBarImageColor3=raised,CanvasSize=off(0,0),
            AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y})
        pages[name],y=page,0
    end
    rect(bar,17,380,130,1,rgb("343148"))
    text(bar,18,393,135,22,player.Name,13,ink,true)
    text(bar,18,416,135,18,"Solo  /  TDS",12,muted)
    text(bar,18,447,135,17,"[ ; ]   Show or hide",11,muted)
    local function row(h)
        local r=rect(page,0,y,width,h or 44,panel,9)
        y+= (h or 44)+6
        return r
    end
    local function group(s)
        if y>0 then y+=7 end
        text(page,1,y,width,22,s,11,accent,true)
        y+=27
    end
    local function info(h)
        local r=row(h)
        return wrap(text(r,13,3,width-26,h-6,"",13,muted))
    end
    local function action(s,fn,primary)
        local b=button(page,0,y,width,38,s,fn,primary)
        y+=44
        return b
    end
    local function bind(fn) table.insert(redraw,fn) fn() end
    local f=a.settings
    local function set(k,v) a.set(k,v) for _,fn in ipairs(redraw) do fn() end end
    local function toggle(label,key)
        local r=row()
        text(r,14,0,456,44,label,13,ink)
        local b=button(r,487,11,42,22,"",function() set(key,not f[key]) end)
        local thumb=rect(b,3,3,16,16,ink,8)
        bind(function()
            b.BackgroundColor3=f[key] and accent or rgb("45425A")
            thumb.Position=off(f[key] and 23 or 3,3)
            thumb.BackgroundColor3=f[key] and bg or ink
        end)
    end
    local function choice(label,key,values)
        local r=row()
        local left = #values>3 and 90 or 182
        text(r,14,0,left-18,44,label,13)
        local w=math.floor((532-left)/#values)
        for i,v in ipairs(values) do
            local b=button(r,left+(i-1)*w,7,w-4,30,v:sub(1,1):upper()..v:sub(2),function() set(key,v) end)
            b.TextSize=#values>3 and 11 or 12
            bind(function()
                b.BackgroundColor3=f[key]==v and rgb("463D6B") or panel
                b.TextColor3=f[key]==v and ink or muted
            end)
        end
    end
    local function input(label,key,hint,limit)
        local r=row()
        text(r,14,0,185,44,label,13)
        local subject=make("TextBox",r,{Position=off(limit and 412 or 201,7),Size=off(limit and 80 or 328,30),
            BackgroundColor3=raised,BorderSizePixel=0,Font=Enum.Font.GothamMedium,TextSize=13,TextColor3=ink,
            PlaceholderText=hint,PlaceholderColor3=muted,Text="",ClearTextOnFocus=false,TextTruncate=Enum.TextTruncate.AtEnd})
        round(subject,7)
        local function update()
            if subject:IsFocused() then return end
            subject.Text=key=="webhook" and (f[key]~="" and "Saved  ••••••••" or "") or tostring(f[key])
        end
        bind(update)
        if key=="webhook" then subject.Focused:Connect(function() subject.Text="" end) end
        subject.FocusLost:Connect(function()
            local value=subject.Text
            if limit then value=math.clamp(math.floor(tonumber(value) or f[key]),1,limit) end
            if key~="webhook" or value~="" then set(key,value) end
            update()
        end)
        if limit then
            for i,d in ipairs({-1,1}) do
                button(r,i==1 and 376 or 498,7,30,30,d<0 and "−" or "+",function() set(key,math.clamp(f[key]+d,1,limit)) end)
            end
        end
    end
    tab("Overview",1)
    local metrics={}
    for i,k in ipairs({"Coins / h","Gems / h","Wins / Losses"}) do
        local r=rect(page,(i-1)*184,0,176,68,panel,10)
        text(r,14,7,150,18,k,12,muted)
        metrics[i]=text(r,14,25,150,34,"—",21,({colors.Coins,colors.Gems,mint})[i],true)
    end
    y=75
    group("SOLO FARM")
    local selected=a.plans.get(f.goal) or a.plans.list[1]
    local borders={}
    local details=rect(page,0,y+90,width,81,panel,10)
    local loadout=text(details,14,6,516,23,"",13,ink,true)
    local confirmed, confirmedGoal
    local hint=wrap(text(details,14,28,516,46,"",13,muted))
    local function preview(p)
        selected=p
        for key,b in pairs(borders) do b.Transparency=key==p.key and 0 or 1 end
        loadout.Text=confirmedGoal==p.key and confirmed or p.towers
        hint.Text=p.hint
    end
    for i,p in ipairs(a.plans.list) do
        local card=rect(page,1+(i-1)*184,y,174,81,rgb("FFFFFF"),11,"TextButton")
        local tint=colors[p.key]
        gradient(card,tint:Lerp(bg,.75),panel,32)
        borders[p.key]=make("UIStroke",card,{Color=tint,Thickness=1.5,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
        icon(card,p.key,tint)
        text(card,56,8,105,29,p.title,16,tint,true)
        text(card,15,42,148,25,p.mode,13,ink)
        card.Activated:Connect(function() preview(p) end)
    end
    preview(selected)
    y+=180
    button(page,0,y,352,39,"Start solo farm",function() a.start(selected.key) end,true)
    button(page,360,y,184,39,"Stop farm",a.stop)
    y+=48
    local status=info(61)
    tab("Automation",2)
    group("STRATEGY")
    choice("Play every match","source",{"Off","Auto","Recorded"})
    input("Opening towers","opening","4",10)
    choice("Learning","learnMode",{"Learn","Best only","Explore"})
    group("LOBBY")
    toggle("Auto join solo","autoJoin")
    choice("Queue","joinMode",{"survival","hardcore"})
    toggle("Auto ready (map vote and match start)","autoReady")
    tab("Match",3)
    group("WAVES")
    toggle("Auto vote difficulty","autoDifficulty")
    choice("Vote","difficulty",{"Easy","Casual","Intermediate","Molten","Fallen"})
    toggle("Auto skip waves","autoSkip")
    input("Skip from wave","skipFrom","1",100)
    toggle("Max speed when already unlocked","maxSpeed")
    group("RESULT")
    choice("After match","afterGame",{"Nothing","Play again","New map"})
    tab("Recorder",4)
    group("STRATEGY LIBRARY")
    input("Strategy name","strategy","Enter a name")
    action("Start recording",a.record,true)
    action("Play saved strategy",a.play)
    action("Stop playback",a.stopPlay)
    local recordStatus=info(58)
    local saved=info(80)
    tab("Session",5)
    group("CURRENT SESSION")
    local run=info(62)
    action("Reset session stats",a.reset)
    group("LEARNED MAPS")
    local history=info(170)
    tab("Settings",6)
    group("GAME")
    toggle("Claim playtime rewards and achievements","autoClaim")
    toggle("Anti AFK","antiAfk")
    group("DISCORD")
    input("Webhook","webhook","Paste webhook URL")
    action("Send test message",a.test)
    action("Remove webhook",function() set("webhook","") end)
    group("TOOLS")
    action("Scan this game",a.scan)
    selectPage("Overview")
    local window={gui=gui}
    function window:refresh(data)
        for _,fn in ipairs(redraw) do fn() end
        if confirmed~=data.lineup or confirmedGoal~=f.goal then
            confirmed,confirmedGoal=data.lineup,f.goal
            preview(selected)
        end
        phase.Text=data.phase
        status.Text=data.status
        recordStatus.Text=data.status
        run.Text=data.session
        metrics[1].Text=data.coins
        metrics[2].Text=data.gems
        metrics[3].Text=data.results
        if data.saved then saved.Text=data.saved end
        if data.history then
            history.Text=data.history
            local _,lines=data.history:gsub("\n","")
            history.Parent.Size=off(width,math.max(170,(lines+1)*36))
            history.Size=off(width-26,history.Parent.Size.Y.Offset-6)
        end
    end
    function window:destroy()
        for _,c in ipairs(links) do c:Disconnect() end
        gui:Destroy()
    end
    return window
end
return UI
