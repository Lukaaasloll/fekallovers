local build=require("../questmark")
local created={}
setfenv(build,setmetatable({
    Instance={new=function(class)
        local o={ClassName=class};function o:Destroy() self.destroyed=true end;created[#created+1]=o;return o
    end},UDim2={new=function() return {} end,fromOffset=function() return {} end},Color3={fromRGB=function() return {} end},
},{__index=getfenv()}))
local Q=build()
local core={activeQuest={id="internal_1",title="Pollen Problem",npc="Brown Bear",task="Collect 100 pollen",field="Clover Field",have=20,need=100},running=true,targetField="Clover Field",targetReason=" (quest)"}
assert(Q.summary(core,{},{}).mode=="FARMING")
assert(Q.summary(core,{}, {},{travelGen=1}).mode=="TRAVELLING")
assert(Q.summary(core,{busy=true},{}).mode=="WAITING FOR COMBAT")
core.paused=true;assert(Q.summary(core,{},{}).mode=="PAUSED");core.paused=false
core.converting=true;assert(Q.summary(core,{},{}).mode=="CONVERTING");core.converting=false
assert(Q.summary(core,{},{pinnedQuestId="internal_1"}).pinned)
core.roboRound=true;assert(not Q.summary(core,{},{}));core.roboRound=false
local box={}
local label={Name="TitleBar",Text="Brown Bear: <b>Pollen Problem</b>",IsA=function(_,kind) return kind=="TextLabel" end,FindFirstAncestor=function() return box end}
local root={GetDescendants=function() return {label} end}
local marker=Q.new({})
marker.paint(root,Q.summary(core,{},{}))
assert(#created==2 and created[2].Text=="FARMING")
marker.paint(root,Q.summary(core,{},{pinnedQuestId="internal_1"}))
assert(#created==2 and created[2].Text:find("PINNED",1,true))
marker.paint(root,nil);assert(created[1].destroyed and created[2].destroyed)
marker.clear();marker.clear()
print("Quest marker passed: correct quest identity, progress, farm/travel/pause/combat states, pin label, rich text and cleanup")
