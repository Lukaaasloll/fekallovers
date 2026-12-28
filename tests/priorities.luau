local P=require("../priorities")()
local Tok=require("../tokens")()
local list=P.normalize({"Bubbles","unknown","Bubbles",false,"Tokens"},{Bubbles=true,Tokens=true})
assert(#list==2 and list[1]=="Bubbles" and list[2]=="Tokens")
assert(not P.add(list,"Bubbles") and P.add(list,"Duped Tokens"))
assert(P.move(list,"Duped Tokens",-1) and list[2]=="Duped Tokens")
assert(P.move(list,"Bubbles",-100) and list[1]=="Bubbles")
assert(P.remove(list,"Tokens") and not P.remove(list,"missing"))
local calls={}
local jobs={}
for _,name in ipairs(P.activities) do jobs[name]=function() calls[#calls+1]=name end end
assert(P.run({"Duped Tokens","Bubbles","Duped Tokens","invalid"},jobs,function() return true end))
assert(#calls==#P.activities and calls[1]=="Duped Tokens" and calls[2]=="Bubbles" and calls[3]=="Tokens")
local active=true
calls={}
jobs["Duped Tokens"]=function() calls[#calls+1]="duped"; active=false end
assert(not P.run({"Duped Tokens"},jobs,function() return active end) and #calls==1)
jobs.Tokens=function() error("test interruption") end
local ok,err=P.run({},jobs,function() return true end)
assert(not ok and err:find("Tokens: ") and err:find("test interruption"))
assert(Tok.priority("Honey",{"Honey","Ticket"})>Tok.priority("Ticket",{"Honey","Ticket"}))
assert(Tok.priority("Ticket",{"Honey"})==Tok.priority("Ticket"))
assert(Tok.priority("Honey",{})==Tok.priority("Honey"))
print("Priorities passed: persistence normalization, edit ordering, defaults, cancellation, errors and token scores")
