local build=require("../battle_tokens")
local boundsBuild=require("../fieldbounds")
local function v(x,y,z) return {X=x,Y=y,Z=z} end
local env=setmetatable({Vector3={new=v}},{__index=getfenv()})
setfenv(boundsBuild,env);setfenv(build,env)
local Field=boundsBuild()
local Tok=require("../tokens")()
local B=build(function(name) return name=="tokens" and Tok or name=="fieldbounds" and Field or error(name) end)
local now=0
local player={UserId=7,Name="Demo"}
local field={Position=v(0,0,0),Size=v(150,1,120)}
local me,boss=v(23,3,0),v(0,10,0)
local function yes() return true end
local function picker() return B.new(function() return now end,player) end
local function token(name,x,z,y,owner)
    local id
    for key,value in pairs(Tok.ids) do if value==name then id=key;break end end
    local t={Name="C",Parent=true,Transparency=0,Orientation={Z=0},Position=v(x,y or 3,z),IsA=function() return true end}
    function t:FindFirstChild(key)
        if key=="FrontDecal" then return {Texture="rbxassetid://"..assert(id)} end
        if key=="Owner" and owner then return {Value=owner} end
    end
    return t
end
local rage,focus,link=token("Rage",23,9),token("Focus",24,1),token("Token Link",25,7)
local p=picker()
local goal,name,target=p.pick(field,me,boss,true,yes,yes,{focus,rage,link})
assert(name=="Token Link" and target==link and goal.X==25 and goal.Z==7 and goal.Y==3)
link.Orientation.Z=80
local _,nextName=p.pick(field,me,boss,true,yes,yes,{link,rage,focus})
assert(nextName=="Rage","skip the game's picked-up animation")
rage.Parent=nil
assert(select(2,p.pick(field,me,boss,true,yes,yes,{rage,focus}))=="Focus")
assert(not p.pick(field,me,boss,false,yes,yes,{focus}),"retreat takes priority at low health")
assert(not picker().pick(field,me,boss,true,function(q) return q.X<20 end,yes,{focus}),"dodge before collecting when standing on a hazard")
assert(not picker().pick(field,me,boss,true,yes,function() return false end,{focus}),"do not push into an obstruction")
assert(not picker().pick(field,me,boss,true,yes,yes,{token("Rage",72,0)}),"do not cross the field's edge margin")
assert(not picker().pick(field,me,boss,true,yes,yes,{token("Rage",23,9,20)}),"ignore airborne tokens")
assert(not picker().pick(field,me,boss,true,yes,yes,{token("Rage",23,9,3,99)}),"respect an explicit other owner")
assert(picker().pick(field,me,boss,true,yes,yes,{token("Rage",23,9,3,7)}))
assert(not picker().pick(field,me,boss,true,yes,yes,{token("Rage",4,0)}),"never enter melee range for a token")
assert(not picker().pick(field,me,boss,true,yes,yes,{token("Rage",-23,0)}),"never walk through the boss")
local farHoney=token("Honey",23,25)
assert(not picker().pick(field,me,boss,true,yes,yes,{farHoney}),"common drops use shorter detours")
assert(not picker().pick(field,me,boss,true,function(q) return math.abs(q.Z-4)>1 end,yes,{rage,token("Focus",23,9)}),"a safe endpoint beyond a warning disk is not a safe route")
local stuck=token("Rage",23,9)
p=picker();assert(p.pick(field,me,boss,true,yes,yes,{stuck}))
now=1;assert(not p.pick(field,me,boss,true,yes,yes,{stuck}),"bound attempts at an unreachable token")
now=2;assert(not p.pick(field,me,boss,true,yes,yes,{stuck}))
now=6;assert(p.pick(field,me,boss,true,yes,yes,{stuck}),"allow a later retry after the obstruction changes")
assert(not B.pathSafe(field,me,v(-25,3,0),boss,yes,yes))
assert(not B.pathSafe(field,me,v(23,3,12),boss,function(q) return q.Z<4 or q.Z>8 end,yes))
assert(B.pathSafe(field,me,v(23,3,12),boss,function(q) return q.Z>4 end,yes),"escape an existing disk without re-entering another")
local many={token("Rage",23,9)}
for _=1,100 do many[#many+1]=token("Focus",23,8) end
local checks=0
assert(select(2,picker().pick(field,me,boss,true,yes,function() checks+=1;return true end,many))=="Rage")
assert(checks==1,"rank candidates before expensive collision checks")
print("Battle tokens passed: buff priorities, physical ground goals, availability, owners, hazards along the route, field edges, spacing, low HP and bounded retries")
