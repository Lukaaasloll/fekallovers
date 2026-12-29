local build=require("../questplan")
local clock,tick=0,nil
setfenv(build,setmetatable({
    os={clock=function() return clock end},
    task={wait=function(dt) clock+=dt; if tick then tick() end end},
},{__index=getfenv()}))
local Q=build()
local now=1797674153
assert(not Q.available(nil,now))
assert(not Q.available({Expiration=0},now))
assert(not Q.available({Expiration=1780289999},now))
assert(not Q.available({Requirements={{Type="Before Deadline",Deadline=0}}},now))
assert(Q.available({Expiration=now+120,Requirements={{Type="Before Deadline",Deadline=now+1}}},now))
assert(Q.available({Tasks={}},now))
local st={amount=5}
local t={OverrideDesc=function(task,stats)
    assert(stats==st and task.Type=="Defeat Snowbear")
    return "Summon and Defeat a Level %amount Snowbear."
end,Type="Defeat Snowbear"}
local def={Tasks=function(stats) assert(st==stats); return {t} end}
assert(Q.tasks(def,st)[1]==t and Q.tasks({Tasks={t}},st)[1]==t)
assert(Q.tasks({Tasks=function() error("unavailable") end},st)==nil)
assert(Q.description({},t,st,{0,0,5})=="Summon and Defeat a Level 5 Snowbear.")
assert(Q.description({},{Description=function(stats) return "Collect "..stats.amount.." tokens" end},st)=="Collect 5 tokens")
assert(Q.description({GetTaskDescription=function() return "Collect %amount Pollen" end},{Description="",Amount=50},st)=="Collect 50 Pollen")
assert(Q.description({},{Description=function() error("unavailable") end},st)==nil)
print("Quest planning passed: event deadlines, active tasks, dynamic descriptions and missing definitions")

local sourceA={id="quest_a",title="Quest A",have=10,need=100}
local sourceB={id="quest_b",title="Quest B",have=30,need=100,pinned=true}
local destination,_,objective,source=Q.choose({
    {field="A",desc="Same task",preferred=true,cost=1,source=sourceA},
    {field="B",desc="Same task",cost=20,source=sourceB}},nil,nil,function() return 1,{} end)
assert(destination=="B" and objective=="Same task" and source==sourceB,"pinned quest identity outranks NPC preference even with identical objective text")

local running=true
local function live() return running end
local flags={autoquests=true,["qtask_Collect Pollen"]=true}
local core={}
tick=function() if clock>=2 then Q.publishField(core,"Pineapple Patch",nil,true) end end
Q.awaitField(core,flags,live)
assert(core.questField=="Pineapple Patch" and clock<2.2)
local began=clock
tick=nil
Q.awaitField({questFieldReady=true},flags,live)
Q.awaitField({roboRound=true},flags,live)
Q.awaitField({}, {},live)
assert(clock==began,"manual farming, empty scans and Robo start immediately")
local resume={goalField="Pine Tree Forest"}
tick=function() if clock-began>=1 then Q.publishField(resume,"Pumpkin Patch",nil,true) end end
Q.awaitField(resume,{autoprog=true,itemGoalByRoute=true},live)
assert(resume.questField=="Pumpkin Patch","a parked item must not skip the first quest scan")
began=clock
tick=function() running=false end
Q.awaitField({},{autoprog=true},live)
assert(clock-began<0.2,"cancel while waiting for the first quest")
running,tick,began=true,nil,clock
Q.awaitField({},flags,live)
assert(clock-began>=6 and clock-began<6.2,"reader failure must not block farming indefinitely")
print("Farm resume passed: first quest, immediate defaults, stop and bounded timeout")

local used=Q.cooldowns(nil)
assert(Q.reserve(used,"buytreat:Feed 2500 Treats"))
assert(Q.reserve(used,"feed:Feed 2500 Treats"))
local previous={questUsed=used}
clock+=30
local reloaded=Q.cooldowns(previous)
assert(not Q.reserve(reloaded,"buytreat:Feed 2000 Treats"),"shared purchase budget despite a new description")
assert(not Q.reserve(reloaded,"feed:Feed 2500 Treats"))
local migrated=Q.cooldowns({})
assert(not Q.reserve(migrated,"buytreat:Feed 2500 Treats"))
clock+=871
assert(Q.reserve(reloaded,"buytreat:Feed 2000 Treats"))
assert(not Q.reserve(migrated,"buytreat:Feed 2500 Treats"))
clock+=30
assert(Q.reserve(migrated,"buytreat:Feed 2500 Treats"))
print("Quest cooldowns passed: fresh session, migration, hot reload and changed quest text")
local goals={{field="Rose",desc="Rose pollen"},{field="Bamboo",desc="Bamboo pollen"},
    {field="Pine",desc="Blue goo",goo=true,colour="Blue"},{field="Locked",preferred=true}}
