-- Astra | Bee Swarm Simulator macro loader (fetches modules from GitHub)
-- Run in your executor:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/loader.lua"))()
-- getgenv().AstraBase = ".../fekallovers/<commit>/" loads an exact commit (skips GitHub's 5-min cache)
-- Preserve options and console aliases from earlier releases.
local env = getgenv()
local aliases = {}
for key, value in pairs(env) do
    if type(key) == "string" and key:sub(1, 8) == "Pollenix" then
        local currentKey = "Astra" .. key:sub(9)
        if env[currentKey] == nil then aliases[currentKey] = value end
    end
end
for key, value in pairs(aliases) do env[key] = value end
-- same commit as the hub resolved (raw "main" is cached by GitHub for minutes: modules came from an old version)
local BASE = (getgenv and (getgenv().AstraBase or (getgenv().AstraHub and getgenv().AstraHub.base)))
    or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
-- re-inject safety: stop the previous copy (its loops check AstraSID) and remove its GUI
pcall(function()
    local me=game:GetService("Players").LocalPlayer
    local bridge=me and env["AstraBridge_"..me.Name]
    if bridge then bridge.running=false end
    local previous=getgenv().AstraStartup
    if previous and previous.cancel then previous.cancel() end
    local old = getgenv().Astra
    if old and old.unload then pcall(old.unload) elseif old and old.stop then pcall(old.stop) end
    local memory=getgenv().AstraMods and getgenv().AstraMods.memory
    if memory and memory.stopHints then pcall(memory.stopHints) end
    local root = (gethui and gethui()) or game:GetService("CoreGui")
    for _, n in ipairs({ "Astra", "Pollenix", "KittySense", "AstraSplash", "PollenixSplash" }) do
        local g = root:FindFirstChild(n); if g then g:Destroy() end
        local pg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild(n); if pg then pg:Destroy() end
    end
end)
local MYSID = tostring(os.clock()) .. "-" .. tostring(math.random(1, 1e9))
getgenv().AstraSID = MYSID
env.PollenixSID = MYSID
env.AstraLoading=MYSID
-- Two loads at the same time (autoexec + a manual/bridge load, a teleport) used to BOTH run: every module
-- reads AstraSID when it loads, so the older load picked up the newer ID halfway and kept farming
-- invisibly next to the new one (Stop / Auto Farm off then did nothing, two copies moved the character).
-- Now a load that's been overtaken stops right there.
local superseded = false
local function current() return getgenv().AstraSID == MYSID end
local Modules, Loaded, Loading, Failed, Done = {}, {}, {}, {}, {}
local Gate
local function logLoad(msg)
    warn("[Astra] " .. msg)
    pcall(function()
        local p = "Pollenix_bridge/load_errors.txt"
        local old = (isfile and isfile(p)) and readfile(p) or ""
        writefile(p, old .. os.date("%H:%M:%S ") .. msg .. "\n")
    end)
end
-- every module runs ONCE per load. Before: a module that errored half-way (or was asked for again while it
-- was still loading) got loaded a second time - its first copy's loops kept running next to the second
-- (verified: two "core" copies with the same load ID, the hidden one kept farming after Auto Farm OFF).
local function req(name)
    if Done[name] then return Loaded[name] end
    if Failed[name] then error(Failed[name], 0) end
    if Loading[name] then
        if Loading[name] == coroutine.running() then error("[Astra] circular require: " .. name, 0) end
        while Loading[name] and not Done[name] and not Failed[name] do task.wait(0.05) end
        if Failed[name] then error(Failed[name], 0) end
        return Loaded[name]
    end
    Loading[name] = coroutine.running()
    local ok, res = pcall(function()
        if not Modules[name] then
            local src = game:HttpGet(BASE .. name .. ".lua")
            local chunk=assert(loadstring(src,name))
            -- Only visual loading modules use the native scheduler before readiness.
            -- Each other module gets a local task facade; global task stays untouched.
            if Gate and name~="intro" and name~="astra" and name~="vesper" then
                setfenv(chunk,setmetatable({task=Gate.task},{__index=getfenv(chunk)}))
            end
            Modules[name] = chunk()   -- each module = function(req) -> table
        end
        if not current() then superseded = true; error("[Astra] a newer load started - this one stops", 0) end
        return Modules[name](req)
    end)
    Loading[name] = nil
    if not ok then
        Failed[name] = tostring(res)
        if not superseded then logLoad("module " .. name .. " failed: " .. tostring(res)) end
        error(res, 0)
    end
    Loaded[name] = res; Done[name] = true
    return res
end

Gate=req("startup").new(task,current)
env.AstraStartup=Gate

----------------------------------------------------------------------
-- Astra intro (intro.lua: shooting stars, the star mark, the real load progress). If it can't load,
-- everything still loads - just without the picture.
----------------------------------------------------------------------
local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local intro
pcall(function() intro = req("intro").new() end)
local function progress(p, text) if intro then pcall(intro.progress, p, text) end end

----------------------------------------------------------------------
-- load everything (each step = one bar segment)
----------------------------------------------------------------------
local STEPS = {
    { "config",   "Loading preferences" },
    { "map",      "Mapping the fields" },
    { "state",    "Reading your hive" },
    { "actions",  "Connecting actions" },
    { "movement", "Preparing movement" },
    { "patterns", "Loading farm patterns" },
    { "tokens",   "Indexing tokens" },
    { "hive",     "Connecting hive tools" },
    { "combat",   "Preparing combat" },
    { "events",   "Watching field events" },
    { "stickers", "Loading sticker tools" },
    { "progression", "Reading progression" },
    { "route", "Preparing your route" },
    { "itemgoals", "Loading item goals" },
    { "advance", "Preparing hive upgrades" },
    { "core",     "Starting farm controls" },
    { "sessionstats", "Starting the session tracker" },
    { "webhook",  "Loading webhook preferences" },
    { "serverhop","Preparing server tools" },
    { "ui",       "Building the Astra menu" },
}
local Core
local okUI = false
for i, s in ipairs(STEPS) do
    if superseded or not current() then superseded = true; break end
    progress((i - 1) / #STEPS, s[2])
    local ok = pcall(function()
        if s[1] == "ui" then req("ui"); okUI = true else req(s[1]) end
    end)
    if s[1] == "core" then Core = Loaded.core end
    if not ok and s[1] == "core" then progress((i - 0.5) / #STEPS, "Couldn't load core - check console (F9)") end
end

if superseded or not current() then
    Gate.cancel()
    if intro then pcall(intro.destroy) end
    pcall(function() if Core then Core.stop() end end)
    return
end
if Core then Core.Stickers = Loaded.stickers; Core.Progression = Loaded.progression; Core.Route = Loaded.route end
getgenv().Astra = Core       -- console control: Astra.start() / Astra.stop()
getgenv().KittySense = Core     -- old name still works
getgenv().AstraCfg = Loaded.config   -- console access to settings (AstraCfg.flags...)
getgenv().AstraMods = Loaded          -- every loaded module (diagnostics: AstraMods.hive, .movement, ...)

-- API for the SSB Discord bot (its bridge jobs call AstraSSB.handle)
if Core then
    local function fmt(n)
        n = tonumber(n) or 0
        for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
            if n >= u[1] then return ("%.2f%s"):format(n / u[1], u[2]) end
        end
        return tostring(math.floor(n))
    end
    getgenv().AstraSSB = {
        game = "Bee Swarm Simulator",
        handle = function(cmd, arg)
            if not Gate.ready then return {ok=false,text="Astra is still loading; automation is paused"} end
            local Cfg, Combat = Loaded.config, Core.Combat or {}
            if cmd == "status" then
                local st = {}
                pcall(function() st = require(game:GetService("ReplicatedStorage").ClientStatCache):Get() end)
                local now = "idle"
                if Combat.busy then now = "fighting " .. tostring(Combat.fightName or "a monster")
                elseif Core.roboRound then now = "Robo Bear round"
                elseif Core.converting then now = "converting honey"
                elseif Core.running then now = "farming " .. tostring(Core.targetField or Cfg.field or "") end
                local lines = {
                    "Now: " .. now,
                    "Honey: " .. fmt(st.Honey),
                    "Farm " .. (Core.running and "running" or "stopped") .. ", field " .. tostring(Core.targetField or Cfg.field),
                }
                local e = Core.lastError
                if Combat.lastError and (not e or Combat.lastError > e) then e = Combat.lastError end
                if e then lines[#lines + 1] = "Last error: " .. e:sub(1, 120) end
                if Core.Route and Core.Route.status and Cfg.flags and Cfg.flags.routeRun then lines[#lines + 1] = "Route: " .. tostring(Core.Route.status) end
                return { ok = true, game = "Bee Swarm Simulator", lines = lines }
            elseif cmd == "farm" then
                Core.toggle(arg == true)
                return { ok = true, text = "Farm " .. (arg == true and "started" or "stopped") }
            elseif cmd == "stats" then
                local St = Loaded.sessionstats
                if not St then return { ok = false, text = "Stats are not loaded" } end
                return { ok = true, game = "Bee Swarm Simulator", lines = St.lines() }
            end
            return { ok = false, text = "This command does not apply to Bee Swarm Simulator" }
        end,
    }
end

-- SSB commands for THIS account (the bot can run several accounts): the bot drops
-- Pollenix_bridge/ssb_cmd_<name>.json = { id, cmd, arg }; this account answers in ssb_res_<id>.json.
-- Only the fixed AstraSSB.handle commands - no code comes from the bot. Works without the file bridge.
if getgenv().AstraSSB then
    local SSB = getgenv().AstraSSB
    local HS = game:GetService("HttpService")
    local me = plr.Name
    local file = "Pollenix_bridge/ssb_cmd_" .. me .. ".json"
    Gate.task.spawn(function()
        while getgenv().AstraSID == MYSID do
            local ok, body = pcall(function() return isfile(file) and readfile(file) end)
            if ok and body and #body > 0 then
                pcall(delfile, file)
                local okJ, job = pcall(function() return HS:JSONDecode(body) end)
                if okJ and type(job) == "table" and job.id then
                    local okH, res = pcall(SSB.handle, tostring(job.cmd), job.arg)
                    res = okH and res or { ok = false, text = "error: " .. tostring(res) }
                    res.game, res.account = res.game or SSB.game, me
                    pcall(writefile, "Pollenix_bridge/ssb_res_" .. tostring(job.id):gsub("[^%w_]", "") .. ".json", HS:JSONEncode(res))
                end
            end
            task.wait(1)
        end
    end)
end

local errors={}
for name in pairs(Failed) do if name~="intro" then errors[#errors+1]=name end end
table.sort(errors)
local loadOk=okUI and Core~=nil and #errors==0
local function activate()
    if not current() or Gate.phase~="loading" then Gate.cancel(); return end
    local ok=pcall(function()
        if Loaded.ui and Loaded.ui.reveal then Loaded.ui.reveal() end
        assert(Loaded.ui and Loaded.ui.gui and Loaded.ui.gui.Enabled,"menu is not ready")
    end)
    if not ok then
        Gate.cancel()
        pcall(function() Loaded.ui.gui.Enabled=false end)
        logLoad("menu activation failed; automation remains paused")
        return
    end
    env.AstraLoading,env.PollenixLoading=nil,nil
    Gate.release()
end
-- Workers start only after the successful splash has fully closed. Skip hides
-- the picture but cannot bypass module initialization or unlock the menu early.
if loadOk then
    if intro then
        local ok=pcall(intro.finish,true,nil,activate)
        if not ok then Gate.cancel(); logLoad("splash completion failed; automation remains paused") end
    else activate() end
else
    Gate.cancel()
    local why="Couldn't finish loading"..(#errors>0 and (": "..table.concat(errors,", ")) or "")..". Automation is paused (F9 for details)."
    if intro then pcall(intro.finish,false,why) end
    logLoad(why)
end

-- Start one bridge per account only after successful loading. A fresh install
-- does not require an enabled marker or a second loadstring.
pcall(function()
    local key = "AstraBridge_" .. plr.Name
    local b = getgenv()[key]
    if env.AstraBridgeEnabled~=false and not (b and b.running) then
        Gate.task.spawn(function() pcall(function() loadstring(game:HttpGet(BASE .. "bridge.lua"), "=bridge")() end) end)
    end
end)

aliases = {}
for key, value in pairs(env) do
    if type(key) == "string" and key:sub(1, 5) == "Astra" then aliases["Pollenix" .. key:sub(6)] = value end
end
for key, value in pairs(aliases) do env[key] = value end
if loadOk then
    warn("=== Astra loaded  (press the key right of L to hide/show menu) ===")
else
    warn("=== Astra could not finish loading; automation remains paused (F9 for details) ===")
end
return Core
