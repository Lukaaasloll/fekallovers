local build=require("../questmark")
local created={}
setfenv(build,setmetatable({
    Instance={new=function(class)
        local o={ClassName=class};function o:Destroy() self.destroyed=true end;created[#created+1]=o;return o
    end},Color3={fromRGB=function(r,g,b) return r..","..g..","..b end},
},{__index=getfenv()}))
local Q=build()
local core={activeQuest={id="internal_1",title="Pollen Problem",npc="Brown Bear",task="Collect 100 pollen",field="Clover Field",have=20,need=100},running=true,targetField="Clover Field",targetReason=" (quest)"}
assert(Q.summary(core,{},{}).mode=="FARMING")
assert(Q.summary(core,{}, {},{travelGen=1}).mode=="TRAVELLING")
assert(Q.summary(core,{busy=true},{}).mode=="WAITING FOR COMBAT")
core.paused=true;assert(Q.summary(core,{},{}).mode=="PAUSED");core.paused=false
core.converting=true;assert(Q.summary(core,{},{}).mode=="CONVERTING");core.converting=false
assert(not Q.summary(core,{},{pinnedQuestId="internal_1"}).pinned,"legacy pins no longer affect the display")
core.roboRound=true;assert(not Q.summary(core,{},{}));core.roboRound=false
local function object(name,class)
    return {Name=name,BackgroundColor3="original "..name,TextColor3="text "..name,BackgroundTransparency=.25,IsA=function(_,kind) return kind==class end}
end
local box=object("QuestBox","Frame");box.Position="native position";box.LayoutOrder=7
local label=object("TitleBar","TextLabel");label.Text="Brown Bear: <b>Pollen Problem</b>";label.FindFirstAncestor=function() return box end
local title,taskbar,fill,description=object("TitleBarBG","Frame"),object("TaskBar","Frame"),object("FillBar","Frame"),object("Description","TextLabel")
fill.Size={X={Scale=.2}};description.Text="native objective"
local completed=false
fill.FindFirstChild=function(_,name) return completed and name=="BarColorChange" end
local nativeSize=fill.Size
box.GetDescendants=function() return {label,title,taskbar,fill,description} end
local frame=setmetatable({Name="Frame"},{__index=function(_,key) error("not a text object: "..key) end})
local root={GetDescendants=function() return {frame,label} end}
local symbol={Visible=false}
label.Parent={FindFirstChild=function(_,name) if name=="TrackButton" then return {FindFirstChild=function() return {FindFirstChild=function() return symbol end} end} end end}
Q.checkbox(root,{id="internal_1",title="Pollen Problem",npc="Brown Bear"},true);assert(symbol.Visible)
Q.checkbox(root,{id="other",title="Pollen Problem Extended"},false);assert(symbol.Visible,"never alter another quest's checkbox")
Q.checkbox(root,{id="internal_1",title="Pollen Problem",npc="Brown Bear"},false);assert(not symbol.Visible)
local marker=Q.new({})
marker.paint(root,Q.summary(core,{},{}))
assert(#created==1 and created[1].ClassName=="UIStroke","no badge, popup or tracker is created")
assert(box.BackgroundColor3=="110,84,150" and title.BackgroundColor3=="79,57,115" and taskbar.BackgroundColor3=="207,184,234" and fill.BackgroundColor3=="165,135,212","tint the whole native card including its task rows")
assert(label.TextColor3=="250,244,255" and description.TextColor3=="25,18,37")
assert(box.Position=="native position" and box.LayoutOrder==7 and fill.Size==nativeSize and description.Text=="native objective","leave quest order, progress and task text intact")
marker.paint(root,Q.summary(core,{},{pinnedQuestId="internal_1"}))
assert(#created==1,"reuse one outline")
completed=true;fill.BackgroundColor3="native completed colour"
marker.paint(root,Q.summary(core,{},{}))
assert(fill.BackgroundColor3=="native completed colour","a completed row keeps its native colour")
for i=1,5 do
    fill.BackgroundColor3="native completion animation "..i
    marker.paint(root,Q.summary(core,{},{}))
    assert(fill.BackgroundColor3=="native completion animation "..i,"never fight the native completed-row animation")
end
marker.paint(root,nil);assert(created[1].destroyed)
assert(box.BackgroundColor3=="original QuestBox" and title.BackgroundTransparency==.25 and label.TextColor3=="text TitleBar")
assert(fill.BackgroundColor3=="native completion animation 5","leave the current completion animation intact on cleanup")
completed=false;fill.Size={X={Scale=1}}
marker.paint(root,Q.summary(core,{},{}))
assert(fill.BackgroundColor3=="native completion animation 5","full bars stay native before the completion script arrives")
marker.clear();marker.clear()
print("Quest marker passed: whole-card colour, task rows, readable text, no extra window, unchanged order, native style restoration and cleanup")
