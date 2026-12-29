-- Stop the current Astra / legacy Pollenix session without deleting saved settings.
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/unload.lua"))()
local env = (getgenv and getgenv()) or _G
local failures = {}
local function attempt(label, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then failures[#failures + 1] = label .. ": " .. tostring(result) end
    return ok, result
end
local function call(object, name, ...)
    if type(object) == "table" and type(object[name]) == "function" then
        return attempt(name, object[name], ...)
    end
end
local function unique(...)
    local result, seen = {}, {}
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if type(value) == "table" and not seen[value] then
            seen[value] = true; result[#result + 1] = value
        end
    end
    return result
end

local modules = unique(env.AstraMods, env.PollenixMods)
local cores = unique(env.Astra, env.Pollenix, env.KittySense)
local hadRuntime = #modules > 0 or #cores > 0 or env.AstraStartup ~= nil or env.PollenixStartup ~= nil

-- Use a fresh, non-nil identity: clearing SID to nil could revive a very old nil-SID worker.
-- Invalidate workers BEFORE destroying a splash whose completion callback can release them.
local stopped = {}
env.AstraSID, env.PollenixSID = stopped, stopped
for _, gate in ipairs(unique(env.AstraStartup, env.PollenixStartup)) do call(gate, "cancel") end
env.AstraLoading, env.PollenixLoading = nil, nil

local seenCores, seenModules = {}, {}
local function stopCore(core)
    if type(core) ~= "table" or seenCores[core] then return end
    seenCores[core] = true
    core.stopped, core.running, core.farmOn = true, false, false
    core.roboRound, core._roboStarted, core.paused, core.converting = false, false, false, false
    call(core, "stop") -- toggle(false) saves settings; stop() only changes runtime state.
    call(core, "unload")
    call(core.Combat, "stop")
end
local function stopModules(mods)
    if seenModules[mods] then return end
    seenModules[mods] = true
    stopCore(mods.core)
    local move = mods.movement
    if type(move) == "table" then
        move.stopped = true
        call(move, "halt", true) -- cancels travel and restores the original collision flags.
        if move._tw then attempt("cancel travel", function() move._tw:Cancel() end); move._tw = nil end
    end
    call(mods.combat, "stop")
    call(mods.robobear, "stop")
    call(mods.memory, "stopHints")
    call(mods.actions, "releaseDig")
    call(mods.hivecombo, "stop")
    call(mods.walkspeed, "stop")
    if mods.ui and mods.ui.gui then attempt("menu", function() mods.ui.gui:Destroy() end) end
end
for _, core in ipairs(cores) do stopCore(core) end
for _, mods in ipairs(modules) do stopModules(mods) end

local player
pcall(function() player = game:GetService("Players").LocalPlayer end)
-- Stop this account's bridge in memory. B.stop() also deletes its persistent enabled marker.
local bridges = unique(env.AstraBridge, env.PollenixBridge,
    player and env["AstraBridge_" .. player.Name], player and env["PollenixBridge_" .. player.Name])
for _, bridge in ipairs(bridges) do
    if not bridge.account or (player and bridge.account == player.Name) then bridge.running = false end
end
if player then
    env["AstraBridge_" .. player.Name], env["PollenixBridge_" .. player.Name] = nil, nil
end
local disconnected = {}
for _, name in ipairs({"AstraDeathConn", "PollenixDeathConn"}) do
    local connection = env[name]
    if connection and not disconnected[connection] then
        disconnected[connection] = true
        attempt(name, function() connection:Disconnect() end)
    end
end

local roots, seenRoots = {}, {}
local function root(fn)
    local ok, value = pcall(fn)
    if ok and value and not seenRoots[value] then seenRoots[value] = true; roots[#roots + 1] = value end
end
root(function() return gethui and gethui() end)
root(function() return game:GetService("CoreGui") end)
root(function() return player and player:FindFirstChildOfClass("PlayerGui") end)
local names = {Astra=true, Pollenix=true, KittySense=true, AstraSplash=true, PollenixSplash=true}
for _, container in ipairs(roots) do
    attempt("find menus", function()
        for _, child in ipairs(container:GetChildren()) do
            if names[child.Name] and child:IsA("ScreenGui") then
                attempt("remove " .. child.Name, function() child:Destroy() end)
            end
        end
        -- Remembered-card annotations live inside the game's board, outside our ScreenGui.
        for _, child in ipairs(container:GetDescendants()) do
            if child.Name == "AstraRememberedCard" and child:IsA("Frame") then
                attempt("remove remembered card", function() child:Destroy() end)
            end
        end
    end)
end
if hadRuntime then
    attempt("stop character travel", function()
        local character = player and player.Character
        local part = character and character:FindFirstChild("HumanoidRootPart")
        if part then
            for name, class in pairs({KSMove="BodyVelocity", KSHold="BodyVelocity", KSGyro="BodyGyro"}) do
                local force = part:FindFirstChild(name)
                if force and force:IsA(class) then
                    attempt(name, function() force:Destroy() end)
                end
            end
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            if humanoid then humanoid:MoveTo(part.Position) end
        end
    end)
end

-- Leave configuration, explicit base overrides, assets, files and other scripts alone.
for _, prefix in ipairs({"Astra", "Pollenix"}) do
    for _, suffix in ipairs({"", "Mods", "Startup", "SSB", "Hub", "Bridge", "DeathConn"}) do
        env[prefix .. suffix] = nil
    end
end
env.KittySense = nil
if #failures > 0 then warn("[Astra] Unload cleanup errors: " .. table.concat(failures, " | "))
else print("[Astra] Unloaded this session.") end
return {errors=failures}
