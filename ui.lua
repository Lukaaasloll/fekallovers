-- ui.lua — KittySense menu (single draggable window), Macroware-style layout 1:1 <3
return function(req)
local Map, Cfg, Move, Core, Combat, A, State = req("map"), req("config"), req("movement"), req("core"), req("combat"), req("actions"), req("state")
local RoboBear = req("robobear")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")
local TPS = game:GetService("TeleportService")
local HttpSvc = game:GetService("HttpService")
local plr = Players.LocalPlayer

local fieldNames = {}
for n in pairs(Map.fields) do fieldNames[#fieldNames + 1] = n end
table.sort(fieldNames)

Cfg.flags = Cfg.flags or {}
local function flag(name, on) Cfg.flags[name] = on end
local PENDING = { "(pending)" }   -- dropdowns whose options we still need from you

----------------------------------------------------------------------
-- THEME
----------------------------------------------------------------------
local T = {
    panel = Color3.fromRGB(24,20,31), nav = Color3.fromRGB(28,23,36), panel2 = Color3.fromRGB(38,31,49),
    row = Color3.fromRGB(34,28,44), stroke = Color3.fromRGB(58,48,74), text = Color3.fromRGB(243,238,250),
    sub = Color3.fromRGB(168,156,184), accent = Color3.fromRGB(255,140,205), accent2 = Color3.fromRGB(190,150,255),
    on = Color3.fromRGB(255,140,205), off = Color3.fromRGB(60,52,74),
}
local FONT, FONTB = Enum.Font.GothamMedium, Enum.Font.GothamBold
local function corner(i,r) local c=Instance.new("UICorner"); c.CornerRadius=UDim.new(0,r or 10); c.Parent=i; return c end
local function stroke(i,col,th) local s=Instance.new("UIStroke"); s.Color=col or T.stroke; s.Thickness=th or 1; s.Parent=i; return s end
local function grad(i,c1,c2,rot) local g=Instance.new("UIGradient"); g.Color=ColorSequence.new(c1,c2); g.Rotation=rot or 0; g.Parent=i; return g end
local function make(class,props,parent) local x=Instance.new(class); for k,v in pairs(props or {}) do x[k]=v end; if parent then x.Parent=parent end; return x end

----------------------------------------------------------------------
-- ROOT
----------------------------------------------------------------------
local gui = make("ScreenGui",{Name="KittySense",ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,IgnoreGuiInset=true})
pcall(function() gui.Parent=(gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent=plr:WaitForChild("PlayerGui") end

local win = make("Frame",{Size=UDim2.fromOffset(600,440),Position=UDim2.new(0.5,-300,0.5,-220),BackgroundColor3=T.panel,BorderSizePixel=0},gui)
corner(win,16); local glow=stroke(win,T.accent,1.6); glow.Transparency=0.2

local topbar = make("Frame",{Size=UDim2.new(1,0,0,46),BackgroundTransparency=1},win)
make("TextLabel",{Size=UDim2.new(0,240,1,0),Position=UDim2.fromOffset(18,0),BackgroundTransparency=1,Text="KittySense \u{2661}",TextColor3=T.accent,Font=FONTB,TextSize=18,TextXAlignment=Enum.TextXAlignment.Left},topbar)
make("TextLabel",{Size=UDim2.new(0,240,1,0),Position=UDim2.new(1,-258,0,0),BackgroundTransparency=1,Text="press \u{016F} to hide",TextColor3=T.sub,Font=FONT,TextSize=12,TextXAlignment=Enum.TextXAlignment.Right},topbar)
do
    local dragging,sp,so
    topbar.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then dragging=true; sp=i.Position; so=win.Position end end)
    UIS.InputChanged:Connect(function(i) if dragging and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then local d=i.Position-sp; win.Position=UDim2.new(so.X.Scale,so.X.Offset+d.X,so.Y.Scale,so.Y.Offset+d.Y) end end)
    UIS.InputEnded:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then dragging=false end end)
end

----------------------------------------------------------------------
-- NAV
----------------------------------------------------------------------
local nav = make("Frame",{Size=UDim2.new(0,186,1,-56),Position=UDim2.fromOffset(10,50),BackgroundColor3=T.nav,BorderSizePixel=0},win)
corner(nav,12)
local card = make("Frame",{Size=UDim2.new(1,-16,0,58),Position=UDim2.fromOffset(8,8),BackgroundColor3=T.panel2,BorderSizePixel=0},nav)
corner(card,10); stroke(card,T.stroke)
local avH = make("Frame",{Size=UDim2.fromOffset(40,40),Position=UDim2.fromOffset(9,9),BackgroundColor3=T.accent,BorderSizePixel=0,ClipsDescendants=true},card)
corner(avH,20); grad(avH,T.accent,T.accent2,45)
make("ImageLabel",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Image="rbxthumb://type=AvatarHeadShot&id="..plr.UserId.."&w=150&h=150"},avH)
make("TextLabel",{Size=UDim2.new(1,-58,0,20),Position=UDim2.fromOffset(56,10),BackgroundTransparency=1,Text=plr.DisplayName,TextColor3=T.text,Font=FONTB,TextSize=14,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd},card)
make("TextLabel",{Size=UDim2.new(1,-58,0,16),Position=UDim2.fromOffset(56,31),BackgroundTransparency=1,Text="@"..plr.Name,TextColor3=T.accent,Font=FONT,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd},card)
local searchBox = make("TextBox",{Size=UDim2.new(1,-16,0,30),Position=UDim2.fromOffset(8,74),BackgroundColor3=T.row,PlaceholderText="Search",PlaceholderColor3=T.sub,Text="",TextColor3=T.text,Font=FONT,TextSize=13,BorderSizePixel=0,ClearTextOnFocus=false,TextXAlignment=Enum.TextXAlignment.Left},nav)
corner(searchBox,8); stroke(searchBox,T.stroke); make("UIPadding",{PaddingLeft=UDim.new(0,10)},searchBox)
local navScroll = make("ScrollingFrame",{Size=UDim2.new(1,-12,1,-142),Position=UDim2.fromOffset(6,112),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=2,ScrollBarImageColor3=T.stroke,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y},nav)
make("UIListLayout",{Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder},navScroll)
make("TextLabel",{Size=UDim2.new(1,-16,0,22),Position=UDim2.new(0,10,1,-26),BackgroundTransparency=1,Text="KittySense \u{2661} v1",TextColor3=T.sub,Font=FONT,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left},nav)

