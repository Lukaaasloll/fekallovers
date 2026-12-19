local build=require("../state")
local player={Name="Test",DisplayName="Player",UserId=123,Character={}}
local ref={IsA=function(_,kind) return kind=="ObjectValue" end}
local model={
    FindFirstChild=function(_,key) if key=="Target" then return ref end end,
    GetAttribute=function(self,key) return self[key] end,
}
setfenv(build,setmetatable({
    game={GetService=function() return {LocalPlayer=player} end},
    typeof=function(v) return type(v)=="table" and "Instance" or type(v) end,
},{__index=getfenv()}))
local S=build()
assert(S.mobTarget(model)==nil)
model.Owner=123
assert(S.mobTarget(model))
model.Owner="Other"
assert(S.mobTarget(model)==false)
ref.Value=player
assert(S.mobTarget(model))
ref.Value=player.Character
assert(S.mobTarget(model))
ref.Value={IsDescendantOf=function(_,parent) return parent==player.Character end}
assert(S.mobTarget(model))
ref.Value={IsDescendantOf=function() return false end}
assert(S.mobTarget(model)==false)
player.Character=nil
assert(S.mobTarget(model)==false)
print("Mob targets passed: other players, character parts, neutral mobs and respawn")
