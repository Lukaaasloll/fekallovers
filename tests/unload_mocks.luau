-- Fixture for test_unload.py; embeds the real unload entrypoint and startup gate.
local environment, events = {}, {}
local function event(name) events[name] = (events[name] or 0) + 1 end
local function node(name, class, parent)
    local object = {Name=name, ClassName=class, Parent=parent, children={}}
    if parent then parent.children[#parent.children+1] = object end
    function object:IsA(want) return self.ClassName == want end
    function object:GetChildren()
        local list = {}
        for _, child in ipairs(self.children) do if child.Parent == self then list[#list+1] = child end end
        return list
    end
    function object:GetDescendants()
        local list = {}
        local function walk(current)
            for _, child in ipairs(current:GetChildren()) do list[#list+1] = child; walk(child) end
        end
        walk(self); return list
    end
    function object:FindFirstChild(want)
        for _, child in ipairs(self:GetChildren()) do if child.Name == want then return child end end
    end
    function object:FindFirstChildOfClass(want)
        for _, child in ipairs(self:GetChildren()) do if child.ClassName == want then return child end end
    end
    function object:Destroy()
        if self.destroyed then return end
        if self.fail then error("synthetic destroy failure") end
        if self.onDestroy then self.onDestroy() end
        self.destroyed = true
        for _, child in ipairs(self:GetChildren()) do child:Destroy() end
        self.Parent = nil
    end
    return object
end
local player = node("Tester", "Player")
local playerGui = node("PlayerGui", "PlayerGui", player)
player.Character = node("Character", "Model")
local root = node("HumanoidRootPart", "Part", player.Character); root.Position = "current position"
local moveForce = node("KSMove", "BodyVelocity", root)
local holdForce = node("KSHold", "BodyVelocity", root)
local gyro = node("KSGyro", "BodyGyro", root)
local foreignForce = node("OtherScript", "BodyVelocity", root)
local humanoid = node("Humanoid", "Humanoid", player.Character)
function humanoid:MoveTo(position) assert(position == root.Position); event("stop walking") end
local coreGui, hiddenGui = node("CoreGui", "CoreGui"), node("Hidden", "Folder")
local gameGui = node("Game", "ScreenGui", playerGui)
local card = node("Card", "ImageButton", gameGui)
card.Image = "game-owned hidden face"; card.Visible = false
local remembered = node("AstraRememberedCard", "Frame", card)
local unrelated = node("OtherMenu", "ScreenGui", hiddenGui)
local sameNameWrongClass = node("Astra", "Folder", coreGui)
local menus = {
    node("Astra", "ScreenGui", hiddenGui), node("Astra", "ScreenGui", hiddenGui),
    node("Pollenix", "ScreenGui", coreGui), node("KittySense", "ScreenGui", playerGui),
    node("AstraSplash", "ScreenGui", hiddenGui), node("PollenixSplash", "ScreenGui", playerGui),
}
local cfg = {flags={autodig=true, autosave=true, _farmWasOn=true}, field="Pine Tree Forest"}
environment.AstraCfg, environment.PollenixCfg = cfg, cfg
environment.AstraBase, environment.PollenixBase = "explicit base", "legacy explicit base"
environment.Unrelated = {running=true}
local oldSID = "injected session"
environment.AstraSID, environment.PollenixSID = oldSID, oldSID
local function spawn(fn)
    local thread = type(fn) == "thread" and fn or coroutine.create(fn)
    local ok, message = coroutine.resume(thread); assert(ok, message)
    return thread
end
local scheduler = {spawn=spawn, defer=spawn}
scheduler.delay = function(_, fn) return spawn(fn) end
local gates = {}
for _, prefix in ipairs({"Astra", "Pollenix"}) do
    local gate = assert(loadstring(startupSource))()().new(scheduler, function() return environment[prefix.."SID"] == oldSID end)
    gate.task.spawn(function() event("worker") end)
    environment[prefix.."Startup"] = gate; gates[#gates+1] = gate
    if scenario == "running" then gate.release() end
end
menus[5].onDestroy = function()
    assert(environment.AstraSID ~= oldSID, "splash destroyed before session invalidation")
    for _, gate in ipairs(gates) do assert(gate.phase == "cancelled"); gate.release() end
end
local cancelled, collisionRestored = false, false
local movement = {_tw={Cancel=function() cancelled=true end}}
function movement.halt(on)
    assert(on and environment.AstraSID ~= oldSID)
    collisionRestored=true; event("halt")
end
local combat = {stop=function() event("combat stop") end}
local core = {running=true, farmOn=true, roboRound=true, Combat=combat}
function core.stop()
    assert(core.stopped and not core.running and not core.roboRound)
    event("farm stop")
    if scenario == "cleanup_errors" then error("synthetic core failure") end
end
local mods = {core=core, movement=movement, combat=combat,
    robobear={stop=function() event("robo stop") end},
    memory={stopHints=function()
        event("hint stop")
        if scenario == "cleanup_errors" then error("synthetic hints failure") end
    end},
    actions={releaseDig=function() event("dig release") end}, ui={gui=menus[1]}}
local bridge = {running=true, account=player.Name, stop=function() error("must not delete enabled marker") end}
local foreignBridge = {running=true, account="OtherAccount"}
local death = {Disconnect=function() event("disconnect") end}
environment.Astra, environment.Pollenix, environment.KittySense = core, core, core
environment.AstraMods, environment.PollenixMods = mods, mods
environment.AstraDeathConn, environment.PollenixDeathConn = death, death
environment.AstraBridge, environment.PollenixBridge = bridge, bridge
environment.AstraBridge_Tester, environment.PollenixBridge_Tester = bridge, bridge
environment.AstraBridge_OtherAccount = foreignBridge
environment.AstraSSB, environment.PollenixSSB = {}, {}
environment.AstraHub, environment.PollenixHub = {}, {}
environment.AstraLoading, environment.PollenixLoading = oldSID, oldSID
if scenario == "cleanup_errors" then
    local broken = node("Pollenix", "ScreenGui", hiddenGui); broken.fail=true
end
if scenario == "legacy" then
    local keys = {}
    for name in pairs(environment) do if name:sub(1,5) == "Astra" then keys[#keys+1]=name end end
    for _, name in ipairs(keys) do environment[name]=nil end
    menus[5].onDestroy=nil
elseif scenario == "no_session" then
    environment={Unrelated=environment.Unrelated}
    for _, menu in ipairs(menus) do menu.onDestroy=nil; menu:Destroy() end
    remembered:Destroy()
end
local mockGame = {GetService=function(_, name)
    if name == "Players" then return {LocalPlayer=scenario ~= "no_player" and player or nil} end
    if name == "CoreGui" then return coreGui end
    error("unexpected service "..name)
end}
local mockGlobals = setmetatable({getgenv=function() return environment end, game=mockGame,
    gethui=function() return hiddenGui end, print=function() end, warn=function() event("warning") end,
    writefile=function() error("must not write settings") end, delfile=function() error("must not delete files") end,
}, {__index=getfenv()})
local function run()
    local entry = assert(loadstring(unloadSource))
    setfenv(entry, mockGlobals)
    return entry()
end
local before = events.worker or 0
local report = run()
assert((events.worker or 0) == before, "unload released startup workers")
assert(environment.AstraSID ~= oldSID and environment.PollenixSID == environment.AstraSID)
assert(not environment.AstraLoading and not environment.PollenixLoading)
assert(not environment.Astra and not environment.Pollenix and not environment.KittySense)
assert(not environment.AstraMods and not environment.PollenixMods)
assert(not environment.AstraStartup and not environment.PollenixStartup)
assert(not environment.AstraSSB and not environment.PollenixSSB)
assert(environment.Unrelated.running and unrelated.Parent and foreignForce.Parent and sameNameWrongClass.Parent)
assert(card.Image == "game-owned hidden face" and card.Visible == false and card.Parent == gameGui)
if scenario ~= "no_session" then
    assert(core.stopped and not core.running and not core.farmOn and not core.roboRound)
    assert(movement.stopped and cancelled and collisionRestored)
    assert(events["farm stop"] == 1 and events["halt"] == 1 and events.disconnect == 1)
    assert(events["robo stop"] == 1 and events["dig release"] == 1)
    assert(environment.PollenixCfg == cfg and cfg.flags.autodig and cfg.flags.autosave and cfg.flags._farmWasOn)
    assert(environment.PollenixBase == "legacy explicit base")
    for _, menu in ipairs(menus) do
        if scenario ~= "no_player" or menu.Parent ~= playerGui then assert(menu.destroyed) end
    end
    if scenario ~= "no_player" then
        assert(not bridge.running and foreignBridge.running)
        assert(not environment.AstraBridge_Tester and not environment.PollenixBridge_Tester)
        assert(not moveForce.Parent and not holdForce.Parent and not gyro.Parent)
        assert(remembered.destroyed and events["stop walking"] == 1)
    end
end
assert((#report.errors > 0) == (scenario == "cleanup_errors"))
local stops = events["farm stop"]
local walking = events["stop walking"]
run()
assert(events["farm stop"] == stops and events["stop walking"] == walking, "repeat unload touched the character")
print("Unload "..scenario.." passed")