local header = make("TextLabel",{Size=UDim2.new(1,-220,0,30),Position=UDim2.fromOffset(208,52),BackgroundTransparency=1,Text="Home",TextColor3=T.text,Font=FONTB,TextSize=18,TextXAlignment=Enum.TextXAlignment.Left},win)

local pages, navItems = {}, {}
local function showPage(name) for n,p in pairs(pages) do p.Visible=(n==name) end header.Text=name end
local function setActive(rec)
    for _,it in ipairs(navItems) do it.btn.BackgroundColor3=T.nav; it.ico.TextColor3=T.sub; it.lbl.TextColor3=T.sub end
    rec.btn.BackgroundColor3=T.panel2; rec.ico.TextColor3=T.text; rec.lbl.TextColor3=T.text
end
local function addTab(name, icon)
    local btn=make("TextButton",{Size=UDim2.new(1,0,0,34),BackgroundColor3=T.nav,AutoButtonColor=false,Text="",BorderSizePixel=0},navScroll)
    corner(btn,9)
    local ico=make("TextLabel",{Size=UDim2.fromOffset(28,34),Position=UDim2.fromOffset(6,0),BackgroundTransparency=1,Text=icon,TextColor3=T.sub,Font=FONT,TextSize=15},btn)
    local lbl=make("TextLabel",{Size=UDim2.new(1,-38,1,0),Position=UDim2.fromOffset(36,0),BackgroundTransparency=1,Text=name,TextColor3=T.sub,Font=FONTB,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left},btn)
    local page=make("ScrollingFrame",{Size=UDim2.new(1,-216,1,-96),Position=UDim2.fromOffset(208,86),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=4,ScrollBarImageColor3=T.stroke,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,Visible=false},win)
    make("UIListLayout",{Padding=UDim.new(0,7),SortOrder=Enum.SortOrder.LayoutOrder},page)
    make("UIPadding",{PaddingRight=UDim.new(0,8),PaddingBottom=UDim.new(0,12)},page)
    pages[name]=page
    local rec={btn=btn,ico=ico,lbl=lbl,name=name}; navItems[#navItems+1]=rec
    btn.MouseButton1Click:Connect(function() setActive(rec); showPage(name) end)
    return page
end
searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    local q=searchBox.Text:lower()
    for _,it in ipairs(navItems) do it.btn.Visible=(q=="" or it.name:lower():find(q,1,true)~=nil) end
end)