local function inspect(field)
    if field=="Locked" then return end
    return ({Rose=20,Pine=40,Bamboo=100})[field],{Blue=field~="Rose"}
end
local selected,goo,desc=Q.choose(goals,nil,nil,inspect)
assert(selected=="Bamboo" and goo=="Bamboo" and desc=="Bamboo pollen")
assert(Q.choose(goals,"Rose",nil,inspect)=="Rose")
goals[3].preferred=true
selected,goo,desc=Q.choose(goals,"Rose",nil,inspect)
assert(selected=="Bamboo" and desc=="Blue goo")
table.remove(goals,3)
assert(Q.choose(goals,nil,"Bamboo",inspect)=="Bamboo")
assert(Q.choose(goals,nil,nil,inspect)=="Rose")
assert(not Q.choose({},nil,nil,inspect))
print("Quest overlap passed: colour, goo, locked fields, NPC, sticky field, Item Goal and distance")
local colour={{field="Pine",desc="Collect blue goo",colour="Blue",goo=true}}
selected,goo,desc=Q.choose(colour,"Pine","Bamboo",inspect)
assert(selected=="Bamboo" and goo==selected and desc==colour[1].desc)
assert(Q.choose(colour,nil,"Rose",inspect)=="Pine")
assert(Q.choose(colour,nil,"Locked",inspect)=="Pine")
assert(not Q.choose({},nil,"Bamboo",inspect))
table.insert(colour,{field="Rose",preferred=true,desc="Rose pollen"})
assert(Q.choose(colour,"Pine","Bamboo",inspect)=="Rose")

local route={itemGoalOn=true,itemGoalByRoute=true,itemGoal="Bubble Mask"}
local farm={questField="Pumpkin",goalField="Blue Flower"}
for t=0,595,5 do Q.balance(farm,route,"Pumpkin",t) end
assert(not farm.fieldTurn.route)
Q.balance(farm,route,nil,600)
Q.balance(farm,route,"Pumpkin",900)
assert(not farm.fieldTurn.route,"travel and other work are not farming")
Q.balance(farm,route,"Pumpkin",905)
assert(farm.fieldTurn.route)
for t=910,1205,5 do Q.balance(farm,route,"Blue Flower",t) end
assert(farm.fieldTurn.route)
Q.balance(farm,route,"Blue Flower",1210)
assert(not farm.fieldTurn.route)
farm.goalField=farm.questField
Q.balance(farm,route,"Pumpkin",1215)
assert(not farm.fieldTurn)
farm.goalField="Blue Flower"
route.itemGoalByRoute=false
Q.balance(farm,route,"Pumpkin",1220)
assert(not farm.fieldTurn,"manual goals retain their priority")
print("Shared colour tasks and alternating route gathering passed")

-- easiest first: the field whose smallest remaining task is smallest wins over a field with more tasks
do
    local QP = require("../questplan")()
    local goals = {
        {field="Pine Tree Forest", desc="Collect 4,000,000,000 White Pollen.", cost=4e9},
        {field="Pine Tree Forest", desc="Collect 2,500,000 Blue Pollen.", cost=2.5e6},
        {field="Clover Field", desc="Collect 25 Tokens in the Clover Field.", cost=25*50000},
    }
    local field, _, text = QP.choose(goals, "Pine Tree Forest", nil, function() return 10, {} end)
    assert(field == "Clover Field" and text:find("Clover"), "easiest task first")
    assert(QP.cost("Collect 1,000 Pollen.", {Amount=1000}, {0.5, 500, 1000}) == 500)
    assert(QP.cost("Defeat 5 Ladybugs.", {Amount=5}, nil) == 5*50000)
    print("Quest easiest-first passed: smallest remaining task picks the field")
end

