-- ui.lua — KittySense menu (single draggable window), Macroware-style layout 1:1 <3
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local Map, Cfg, Move, Core, Combat, A, State = req("map"), req("config"), req("movement"), req("core"), req("combat"), req("actions"), req("state")
local RoboBear = req("robobear")
local Hive = req("hive")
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

----------------------------------------------------------------------
-- THEME
----------------------------------------------------------------------
-- calm palettes (low saturation, no glow, softened text). Switch live in Settings -> Theme.
local function hex(h) return Color3.fromRGB(tonumber(h:sub(1,2),16), tonumber(h:sub(3,4),16), tonumber(h:sub(5,6),16)) end
--            panel    nav      panel2   row      stroke   text     sub      accent   accent2  off
local THEMES = {
    ["Matcha"]        = {"1B1F1C","1E2320","2A312C","232925","2E3530","E6EAE4","8F988F","9CC3A5","7FA388","38403A"},
    ["Lavender mist"] = {"1D1E26","20212A","2C2D3A","25262F","30323F","E7E6EE","9493A6","B4A7E6","9A8FCB","3A3B4A"},
    ["Dusty rose"]    = {"1E1A20","221D24","2E272F","262027","332B34","EDE6EA","9E929A","D9A5B8","B98A9C","3D343E"},
    ["Honey milk"]    = {"1F1B17","231E1A","332B23","29231D","352D25","EEE7DD","A39788","E8C48A","C2A06E","3D342A"},
    ["Ocean calm"]    = {"171D20","1A2124","283236","1F272B","2B3539","E3EBEC","8E9EA2","8CC7C9","70A7A9","334045"},
    ["Peach cream"]   = {"1E1B1B","221E1E","322B2A","282323","342D2C","EFE7E3","A3958F","F0B49A","CC9580","3E3533"},
    ["Sky dusk"]      = {"181B24","1B1F29","2A2F3C","20242F","2D3240","E4E8F0","8F97A8","9DB7E8","7F98C8","353B4B"},
    ["Mono soft"]     = {"1A1A1B","1D1D1E","2D2D2F","232324","2F2F31","ECECEE","99999E","D9D9DC","B4B4B8","3A3A3D"},
    ["Mint frost"]    = {"191E1E","1C2222","2A3232","212828","2D3535","E5EDEA","90A19B","A6DCC6","86BBA5","344040"},
}
local THEME_NAMES = {"Matcha","Lavender mist","Dusty rose","Honey milk","Ocean calm","Peach cream","Sky dusk","Mono soft","Mint frost"}
local KEYS = {"panel","nav","panel2","row","stroke","text","sub","accent","accent2","off"}
local function palette(name)
    local t, src = {}, THEMES[name] or THEMES["Matcha"]
    for i, k in ipairs(KEYS) do t[k] = hex(src[i]) end
    t.on = t.accent
    return t
end
if not THEMES[Cfg.flags.theme or ""] then Cfg.flags.theme = "Matcha" end
local T = palette(Cfg.flags.theme)
local FONT, FONTB = Enum.Font.GothamMedium, Enum.Font.GothamBold
local function corner(i,r) local c=Instance.new("UICorner"); c.CornerRadius=UDim.new(0,r or 10); c.Parent=i; return c end
local function stroke(i,col,th) local s=Instance.new("UIStroke"); s.Color=col or T.stroke; s.Thickness=th or 1; s.Parent=i; return s end
local function grad(i,c1,c2,rot) local g=Instance.new("UIGradient"); g.Color=ColorSequence.new(c1,c2); g.Rotation=rot or 0; g.Parent=i; return g end
local function make(class,props,parent) local x=Instance.new(class); for k,v in pairs(props or {}) do x[k]=v end; if parent then x.Parent=parent end; return x end

----------------------------------------------------------------------
-- ROOT
----------------------------------------------------------------------
-- a reload must not leave the old menu behind (two menus = two sets of buttons on screen)
for _,root in ipairs({(gethui and gethui()) or nil, game:GetService("CoreGui"), plr:FindFirstChild("PlayerGui")}) do
    pcall(function() for _,g in ipairs(root:GetChildren()) do if g:IsA("ScreenGui") and (g.Name=="Pollenix" or g.Name=="KittySense") then g:Destroy() end end end)
end
local gui = make("ScreenGui",{Name="Pollenix",ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,IgnoreGuiInset=true})
do local sid=getgenv and getgenv().PollenixSID
    task.spawn(function() while gui.Parent do if getgenv and getgenv().PollenixSID~=sid then gui:Destroy() break end task.wait(2) end end) end
pcall(function() gui.Parent=(gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent=plr:WaitForChild("PlayerGui") end

local win = make("Frame",{Size=UDim2.fromOffset(600,440),Position=UDim2.new(0.5,-300,0.5,-220),BackgroundColor3=T.panel,BorderSizePixel=0},gui)
corner(win,16); stroke(win,T.stroke,1)

local topbar = make("Frame",{Size=UDim2.new(1,0,0,46),BackgroundTransparency=1},win)
make("TextLabel",{Size=UDim2.new(0,240,1,0),Position=UDim2.fromOffset(18,0),BackgroundTransparency=1,Text="\u{273F} Pollenix \u{273F}",TextColor3=T.accent,Font=FONTB,TextSize=18,TextXAlignment=Enum.TextXAlignment.Left},topbar)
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
make("TextLabel",{Size=UDim2.new(1,-16,0,22),Position=UDim2.new(0,10,1,-26),BackgroundTransparency=1,Text="\u{273F} Pollenix \u{273F} v1 \u{00B7} "..(tostring((getgenv and getgenv().PollenixHub and getgenv().PollenixHub.base) or (getgenv and getgenv().PollenixBase) or ""):match("/(%x%x%x%x%x%x%x)%x*/$") or "main"),TextColor3=T.sub,Font=FONT,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left},nav)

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
    make("UIListLayout",{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder},page)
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
local function info(page,text)
    if text=="" then  -- empty info rows were visual gaps; keep a small spacer instead
        return make("TextLabel",{Size=UDim2.new(1,0,0,2),BackgroundTransparency=1,Text=""},page)
    end
    local _,t=baseRow(page); t.Text=text; t.TextColor3=T.sub; return t
end
local function label(page,text) return make("TextLabel",{Size=UDim2.new(1,0,0,18),BackgroundTransparency=1,Text=text,TextColor3=T.sub,Font=FONT,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true},page) end
-- get (optional): a function returning the real state; the switch follows it live, so it never shows
-- OFF while the thing runs (Auto Farm started from elsewhere needed two clicks to stop - reported)
local function toggle(page,text,default,cb,get)
    local r,t=baseRow(page); t.Text=text
    if get then default=get() and true or false end
    local tr=make("Frame",{Size=UDim2.fromOffset(42,22),Position=UDim2.new(1,-54,0.5,-11),BackgroundColor3=default and T.on or T.off,BorderSizePixel=0},r); corner(tr,11)
    local dot=make("Frame",{Size=UDim2.fromOffset(16,16),Position=default and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8),BackgroundColor3=T.text,BorderSizePixel=0},tr); corner(dot,8)
    local st=default or false
    local function show(v)
        Tween:Create(tr,TweenInfo.new(0.15),{BackgroundColor3=v and T.on or T.off}):Play()
        Tween:Create(dot,TweenInfo.new(0.15),{Position=v and UDim2.new(1,-19,0.5,-8) or UDim2.new(0,3,0.5,-8)}):Play()
    end
    make("TextButton",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text=""},r).MouseButton1Click:Connect(function()
        st=not st
        show(st)
        if cb then task.spawn(cb,st) end
    end)
    if get then
        task.spawn(function()
            while r.Parent do
                local real=get() and true or false
                if real~=st then st=real; show(st) end
                task.wait(0.5)
            end
        end)
    end
    return r
end
local function slider(page,text,min,max,default,cb,get)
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
    if get then  -- follow the stored value (presets change it from code)
        task.spawn(function()
            while r.Parent do
                local v=tonumber(get())
                if v and not drag and val.Text~=tostring(v) then
                    v=math.clamp(v,min,max); val.Text=tostring(v); fill.Size=UDim2.new((v-min)/(max-min),0,1,0)
                end
                task.wait(0.5)
            end
        end)
    end
    return r