----------------------------------------------------------------------
-- CONTROLS
----------------------------------------------------------------------
local function section(page,text) make("TextLabel",{Size=UDim2.new(1,0,0,20),BackgroundTransparency=1,Text=text:upper(),TextColor3=T.accent2,Font=FONTB,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left},page) end
local function baseRow(page,h)
    local r=make("Frame",{Size=UDim2.new(1,0,0,h or 38),BackgroundColor3=T.row,BorderSizePixel=0},page); corner(r,9); stroke(r,T.stroke)
    local t=make("TextLabel",{Name="t",Size=UDim2.new(1,-120,1,0),Position=UDim2.fromOffset(12,0),BackgroundTransparency=1,TextColor3=T.text,Font=FONT,TextSize=13,TextXAlignment=Enum.TextXAlignment.Left},r)
    return r,t
end
local function info(page,text) local _,t=baseRow(page); t.Text=text; t.TextColor3=T.sub; return t end
local function label(page,text) return make("TextLabel",{Size=UDim2.new(1,0,0,18),BackgroundTransparency=1,Text=text,TextColor3=T.sub,Font=FONT,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true},page) end
local function toggle(page,text,default,cb)
    local r,t=baseRow(page); t.Text=text
    local tr=make("Frame",{Size=UDim2.fromOffset(42,22),Position=UDim2.new(1,-54,0.5,-11),BackgroundColor3=default and T.on or T.off,BorderSizePixel=0},r); corner(tr,11)
    local dot=make("Frame",{Size=UDim2.fromOffset(16,16),Position=default and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8),BackgroundColor3=Color3.fromRGB(255,255,255),BorderSizePixel=0},tr); corner(dot,8)
    local st=default or false
    make("TextButton",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text=""},r).MouseButton1Click:Connect(function()
        st=not st
        Tween:Create(tr,TweenInfo.new(0.15),{BackgroundColor3=st and T.on or T.off}):Play()
        Tween:Create(dot,TweenInfo.new(0.15),{Position=st and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8)}):Play()
        if cb then task.spawn(cb,st) end
    end)
    return r
end
local function slider(page,text,min,max,default,cb)
    local r,t=baseRow(page,48); t.Text=text
    local val=make("TextLabel",{Size=UDim2.fromOffset(60,18),Position=UDim2.new(1,-72,0,6),BackgroundTransparency=1,Text=tostring(default),TextColor3=T.accent,Font=FONTB,TextSize=12,TextXAlignment=Enum.TextXAlignment.Right},r)
    local bar=make("Frame",{Size=UDim2.new(1,-24,0,6),Position=UDim2.new(0,12,1,-14),BackgroundColor3=T.off,BorderSizePixel=0},r); corner(bar,3)
    local fill=make("Frame",{Size=UDim2.new((default-min)/(max-min),0,1,0),BackgroundColor3=T.accent,BorderSizePixel=0},bar); corner(fill,3); grad(fill,T.accent2,T.accent,0)
    local drag=false
    local function set(px) local rel=math.clamp((px-bar.AbsolutePosition.X)/bar.AbsoluteSize.X,0,1); local v=math.floor(min+(max-min)*rel+0.5); fill.Size=UDim2.new((v-min)/(max-min),0,1,0); val.Text=tostring(v); if cb then task.spawn(cb,v) end end
    local b=make("TextButton",{Size=UDim2.new(1,0,0,20),Position=UDim2.new(0,0,1,-20),BackgroundTransparency=1,Text=""},r)
    b.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then drag=true; set(i.Position.X) end end)
    b.InputEnded:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then drag=false end end)
    UIS.InputChanged:Connect(function(i) if drag and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then set(i.Position.X) end end)
    return r
