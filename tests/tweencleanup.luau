local RouteRetry=require("../route_retry")()
local Mountain=require("../mountainroute")()
-- Run with luau tests/tweencleanup.luau; no live game, network, or physics needed.
local build=require("../movement")
local vectorMeta={}
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z},vectorMeta) end
function vectorMeta.__index(value,key)
    if key=="Magnitude" then return math.sqrt(value.X^2+value.Y^2+value.Z^2) end
end
function vectorMeta.__add(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function vectorMeta.__sub(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function vectorMeta.__mul(a,b)
    if type(b)=="number" then return vec(a.X*b,a.Y*b,a.Z*b) end
    return vec(a.X*b.X,a.Y*b.Y,a.Z*b.Z)
end
local frameMeta={}
local function frame(position) return setmetatable({Position=position},frameMeta) end
function frameMeta.__sub(a,b) return frame(a.Position-b) end
function frameMeta.__mul(a,b) return frame(a.Position+b.Position) end
local function signal()
    local event={listeners={}}
    function event:Connect(callback)
        local connection={Connected=true,callback=callback}
        function connection:Disconnect() self.Connected=false end
        table.insert(self.listeners,connection)
        return connection
    end
    function event:Fire()
        for _,connection in ipairs(table.clone(self.listeners)) do if connection.Connected then connection.callback() end end
    end
    function event:count()
        local count=0
        for _,connection in ipairs(self.listeners) do if connection.Connected then count+=1 end end
        return count
    end
    return event
end

local stepped=signal()
local players={LocalPlayer={}}
local instances={}
local root,character,part,ghost,move,onWait,onCreate,lastDuration,segments
local humanoid={Health=100,WalkSpeed=16}
local function newCharacter()
    local model={parts={}}
    local function body(collide)
        return {Parent=model,CanCollide=collide,IsA=function(_,class) return class=="BasePart" end}
    end
    local rootPart=body(true)
    rootPart.Position=vec(0,0,0); rootPart.CFrame=frame(rootPart.Position)
    function rootPart:FindFirstChild(name)
        for _,object in ipairs(instances) do if object.Parent==self and object.Name==name then return object end end
    end
    local solid,decoration=body(true),body(false)
    model.parts={rootPart,solid,decoration}
    function model:GetDescendants() return self.parts end
    function model:FindFirstChild(name) if name=="HumanoidRootPart" then return rootPart end end
    function model:FindFirstChildOfClass() return humanoid end
    return model,rootPart,solid,decoration
end
local services={
    Players=players,
    RunService={Stepped=stepped},
    TweenService={Create=function(_,moving,_,goal)
        table.insert(segments,goal.CFrame.Position)
        if onCreate then onCreate() end
        local tween={PlaybackState="Ready"}
        function tween:Play()
            self.PlaybackState="Playing"
            moving.CFrame=goal.CFrame; moving.Position=goal.CFrame.Position
            stepped:Fire()
        end
        function tween:Cancel() self.PlaybackState="Cancelled" end
        tween.Completed={Wait=function()
            if onWait then onWait(tween) end
            if tween.PlaybackState=="Playing" then tween.PlaybackState="Completed" end
            return tween.PlaybackState
        end}
        return tween
    end},
}
setfenv(build,setmetatable({
    game={GetService=function(_,name) return services[name] or {} end},
    Vector3={new=vec,zero=vec(0,0,0)},
    CFrame={new=frame},TweenInfo={new=function(duration) lastDuration=duration; return {} end},
    RaycastParams={new=function() return {} end},
    typeof=function(value) return getmetatable(value)==vectorMeta and "Vector3" or type(value) end,
    Enum={PlaybackState={Playing="Playing",Completed="Completed"},EasingStyle={Linear=1},RaycastFilterType={Exclude=1},
        PathWaypointAction={Jump="Jump",Custom="Custom"}},
    Instance={new=function(class)
        local object={ClassName=class}
        function object:Destroy() self.Parent=nil; self.destroyed=true end
        table.insert(instances,object)
        return object
    end},
    task={spawn=function() end,wait=function() error("Unexpected wait") end},
},{__index=getfenv()}))
local portal={route=function(_,goal) return {goal} end}
local function reset()
    if move then move.halt(true) end
    stepped=signal(); services.RunService.Stepped=stepped
    instances={}; segments={}; onWait=nil; onCreate=nil
    character,root,part,ghost=newCharacter()
    players.LocalPlayer.Character=character
    move=build(function(name)
        if name=="route_retry" then return RouteRetry end
        if name=="mountainroute" then return Mountain end
        if name=="hubportal" then return portal end
        if name=="config" then return {flags={moveMethod="Tween"}} end
        return {}
    end)
end
local function flight(x) return move.flyDirect(vec(x or 10,0,0)) end
local function restored()
    assert(root.CanCollide and part.CanCollide,"restore solid body parts")
    assert(not ghost.CanCollide,"preserve originally non-colliding parts")
    assert(stepped:count()==0,"release the frame connection")
    for _,object in ipairs(instances) do assert(object.Parent==nil,"remove every flight force") end
end

reset()
onWait=function()
    assert(not root.CanCollide and not part.CanCollide and not ghost.CanCollide)
    local accessory={Parent=character,CanCollide=true,IsA=part.IsA}
    table.insert(character.parts,accessory)
    stepped:Fire()
    assert(not accessory.CanCollide,"include parts added during a flight")
end
assert(flight())
assert(character.parts[4].CanCollide)
restored()
print("Tween cleanup: arrival restores original collision, added accessories, and flight forces")

reset()
onCreate=function() stepped:Fire(); error("Tween creation failed") end
assert(not flight())
restored()
print("Tween cleanup: failed tween creation restores collision and removes forces")

reset()
onWait=function()
    move.noclip=false
    stepped:Fire()
    assert(root.CanCollide and part.CanCollide,"disabling noclip restores immediately")
end
assert(flight())
restored()
print("Tween cleanup: turning noclip off mid-flight still releases its lease")

reset()
onWait=function()
    move.halt(true)
    assert(root.CanCollide and part.CanCollide,"Stop restores collision before the old trip returns")
    move.halt(false)
end
assert(not flight(),"Stop stays cancelled after an immediate resume")
restored()
print("Tween cleanup: Stop/Resume cannot resurrect an old flight")

for _,haltFirst in ipairs({false,true}) do
    reset()
    local replacement,replacementDone
    onWait=function()
        onWait=nil
        if haltFirst then move.halt(true); move.halt(false) end
        onWait=function() coroutine.yield() end
        replacement=coroutine.create(function() replacementDone=flight(20) end)
        assert(coroutine.resume(replacement))
        assert(coroutine.status(replacement)=="suspended")
        assert(not part.CanCollide)
    end
    assert(not move.fly(vec(10,0,0)),"combat may preempt a background flight")
    assert(not part.CanCollide and stepped:count()==1,"old completion must not release a newer flight's noclip")
    onWait=nil
    assert(coroutine.resume(replacement))
    assert(coroutine.status(replacement)=="dead" and replacementDone)
    restored()
end
print("Tween cleanup: overlapping flights and stop/restart keep the current flight's lease")

reset()
move.blocker=function() return true end
onWait=function()
    local generation=move._gen
    local contender=coroutine.create(function()
        assert(not move.tweenTo(vec(30,0,0)))
        assert(not move.fly(vec(30,0,0)),"ordinary flight cannot bypass combat")
        assert(not move.flyDirect(vec(30,0,0)),"another combat worker cannot steal the active trip")
    end)
    assert(coroutine.resume(contender))
    assert(move._gen==generation and move.owner=="combat")
    assert(move.blocker(),"ownership never removes the shared blocker")
end
assert(flight() and not move.owner)
restored()
print("Movement ownership: background and competing combat trips cannot interrupt the owner")

reset()
onWait=function()
    local previous=character
    local nextCharacter,nextRoot,nextPart=newCharacter()
    players.LocalPlayer.Character=nextCharacter
    stepped:Fire()
    assert(previous.parts[1].CanCollide and part.CanCollide)
    assert(nextRoot.CanCollide and nextPart.CanCollide,"an old flight cannot noclip a respawned character")
end
assert(not flight(),"cancel when the original character is replaced")
restored()
print("Tween cleanup: respawn restores the old body without changing the new character")

reset()
move.tweenAtPlayerSpeed=true; humanoid.WalkSpeed=20
assert(flight(1200))
assert(lastDuration==60,"player-speed tween must not accelerate a long trip by capping its duration")
humanoid.WalkSpeed=40
assert(flight(1400) and lastDuration==5,"read the current walk speed for each segment")
restored()
humanoid.WalkSpeed=0
assert(not flight(1600),"do not fly at a made-up speed while the character cannot move")
restored()
print("Player-speed tween: current speed, long trips, changed buffs and immobile characters")

local west={vec(-188.5,68.5,-101.6),vec(-188.5,68.5,-183.8),vec(-328.7,68.5,-187.3),vec(-429.4,69.3,-53.8)}
local east={vec(256.5,69.1,-207.5),vec(424.5,97.4,-174.8),vec(136.7,67.6,-95.7)}
local mountain=vec(77.685,176.5,-165.431)
local function close(a,b) return (a-b).Magnitude<.01 end
local function trip(from,to,sky)
    reset();root.Position=from;root.CFrame=frame(from);move.skyRoute=sky or false
    assert(move.fly(to-vec(0,3,0)))
    assert(close(segments[#segments],to),"keep the original final destination")
    restored()
end
for _,a in ipairs(west) do
    for _,b in ipairs(east) do
        for _,pair in ipairs({{a,b},{b,a}}) do
            trip(pair[1],pair[2],true)
            assert(#segments==2 and close(segments[1],mountain),"two straight tweens via the field, including Memory Match")
        end
    end
end
trip(west[1],west[2]);assert(#segments==1,"same plateau stays direct")
trip(east[1],east[2]);assert(#segments==1)
trip(vec(0,3,200),vec(424.5,97.4,-174.8),true);assert(#segments==1,"old sky-route values cannot re-enable a height detour")
trip(vec(-500,68,-180),vec(510,68,-180),true);assert(#segments==1,"other trips are straight even when their line intersects the cave buffer")
trip(mountain,west[1]);assert(#segments==1,"do not repeat Mountain Top when already there")
trip(west[1],mountain);assert(#segments==1)
reset();root.Position=west[1];root.CFrame=frame(root.Position)
onWait=function() move.halt(true) end
assert(not move.fly(east[1]) and #segments==1,"Stop at Mountain Top cannot start the second leg")
restored()
reset();root.Position=west[1];root.CFrame=frame(root.Position)
assert(move.flyDirect(east[1]) and #segments==1,"combat's precise flight remains explicit")
restored()
print("Mountain Top tween passed: 24 field/toy crossings, exactly two straight segments, no height detours, local trips, stop and combat")
reset()
local release,reservation=move.reserve()
assert(release and move.reservation==reservation and flight(),"a reserved worker can perform its own trip")
local other=coroutine.create(function()
    assert(not move.fly(vec(20,0,0)) and not move.hopTo(vec(20,0,0)),"background trips cannot interrupt a reserved minigame")
    assert(move.flyDirect(vec(25,0,0)),"a combat trip can still preempt a minigame")
end)
assert(coroutine.resume(other));release();assert(not move.reservation)
local oldRelease=move.reserve();move.halt(true);move.halt(false)
local newRelease,newReservation=move.reserve();oldRelease()
assert(move.reservation==newReservation,"stale cleanup cannot release a newer reservation")
newRelease();assert(not move.reservation)
print("Movement reservation passed: owned travel, blocked background trips, combat preemption, stop and stale cleanup")