end
local function dropdown(page,text,values,default,cb)
    -- values: a list, or a function returning one (re-read every time the list opens)
    local function getVals() local v=(type(values)=="function") and values() or values; return (type(v)=="table" and #v>0) and v or {"None"} end
    local r,t=baseRow(page); t.Text=text; t.Size=UDim2.new(1,-170,0,38)
    r.ClipsDescendants=true
    local first=getVals()
    local box=make("TextButton",{Size=UDim2.fromOffset(150,26),Position=UDim2.new(1,-160,0,6),BackgroundColor3=T.panel2,Text=tostring(default or first[1] or ""),TextColor3=T.text,Font=FONT,TextSize=12,BorderSizePixel=0,AutoButtonColor=false,TextTruncate=Enum.TextTruncate.AtEnd},r)
    corner(box,7); stroke(box,T.stroke)
    local list=make("ScrollingFrame",{Size=UDim2.new(1,-16,0,28),Position=UDim2.fromOffset(8,42),BackgroundColor3=T.panel2,BorderSizePixel=0,Visible=false,
        ScrollBarThickness=3,ScrollBarImageColor3=T.stroke,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y},r)
    corner(list,7); make("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder},list)
    local open,shown=false,1
    local function setOpen(v)
        open=v; list.Visible=v
        r.Size=v and UDim2.new(1,0,0,38+shown*28+10) or UDim2.new(1,0,0,38)
    end
    local function build()
        for _,c in ipairs(list:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
        local vals=getVals()
        shown=math.min(#vals,6); list.Size=UDim2.new(1,-16,0,shown*28)
        for i,v in ipairs(vals) do
            local o=make("TextButton",{Size=UDim2.new(1,0,0,28),BackgroundColor3=T.panel2,BackgroundTransparency=1,Text=tostring(v),TextColor3=(box.Text==tostring(v)) and T.text or T.sub,Font=FONT,TextSize=12,BorderSizePixel=0,AutoButtonColor=false,LayoutOrder=i},list)
            o.MouseEnter:Connect(function() o.TextColor3=T.accent end)
            o.MouseLeave:Connect(function() o.TextColor3=(box.Text==tostring(v)) and T.text or T.sub end)
            o.MouseButton1Click:Connect(function() box.Text=tostring(v); setOpen(false); if cb then task.spawn(cb,v) end end)
        end
    end
    build()
    box.MouseButton1Click:Connect(function() if not open then build() end setOpen(not open) end)
    return r
end
-- multi-select: tick any number of values; the set lives in Cfg.flags[key] as { [value] = true }
local function multiselect(page,text,values,key,cb)
    local function getVals() local v=(type(values)=="function") and values() or values; return (type(v)=="table" and #v>0) and v or {"None"} end
    if type(Cfg.flags[key])~="table" then Cfg.flags[key]={} end
    local sel=Cfg.flags[key]
    local r,t=baseRow(page); t.Text=text; t.Size=UDim2.new(1,-170,0,38)
    r.ClipsDescendants=true
    local box=make("TextButton",{Size=UDim2.fromOffset(150,26),Position=UDim2.new(1,-160,0,6),BackgroundColor3=T.panel2,Text="",TextColor3=T.text,Font=FONT,TextSize=12,BorderSizePixel=0,AutoButtonColor=false,TextTruncate=Enum.TextTruncate.AtEnd},r)
    corner(box,7); stroke(box,T.stroke)
    local function summary()
        local vals,n,last=getVals(),0,nil
        for _,v in ipairs(vals) do if sel[v] then n=n+1; last=v end end
        box.Text=(n==0 and "None") or (n==#vals and "All ("..n..")") or (n==1 and tostring(last)) or (n.." selected")
    end
    local list=make("ScrollingFrame",{Size=UDim2.new(1,-16,0,28),Position=UDim2.fromOffset(8,42),BackgroundColor3=T.panel2,BorderSizePixel=0,Visible=false,
        ScrollBarThickness=3,ScrollBarImageColor3=T.stroke,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y},r)
    corner(list,7); make("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder},list)
    local open,shown=false,1
    local function setOpen(v)
        open=v; list.Visible=v
        r.Size=v and UDim2.new(1,0,0,38+shown*28+10) or UDim2.new(1,0,0,38)
    end
    local build
    local function item(label,order,isOn,onClick)
        local o=make("TextButton",{Size=UDim2.new(1,0,0,28),BackgroundTransparency=1,Text=(isOn and "\u{2713}  " or "     ")..label,TextColor3=isOn and T.text or T.sub,Font=FONT,TextSize=12,BorderSizePixel=0,AutoButtonColor=false,TextXAlignment=Enum.TextXAlignment.Left,LayoutOrder=order},list)
        make("UIPadding",{PaddingLeft=UDim.new(0,10)},o)
        o.MouseEnter:Connect(function() o.TextColor3=T.accent end)
        o.MouseLeave:Connect(function() o.TextColor3=isOn and T.text or T.sub end)
        o.MouseButton1Click:Connect(onClick)
    end
    build=function()
        for _,c in ipairs(list:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
        local vals=getVals()
        shown=math.min(#vals+2,7); list.Size=UDim2.new(1,-16,0,shown*28)
        item("Select All",0,false,function() for _,v in ipairs(vals) do sel[v]=true end summary(); build(); if cb then task.spawn(cb,sel) end end)
        item("Clear",1,false,function() for k in pairs(sel) do sel[k]=nil end summary(); build(); if cb then task.spawn(cb,sel) end end)
        for i,v in ipairs(vals) do
            item(tostring(v),i+1,sel[v]==true,function() sel[v]=(not sel[v]) or nil; summary(); build(); if cb then task.spawn(cb,sel) end end)
        end
        if open then setOpen(true) end
    end
    summary(); build()
    box.MouseButton1Click:Connect(function() if not open then build() end setOpen(not open) end)
    return r
end
local function button(page,text,cb)
    -- calm button: soft surface + accent text instead of a bright filled gradient
    local r=make("TextButton",{Size=UDim2.new(1,0,0,36),BackgroundColor3=T.panel2,Text=text,TextColor3=T.accent,Font=FONTB,TextSize=13,BorderSizePixel=0,AutoButtonColor=true},page)
    corner(r,9); stroke(r,T.stroke)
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
-- both follow Cfg.flags live (presets / quests flip flags from code, the switch must show it)
local function ft(page,text,key,default) if default then Cfg.flags[key]=(Cfg.flags[key]~=false) end return toggle(page,text,default or Cfg.flags[key] or false,function(on) flag(key,on) end,function() return Cfg.flags[key] end) end
-- the slider's value is stored right away (before, nothing was stored until you dragged it, so the
-- code used its own fallback instead of the number shown)
local function fs(page,text,min,max,def,key)
    if Cfg.flags[key]==nil then Cfg.flags[key]=def end
    return slider(page,text,min,max,tonumber(Cfg.flags[key]) or def,function(v) Cfg.flags[key]=v end,function() return Cfg.flags[key] end)
end
-- shows the saved value (it showed the default, so a saved webhook URL looked empty after a restart)
local function fi(page,text,def,key) local cur=Cfg.flags[key]; return input(page,text,(cur~=nil and cur~="") and cur or def,function(v) local n=tonumber(v); Cfg.flags[key]=(n and #tostring(v)<=15) and n or v end) end  -- long ids (Discord) stay text
local function fd(page,text,vals,def,key) return dropdown(page,text,vals,def,function(v) Cfg.flags[key]=v end) end

----------------------------------------------------------------------
-- TABS (1:1 structure from the Macroware screenshots)
----------------------------------------------------------------------
-- HOME
local pHome=addTab("Home","🏠")
section(pHome,"Pollenix")
info(pHome,"made with love \u{2661}")
local lNow=info(pHome,"Now: idle")
local lErr=info(pHome,"Last error: none")
local lKills=info(pHome,"Kills this session: none")
task.spawn(function()
    while lNow.Parent do
        local now="idle"
        if Combat.busy then now="fighting "..tostring(Combat.fightName or "a monster")
        elseif Core.roboRound then now="Robo Bear round"
        elseif Core.converting then now="converting honey"
        elseif Core.paused then now="fetching something"
        elseif Core.running then now="farming "..tostring(Combat.fieldOverride or Core.questField or Cfg.field or "")
        end
        lNow.Text="Now: "..now
        local e=Core.lastError
        if Combat.lastError and (not e or Combat.lastError>e) then e=Combat.lastError end
        lErr.Text="Last error: "..(e and e:sub(1,90) or "none")
        local ks={}
        for n,c in pairs(Combat.kills or {}) do ks[#ks+1]=n.." "..c end
        lKills.Text="Kills this session: "..(#ks>0 and table.concat(ks,", ") or "none")
        task.wait(1)
    end
end)
section(pHome,"Session Stats")
local Stats; pcall(function() Stats=req("sessionstats") end)
local statLbl=label(pHome,"\u{2014}"); statLbl.Size=UDim2.new(1,0,0,0); statLbl.AutomaticSize=Enum.AutomaticSize.Y
task.spawn(function()
    while statLbl.Parent do
        if Stats and statLbl.Visible then pcall(function() statLbl.Text=table.concat(Stats.lines(),"\n") end) end
        task.wait(5)
    end
end)
button(pHome,"Reset Session Stats",function() if Stats then Stats.reset() end end)
ft(pHome,"Send Stats to Discord (SSB bot)","statsDiscord")
fs(pHome,"Stats every (minutes)",5,240,60,"statsEvery")
ft(pHome,"Resume Farm After Rejoin","resumefarm",true)
info(pHome,"After a crash/kick the SSB bot rejoins your private server; the farm then starts again by itself.")
button(pHome,"Redeem Codes",function() A.redeemAll() end)
-- Stop Everything: a pause switch. ON = every feature off and all movement blocked (the speed hack,
-- walk/tween speed and the safety/cosmetic settings stay as they are); OFF = everything you had on comes back.
-- While stopped nothing is auto-saved, so the stop never overwrites your config.
local STOP_KEEP={speedhack=true,autosave=true,hidename=true,anonmode=true,hidefx=true,hidetokens=true,savecpu=true,
    reconnect=true,reconnectPublic=true,resumefarm=true,statsDiscord=true}
local stopBackup
toggle(pHome,"Stop Everything",false,function(on)
    if on then
        if Core.stopped then return end
        stopBackup={farm=Core.farmOn,flags={}}
        for k,v in pairs(Cfg.flags) do
            if v==true and not STOP_KEEP[k] and k~="_farmWasOn" then stopBackup.flags[k]=true; Cfg.flags[k]=false end
        end
        Core.stopped=true
        Move.halt(true)
        Core.toggle(false); Combat.stop(); RoboBear.stop()
        Core.paused=false; Core.converting=false
        pcall(function()
            local c=plr.Character; local r=c and c:FindFirstChild("HumanoidRootPart")
            if r then for _,n in ipairs({"KSHold","KSMove"}) do local h=r:FindFirstChild(n); if h then h:Destroy() end end end
            local hum=c and c:FindFirstChildOfClass("Humanoid"); if hum and r then hum:MoveTo(r.Position) end
        end)
    else
        if not Core.stopped then return end
        Core.stopped=false
        Move.halt(false)
        if stopBackup then
            for k in pairs(stopBackup.flags) do Cfg.flags[k]=true end
            if stopBackup.farm then Core.toggle(true) end
        end
        stopBackup=nil
    end
end,function() return Core.stopped end)
info(pHome,"Script version: Pollenix v1 ("..(tostring((getgenv and getgenv().PollenixHub and getgenv().PollenixHub.base) or getgenv().PollenixBase or ""):match("/(%x%x%x%x%x%x%x)%x*/$") or "main")..")")
local lTask=info(pHome,"Current Task: Stopped")
local bFavor
bFavor=button(pHome,"Check Windy Favor",function()
    local st=Hive.stats(0)
    local wf=st and st.WindShrine and st.WindShrine.WindyFavor
    bFavor.Text=wf and ("Windy Favor: "..tostring(wf)) or "Windy Favor: ?"
    task.delay(6,function() bFavor.Text="Check Windy Favor" end)
end)
section(pHome,"Stats Tracker")
local lUp=info(pHome,"Uptime: 00:00:00")
local lSrv=info(pHome,"Server Uptime: 00:00:00")
local lDaily=info(pHome,"Daily Honey: ?")
local lHourly=info(pHome,"Hourly Honey: ?")
section(pHome,"Boss Timers")
-- {label, spawner key in stats.MonsterTimes, respawn cooldown in seconds}
local BOSSES={{"Commando Chick","Commando Chick",1800},{"Coconut Crab","CoconutCrab",129600},{"Tunnel Bear","TunnelBear",172800},{"Stump Snail","StumpSnail",345600},{"King Beetle","King Beetle Cave",86400}}
local lBoss={}
for _,b in ipairs(BOSSES) do lBoss[b[1]]=info(pHome,b[1]..": \u{2014}") end
section(pHome,"Debug")
local lDbgId
local t0=os.clock()
local function hms(s) s=math.floor(s) return ("%02d:%02d:%02d"):format(math.floor(s/3600),math.floor(s/60)%60,s%60) end
button(pHome,"Upload Debug Info",function()
    local out={}
    local ok,ex=pcall(function() return identifyexecutor and identifyexecutor() or "unknown" end)
    out[#out+1]="Executor: "..tostring(ok and ex or "unknown")
    out[#out+1]="Uptime: "..hms(os.clock()-t0).." | Farming: "..tostring(Core.running).." | Field: "..tostring(Cfg.field)
    pcall(function() out[#out+1]="Config: "..HttpSvc:JSONEncode(Cfg) end)
    pcall(function()
        local hist=game:GetService("LogService"):GetLogHistory()
        out[#out+1]="--- last console messages ---"
        for i=math.max(1,#hist-30),#hist do out[#out+1]=hist[i].message end
    end)
    local txt=table.concat(out,"\n")
    local f=setclipboard or toclipboard or writeclipboard
    if f then pcall(f,txt); lDbgId.Text="ID: Copied to clipboard" else lDbgId.Text="ID: Clipboard not supported" end
end)
lDbgId=info(pHome,"ID: Waiting for upload..")
info(pHome,"Data Uploaded:")
info(pHome,"\u{2192} Executor Name")
info(pHome,"\u{2192} Console messages")
info(pHome,"\u{2192} Config currently in memory")
info(pHome,"\u{2192} Script State (uptime, etc)")
local function shortN(n) n=tonumber(n); if not n then return "?" end local u={"","K","M","B","T","Qa"} local i=1 while n>=1000 and i<#u do n=n/1000 i=i+1 end return (i==1 and tostring(math.floor(n)) or string.format("%.2f%s",n,u[i])) end
-- boss timer: last kill time (stats.MonsterTimes) + respawn cooldown; spawner label as fallback
local function bossTimer(b)
    local st=Hive.stats(30)
    local mt=st and st.MonsterTimes
    local last=mt and tonumber(mt[b[2]])
    if last then
        local rem=last+b[3]-os.time()
        if rem<=0 then return "Ready" end
        return hms(rem)
    end
    local ms=workspace:FindFirstChild("MonsterSpawners")
    local sp=ms and ms:FindFirstChild(b[2])
    if sp then
        for _,d in ipairs(sp:GetDescendants()) do
            if d:IsA("TextLabel") and d.Name=="TimerLabel" then
                local t=d.Text:match("(%d+:%d+:%d+)") or d.Text:match("(%d+:%d+)")
                if d.Visible and t then return t end
            end
        end
        return "Ready"
    end
end
task.spawn(function()
    local hBase,hBaseT=nil,os.clock()
    local daily,lastStats=nil,0
    while lUp.Parent do
        lUp.Text="Uptime: "..hms(os.clock()-t0)
        lSrv.Text="Server Uptime: "..hms(workspace.DistributedGameTime)
        local fld,why=Cfg.field,""
        if Core.roboRound and Core.questField then fld,why=Core.questField," (Robo round)"
        elseif Combat.fieldOverride then fld,why=Combat.fieldOverride," (monsters)"
        elseif Core.questField then fld,why=Core.questField," (quest)"
        elseif Core._boostField then fld,why=Core._boostField," (boosted)" end
        lTask.Text="Current Task: "..(Core.running and ("Farming "..tostring(fld)..why) or "Stopped")
        local h=State.honey()
        if h then
            if not hBase then hBase,hBaseT=h,os.clock() end
            local dt=os.clock()-hBaseT
            if dt>5 then lHourly.Text="Hourly Honey: "..shortN((h-hBase)/dt*3600) end
        end
        -- daily honey from player stats if present (every 60s), else honey gained this session
        if os.clock()-lastStats>60 then
            lastStats=os.clock()
            pcall(function()
                local st=Hive.stats(60)
                if type(st)=="table" then
                    for k,v in pairs(st) do
                        local lk=tostring(k):lower()
                        if lk:find("daily") and lk:find("honey") and tonumber(v) then daily=tonumber(v) end
                    end
                end
            end)
        end
        if daily then lDaily.Text="Daily Honey: "..shortN(daily)
        elseif h and hBase then lDaily.Text="Daily Honey: "..shortN(h-hBase) end
        for _,b in ipairs(BOSSES) do
            local ok,t=pcall(bossTimer,b)
            lBoss[b[1]].Text=b[1]..": "..((ok and t) or "\u{2014}")
        end
        task.wait(1)
    end
end)

-- TELEPORTS
local pTp=addTab("Teleports","📍")
section(pTp,"Teleports")
-- teleport to any named object in the workspace (exact first, then case-insensitive contains)
local function tpTo(name)
    local best
    for _,d in ipairs(workspace:GetDescendants()) do
        if (d:IsA("Model") or d:IsA("BasePart")) and d.Name==name then best=d; break end
    end
    if not best then
        local ln=name:lower()
        for _,d in ipairs(workspace:GetDescendants()) do
            if (d:IsA("Model") or d:IsA("BasePart")) and d.Name:lower():find(ln,1,true) then best=d; break end
        end
    end
    if not best then return end
    local pos
    if best:IsA("Model") then local ok,cf=pcall(function() return best:GetPivot() end); pos=(ok and cf.Position) or (best.PrimaryPart and best.PrimaryPart.Position)
    else pos=best.Position end
    if pos then Move.tweenTo(pos+Vector3.new(0,3,0)) end
end
local NPCS_TP={"Black Bear","Brown Bear","Bucko Bee","Dapper Bear","Gummy Bear","Honey Bee","Mother Bear","Onett","Panda Bear","Polar Bear","Riley Bee","Science Bear","Spirit Bear","Stick Bug"}
local SHOPS_TP={"Badge Building","Blue HQ","Dapper's Shop","Mountain Top Shop","Noob Shop","Pro Shop","Red HQ","Ticket Shop"}
-- names straight from the game's own folders (1:1 with what exists), sorted; fallback lists otherwise
local function folderNames(folder,fallback)
    local f=workspace:FindFirstChild(folder); local t,seen={},{}
    if f then for _,c in ipairs(f:GetChildren()) do if not seen[c.Name] then seen[c.Name]=true t[#t+1]=c.Name end end end
    if #t==0 then return fallback end
    table.sort(t); return t
end
local function tpIn(folder,name)
    local f=workspace:FindFirstChild(folder)
    local obj=f and f:FindFirstChild(name)
    if obj then
        local pos
        if obj:IsA("Model") then local ok,cf=pcall(function() return obj:GetPivot() end); pos=ok and cf.Position
        elseif obj:IsA("BasePart") then pos=obj.Position
        else local p=obj:FindFirstChildWhichIsA("BasePart",true); pos=p and p.Position end
        if pos then Move.tweenTo(pos+Vector3.new(0,3,0)) return end
    end
    tpTo(name)
end
dropdown(pTp,"Fields",folderNames("FlowerZones",fieldNames),nil,function(v) Cfg.field=v; tpIn("FlowerZones",v) end)
dropdown(pTp,"NPCs",folderNames("NPCs",NPCS_TP),nil,function(v) tpIn("NPCs",v) end)
dropdown(pTp,"Toys",folderNames("Toys",A.TOYS),nil,function(v) tpIn("Toys",v) end)
dropdown(pTp,"Shops",folderNames("Shops",SHOPS_TP),nil,function(v) tpIn("Shops",v) end)

-- AUTO PROGRESSION
local Prog=req("progression")
local pProg=addTab("Auto Progression","\u{25B6}\u{FE0F}")
section(pProg,"Auto Progression")
ft(pProg,"Auto Progression","autoprog")
info(pProg,"Farms the best field you have unlocked for your hive colour and keeps the story quests going. Buys nothing.")
local lProg=info(pProg,"Status: off")
local lGoal=info(pProg,"Goal: \u{2014}")
local lRank={info(pProg,"1. \u{2014}"),info(pProg,"2. \u{2014}"),info(pProg,"3. \u{2014}")}
local Goals=req("itemgoals")
section(pProg,"Item Goals")
info(pProg,"Pick an item (e.g. Coconut Belt, Turpentine). Pollenix reads its price / recipe from the game, works out what you're missing and goes for it: farms the right field with its tokens first, runs the dispensers and bosses that give it (Coconut Crab, sprouts...), blends the in-between items and buys / blends the goal when everything is there. Spends honey and materials only - never Tickets or Robux.")
dropdown(pProg,"Item",function() local ok,l=pcall(Goals.targets) return ok and l or {} end,Cfg.flags.itemGoal or "Pick an item",function(v) Cfg.flags.itemGoal=v end)
input(pProg,"How many",Cfg.flags.itemGoalQty or 1,function(v) Cfg.flags.itemGoalQty=math.max(1,math.floor(tonumber(v) or 1)) end)
ft(pProg,"Go For Item Goal","itemGoalOn")
button(pProg,"Check What's Missing",function() pcall(Goals.step) end)
local lIG=info(pProg,"Item Goal: off")
local lIGl={}
for i=1,6 do lIGl[i]=label(pProg,"") end
task.spawn(function()
    while lIG.Parent do
        lIG.Text="Item Goal: "..(Cfg.flags.itemGoalOn and tostring(Goals.status) or ("off"..(Goals.lastPlan and (" (last check: "..tostring(Goals.status)..")") or "")))
        for i=1,6 do lIGl[i].Text=(Goals.lines and Goals.lines[i]) and ("  \u{2022} "..Goals.lines[i]) or "" end
        task.wait(2)
    end
end)
local Route=req("route")
section(pProg,"Route (Macroware style)")
info(pProg,"Steps: codes, farming field, purchases (only when the game says you can afford it), bee count (hatch / hive slot / Basic Egg). Your own route files: workspace/Pollenix_routes/*.json")
dropdown(pProg,"Route",Route.list,Cfg.flags.routeName or "Pick a route",function(v) Cfg.flags.routeName=v end)
ft(pProg,"Run Route","routeRun")
ft(pProg,"Park purchases stuck on missing items (10 min)","routeSkipStuck",true)
local lRoute=info(pProg,"Route: off")
button(pProg,"Restart Route From Step 1",function() if Cfg.flags.routeName then Route.reset(Cfg.flags.routeName) end end)
task.spawn(function() while lRoute.Parent do lRoute.Text="Route: "..(Cfg.flags.routeRun and tostring(Route.status) or "off")..((Route.parked and #Route.parked>0) and (" | parked: "..table.concat(Route.parked,", ")) or "") task.wait(2) end end)
task.spawn(function()
    while lProg.Parent do
        lProg.Text="Status: "..tostring(Prog.status)
        local ok,best,color,bees,rank=pcall(Prog.best)
        if ok and bees then
            local st=Prog.stage(bees)
            lGoal.Text="Goal: "..(st and (st.name.." \u{2014} "..st.goal) or "\u{2014}")
        end
        if ok and rank then
            for i=1,3 do
                local e=rank[i]
                lRank[i].Text=e and ("%d. %s  (value %.2f for a %s hive, %d bees)"):format(i,e[1],e[2],tostring(color),bees) or (i..". \u{2014}")
            end
        end
        task.wait(10)
    end
end)

-- AUTO FARM
local pFarm=addTab("Auto Farm","🌻")
section(pFarm,"Auto Farm")
dropdown(pFarm,"Farming Field",fieldNames,Cfg.field,function(v) Cfg.field=v end)
toggle(pFarm,"Auto Farm",false,function(on) Core.toggle(on) end,function() return Core.farmOn end)
ft(pFarm,"Auto Dig","autodig",true)
-- Auto Dig always digs with the animation (clicks like a player); old dig settings are dropped
Cfg.flags.diganim=nil; Cfg.flags.digmode=nil
-- the animated dig clicks the screen: never where our menu is
A.overMenu=function(x,y)
    if not gui.Enabled then return false end
    for _,f in ipairs(gui:GetChildren()) do
        if f:IsA("GuiObject") and f.Visible then
            local p,sz=f.AbsolutePosition,f.AbsoluteSize
            if x>=p.X and x<=p.X+sz.X and y>=p.Y and y<=p.Y+sz.Y then return true end
        end
    end
    return false
end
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
dropdown(pFarm,"Showers/Coconuts Farm Method",{"Nearest","Stay in Field","Follow"},Cfg.flags.showerMethod,function(v) Cfg.flags.showerMethod=v end)
ft(pFarm,"Farm Duped Tokens","duped")
ft(pFarm,"Allow All Duped Tokens","allduped")
ft(pFarm,"Farm Sprouts","sprouts")
ft(pFarm,"Farm Boosted Fields","boostedfields")
ft(pFarm,"Boosted: any colour (off = only your hive colour)","boostAnyColor")
local lBoost=info(pFarm,"Boosted: none")
task.spawn(function()
    while lBoost.Parent do
        local ok,b=pcall(Core.fieldBoosts)
        local parts={}
        if ok and b then for f,n in pairs(b) do parts[#parts+1]=f.." x"..n end end
        lBoost.Text="Boosted: "..(#parts>0 and table.concat(parts,", ") or "none")
        task.wait(5)
    end
end)
ft(pFarm,"Smart Precise Crosshair","smartcross")
dropdown(pFarm,"Smart Crosshair Farm",{"Off","Nearest Token","Densest"},Cfg.flags.crosshairMode,function(v) Cfg.flags.crosshairMode=v end)
dropdown(pFarm,"Follow Player",function() local t={"Off"} for _,pl in ipairs(game:GetService("Players"):GetPlayers()) do if pl~=plr then t[#t+1]=pl.Name end end return t end,Cfg.flags.followPlayer,function(v) Cfg.flags.followPlayer=v end)
section(pFarm,"Puffshrooms")
ft(pFarm,"Farm Puffshrooms","puffshrooms")
fs(pFarm,"Minimum Level",1,16,1,"puffMin")
fs(pFarm,"Maximum Level",1,16,16,"puffMax")
dropdown(pFarm,"Level Priority",{"Highest","Lowest"},Cfg.flags.puffLevelPrio,function(v) Cfg.flags.puffLevelPrio=v end)
dropdown(pFarm,"Rarity Priority",{"Highest","Lowest"},Cfg.flags.puffRarityPrio,function(v) Cfg.flags.puffRarityPrio=v end)
section(pFarm,"Auto Face")
ft(pFarm,"Face Field Center","facecenter")
ft(pFarm,"Face Golden Balloons","facegolden")
ft(pFarm,"Face Bubbles","facebubbles")
ft(pFarm,"Face Flames","faceflames")
section(pFarm,"Pattern")
dropdown(pFarm,"Farm Pattern",{"Auto","Lines","Snake","Squares","XSnake","CornerXSnake","e_lol","Fork","SuperCat","Diamond","Pineshift Redux","Stationary"},Cfg.pattern,function(v) Cfg.pattern=v end)
dropdown(pFarm,"Pattern Size",{"XS","S","M","L","XL"},Cfg.patternSize or "M",function(v) Cfg.patternSize=v end)
local patLbl=info(pFarm,"Farming: -")
info(pFarm,"A change applies from the next lap of the pattern. Size works with a chosen Farm Pattern (Auto = each field's own preset).")
task.spawn(function()
    while patLbl.Parent do
        if Core.patternInfo and patLbl.Visible then pcall(function() patLbl.Text="Farming: "..Core.patternInfo() end) end
        task.wait(2)
    end
end)

-- AUTO QUEST
local pQ=addTab("Auto Quest","📜")
section(pQ,"Status")
local lQuest=info(pQ,"Quest: None")
info(pQ,"")
task.spawn(function() while lQuest.Parent do lQuest.Text="Quest: "..((Cfg.flags.autoquests or Cfg.flags.repeatquests) and tostring(Core.questStatus or "None") or "None") task.wait(1) end end)
section(pQ,"Auto Quest")
ft(pQ,"Auto Quests","autoquests")
ft(pQ,"Auto Repeatable Quests","repeatquests")
ft(pQ,"Accept All Quests","acceptall")
info(pQ,"")
for _,q in ipairs({"Black Bear","Brown Bear","Mother Bear","Panda Bear","Science Bear","Polar Bear","Spirit Bear","Bucko Bee","Riley Bee","Honey Bee","Dapper Bear","Onett With Stickers"}) do ft(pQ,q.." Quests","quest_"..q) end
section(pQ,"Auto Quest Priority")
dropdown(pQ,"NPC",{"None","Black Bear","Brown Bear","Mother Bear","Panda Bear","Science Bear","Polar Bear","Spirit Bear","Bucko Bee","Riley Bee","Honey Bee","Onett"},Cfg.flags.questNPC or "None",function(v) Cfg.flags.questNPC=(v~="None") and v or nil end)
info(pQ,"This NPC's quest tasks are done first.")
section(pQ,"Auto Quest Tasks")
for _,t in ipairs({"Farm Blooms","Collect Pollen","Defeat Monsters","Kill Ants","Feed Bees","Use Toys","Use Items","Do Memory Match Quests","Donate To Wind Shrine","Collect Goo"}) do ft(pQ,t,"qtask_"..t) end
if Cfg.flags.gooMethod~="Gumdrops" then Cfg.flags.gooMethod="Passive" end
dropdown(pQ,"Farm Goo Method",{"Passive","Gumdrops"},Cfg.flags.gooMethod,function(v) Cfg.flags.gooMethod=v end)
info(pQ,"Passive: needs a Gummy Bee (its goo). Gumdrops: throws Gumdrops on the quest field.")
section(pQ,"Best Fields")
dropdown(pQ,"Best Blue Pollen Field",fieldNames,Cfg.flags.bestBlue,function(v) Cfg.flags.bestBlue=v end)
dropdown(pQ,"Best Red Pollen Field",fieldNames,Cfg.flags.bestRed,function(v) Cfg.flags.bestRed=v end)
dropdown(pQ,"Best White Pollen Field",fieldNames,Cfg.flags.bestWhite,function(v) Cfg.flags.bestWhite=v end)

-- AUTO PLANTERS
local pPl=addTab("Auto Planters","🪴")
section(pPl,"Auto Planters")
ft(pPl,"Auto Planters","autoplanters")
section(pPl,"Active Planters")
local lPlant={info(pPl,"1: \u{2014}"),info(pPl,"2: \u{2014}"),info(pPl,"3: \u{2014}")}
-- active planters: YOUR planters from the game's own planter list (A.myPlanters - workspace.Planters also holds
-- other players' planters, so the list showed someone's Ticket Planter), growth %, age from PlayerActiveTimes
local function fieldAt(pos)
    local z=workspace:FindFirstChild("FlowerZones"); if not (z and pos) then return "?" end
    for _,p in ipairs(z:GetChildren()) do
        if p:IsA("BasePart") and math.abs(pos.X-p.Position.X)<=p.Size.X/2 and math.abs(pos.Z-p.Position.Z)<=p.Size.Z/2 then return p.Name end
    end
    return "?"
end
task.spawn(function()
    while lPlant[1].Parent do
        local list={}
        pcall(function() list=A.myPlanters() end)
        local st=Hive.stats(60)
        local times=st and st.PlayerActiveTimes
        for i=1,3 do
            local p=list[i]
            if p then
                local placed=times and tonumber(times[tostring(p.type).." Planter"])
                local age=placed and (math.floor((os.time()-placed)/3600).."h "..(math.floor((os.time()-placed)/60)%60).."m") or "?"
                lPlant[i].Text=("%d: %s | %s | %d%% grown | placed %s ago"):format(i,tostring(p.type),fieldAt(p.pos),math.floor((p.growth or 0)*100+0.5),age)
            else
                lPlant[i].Text=i..": \u{2014}"
            end
        end
        task.wait(5)
    end
end)
section(pPl,"Nectar Settings")
local lNect=info(pPl,"Nectar: \u{2014}")
local lPlStat=info(pPl,"Planters: idle")
task.spawn(function()
    while lNect.Parent do
        local ok,lv=pcall(Core.nectarLevels)
        if ok and lv then
            lNect.Text=("Nectar: Comf %d%% | Moti %d%% | Sati %d%% | Refr %d%% | Invi %d%%"):format(lv.Comforting,lv.Motivating,lv.Satisfying,lv.Refreshing,lv.Invigorating)
        end
        lPlStat.Text="Planters: "..tostring(Core.planterStatus or (Core.nectarMode and Core.nectarMode() and "waiting for a nectar under its Min %" or "tick a nectar below to start the cycle"))
        task.wait(3)
    end
end)
-- presets: the nectars that boost that hive colour (from the nectar buffs in game), best first
local NECTAR_PRESETS={
    Red={Invigorating={1,80},Refreshing={2,80},Satisfying={3,60}},     -- x1.5 red pollen, x1.5 red pollen, x2 red bee convert
    Blue={Comforting={1,80},Motivating={2,80},Refreshing={3,60}},      -- x1.5 blue pollen, x1.5 blue pollen, x2 blue bee convert
    White={Satisfying={1,80},Comforting={2,60},Motivating={3,50}},     -- x2 white pollen, x2 colorless convert, x1.5 convert
}
dropdown(pPl,"Preset",{"Custom","Red","Blue","White"},Cfg.flags.nectarPreset or "Custom",function(v)
    Cfg.flags.nectarPreset=v
    local p=NECTAR_PRESETS[v]; if not p then return end
    for _,n in ipairs({"Comforting","Motivating","Satisfying","Refreshing","Invigorating"}) do
        local e=p[n]
        Cfg.flags["nectar_"..n]=e and true or false
        if e then Cfg.flags["prio_"..n]=e[1]; Cfg.flags["min_"..n]=e[2] end
    end
end)
info(pPl,"Lower Priority number = planted first. A nectar is planted when it's under its Min %.")
local NECS={{"Satisfying",3,80},{"Comforting",1,70},{"Invigorating",5,40},{"Motivating",2,80},{"Refreshing",4,80}}
for i,n in ipairs(NECS) do
    if i>1 then info(pPl,"") end
    ft(pPl,"Farm "..n[1].." Nectar","nectar_"..n[1])
    fs(pPl,n[1].." Priority",1,10,n[2],"prio_"..n[1])
    fs(pPl,n[1].." Min %",0,100,n[3],"min_"..n[1])
end
section(pPl,"Other Settings")
multiselect(pPl,"Allowed Planters (none = any reusable)",A.PLANTERS,"allowedPlanters")
multiselect(pPl,"Allowed Fields (none = any)",fieldNames,"allowedFields")
fs(pPl,"Harvest Every (hours)",0,24,4,"harvestEvery")
fs(pPl,"Harvest At (%)",0,100,95,"harvestAt")
info(pPl,"To use harvest at %, set harvest every to 0")
ft(pPl,"Use Glitter After Planting","glitter")

-- AUTO BLENDER
local pBl=addTab("Auto Blender","🧪")
section(pBl,"Blender Queue")
multiselect(pBl,"Queue (blended in turn)",A.RECIPES,"blendQueueSet")
local lBl=info(pBl,"Blender: \u{2014}")
task.spawn(function() while lBl.Parent do lBl.Text="Blender: "..tostring(Core.blenderStatus or "idle") task.wait(3) end end)
section(pBl,"Blend Material")
local blendMat=Cfg.flags.blendMat or "RedExtract"
button(pBl,"Blend",function() A.blend(blendMat, Cfg.flags.blendQty or 1) end)
dropdown(pBl,"Material",A.RECIPES,blendMat,function(v) blendMat=v; Cfg.flags.blendMat=v end)
fi(pBl,"Material Quantity","1","blendQty")
info(pBl,"You can increase the quantity by pressing blend more than once.")
section(pBl,"Auto Blender Settings")
ft(pBl,"Auto Blender","autoblender")
ft(pBl,"Use Tickets","blendtickets")
dropdown(pBl,"Quantity Method",{"Fixed","Fill Bag","Max"},Cfg.flags.blendQtyMethod,function(v) Cfg.flags.blendQtyMethod=v end)

-- STICKERS
local pSt=addTab("Stickers","🏷️")
section(pSt,"Auto Sticker Stack")
ft(pSt,"Auto Stack","autostack")
info(pSt,"Activates the Sticker Stack with Tickets every 2 min (spends tickets).")
Cfg.flags.stackMethod="Tickets"
section(pSt,"Auto Sticker Printer")
ft(pSt,"Auto Print","autoprint")
dropdown(pSt,"Egg",{"Basic Egg","Silver Egg","Gold Egg","Diamond Egg","Mythic Egg","Star Egg"},Cfg.flags.printEgg or "Basic Egg",function(v) Cfg.flags.printEgg=v end)
section(pSt,"Hidden Stickers")
ft(pSt,"Collect Hidden Stickers","hiddenstickers")

-- COMBAT
local pCombat=addTab("Combat","⚔️")
section(pCombat,"Auto Bosses")
for _,b in ipairs({"Crab","Commando Chick","King Beetle","Tunnel Bear","Mondo Chick","Stump Snail"}) do ft(pCombat,"Auto kill "..b,"boss_"..b) end
ft(pCombat,"Convert Honey (When killing Snail)","convertsnail")
dropdown(pCombat,"Coconut Crab Style",{"Above","Circle + Dodge"},Cfg.flags.crabStyle or "Above",function(v) Cfg.flags.crabStyle=v end)
fs(pCombat,"Crab Platform Height (studs over the crab)",3,25,10,"crabPadHeight")
info(pCombat,"Above: flies to the Wind Shrine corner, then over the Coconut Field and lands in the middle on an invisible platform over the crab (Macroware style). There flying is switched off - you stand and can walk on it yourself; the script walks to the tokens your bees make up there and comes back to the middle.")
info(pCombat,"")
ft(pCombat,"Use Stingers on Bosses","stingerboss")
dropdown(pCombat,"Stinger Bosses",{"Tunnel Bear","King Beetle","Stump Snail","Commando Chick","Coconut Crab","Werewolf","Mondo Chick"},Cfg.flags.stingerBoss,function(v) Cfg.flags.stingerBoss=v end)
section(pCombat,"Auto Monsters")
for _,m in ipairs({"Ladybug","Rhino Beetle","Spider","Mantis","Scorpion","Werewolf"}) do ft(pCombat,"Auto kill "..m,"mob_"..m) end
ft(pCombat,"Only Kill When All Available","killallavail")
section(pCombat,"Auto Vicious")
ft(pCombat,"Auto Vicious","vicious")
fs(pCombat,"Minimum Level",1,12,1,"viciousMin")
fs(pCombat,"Maximum Level",1,12,12,"viciousMax")
section(pCombat,"Auto Windy")
ft(pCombat,"Auto Wild Windy","windy")
fs(pCombat,"Minimum Level",1,31,1,"windyMin")
fs(pCombat,"Maximum Level",1,31,31,"windyMax")
ft(pCombat,"Use Stingers","windystinger")
section(pCombat,"Auto Stick Bug")
ft(pCombat,"Auto Stick Bug","stickbug")
fs(pCombat,"Minimum Level",1,26,1,"stickMin")
fs(pCombat,"Maximum Level",1,26,26,"stickMax")
section(pCombat,"Robo Bear Challenge")
ft(pCombat,"Auto Robo Bear Challenge","robobear")
fs(pCombat,"Max New Challenges (0 = no limit)",0,10,0,"roboMax")
task.spawn(function() -- keeps the challenge going while the toggle is on (uses Robo Passes)
    local sid=getgenv and getgenv().PollenixSID
    while (not getgenv or getgenv().PollenixSID==sid) do
        if Cfg.flags.robobear and not RoboBear.running then RoboBear.start() end
        if not Cfg.flags.robobear and RoboBear.running then RoboBear.stop() end
        task.wait(5)
    end
end)
button(pCombat,"Start Robo Bear (auto)",function() RoboBear.start() end)
button(pCombat,"Stop Robo Bear",function() RoboBear.stop() end)

-- ITEMS
local pItems=addTab("Items","🎒")
section(pItems,"Use When Converting Bag")
ft(pItems,"Auto Use Micro-Converter","item_Micro-Converter")
ft(pItems,"Auto Use Whirligig","item_Whirligig")
section(pItems,"Auto Use")
for _,it in ipairs({"Gumdrops","Gumdrops When Unlimited","Magic Bean","Festive Bean","Jelly Beans","Oil","Tropical Drink","Blue Extract","Red Extract","Stinger","Enzymes","Glue","Purple Potion","Super Smoothie","Instant Converter","Marshmallow Bee"}) do ft(pItems,"Auto "..it,"item_"..it) end

-- HIVE
local pHive=addTab("Hive","🍯")
section(pHive,"Bee Selector")
local lSelBee=info(pHive,"Selected Bee: \u{2014}")
fi(pHive,"Left \u{2192} Right","1","beeCol")
fi(pHive,"Down \u{2192} Up","1","beeRow")
section(pHive,"Auto Royal Jelly")
dropdown(pHive,"Selected Bees",{"Any","Basic","Brave","Bomber","Rad","Hasty","Bumble","Cool","Rage","Fire","Frosty","Honey","Bubble","Fuzzy","Shy","Diamond","Baby","Lion","Music","Demon","Precise","Ninja","Vicious","Crimson","Cobalt","Windy","Riley","Bucko","Gummy","Photon","Puppy","Festive","Tabby","Marshmallow","Digital","Stripe","Bear"},Cfg.flags.rjBee,function(v) Cfg.flags.rjBee=v end)
dropdown(pHive,"Selected Rarities",{"Common","Rare","Epic","Legendary","Mythic","Event","Gifted"},Cfg.flags.rjRarity,function(v) Cfg.flags.rjRarity=v end)
ft(pHive,"Stop on any gifted","rjstopgifted")
button(pHive,"Start Auto Royal Jelly",function() flag("rj",true) end)
button(pHive,"Stop Auto Royal Jelly",function() flag("rj",false) end)
section(pHive,"Auto Gifted Basic Bee")
fi(pHive,"Basic Eggs to buy","1","basicEggs")
button(pHive,"Buy Basic Eggs",function() pcall(A.buy,"Basic Egg",tonumber(Cfg.flags.basicEggs) or 1,"Eggs") end)
button(pHive,"Start Auto Gifted Basic Bee",function() flag("giftedbasic",true) end)
button(pHive,"Stop Auto Gifted Basic Bee",function() flag("giftedbasic",false) end)
section(pHive,"Auto Mutations")
dropdown(pHive,"Selected Mutations",{"Any","Movespeed","Convert Rate","Gather","Attack","Ability Rate","Critical Chance","Instant Conversion","Energy"},Cfg.flags.mutType or "Any",function(v) Cfg.flags.mutType=v end)
info(pHive,"Feeds Bitterberry until the selected bee has this mutation, then stops.")
fi(pHive,"Bitterberry Feed Amount","1","bitterFeed")
button(pHive,"Start Auto Mutations",function() flag("mutations",true) end)
button(pHive,"Stop Auto Mutations",function() flag("mutations",false) end)
section(pHive,"Auto Feed")
local lLikes=info(pHive,"Selected Bee Likes: "..tostring(Cfg.flags.treatType or "Treat"))
local lHave=info(pHive,"You have: \u{2014}")
dropdown(pHive,"Treat",A.TREATS,Cfg.flags.treatType or "Treat",function(v) Cfg.flags.treatType=v; lLikes.Text="Selected Bee Likes: "..v end)
fs(pHive,"Fruits To Feed",0,5000,500,"fruitsFeed")
fs(pHive,"Fruits Limit",0,10000,6968,"fruitsLimit")
button(pHive,"Start Auto Feed",function() flag("feed",true) end)
button(pHive,"Stop Auto Feed",function() flag("feed",false) end)
local lHiveStatus=info(pHive,"Status: Idle")
task.spawn(function()
    while lSelBee.Parent do
        pcall(function() lSelBee.Text=Hive.selectedText() end)
        local item=Cfg.flags.treatType or "Treat"
        local n=Hive.count(item)
        lHave.Text="You have: "..(n and (tostring(n).." "..item) or "\u{2014}")
        lHiveStatus.Text="Status: "..tostring(Hive.status)
        task.wait(2)
    end
end)

-- AMULETS
local pAm=addTab("Amulets","⭐")
section(pAm,"Star Amulet Generator")
dropdown(pAm,"Amulet",{"Bronze Star Amulet","Silver Star Amulet","Gold Star Amulet","Diamond Star Amulet","Supreme Star Amulet"},Cfg.flags.amulet or "Bronze Star Amulet",function(v) Cfg.flags.amulet=v end)
dropdown(pAm,"Passives for selected Amulet",{"Any","Any passive","Star Shower","Pop Star","Gummy Star","Guiding Star","Scorching Star","Star Saw"},Cfg.flags.amuletPassive or "Any",function(v) Cfg.flags.amuletPassive=v end)
dropdown(pAm,"Buffs (all required)",{"Any","Capacity","Pollen","Blue Pollen","Red Pollen","White Pollen","Convert Rate","Instant Conversion","Critical Chance","Bee Ability Rate","Bee Gather Pollen"},Cfg.flags.amuletBuffs or "Any",function(v) Cfg.flags.amuletBuffs=v end)
dropdown(pAm,"Second Buff (also required)",{"Any","Capacity","Pollen","Blue Pollen","Red Pollen","White Pollen","Convert Rate","Instant Conversion","Critical Chance","Bee Ability Rate","Bee Gather Pollen"},Cfg.flags.amuletBuffs2 or "Any",function(v) Cfg.flags.amuletBuffs2=v end)
slider(pAm,"Min Buff Value (%, Convert x1.15 = 15)",0,70,Cfg.flags.amuletBuffMin or 0,function(v) Cfg.flags.amuletBuffMin=v end)
slider(pAm,"Max Rolls per Start (0 = no limit)",0,1000,Cfg.flags.amuletMaxRolls or 100,function(v) Cfg.flags.amuletMaxRolls=v end)
ft(pAm,"Require two passives","amuletTwoPassives")
ft(pAm,"Must beat current amulet (chosen buffs higher, keep passives)","amuletBeatCurrent")
ft(pAm,"Roll for 500B (SSA)","amulet500b")
ft(pAm,"Auto Claim Matching Amulet","amuletAutoClaim")
info(pAm,"")
local lAmStatus=info(pAm,"Status: None")
local Amulet=req("amulet")
task.spawn(function() while lAmStatus.Parent do lAmStatus.Text="Status: "..tostring(Amulet.status) task.wait(1) end end)
button(pAm,"Start Auto Star Amulet",function() flag("amuletRun",true) end)
button(pAm,"Stop Auto Star Amulet",function() flag("amuletRun",false) end)

-- MISCELLANEOUS
local pMisc=addTab("Miscellaneous","🧰")
section(pMisc,"Performance")
ft(pMisc,"Save CPU","savecpu")
ft(pMisc,"Hide Tokens","hidetokens")
ft(pMisc,"Hide Frogs","hidefrogs")
ft(pMisc,"Hide Decoration","hidedeco")
ft(pMisc,"Hide FX","hidefx")
section(pMisc,"TP to Rare")
ft(pMisc,"TP To Rares \u{26A0}\u{FE0F}","tprares")
dropdown(pMisc,"Rares",{"Any","Star Jelly","Diamond Egg","Gold Egg","Royal Jelly","Glitter","Glue","Loaded Dice","Smooth Dice","Ticket","Enzymes","Broken Drive","Cloud Vial","Micro-Converter","Soft Wax","Whirligig","Honeysuckle","Ant Pass","Robo Pass"},Cfg.flags.shopRares or "Any",function(v) Cfg.flags.shopRares=v end)
section(pMisc,"Stickers")
ft(pMisc,"Collect Hidden Stickers","hiddenstickers")
button(pMisc,"Collect Hidden Stickers Now",function()
    local St=getgenv().Pollenix and getgenv().Pollenix.Stickers
    if St then task.spawn(St.collectAll) end
end)
section(pMisc,"Auto Donate Windshrine")
ft(pMisc,"Auto Donate Windshrine","donatewind")
dropdown(pMisc,"Item to Donate",{"Treat","Blueberry","Strawberry","Pineapple","Sunflower Seed","Royal Jelly","Gumdrops","Ticket"},Cfg.flags.donateItem,function(v) Cfg.flags.donateItem=v end)
fs(pMisc,"Quantity to Donate",0,100,5,"donateQty")
section(pMisc,"Miscellaneous")
ft(pMisc,"Auto Reconnect","reconnect")
ft(pMisc,"Reconnect: Allow Public Server","reconnectPublic")
button(pMisc,"Retro Swarm",function() flag("retroswarm",true) end)
section(pMisc,"Automation")
multiselect(pMisc,"Dispensers",A.DISPENSERS,"dispensers")
ft(pMisc,"Auto Use Selected Dispensers","autoDispensers")
info(pMisc,"Uses each one the moment its cooldown ends (reads the game's own toy timers).")
local dispLbl=label(pMisc,"Timers: …"); dispLbl.Size=UDim2.new(1,0,0,0); dispLbl.AutomaticSize=Enum.AutomaticSize.Y
task.spawn(function()
    while dispLbl.Parent do
        if Core.toyReadyIn and dispLbl.Visible then
            local pick, out = Cfg.flags.dispensers or {}, {}
            for _,d in ipairs(A.DISPENSERS) do if pick[d] then
                local ok,left = pcall(Core.toyReadyIn,d)
                out[#out+1] = (d=="Field Booster" and "Mountain Booster" or d:gsub(" Dispenser",""):gsub(" Field Booster"," Booster"))..": "..((ok and left and left>0) and hms(left) or "ready")
            end end
            dispLbl.Text = #out>0 and table.concat(out,"  ·  ") or "Timers: pick dispensers above"
        end
        task.wait(5)
    end
end)
button(pMisc,"Use Selected Dispensers Now",function()
    for _,d in ipairs(A.DISPENSERS) do if Cfg.flags.dispensers[d] then pcall(A.useToy,d); task.wait(1) end end
end)
local OTHER={
    ["Redeem All Codes"]=function() A.redeemAll() end,
    ["Collect All Planters"]=function() for i=1,8 do A.collectPlanter(i); task.wait(0.2) end end,
    ["Use All Dispensers"]=function() for _,d in ipairs(A.DISPENSERS) do A.useToy(d); task.wait(1) end end,
    ["Claim Free Royal Jelly"]=function() A.royalJellyDispenser() end,
    ["Claim Free Ant Pass"]=function() A.antPassDispenser() end,
    ["Place Sprinkler"]=function() A.placeSprinkler() end,
    ["Use Field Dice"]=function() A.fieldDice() end,
}
local OTHER_LIST={"Redeem All Codes","Collect All Planters","Use All Dispensers","Claim Free Royal Jelly","Claim Free Ant Pass","Place Sprinkler","Use Field Dice"}
multiselect(pMisc,"Other Automations",OTHER_LIST,"otherAuto")
local function runOther()
    for _,n in ipairs(OTHER_LIST) do if Cfg.flags.otherAuto[n] and OTHER[n] then pcall(OTHER[n]); task.wait(1) end end
end
button(pMisc,"Run Selected Now",function() runOther() end)
ft(pMisc,"Repeat Selected Every 10 Min","otherAutoRepeat")
task.spawn(function()
    local sid=getgenv and getgenv().PollenixSID
    local last=-1e9
    while (not getgenv or getgenv().PollenixSID==sid) do
        if Cfg.flags.otherAutoRepeat and os.clock()-last>=600 then last=os.clock(); runOther() end
        task.wait(5)
    end
end)
ft(pMisc,"Use Honey Wreath When Converting","honeywreath")
ft(pMisc,"Auto Ant Challenge","antchallenge")
ft(pMisc,"Buy Ant Passes","buyantpass")
ft(pMisc,"Switch to Spark Staff (Ant)","sparkstaff")
section(pMisc,"Auto Memory Match")
dropdown(pMisc,"Auto Memory Match",{"Off","Memory Match","Mega Memory Match","Night Memory Match","Extreme Memory Match","All"},Cfg.flags.mmType or "Off",function(v) Cfg.flags.mmType=v; Cfg.flags.memorymatch=(v~="Off") end)
section(pMisc,"Shop")
ft(pMisc,"Buy Dapper Beequips","buydapper")
dropdown(pMisc,"Beequips",{"Dapper Bundle 1","Dapper Bundle 2","Dapper Bundle 3"},Cfg.flags.dapperBundle or "Dapper Bundle 1",function(v) Cfg.flags.dapperBundle=v end)
section(pMisc,"Auto Field Dice")
ft(pMisc,"Auto Use Dice","fielddice")
dropdown(pMisc,"Dice",{"Field Dice","Smooth Dice","Loaded Dice","Precise Dice"},Cfg.flags.diceType or "Field Dice",function(v) Cfg.flags.diceType=v end)

-- SETTINGS
local pSet=addTab("Settings","⚙️")
section(pSet,"Theme")
local function applyTheme(name)
    local new = palette(name)
    local function key(c) return string.format("%d,%d,%d", math.floor(c.R*255+0.5), math.floor(c.G*255+0.5), math.floor(c.B*255+0.5)) end
    local map = {}
    for _, k in ipairs(KEYS) do map[key(T[k])] = new[k] end
    local props = {"BackgroundColor3","TextColor3","PlaceholderColor3","ScrollBarImageColor3","Color","ImageColor3"}
    for _, d in ipairs(gui:GetDescendants()) do
        if d:IsA("UIGradient") then
            d.Color = ColorSequence.new(new.accent2, new.accent)
        else
            for _, pr in ipairs(props) do
                pcall(function()
                    local v = d[pr]
                    if typeof(v) == "Color3" and map[key(v)] then d[pr] = map[key(v)] end
                end)
            end
        end
    end
    for k, v in pairs(new) do T[k] = v end   -- later toggles/tweens use the new colors
    Cfg.flags.theme = name
end
dropdown(pSet,"Menu Theme",THEME_NAMES,Cfg.flags.theme,function(v) applyTheme(v) end)
section(pSet,"Hive")
dropdown(pSet,"Hive Colour",{"Auto","Blue","Red","White"},Cfg.flags.hiveColorSet or "Auto",function(v) Cfg.flags.hiveColorSet=v end)
local lHive=info(pSet,"Hive colour: \u{2014}")
task.spawn(function() while lHive.Parent do local ok,c=pcall(Core.hiveColor); lHive.Text="Hive colour: "..tostring(ok and c or "?") task.wait(10) end end)
section(pSet,"Auto Farm Settings")
toggle(pSet,"Convert Honey",Cfg.autoConvert,function(on) Cfg.autoConvert=on end)
slider(pSet,"Convert Honey At",50,100,math.floor(Cfg.convertAt*100),function(v) Cfg.convertAt=v/100 end)
ft(pSet,"Convert Hive Balloon","convballoon")
fs(pSet,"Convert Balloon Every (minutes)",1,120,30,"balloonAt")
fs(pSet,"Farm In Field When Full (seconds)",0,60,15,"farmWhenFull")
dropdown(pSet,"Default Mask",{"None","Diamond Mask","Gummy Mask","Demon Mask","Bubble Mask","Fire Mask","Honey Mask","Marshmallow Mask","Cool Mask","Rad Mask"},Cfg.flags.defaultMask,function(v) Cfg.flags.defaultMask=v end)
dropdown(pSet,"Default Tool",{"Scooper","Rake","Scythe","Spinner","Petal Wand","Dark Scythe","Tide Popper","Gummybearjitsu","Porcelain Petal Wand","Bubble Wand","Golden Rake"},Cfg.flags.defaultTool,function(v) Cfg.flags.defaultTool=v end)
ft(pSet,"Auto Honey Mask","honeymask")
section(pSet,"Local Player Settings")
Cfg.flags.walkspeed=Cfg.flags.walkspeed or 16
Cfg.flags.tweenspeed=Cfg.flags.tweenspeed or 7
local function setWalk(v) local c=plr.Character; local h=c and c:FindFirstChildOfClass("Humanoid"); if h then h.WalkSpeed=v end end
-- sliders only STORE the values; they take effect only while Speed Hack is on
slider(pSet,"Walkspeed",16,70,Cfg.flags.walkspeed,function(v) Cfg.flags.walkspeed=v end)
slider(pSet,"Tween Speed",1,10,Cfg.flags.tweenspeed,function(v) Cfg.flags.tweenspeed=v end)
toggle(pSet,"Speed Hack",false,function(on) Cfg.flags.speedhack=on end)
-- enforcer: apply slider values only when Speed Hack is on, else normal (walk 16, tween 16)
task.spawn(function()
    -- Speed Hack off: leave the game's own walkspeed alone (gear/haste buffs), reset once
    local was=false
    local hookedHum
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.speedhack then
            setWalk(Cfg.flags.walkspeed or 16)
            -- the game lowers WalkSpeed constantly in some places (Robo Bear upgrades, debuffs):
            -- put it back the moment it changes, not once a second
            local h=plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
            if h and h~=hookedHum then
                hookedHum=h
                h:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
                    if Cfg.flags.speedhack and (not getgenv or getgenv().PollenixSID==SID) then
                        local want=Cfg.flags.walkspeed or 16
                        if h.WalkSpeed~=want then h.WalkSpeed=want end
                    end
                end)
            end
            Move.speed = (Cfg.flags.tweenspeed or 7) * 10
            was=true
        else
            if was then setWalk(16); was=false end
            Move.speed = 70
        end
        Cfg.moveSpeed = Move.speed
        task.wait(1)
    end
end)
section(pSet,"Safety Settings")
Move.method=Cfg.flags.moveMethod or "Tween"
dropdown(pSet,"Movement Method",{"Tween","Walk"},Move.method,function(v) Cfg.flags.moveMethod=v; Move.method=v end)
ft(pSet,"Walk: Use Red Cannon (to Mountain Top)","walkCannon",true)
ft(pSet,"Walk: Glide down to lower places (e.g. back to hive)","walkGlide",true)
info(pSet,"Walk: walks the game's paths like a player (slower), flies only where it can't walk.")
Move.skyRoute=Cfg.flags.skyroute==true
toggle(pSet,"Fly High On Long Trips",Move.skyRoute,function(on) Cfg.flags.skyroute=on; Move.skyRoute=on end)
ft(pSet,"Sprinkler In Field Center","sprcenter",true)
info(pSet,"Fly to the middle of the field, put the sprinkler there and farm from it (off = per-field preset spot).")
section(pSet,"Anonymous Mode")
ft(pSet,"Anonymous Mode","anonmode")
ft(pSet,"Hide name on Hive","hidename")
local lCurName=info(pSet,"Current Name: "..tostring((Cfg.flags.anonname and Cfg.flags.anonname~="" and Cfg.flags.anonname) or plr.Name))
input(pSet,"Name",Cfg.flags.anonname or "",function(v) Cfg.flags.anonname=v; lCurName.Text="Current Name: "..(v~="" and v or plr.Name) end)

-- WEBHOOK
local pWh=addTab("Webhook","🔗")
section(pWh,"Webhook")
ft(pWh,"Send Webhook","wh_send")
fs(pWh,"Webhook frequency (mins)",1,120,30,"wh_freq")
fi(pWh,"URL","","wh_url")
fi(pWh,"Discord User ID","","wh_userid")
fi(pWh,"Webhook Hex Color","","wh_color")
ft(pWh,"Ping Discord ID","wh_ping")
button(pWh,"Test Webhook",function() flag("wh_test",true) end)
local lWh=info(pWh,"Last send: \u{2014}")
task.spawn(function()
    while lWh.Parent do
        local W=getgenv and getgenv().PollenixMods and getgenv().PollenixMods.webhook
        if W and W.last then lWh.Text="Last send: "..W.last end
        task.wait(2)
    end
end)
section(pWh,"Webhook Settings")
for _,w in ipairs({"Show Graph","Shorten Numbers","Show Daily Honey","Show Honey Per Hour","Show Total Honey","Show Balloon","Show Nectars","Show Position on Leaderboards","Show Planters","Send on quest complete","Send Item Changes","Send on Auto Blender Complete","Send on Auto Progress Update","Send on boss kill"}) do ft(pWh,w,"whs_"..w) end

-- UI
local pUI=addTab("UI","🖥️")
section(pUI,"Hide UI")
toggle(pUI,"Hide UI Button",false,function(on) win.Visible=not on end)

-- CONFIG
local pCfg=addTab("Config","💾")
section(pCfg,"Save Config")
local cfgName="default"
input(pCfg,"Name","default",function(v) cfgName=v end)
-- what gets saved: everything except run-once switches and flags a quest turned on for itself
local TRANSIENT={amuletRun=true,rj=true,giftedbasic=true,mutations=true,feed=true,retroswarm=true,wh_test=true}
local function snapshot()
    local copy={}
    for k,v in pairs(Cfg) do if k~="flags" then copy[k]=v end end
    copy.flags={}
    local qo=Core.questOn or {}
    for k,v in pairs(Cfg.flags) do
        if not TRANSIENT[k] and not qo[k] then copy.flags[k]=v end
    end
    return copy
end
local function saveTo(name)
    if not writefile then return false end
    return pcall(function() writefile("KittySense_"..name..".json", HttpSvc:JSONEncode(snapshot())) end)
end
button(pCfg,"Save Config",function() saveTo(cfgName) end)
-- auto-save: settings survive a restart / teleport / rejoin without pressing Save (it's loaded back
-- on start as "default"); written only when something changed
ft(pCfg,"Auto Save Settings (to default)","autosave",true)
local lSaved=info(pCfg,"Last auto-save: \u{2014}")
task.spawn(function()
    local sid=getgenv and getgenv().PollenixSID
    local last
    task.wait(20)   -- let everything load (and a reload restore its flags) first
    while (not getgenv or getgenv().PollenixSID==sid) do
        if Cfg.flags.autosave ~= false and not Core.stopped then
            local ok,js=pcall(function() return HttpSvc:JSONEncode(snapshot()) end)
            if ok and js~=last then
                if pcall(function() writefile("KittySense_default.json", js) end) then
                    last=js; lSaved.Text="Last auto-save: "..os.date("%H:%M:%S")
                end
            end
        end
        task.wait(15)
    end
end)
section(pCfg,"Import from Macroware")
local MW; pcall(function() MW=req("mwimport") end)
local mwPick=(MW and (MW.mine() or MW.list()[1])) or nil
dropdown(pCfg,"Macroware Config",function() return (MW and #MW.list()>0) and MW.list() or {"(no Macro V4 configs found)"} end,mwPick,function(v) mwPick=v end)
local lMw=info(pCfg,"Copies every Macro V4 setting Pollenix has, then reloads the menu."..(MW and MW.mine() and ("  This account uses: "..MW.mine()) or ""))
button(pCfg,"Import Macroware Config",function()
    if not (MW and mwPick and mwPick:sub(1,1)~="(") then lMw.Text="No Macro V4 config to import." return end
    local n,skipped=MW.apply(mwPick)
    if not n then lMw.Text="Import failed: "..tostring(skipped) return end
    saveTo("default")
    lMw.Text=("Imported %d settings from %s.%s Reloading..."):format(n,mwPick,(#skipped>0) and ("  Not in Pollenix: "..table.concat(skipped,", ")..".") or "")
    task.delay(4,function()
        local base=(getgenv and getgenv().PollenixBase) or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
        pcall(function() loadstring(game:HttpGet(base.."hub.lua"))() end)
    end)
end)
section(pCfg,"Load Config")
local function savedConfigs()
    local t={}
    pcall(function() for _,f in ipairs(listfiles("")) do local n=tostring(f):match("KittySense_(.-)%.json$") if n then t[#t+1]=n end end end)
    if #t==0 then t={"default"} end
    table.sort(t); return t
end
dropdown(pCfg,"Load Config",savedConfigs,nil,function(v)
    if readfile and isfile and isfile("KittySense_"..v..".json") then
        pcall(function()
            local saved = HttpSvc:JSONDecode(readfile("KittySense_"..v..".json"))
            if type(saved)=="table" then for k,val in pairs(saved) do Cfg[k]=val end end
        end)
    end
end)

-- SERVER HOP
local pHop=addTab("Server Hop","☁️")
section(pHop,"Server Hop")
button(pHop,"Server Hop",function() pcall(function() req("serverhop").hop() end) end)
ft(pHop,"Continuous Hop","continuoushop")
fs(pHop,"Hop Delay After Finished (If Continuous) (seconds)",0,120,15,"hopDelay")
dropdown(pHop,"Hop For:",{"Night","Mountain Top Boost","Blue Boost","Red Boost","Any Boost","Ant Challenge","Vicious Bee","Low Player Count"},Cfg.flags.hopFor,function(v) Cfg.flags.hopFor=v end)
info(pHop,"Ensure you have Pollenix in your auto exec!")

----------------------------------------------------------------------
-- INIT
----------------------------------------------------------------------
setActive(navItems[1]); showPage("Home")
UIS.InputBegan:Connect(function(i,gp) if gp then return end if i.KeyCode==Enum.KeyCode.Semicolon then win.Visible=not win.Visible end end)
return { gui=gui, win=win }
end
