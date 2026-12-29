local choose=require("../farmboss")().choose
local function mob(name,field,ours,dead) return {name=name,root={Position=field},ours=ours~=false,dead=dead} end
local opts={now=100,skipUntil={},fieldOf=function(p) return p end,alive=function(m) return not m.dead end,mine=function(m) return m.ours end}
local crab=mob("Coconut Crab (Lvl 12)","wrong field")
local mondo=mob("Mondo Chick","Pine Tree Forest")
local snail=mob("Stump Snail","Stump Field")
local vicious=mob("Vicious Bee (Lvl 9)","Coconut Field")
local list={vicious,mondo,crab,snail,mob("King Beetle","Coconut Field"),mob("Commando Chick","Coconut Field")}
assert(choose("Coconut Field",list,opts)==crab,"field boss before optional specials and cave fights")
assert(choose("Mountain Top Field",list,opts)==mondo,"Mondo belongs to its field even when roaming")
assert(choose("Stump Field",list,opts)==snail)
crab.ours=false; assert(choose("Coconut Field",list,opts)==vicious,"never attack another player's crab")
vicious.dead=true; assert(not choose("Coconut Field",list,opts))
crab.ours=true; opts.skipUntil["Coconut Crab"]=200
assert(not choose("Coconut Field",list,opts),"retain existing recovery breaks")
opts.includeSkipped=true; assert(choose("Coconut Field",list,opts)==crab,"a recovery break still blocks ordinary farming")
opts.includeSkipped=false; opts.now=201
assert(choose("Coconut Field",list,opts)==crab)
assert(not choose("Pepper Patch",list,opts))
print("Farm boss priority passed: field matching, shared bosses, ownership, specials, death and recovery breaks")
