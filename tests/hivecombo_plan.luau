local P=require("../hivecombo_plan")()
local function bee(kind,gifted,mutation)
    return {Type=kind,Lvl=10,Traits=gifted and {"Gifted"} or {},Mutas=mutation and {[mutation]=1.2} or {},Birth=kind..tostring(gifted),Equips={{T="Cap",IDs={12}}}}
end
local def={Name="test",Level=1,Slots={{1,1,"A"},{2,1,"B"},{3,1,"C"}},Placements={{X=1,Y=1,Slots={{1,1},{2,1},{3,1}}}}}
local map={["1:1"]=bee("C"),["2:1"]=bee("A"),["3:1"]=bee("B")}
local signature=P.signature(map)
local plan=assert(P.plan(def,map));assert(#plan.moves==2 and P.same(map,signature),"plan a cycle without mutating its input")
local arranged=table.clone(map)
for _,move in ipairs(plan.moves) do arranged[move.from],arranged[move.to]=arranged[move.to],arranged[move.from] end
assert(arranged["1:1"].Type=="A" and arranged["2:1"].Type=="B" and arranged["3:1"].Type=="C")
assert(#assert(P.plan(def,arranged)).moves==0)
assert(not P.plan(def,map,{locked={["1:1"]=true}}))
assert(not P.plan(def,map,{verify=function() return false end}),"a matching pattern must also activate according to the game")
assert(not P.plan(def,map,{canSwap=function() return false end}))
local gifts={Name="gifted",Level=5,Slots={{1,1,"A"},{2,1,"A",true}},Placements={{Slots={{1,1},{2,1}}}}}
local mixed={["1:1"]=bee("A",true),["2:1"]=bee("B"),["3:1"]=bee("A")}
assert(#assert(P.plan(gifts,mixed)).moves==2,"reserve the gifted bee for the constrained role")
gifts.Mutation="Attack"
assert(not P.plan(gifts,mixed,{mutationGroup=function() return "Attack" end}))
for _,b in pairs(mixed) do b.Mutas={AttackAdd=2} end
assert(P.plan(gifts,mixed,{mutationGroup=function(key) return key=="AttackAdd" and "Attack" end}))
gifts.Level=20;assert(not P.plan(gifts,mixed,{mutationGroup=function() return "Attack" end}))
local flat=P.flatten({x1={y1=bee("A")}},2)
assert(flat["1:1"] and flat["2:1"]==false and flat["3:1"]==nil)
assert(P.expand(flat).x2.y1.Type=="Empty")
local function execute(options)
    options=options or {};local state=table.clone(map);local count,calls,now=3,0,0
    if options.stale then state["3:1"]=bee("D") end
    local ok,reason=P.execute(plan,{budget=options.budget or 3,
        active=function() return not options.stopAfter or calls<options.stopAfter end,
        snapshot=function() return state,count end,clock=function() return now end,wait=function(dt) now+=dt end,
        swap=function(a,b)
            calls+=1
            if options.reject then return false,"server refused" end
            if not options.noAck then state[a],state[b]=state[b],state[a];count-=1 end
            return true
        end,verify=function() return options.verify~=false end,progress=function() end})
    return ok,reason,calls,state,count
end
local ok,_,calls,state,count=execute();assert(ok and calls==2 and count==1 and state["1:1"].Type=="A")
assert(P.fingerprint(state["1:1"])==P.fingerprint(map["2:1"]),"keep level, gifted status, mutation and beequip with the bee")
local _,_,budgetCalls=execute({budget=1});assert(budgetCalls==0)
local _,_,staleCalls=execute({stale=true});assert(staleCalls==0)
local failed,_,rejected=execute({reject=true});assert(not failed and rejected==1)
local ack,why,noAckCalls=execute({noAck=true});assert(not ack and noAckCalls==1 and why:find("without retrying",1,true))
local stopped,_,stopCalls=execute({stopAfter=1});assert(not stopped and stopCalls==1)
assert(not execute({verify=false}))
print("Hive combo planner passed: cycles, gifted duplicates, mutations, levels, locked cells, game activation, budgets, stale hives, acknowledgement and no repeat spending")
