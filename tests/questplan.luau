local Q=require("../questplan")()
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