end
local function dropdown(page,text,values,default,cb)
    local r,t=baseRow(page); t.Text=text
    local box=make("TextButton",{Size=UDim2.fromOffset(140,26),Position=UDim2.new(1,-152,0.5,-13),BackgroundColor3=T.panel2,Text=tostring(default or values[1] or ""),TextColor3=T.text,Font=FONT,TextSize=12,BorderSizePixel=0,AutoButtonColor=false},r)
    corner(box,7); stroke(box,T.stroke)
    local list=make("Frame",{Size=UDim2.new(1,0,0,0),Position=UDim2.new(0,0,1,42),BackgroundColor3=T.panel2,BorderSizePixel=0,Visible=false,ClipsDescendants=true,ZIndex=5},r); corner(list,7); stroke(list,T.stroke); make("UIListLayout",{},list)
    for _,v in ipairs(values) do
        local o=make("TextButton",{Size=UDim2.new(1,0,0,26),BackgroundColor3=T.panel2,Text=tostring(v),TextColor3=T.sub,Font=FONT,TextSize=12,BorderSizePixel=0,ZIndex=6},list)
        o.MouseButton1Click:Connect(function() box.Text=tostring(v); list.Visible=false; r.Size=UDim2.new(1,0,0,38); if cb then task.spawn(cb,v) end end)
    end
    local open=false
    box.MouseButton1Click:Connect(function() open=not open; list.Visible=open; r.Size=open and UDim2.new(1,0,0,38+math.min(#values,6)*26+6) or UDim2.new(1,0,0,38) end)
    return r
end
local function button(page,text,cb)
    local r=make("TextButton",{Size=UDim2.new(1,0,0,36),BackgroundColor3=T.accent,Text=text,TextColor3=Color3.fromRGB(40,25,50),Font=FONTB,TextSize=13,BorderSizePixel=0,AutoButtonColor=true},page)
    corner(r,9); grad(r,T.accent2,T.accent,15)
    r.MouseButton1Click:Connect(function() if cb then task.spawn(cb) end end)
    return r
end
local function input(page,text,default,cb)
    local r,t=baseRow(page); t.Text=text
    local box=make("TextBox",{Size=UDim2.fromOffset(110,26),Position=UDim2.new(1,-122,0.5,-13),BackgroundColor3=T.panel2,Text=tostring(default or ""),TextColor3=T.text,Font=FONT,TextSize=12,BorderSizePixel=0,ClearTextOnFocus=false},r)
    corner(box,7); stroke(box,T.stroke)
    box.FocusLost:Connect(function() if cb then task.spawn(cb,box.Text) end end)
    return r
end
-- flag toggle shorthand (stores to Cfg.flags[key])
local function ft(page,text,key,default) if default then Cfg.flags[key]=(Cfg.flags[key]~=false) end return toggle(page,text,default or Cfg.flags[key] or false,function(on) flag(key,on) end) end

----------------------------------------------------------------------
-- TABS (1:1 structure from the Macroware screenshots)
----------------------------------------------------------------------
-- HOME
local pHome=addTab("Home","🏠")
section(pHome,"KittySense")
info(pHome,"made with love \u{2661}")
button(pHome,"Redeem Codes",function() A.redeemAll() end)
toggle(pHome,"Auto Farm",false,function(on) Core.toggle(on) end)
local lTask=info(pHome,"Current Task: Stopped")
info(pHome,"Script version: KittySense v1")
section(pHome,"Stats Tracker")
local lUp=info(pHome,"Uptime: 00:00:00")
local lPollen=info(pHome,"Pollen: ? / ?")
local lField=info(pHome,"Field: "..tostring(Cfg.field))
section(pHome,"Boss Timers")
info(pHome,"Commando Chick: \u{2014}"); info(pHome,"Coconut Crab: \u{2014}"); info(pHome,"Tunnel Bear: \u{2014}"); info(pHome,"Stump Snail: \u{2014}"); info(pHome,"King Beetle: \u{2014}")
local t0=os.clock()
task.spawn(function()
    while lUp.Parent do
        local s=math.floor(os.clock()-t0)
        lUp.Text=("Uptime: %02d:%02d:%02d"):format(math.floor(s/3600),math.floor(s/60)%60,s%60)
        lTask.Text="Current Task: "..(Core.running and "Farming" or "Stopped")
        local c,m=State.pollen(); lPollen.Text=("Pollen: %s / %s"):format(tostring(c or "?"),tostring(m or "?"))
        lField.Text="Field: "..tostring(Cfg.field)
        task.wait(1)
    end
end)

-- TELEPORTS
local pTp=addTab("Teleports","📍")
section(pTp,"Teleports")
dropdown(pTp,"Fields",fieldNames,nil,function(v) local f=Map.fields[v]; if f then Cfg.field=v; Move.tweenTo(f.pos) end end)
dropdown(pTp,"NPCs",PENDING,nil,nil)      -- need option list + positions
dropdown(pTp,"Toys",PENDING,nil,nil)      -- need option list + positions
dropdown(pTp,"Shops",PENDING,nil,nil)     -- need option list + positions

-- AUTO PROGRESSION
local pProg=addTab("Auto Progression","▶️")
section(pProg,"Auto Progression")
ft(pProg,"Auto Progression","autoprog")
dropdown(pProg,"Route",PENDING,nil,nil)   -- need route options
info(pProg,"Task: None.")

-- AUTO FARM
local pFarm=addTab("Auto Farm","🌻")
section(pFarm,"Auto Farm")
dropdown(pFarm,"Farming Field",fieldNames,Cfg.field,function(v) Cfg.field=v end)
toggle(pFarm,"Auto Farm",false,function(on) Core.toggle(on) end)
ft(pFarm,"Auto Dig","autodig",true)
toggle(pFarm,"Auto Sprinkler",Cfg.useSprinkler,function(on) Cfg.useSprinkler=on end)
ft(pFarm,"Ignore Honey Token","ignorehoney")
ft(pFarm,"Farm Bubbles","farmbubbles")
ft(pFarm,"Farm Fuzzy Bombs","fuzzybombs")
ft(pFarm,"Farm Puppy Ball","puppyball")
ft(pFarm,"Farm Under Clouds","underclouds")
ft(pFarm,"Farm Under Balloons","underballoons")
ft(pFarm,"Farm Showers","showers")
ft(pFarm,"Farm Coconuts","coconuts")
ft(pFarm,"Farm Coconut Combo","coconutcombo")
dropdown(pFarm,"Showers/Coconuts Method",PENDING,nil,nil)
ft(pFarm,"Farm Mythic Meteor Showers","meteor")
ft(pFarm,"Farm Duped Tokens","duped")
ft(pFarm,"Allow All Duped Tokens","allduped")
ft(pFarm,"Farm Sprouts","sprouts")
ft(pFarm,"Farm Leaves","leaves")
ft(pFarm,"Farm Boosted Fields","boostedfields")
dropdown(pFarm,"Farmable Boosted Field",fieldNames,nil,nil)
ft(pFarm,"Smart Precise Crosshair","smartcross")
dropdown(pFarm,"Smart Crosshair Farm",PENDING,nil,nil)
ft(pFarm,"Auto Triangulate","triangulate")
dropdown(pFarm,"Follow Player",PENDING,nil,nil)
section(pFarm,"Farming")
ft(pFarm,"Farm Fireflies","fireflies")
section(pFarm,"Badges")
ft(pFarm,"Farm Badges","farmbadges")
dropdown(pFarm,"Badge Level",PENDING,nil,nil)
dropdown(pFarm,"Priority",PENDING,nil,nil)
info(pFarm,"Farming Badge: None")
section(pFarm,"Puffshrooms")
ft(pFarm,"Farm Puffshrooms","puffshrooms")
ft(pFarm,"Maintain 100x Blessing","blessing100")
input(pFarm,"Minimum Level","1",function(v) Cfg.flags.puffMin=tonumber(v) end)
input(pFarm,"Maximum Level","16",function(v) Cfg.flags.puffMax=tonumber(v) end)
dropdown(pFarm,"Level Priority",PENDING,nil,nil)
dropdown(pFarm,"Rarity Priority",PENDING,nil,nil)
section(pFarm,"Auto Face")
ft(pFarm,"Face Field Center","facecenter")
ft(pFarm,"Face Golden Balloons","facegolden")
ft(pFarm,"Face Balloons During Tidal Surge","facetidal")
ft(pFarm,"Face Bubbles","facebubbles")
ft(pFarm,"Face Flames","faceflames")

-- AUTO QUEST
local pQ=addTab("Auto Quest","📜")
section(pQ,"Status")
info(pQ,"Quest: None")
section(pQ,"Auto Quest")
ft(pQ,"Auto Quests","autoquests")
ft(pQ,"Auto Repeatable Quests","repeatquests")
ft(pQ,"Accept All Quests","acceptall")
ft(pQ,"Only Accept From Enabled NPCs","onlyenablednpc")
dropdown(pQ,"Quest Type",PENDING,nil,nil)
for _,q in ipairs({"Black Bear","Brown Bear","Mother Bear","Panda Bear","Science Bear","Polar Bear","Spirit Bear","Bucko Bee","Riley Bee","Honey Bee","Dapper Bear","Onett With Stickers"}) do
    ft(pQ,q.." Quests","quest_"..q)
end
section(pQ,"Auto Quest Priority")
dropdown(pQ,"NPC",PENDING,nil,nil)
input(pQ,"Priority","1",function(v) Cfg.flags.questPriority=tonumber(v) end)
section(pQ,"Auto Quest Tasks")
for _,t in ipairs({"Farm Blooms","Collect Pollen","Defeat Monsters","Kill Ants","Feed Bees","Use Toys","Use Items","Do Memory Match Quests","Donate To Wind Shrine","Collect Goo"}) do
    ft(pQ,t,"qtask_"..t)
end
dropdown(pQ,"Farm Goo Method",PENDING,nil,nil)
section(pQ,"Best Fields")
dropdown(pQ,"Best Blue Pollen Field",fieldNames,nil,nil)
dropdown(pQ,"Best Red Pollen Field",fieldNames,nil,nil)
dropdown(pQ,"Best White Pollen Field",fieldNames,nil,nil)

-- AUTO PLANTERS
local pPl=addTab("Auto Planters","🪴")
section(pPl,"Auto Planters")
ft(pPl,"Auto Planters","autoplanters")
dropdown(pPl,"Hive Color",{"Blue","Red","White"},Cfg.hiveColor,function(v) Cfg.hiveColor=v end)
section(pPl,"Active Planters")
info(pPl,"1: \u{2014}"); info(pPl,"2: \u{2014}"); info(pPl,"3: \u{2014}")
section(pPl,"Nectar Settings")
dropdown(pPl,"Presets",PENDING,nil,nil)
local nectars={{"Satisfying",3,80},{"Comforting",1,70},{"Invigorating",5,40},{"Motivating",2,80},{"Refreshing",4,80}}
for _,n in ipairs(nectars) do
    ft(pPl,"Farm "..n[1].." Nectar","nectar_"..n[1])
    slider(pPl,n[1].." Priority",1,10,n[2],function(v) Cfg.flags["prio_"..n[1]]=v end)
    slider(pPl,n[1].." Min %",0,100,n[3],function(v) Cfg.flags["min_"..n[1]]=v end)
end
section(pPl,"Other Settings")
dropdown(pPl,"Allowed Planters",PENDING,nil,nil)
dropdown(pPl,"Allowed Fields",fieldNames,nil,nil)
slider(pPl,"Harvest Every (hours)",0,24,4,function(v) Cfg.flags.harvestEvery=v end)
slider(pPl,"Harvest At (%)",0,100,95,function(v) Cfg.flags.harvestAt=v end)
ft(pPl,"Use Glitter After Planting","glitter")
button(pPl,"Collect Planters Now",function() for i=1,3 do A.collectPlanter(i) end end)

-- AUTO BLENDER
local pBl=addTab("Auto Blender","🧪")
section(pBl,"Blender Queue")
dropdown(pBl,"Queue",PENDING,nil,nil)
section(pBl,"Blend Material")
local blendMat=Cfg.flags.blendMat or "RedExtract"
dropdown(pBl,"Material",A.RECIPES,blendMat,function(v) blendMat=v; Cfg.flags.blendMat=v end)
input(pBl,"Material Quantity","1",function(v) Cfg.flags.blendQty=tonumber(v) or 1 end)
button(pBl,"Blend",function() A.blend(blendMat, Cfg.flags.blendQty or 1) end)
button(pBl,"Speed Up Order",function() A.blendSpeedUp() end)
section(pBl,"Auto Blender Settings")
ft(pBl,"Auto Blender","autoblender")
ft(pBl,"Use Tickets","blendtickets")
dropdown(pBl,"Quantity Method",PENDING,nil,nil)
ft(pBl,"Do Queue In Order","queueorder")

-- STICKERS
local pSt=addTab("Stickers","🏷️")
section(pSt,"Auto Sticker Stack")
ft(pSt,"Auto Stack","autostack")
dropdown(pSt,"Stack Method",PENDING,nil,nil)
input(pSt,"Add ignored sticker","",function(v) Cfg.flags.addIgnored=v end)
dropdown(pSt,"Ignored Stickers",PENDING,nil,nil)
section(pSt,"Auto Sticker Printer")
ft(pSt,"Auto Print","autoprint")
dropdown(pSt,"Egg",PENDING,nil,nil)
section(pSt,"Hidden Stickers")
ft(pSt,"Collect Hidden Stickers","hiddenstickers")

-- COMBAT (not in screenshots — best guess, confirm contents)
local pCombat=addTab("Combat","⚔️")
section(pCombat,"Auto Combat")
toggle(pCombat,"Enable Auto Kill",false,function(on) if on then Combat.start() else Combat.stop() end end)
section(pCombat,"Bosses")
for _,b in ipairs({"Tunnel Bear","King Beetle","Coconut Crab","Stump Snail","Commando Chick","Mondo Chick"}) do ft(pCombat,b,"boss_"..b) end
section(pCombat,"Monsters")
for _,m in ipairs({"Ladybug","Rhino Beetle","Spider","Mantis","Scorpion","Werewolf"}) do ft(pCombat,m,"mob_"..m) end
section(pCombat,"Robo Bear Challenge")
button(pCombat,"Start Robo Bear (auto-pick quest)",function() RoboBear.start() end)
button(pCombat,"Stop Robo Bear",function() RoboBear.stop() end)
label(pCombat,"Picks the higher-reward quest automatically; the farm collects the pollen.")

-- ITEMS (not in screenshots — best guess)
local pItems=addTab("Items","🎒")
section(pItems,"Auto Use")
for _,it in ipairs({"Gumdrops","Oil","Enzymes","Glue","Blue Extract","Red Extract","Super Smoothie","Tropical Drink"}) do ft(pItems,"Auto "..it,"item_"..it) end
label(pItems,"Not from your screenshots — send me this tab's real layout.")

-- HIVE (not in screenshots — best guess)
local pHive=addTab("Hive","🍯")
section(pHive,"Convert")
toggle(pHive,"Auto Convert",Cfg.autoConvert,function(on) Cfg.autoConvert=on end)
dropdown(pHive,"Convert Mode",{"Hive","Converter"},Cfg.convertMode,function(v) Cfg.convertMode=v end)
slider(pHive,"Convert at %",50,100,math.floor(Cfg.convertAt*100),function(v) Cfg.convertAt=v/100 end)
ft(pHive,"Auto Claim Hive","autohive")
section(pHive,"Hive")
ft(pHive,"Auto Royal Jelly","rj")
ft(pHive,"Auto Feed Bees","feed")
label(pHive,"Not from your screenshots — send me this tab's real layout.")

-- AMULETS (not in screenshots)
local pAm=addTab("Amulets","⭐")
ft(pAm,"Auto Amulet","autoamulet")
label(pAm,"Not from your screenshots — send me this tab's real layout.")

-- MISCELLANEOUS (not in screenshots — best guess)
local pMisc=addTab("Miscellaneous","🧰")
section(pMisc,"Boosts")
toggle(pMisc,"Auto Dispensers",Cfg.useDispensers,function(on) Cfg.useDispensers=on end)
button(pMisc,"Redeem All Codes",function() A.redeemAll() end)
section(pMisc,"Automation")
ft(pMisc,"Auto Reconnect","reconnect")
ft(pMisc,"Anti AFK","antiafk")
label(pMisc,"Not from your screenshots — send me this tab's real layout.")

-- SETTINGS (movement lives here for now)
local pSet=addTab("Settings","⚙️")
section(pSet,"Local Player Settings")
Cfg.flags.walkspeed=Cfg.flags.walkspeed or 16
local function setWalk(v) local c=plr.Character; local h=c and c:FindFirstChildOfClass("Humanoid"); if h then h.WalkSpeed=v end end
slider(pSet,"Walkspeed",16,70,Cfg.flags.walkspeed,function(v) Cfg.flags.walkspeed=v; setWalk(v) end)
slider(pSet,"Tween Speed",1,10,math.floor(Cfg.moveSpeed/10),function(v) Cfg.moveSpeed=v*10; Move.speed=v*10 end)  -- 1-10 scale (x10 = studs/s)
toggle(pSet,"Speed Hack",false,function(on) Cfg.flags.speedhack=on end)
-- keep walkspeed applied (survives respawn) while Speed Hack is on
task.spawn(function() while true do if Cfg.flags.speedhack then setWalk(Cfg.flags.walkspeed or 70) end task.wait(1) end end)
section(pSet,"Advanced")
slider(pSet,"Hover Height",0,15,Cfg.hoverY,function(v) Cfg.hoverY=v; Move.hoverY=v end)
slider(pSet,"Cruise Lift",10,250,Move.cruiseLift,function(v) Move.cruiseLift=v end)
toggle(pSet,"Noclip (during tween)",Cfg.noclip,function(on) Cfg.noclip=on; Move.noclip=on end)
section(pSet,"About")
label(pSet,"KittySense \u{2661} — your own Bee Swarm macro. Press \u{016F} to hide.")

-- WEBHOOK
local pWh=addTab("Webhook","🔗")
section(pWh,"Webhook")
for _,w in ipairs({"Shorten Numbers","Show Daily Honey","Show Honey Per Hour","Show Total Honey","Show Balloon","Show Nectars","Show Position on Leaderboards","Show Planters","Send on quest complete","Send on auto badge claim","Send Item Changes","Send on Auto Blender Complete","Send on Auto Progress Update"}) do
    ft(pWh,w,"wh_"..w)
end

-- UI
local pUI=addTab("UI","🖥️")
section(pUI,"Hide UI")
toggle(pUI,"Hide UI Button",false,function(on) win.Visible=not on end)
ft(pUI,"Hide Task Display","hidetasks")

-- CONFIG
local pCfg=addTab("Config","💾")
section(pCfg,"Save Config")
local cfgName="default"
input(pCfg,"Name","default",function(v) cfgName=v end)
button(pCfg,"Save Config",function()
    if writefile then pcall(function() writefile("KittySense_"..cfgName..".json", HttpSvc:JSONEncode({field=Cfg.field,convertAt=Cfg.convertAt,convertMode=Cfg.convertMode,moveSpeed=Cfg.moveSpeed,noclip=Cfg.noclip,flags=Cfg.flags})) end) end
end)
section(pCfg,"Load Config")
dropdown(pCfg,"Load Config",PENDING,nil,nil)

-- SERVER HOP
local pHop=addTab("Server Hop","☁️")
section(pHop,"Server Hop")
button(pHop,"Server Hop",function() pcall(function() TPS:Teleport(game.PlaceId, plr) end) end)
ft(pHop,"Continuous Hop","continuoushop")
slider(pHop,"Hop Delay (seconds)",0,120,15,function(v) Cfg.flags.hopDelay=v end)
dropdown(pHop,"Hop For:",PENDING,nil,nil)
label(pHop,"Server hop re-queues you into a fresh server.")

----------------------------------------------------------------------
-- INIT
----------------------------------------------------------------------
setActive(navItems[1]); showPage("Home")
UIS.InputBegan:Connect(function(i,gp) if gp then return end if i.KeyCode==Enum.KeyCode.Semicolon then win.Visible=not win.Visible end end)
return { gui=gui, win=win }
end
