local build=require("../sprinklers")
local plan=require("../challengeplan")()
local map=require("../map")
local patterns=require("../patterns")
local function v(x,y,z) return {X=x,Y=y,Z=z} end
local now, here, active, rejected, calls = 0,nil,true,false,0
local stats={EquippedSprinkler="Silver Soakers"}
local hum={FloorMaterial="Ground"}
local folder={children={}}
function folder:GetChildren() return self.children end
local function add(p,name)
    local model={Parent=folder,Name=name,IsA=function(_,k) return k=="Model" end,
        GetPivot=function() return {Position=p} end}
    table.insert(folder.children,model)
end
local deps={
    challengeplan=plan, config={useSprinkler=true},
    state={position=function() return here end,char=function() return nil,nil,hum end},
    actions={placeSprinkler=function()
        calls+=1
        if not rejected then add(here,stats.EquippedSprinkler) end
    end},
}
local env=setmetatable({
    Vector3={new=v},Enum={Material={Air="Air"}},
    game={ReplicatedStorage={ClientStatCache={}}},
    require=function() return {Get=function() return stats end} end,
    workspace={FindFirstChild=function(_,key) if key=="Gadgets" then return folder end end},
    os={clock=function() return now end},task={wait=function(dt) now+=dt end},
},{__index=getfenv()})
for _,f in ipairs({build,map,patterns}) do setfenv(f,env) end
local fields,pat=map().fields,patterns()
local d=build(function(k) return deps[k] end)
local field,start="Pine Tree Forest",v(0,0,24)
local function walk(p) here=p end
local function step(dt,move)
    now+=dt or 5
    local zone=fields[field]
    d.step(field,zone.pos,zone.size,start,move or walk,function() return active end)
end
here=fields[field].pos
add(fields["Sunflower Field"].pos,"Silver Soakers")
add(here,"The Supreme Saturator")
step()
step(1)
assert(calls==1 and d.count==0,"wait for replication and cooldown")
step()
step()
assert(calls==2 and d.count==2)
for i=1,20 do step() end
assert(calls==2,"no repeated placement while complete")
table.remove(folder.children,3).Parent=nil
step()
step()
assert(calls==3 and d.count==2,"replace a missing model")
field="Sunflower Field"
here=fields[field].pos
start=v(-32,0,0)
step(5,function(p) walk(p); active=false end)
assert(calls==3,"cancelled while walking")
active=true
hum.FloorMaterial="Air"
step()
hum.FloorMaterial="Ground"
deps.config.useSprinkler=false
step()
assert(calls==3)
deps.config.useSprinkler=true
rejected=true
step()
assert(d.count==0)
rejected=false
for i=1,6 do step() end
assert(d.count==2,"recover from a rejected request")
for name,n in pairs({["Silver Soakers"]=2,["Basic Sprinkler"]=1,["The Supreme Saturator"]=1,
        ["Golden Gushers"]=3,["Diamond Drenchers"]=4}) do
    stats.EquippedSprinkler=name
    for key,zone in pairs(fields) do
        if key=="Ant Field" then continue end
        for _,offset in ipairs({v(0,0,0),pat.sprinklerOffset(pat.presets[key])}) do
            start,field,here=offset,key,zone.pos
            folder.children={}
            calls=0
            for i=1,n+2 do step() end
            assert(d.count==n and calls==n,key.." "..name.." got "..d.count)
            local placed={}
            for _,model in ipairs(folder.children) do
                local p=model:GetPivot().Position
                assert(plan.canPlace({Position=zone.pos,Size=zone.size},p,name,placed))
                table.insert(placed,p)
            end
        end
    end
end
print("Farm sprinklers passed: all fields and tiers, placement spacing, cancellation, retry and replacement")
