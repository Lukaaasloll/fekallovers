-- games/tds.lua — Pollenix for Tower Defense Simulator (GameId 1176784616; lobby 3260590327, match e.g. 5591597781)
-- Loaded by hub.lua.
--   * Strategy recorder: play a match normally while recording; every tower action is saved with its wave.
--   * Strategy player: repeats the recorded actions (retries until you have the cash).
--   * Auto difficulty vote + ready, auto skip, after the match: Play Again / back to lobby.
--   * Reloads itself after teleports, so the loop (match -> rematch -> match) keeps going.
--
-- Game API (read from the game's own client code):
--   Network.Channel("Troops"):InvokeServer("Place", {Position = Vector3, Rotation = CFrame}, towerName) -> model | error text
--   Troops: "Upgrade","Set",{Troop,Path} | "Sell",{Troop} | "Target","Set",{Troop,Target} | "Abilities","Activate",{Name,Troop,Data}
--   Network.Channel("Voting"):InvokeServer("Skip")          Network.Channel("Difficulty"):InvokeServer("Vote", name) / ("Ready")
--   NewNetwork.Channel("GameManager"):fireServer("Rematch")  NewNetwork.Channel("Teleport"):fireServer("backToLobby")
-- On the wire a Network channel call is ReplicatedStorage.RemoteFunction:InvokeServer(channel, ...).

local env = (getgenv and getgenv()) or _G
local HUB = env.PollenixHub or {}
local BASE = HUB.base or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"

pcall(function() if env.PollenixTDS and env.PollenixTDS.stop then env.PollenixTDS.stop() end end)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local plr = Players.LocalPlayer
local LOBBY = game.PlaceId == 3260590327

local UI = loadstring(game:HttpGet(BASE .. "games/tds_ui.lua"), "=tds_ui")()
local Plans = loadstring(game:HttpGet(BASE .. "games/tds_plans.lua"), "=tds_plans")()
-- strategies saved as text in workspace/Pollenix_tds/strats/*.txt (the "TDS:" script format) - read, never run
pcall(function()
    if not isfolder("Pollenix_tds/strats") then makefolder("Pollenix_tds/strats") end
    for _, path in ipairs(listfiles("Pollenix_tds/strats")) do
        local name = tostring(path):match("([^/\\]+)%.txt$")
        if name then
            local ok, st = pcall(Plans.importScript, readfile(path), name)
            if ok and st then Plans.addImported(st) end
        end
    end
end)
local Loadout
if LOBBY then
    pcall(function() Loadout = loadstring(game:HttpGet(BASE .. "games/tds_loadout.lua"), "=tds_loadout")()(Plans) end)
end
local Auto -- automatic strategy module, loaded further down

-- a second load (autoexec + pasted loader, or a reload) stops the running copy first; two copies placed every
-- tower twice and toggled the Ace Pilot's reverse against each other (22.12)
do
    local prev = env.PollenixTDS
    if type(prev) == "table" and type(prev.stop) == "function" then pcall(prev.stop) end
end
local T = { running = true, conns = {} }
env.PollenixTDS = T
local function conn(c) T.conns[#T.conns + 1] = c return c end
local function alive() return T.running and env.PollenixTDS == T end

-- Keep the next teleport available even if this client fails to mount its HUD.
pcall(function()
    local q = queue_on_teleport or (syn and syn.queue_on_teleport)
    if q then q('loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/boot.lua"))()') end
end)

-- Do not initialize game modules, recording or automation during the native
-- loading sequence. A replacement loader cancels this wait via alive().
function T.stop() T.running = false end
do
    local started, notified = os.clock(), false
    while alive() and not Plans.hudReady(plr:FindFirstChildOfClass("PlayerGui"), LOBBY) do
        if not notified and os.clock() - started >= 20 then
            notified = true
            warn("[Vesper TDS] Waiting for the native HUD. Automation is paused.")
            pcall(function()
                game:GetService("StarterGui"):SetCore("SendNotification", {
                    Title = "Vesper", Text = "Waiting for the TDS interface. Automation is paused.", Duration = 8,
                })
            end)
        end
        task.wait(notified and 1 or 0.25)
    end
    if not alive() then return end
end

---------------------------------------------------------------- settings (persist across matches)
local DIR = "Pollenix_tds"
pcall(function() if not isfolder(DIR) then makefolder(DIR) end end)
local SETTINGS_FILE = DIR .. "/settings.json"
local F = { strategy = "", source = "Off", goal = "Custom", difficulty = "Easy", autoDifficulty = false, autoSkip = false,
    skipFrom = 1, afterGame = "Nothing", antiAfk = true, autoJoin = false, joinMode = "survival", autoReady = false, opening = 4, learnMode = "Learn",
    maxSpeed = true, webhook = "", autoClaim = true, strat = "" }
pcall(function()
    local saved = HttpService:JSONDecode(readfile(SETTINGS_FILE))
    for k, v in pairs(saved) do if F[k] ~= nil then F[k] = v end end
end)
local function saveSettings() pcall(function() writefile(SETTINGS_FILE, HttpService:JSONEncode(F)) end) end

---------------------------------------------------------------- network
local Network, NewNetwork
pcall(function() Network = require(RS.Shared.Modules.Network) end)
pcall(function() NewNetwork = require(RS.Shared.Modules.NewNetwork) end)
local RF, RE = RS:FindFirstChild("RemoteFunction"), RS:FindFirstChild("RemoteEvent")

local function invoke(channel, ...)
    local args = { ... }
    local ok, a, b = pcall(function()
        if Network then return Network.Channel(channel):InvokeServer(table.unpack(args)) end
        return RF:InvokeServer(channel, table.unpack(args))
    end)
    if not ok then return nil, a end
    return a, b
end
local function newFire(channel, ...)
    local args = { ... }
    return pcall(function()
        if NewNetwork then NewNetwork.Channel(channel):fireServer(table.unpack(args)) return end
        RE:FireServer(channel, table.unpack(args))
    end)
end

---------------------------------------------------------------- game state helpers
local myRep
local function cash()
    if not (myRep and myRep.Parent) then
        myRep = nil
        local reps = game:GetService("ReplicatedStorage"):FindFirstChild("StateReplicators")
        if reps then
            for _, f in ipairs(reps:GetChildren()) do
                if f:GetAttribute("UserId") == game:GetService("Players").LocalPlayer.UserId then myRep = f break end
            end
        end
    end
    local v = myRep and myRep:GetAttribute("Cash")
    if type(v) == "number" then return v end
    local c = game:GetService("Players").LocalPlayer:FindFirstChild("Cash")
    return c and c.Value or 0
end

local waveLabel
local GameState
pcall(function() GameState = require(RS.Shared.Modules.GameState) end)
local function wave()
    if GameState then
        if type(GameState.Wave) == "number" then return GameState.Wave end
        for _, getter in ipairs({ "Get", "GetState" }) do
            local ok, v = pcall(function() return GameState[getter](GameState, "Wave") end)
            if ok and type(v) == "number" then return v end
            ok, v = pcall(function() return GameState[getter]("Wave") end)
            if ok and type(v) == "number" then return v end
        end
    end
    -- UI fallback: the "N / M" text next to "Wave:"
    if waveLabel and waveLabel.Parent then
        local n = tonumber(waveLabel.Text:match("^%s*(%d+)"))
        if n then return n end
    end
    local pg = plr:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextLabel") and d.Text == "Wave:" then
                for _, s in ipairs(d.Parent:GetDescendants()) do
                    if s:IsA("TextLabel") and s.Text:match("^%s*%d+%s*/%s*%d+") then
                        waveLabel = s
                        return tonumber(s.Text:match("^%s*(%d+)"))
                    end
                end
            end
        end
    end
    return 0
end

local function towersFolder() return workspace:FindFirstChild("Towers") end
local function pivot(m) local ok, cf = pcall(function() return m:GetPivot() end) return ok and cf.Position or nil end

local function visibleButton(text)
    local pg = plr:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil end
    for _, d in ipairs(pg:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text == text then
            local ok, vis = pcall(function()
                local cur = d
                while cur and cur:IsA("GuiObject") do
                    if not cur.Visible then return false end
                    cur = cur.Parent
                end
                return true
            end)
            if ok and vis then return d end
        end
    end
    return nil
end

---------------------------------------------------------------- (de)serialising call arguments
local towerIndex = {}   -- model -> index (recording and playback)
local towerByIndex = {} -- index -> model (playback)

local function ser(v)
    local t = typeof(v)
    if t == "Vector3" then return { __v3 = { v.X, v.Y, v.Z } }
    elseif t == "CFrame" then return { __cf = { v:GetComponents() } }
    elseif t == "EnumItem" then return { __enum = tostring(v) }
    elseif t == "Instance" then
        if towerIndex[v] then return { __troop = towerIndex[v] } end
        local ok, n = pcall(function() return v:GetFullName() end)
        return { __inst = ok and n or v.Name }
    elseif t == "table" then
        local o = {}
        for k, x in pairs(v) do o[tostring(k)] = ser(x) end
        if #v > 0 then o.__array = #v end
        return o
    end
    return v
end
local function resolvePath(path)
    local cur = game
    for name in path:gmatch("[^%.]+") do
        if cur == game and name == "Workspace" then cur = workspace
        else cur = cur and cur:FindFirstChild(name) end
    end
    return cur
end
local function deser(v)
    if type(v) ~= "table" then return v end
    if v.__v3 then return Vector3.new(table.unpack(v.__v3)) end
    if v.__cf then return CFrame.new(table.unpack(v.__cf)) end
    if v.__troop then return towerByIndex[v.__troop] end
    if v.__inst then return resolvePath(v.__inst) end
    if v.__enum then
        local ok, e = pcall(function()
            local _, enumName, item = v.__enum:match("^(Enum)%.([^%.]+)%.(.+)$")
            return Enum[enumName][item]
        end)
        return ok and e or nil
    end
    local o = {}
    if v.__array then
        for i = 1, v.__array do o[i] = deser(v[tostring(i)]) end
    else
        for k, x in pairs(v) do o[k] = deser(x) end
    end
    return o
end

---------------------------------------------------------------- recorder
local REC = { on = false, steps = {}, nextIdx = 0, t0 = 0 }
local status = "Select a goal to start a solo run."
local revision, lineup = 0, nil
local function resetLineup()
    revision += 1
    lineup = nil
end

local function bindPlacedTower(idx, pos)
    -- the server returns the model to the game; we find it ourselves: the new tower nearest to the placement
    local folder = towersFolder()
    if not folder then return end
    local deadline = os.clock() + 6
    while os.clock() < deadline do
        local best, bestD
        for _, m in ipairs(folder:GetChildren()) do
            local owner = m:FindFirstChild("Owner")
            if owner and owner.Value == plr.UserId and not towerIndex[m] then
                local p = pivot(m)
                local d = p and (Vector3.new(p.X, 0, p.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
                if d and d < .5 and (not bestD or d < bestD) then best, bestD = m, d end
            end
        end
        if best then towerIndex[best] = idx return end
        task.wait(0.1)
    end
end

local oldNamecall
local function installRecorder()
    if oldNamecall then return end
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if REC.on and self == RF and getnamecallmethod() == "InvokeServer" and not checkcaller() then
            local channel, action = ...
            if channel == "Troops" then
                local args = { select(2, ...) }
                pcall(function()
                    local step = { wave = wave(), t = math.floor((os.clock() - REC.t0) * 10) / 10, cash = cash() }
                    if action == "Place" then
                        REC.nextIdx = REC.nextIdx + 1
                        step.idx = REC.nextIdx
                        local info = args[2]
                        if type(info) == "table" and typeof(info.Position) == "Vector3" then
                            local pos, idx = info.Position, REC.nextIdx
                            task.spawn(bindPlacedTower, idx, pos)
                        end
                    end
                    step.args = ser(args)
                    step.args.__array = #args
                    REC.steps[#REC.steps + 1] = step
                    status = ("Recording — %d actions (last: %s, wave %d)"):format(#REC.steps, tostring(action), step.wave)
                end)
            end
        end
        return oldNamecall(self, ...)
    end))
end

local function stratFile(name) return DIR .. "/" .. name:gsub("[^%w%-_ ]", "") .. ".json" end

local function startRecording()
    if not pcall(installRecorder) then
        status = "Recording is unavailable in this session."
        return
    end
    REC.on, REC.steps, REC.nextIdx, REC.t0 = true, {}, 0, os.clock()
    towerIndex = {}
    status = "Recording — play normally, every tower action is saved"
end
local function stopRecording()
    REC.on = false
    local name = F.strategy ~= "" and F.strategy or ("strategy_" .. os.date("%m%d_%H%M"))
    name = name:gsub("[^%w%-_ ]", "")
    local key = name:lower()
    if key=="settings" or key=="session" or key=="limits" or key:match("^session_%d+$") or not name:match("%w") then
        name = "strategy_" .. os.date("%m%d_%H%M%S")
    end
    F.strategy = name
    saveSettings()
    local map = "?"
    pcall(function() map = GameState and GameState.MapName or map end)
    local data = { version = 1, created = os.date("%Y-%m-%d %H:%M"), placeId = game.PlaceId, map = map, steps = REC.steps }
    local ok = pcall(function() writefile(stratFile(name), HttpService:JSONEncode(data)) end)
    status = ok and ("Saved '%s' — %d actions"):format(name, #REC.steps) or "Could not save the strategy"
end

---------------------------------------------------------------- player
local PLAY = { on = false, session = 0 }

local function describe(step)
    local a = step.args
    return tostring(a["1"]) .. (type(a["2"]) == "string" and (" " .. a["2"]) or "")
end

local function playStrategy()
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(stratFile(F.strategy))) end)
    if not ok or type(data) ~= "table" or type(data.steps) ~= "table" then
        status = "Strategy '" .. F.strategy .. "' not found"
        PLAY.on = false
        return
    end
    PLAY.session = PLAY.session + 1
    local my = PLAY.session
    if GameState and GameState.MapName and data.map and data.map~="?" and data.map~=GameState.MapName then
        status = "Playback stopped: this recording is for "..tostring(data.map)
        PLAY.on = false
        return
    end
    towerByIndex, towerIndex = {}, {}
    local function still() return alive() and PLAY.on and PLAY.session == my end
    for i, step in ipairs(data.steps) do
        if not still() then return end
        -- wait for the recorded wave
        while still() and wave() < (step.wave or 0) do
            status = ("Step %d/%d (%s) — waiting for wave %d (now %d)"):format(i, #data.steps, describe(step), step.wave, wave())
            task.wait(0.5)
        end
        local args = deser(step.args)
        local action = args[1]
        if action == "Place" and Auto and args[2] and typeof(args[2].Position) == "Vector3" then
            local valid, exact = Auto.check({team=myRep and myRep:GetAttribute("Team")}, args[3], args[2].Position)
            if not valid then
                status = ("Step %d: recorded position blocked. Playback stopped."):format(i)
                PLAY.on = false
                return
            end
            args[2].Position = exact
        end
        local tries = 0
        while still() do
            tries = tries + 1
            -- actions on a tower ("Troop" in the 2nd or 3rd argument) need that tower to exist
            local ref
            for _, k in ipairs({ "2", "3" }) do
                local a = step.args[k]
                if type(a) == "table" and type(a.Troop) == "table" and a.Troop.__troop then ref = a.Troop.__troop end
            end
            if ref and not (towerByIndex[ref] and towerByIndex[ref].Parent) then
                status = ("Step %d: tower #%d is missing, skipping"):format(i, ref)
                break
            end
            local res, err = invoke("Troops", table.unpack(args))
            if action == "Place" then
                if typeof(res) == "Instance" then
                    local actual = pivot(res)
                    local wanted = args[2].Position
                    if actual and wanted and (math.abs(actual.X-wanted.X) > .25 or math.abs(actual.Z-wanted.Z) > .25) then
                        status = ("Step %d: tower landed off target. Playback stopped."):format(i)
                        PLAY.on = false
                        return
                    end
                    towerByIndex[step.idx] = res
                    towerIndex[res] = step.idx
                    break
                end
            elseif res then
                break
            elseif action ~= "Upgrade" then
                break -- sell / target / ability: one try is enough
            end
            if action=="Place" and (type(res)~="string" or not res:lower():find("cash") and not res:lower():find("money")
                and not res:lower():find("afford")) then
                status = ("Step %d: placement unconfirmed. Playback stopped."):format(i)
                PLAY.on = false
                return
            end
            status = ("Step %d/%d (%s) — waiting for cash (%s)"):format(i, #data.steps, describe(step), tostring(type(res) == "string" and res or err or cash()))
            task.wait(tries < 5 and 0.5 or 1)
        end
        status = ("Step %d/%d done: %s"):format(i, #data.steps, describe(step))
        task.wait(0.25)
    end
    if still() then PLAY.on=false status = "Strategy finished — " .. #data.steps .. " actions" end
end

---------------------------------------------------------------- automation loops
-- difficulty vote at match start
task.spawn(function()
    if LOBBY then return end
    local start = os.clock()
    while alive() and os.clock() - start < 60 do
        if F.autoDifficulty and F.joinMode == "survival" and F.goal ~= "Event" then
            local res = invoke("Difficulty", "Vote", F.difficulty)
            invoke("Difficulty", "Ready")
            if res ~= nil then break end
        end
        task.wait(2)
    end
end)

-- "Ready? 0/1 Required" before wave 1 (after the map vote, every queue incl. Hardcore) is the vote prompt
-- ReactOverridesVote: its button is Voting:InvokeServer("Skip") (Universal.Views.Vote), checked 20.12 - the
-- count went 0/1 -> 1/1. Difficulty "Ready" is sent too for the difficulty screen. Before this only the
-- Survival difficulty vote pressed anything, so Hardcore matches sat on the Ready screen.
task.spawn(function()
    if LOBBY then return end
    -- the Survival difficulty vote (above) goes first, so Ready doesn't lock in the default difficulty
    local lastPress = (F.autoDifficulty and F.joinMode == "survival") and os.clock() + 2 or -1e9
    while alive() do
        if F.autoReady and GameState and not GameState.GameStarted and not GameState.VotingForMap
            and not GameState.GameOver and workspace:GetAttribute("MapLoaded") and os.clock() - lastPress > 4 then
            lastPress = os.clock()
            invoke("Difficulty", "Ready")
            invoke("Voting", "Skip")
        end
        if GameState and GameState.GameStarted then break end
        task.wait(1)
    end
end)

-- auto skip
task.spawn(function()
    while alive() do
        -- with a strategy only its own skip rule counts: from its skipFrom wave on, never on its noSkip waves
        local st = F.source == "Auto" and Plans.strat(F.strat)
        if st then
            local w = wave()
            local want = (st.skipFrom and w >= st.skipFrom and not (st.noSkip and table.find(st.noSkip, w)))
                or (st.skipWaves and table.find(st.skipWaves, w) ~= nil)
            if not LOBBY and want then invoke("Voting", "Skip") end
        elseif F.autoSkip and not LOBBY and wave() >= F.skipFrom then invoke("Voting", "Skip") end
        task.wait(2)
    end
end)

-- after the match
task.spawn(function()
    local done = false
    while alive() do
        -- a new game started in the same server (rematch): allow the next after-match action
        if done and not (GameState and GameState.GameOver == true) and wave() <= 2
            and not visibleButton("Play Again") and not visibleButton("Return to Lobby") then
            done = false
        end
        if not LOBBY and F.afterGame ~= "Nothing" and not done then
            local over = GameState and GameState.GameOver == true
            if over or visibleButton("Play Again") or visibleButton("Return to Lobby") then
                task.wait(3)
                while alive() and T.bot and T.bot.settling do task.wait(.2) end
                if not alive() then return end
                if F.afterGame == "Nothing" or (F.goal=="Event" and not Plans.eventMap(GameState and GameState.MapName)) then
                    continue
                end
                if F.afterGame == "Play again" then
                    status = "Match over — Play Again"
                    newFire("GameManager", "Rematch")
                else
                    status = "Match over — back to lobby"
                    plr:SetAttribute("Teleporting", true)
                    newFire("Teleport", "backToLobby")
                end
                done = true
            end
        end
        task.wait(2)
    end
end)

-- a strategy made for one map, on another map (e.g. no map vote came up): back to the lobby and queue again,
-- before money goes into towers that would stand in the wrong places
task.spawn(function()
    if LOBBY then return end
    local left = false
    while alive() and not left do
        pcall(function()
            local st = F.source == "Auto" and Plans.strat(F.strat)
            local map = GameState and GameState.MapName
            if st and st.maps and #st.maps > 0 and type(map) == "string" and map ~= "" and not GameState.VotingForMap then
                local ok = false
                for _, m in ipairs(st.maps) do if m == map then ok = true end end
                if not ok and (GameState.Wave or 0) <= 3 then
                    status = ("%s is for %s, this match is on %s - back to the lobby, queueing again"):format(st.title, table.concat(st.maps, " / "), map)
                    left = true
                    plr:SetAttribute("Teleporting", true)
                    newFire("Teleport", "backToLobby")
                    task.delay(8, function() pcall(function() game:GetService("TeleportService"):Teleport(3260590327, plr) end) end)
                end
            end
        end)
        task.wait(2)
    end
end)

-- intermission: vote a map (a learned map we win on, otherwise random) and press Ready
task.spawn(function()
    if LOBBY then return end
    local votedFor
    while alive() do
        local okLoop, errLoop = pcall(function()
        if F.autoReady and GameState and GameState.VotingForMap then
            if not votedFor then
                local options = {}
                for i = 1, 4 do
                    local m = workspace:GetAttribute("Map" .. i)
                    if type(m) == "string" and m ~= "" then options[#options + 1] = { i = i, map = m } end
                end
                if #options > 0 then
                    local bestOpt, bestScore
                    if Auto and F.source == "Auto" then
                        local myLoadout = Auto.equipped and Auto.equipped(invoke,F.goal) or {}
                        for _, o in ipairs(options) do
                            local data = Auto.loadLearn(o.map, Plans.difficulty(F), myLoadout)
                            for _, r in ipairs(data.runs) do
                                if Plans.usable(r,F.goal) then
                                    local sc = Auto.runScore(r,F.goal)
                                    if not bestScore or sc > bestScore then bestOpt, bestScore = o, sc end
                                end
                            end
                        end
                    end
                    local exploit = bestOpt and (F.learnMode == "Best only" or (F.learnMode == "Learn" and math.random() < 0.75))
                    local choice = exploit and bestOpt or options[math.random(#options)]
                    local preset = Plans.get(F.goal)
                    if not bestOpt and preset and preset.map then
                        for _,o in ipairs(options) do if o.map == preset.map then choice=o break end end
                    end
                    -- the strategy's own maps come first (in its order)
                    local st = F.source == "Auto" and Plans.strat(F.strat)
                    local stratMap
                    for _,m in ipairs(st and st.maps or {}) do
                        for _,o in ipairs(options) do if o.map == m then choice, stratMap = o, true break end end
                        if stratMap then break end
                    end
                    if st and st.maps and #st.maps > 0 and not stratMap then
                        -- the strategy is for one map only: not on offer -> back to the lobby and queue again
                        status = "Strategy map " .. table.concat(st.maps, " / ") .. " not offered - back to lobby, queueing again"
                        plr:SetAttribute("Teleporting", true)
                        newFire("Teleport", "backToLobby")
                        votedFor = "leaving"
                        return
                    end
                    local board
                    local lobbyModel = workspace:FindFirstChild("IntermissionLobby")
                    local boards = lobbyModel and lobbyModel:FindFirstChild("Boards")
                    if boards then
                        for _, b in ipairs(boards:GetChildren()) do
                            if tonumber(b.Name:match("%d+")) == choice.i then board = b end
                        end
                    end
                    local plat = board and board:FindFirstChild("Hitboxes") and board.Hitboxes:FindFirstChild("VotePlatform")
                    local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    if plat and root then
                        root.CFrame = plat.CFrame + Vector3.new(0, 3, 0)
                        task.wait(0.5)
                    end
                    pcall(function()
                        Network.Channel("LobbyVoting"):FireServer("Vote", choice.map, (plat and plat.Position) or (root and root.Position))
                    end)
                    votedFor = choice.map
                    status = "Map vote: " .. choice.map .. (stratMap and " (strategy map)" or exploit and " (best learned map)" or " (random, learning)")
                    task.wait(1)
                end
            end
            pcall(function() Network.Channel("LobbyVoting"):FireServer("Ready") end)
            task.wait(4)
        elseif GameState and not GameState.VotingForMap then
            votedFor = nil
        end
        end)
        if not okLoop then status = "Map vote error: " .. tostring(errLoop) task.wait(3) end
        task.wait(1)
    end
end)

-- One worker serializes inventory changes and queue entry. A new selection,
-- including another press of Start on the same card, invalidates a pending run.
task.spawn(function()
    if not LOBBY then return end
    local io = {
        read = function(key) return invoke("Session", "Search", key) end,
        -- The game's own inventory (InventoryView) fires Inventory:FireServer("Equip"/"Unequip", "Tower", name).
        -- The old invoke("Inventory", "Execute", "Troops", action, {Name=...}) still returns ok but changes
        -- nothing, so every swap ended in "Could not free a tower slot." (checked 20.12 on AbsoluteLucky)
        change = function(action,name)
            return pcall(function() Network.Channel("Inventory"):FireServer(action, "Tower", name) end)
        end,
        wait = task.wait,
        -- the strategy picked for the owned towers sets the queue / difficulty / skipping before joining
        strat = function(st)
            Plans.applyStrat(F, st)
            saveSettings()
        end,
    }
    task.wait(6)
    local attempted, retryAt = nil, 0
    while alive() do
        local token, goal, source, mode = revision, F.goal, F.source, F.joinMode
        local function current()
            return alive() and revision == token and F.goal == goal and F.source == source and F.joinMode == mode
        end
        local join = F.autoJoin and goal ~= "Event"
        local preset = source == "Auto" and Plans.get(goal)
        if attempted ~= token then retryAt = 0 end
        if os.clock() >= retryAt and (join or (preset and attempted ~= token)) then
            attempted = token
            if preset then
                status, lineup = "Checking tower loadout...", nil
                local ok, label, err = pcall(function()
                    if not Loadout then return nil, "Loadout unavailable." end
                    return Loadout.prepare(preset, io, current)
                end)
                if current() then
                    if ok and label then
                        lineup = label
                        status = goal == "Event" and "Ready. Enter Krampus Frosthold solo." or "Loadout ready."
                    else
                        status = (ok and err or "Loadout check failed.") .. " Check inventory and press Start again."
                        retryAt = math.huge
                    end
                end
            end
            if current() and join and F.autoJoin and (not preset or lineup) then
                local ok, a, b = pcall(function()
                    local MC = require(RS.Client.Interfaces.LegacyInterface.Controllers.MatchmakingController)
                    pcall(function() MC:init() end)
                    local Store = require(RS.Client.Interfaces.Stores.Lobby.MatchmakingStore)
                    if not current() then return end
                    if not Store.getIsInParty() then MC:createParty(true) end
                    if not current() then return end
                    pcall(function() MC:setCount(1) end)
                    -- the lobby's own queue cards pass a difficulty: Hardcore = "Easy" (Voidcore = "Hard"), survival =
                    -- the card's difficulty. Without it the server made a 30-wave "Hardcore" that paid 0 gems and
                    -- 0 XP on a loss (22.12: waves 27 and 26, gems stayed 292); the real Hardcore has 45 waves.
                    local diff = mode == "hardcore" and "Easy" or (mode == "survival" and F.autoDifficulty and F.difficulty) or nil
                    if current() and F.autoJoin then return MC:startMatchmaking(mode, 1, nil, diff) end
                end)
                if current() then
                    status = ok and (a and ("Matchmaking: " .. mode .. " solo...") or ("Matchmaking failed: " .. tostring(b))) or ("Matchmaking error: " .. tostring(a))
                    retryAt = os.clock() + 20
                end
            end
        end
        task.wait(1)
    end
end)

---------------------------------------------------------------- session statistics (kept across teleports)
local SESSION_FILE = DIR .. "/session_" .. plr.UserId .. ".json"
local function playerValue(name)
    local v = plr:FindFirstChild(name)
    return v and tonumber(v.Value)
end
local S
pcall(function() S = HttpService:JSONDecode(readfile(SESSION_FILE)) end)
local function saveSession()
    S.last = os.time()
    pcall(function() writefile(SESSION_FILE, HttpService:JSONEncode(S)) end)
end
local function resetSession()
    S = { start=os.time(), coins0=playerValue("Coins"), gems0=playerValue("Gems"), level0=playerValue("Level"),
        wins=0, losses=0, matches=0, coinsGained=0 }
    saveSession()
end
if type(S) ~= "table" or not S.start or os.time() - (S.last or 0) > 3*3600 then resetSession() end
local function sessionStats()
    local secs = os.time()-S.start
    local coins,gems = playerValue("Coins"),playerValue("Gems")
    S.coins0,S.gems0 = S.coins0 or coins,S.gems0 or gems
    local c,g = Plans.delta(coins,S.coins0),Plans.delta(gems,S.gems0)
    local function signed(n) return n and ("%+d"):format(n) or "—" end
    return ("%dh %02dm   /   Coins %s   /   Gems %s   /   %d matches"):format(
        math.floor(secs/3600),math.floor(secs/60)%60,signed(c),signed(g),S.matches or 0),
        tostring(Plans.rate(c,secs) or "—"),tostring(Plans.rate(g,secs) or "—")
end
local function sessionText()
    local summary,c,g = sessionStats()
    return summary.." · "..c.." coins/h · "..g.." gems/h"
end

---------------------------------------------------------------- Discord webhook
local function httpRequest(opts)
    local fn = (syn and syn.request) or http_request or request or (http and http.request) or (fluxus and fluxus.request)
    if not fn then return false end
    return pcall(fn, opts)
end
local function sendWebhook(title, fields, color)
    if type(F.webhook) ~= "string" or not F.webhook:find("^https://") then return end
    local list = {}
    for _, f in ipairs(fields) do list[#list + 1] = { name = f[1], value = tostring(f[2]), inline = f[3] ~= false } end
    local body = HttpService:JSONEncode({ username = "Vesper", embeds = { {
        title = title, color = color or 0x9CC3A5, fields = list,
        footer = { text = "Vesper · Tower Defense Simulator" }, timestamp = DateTime.now():ToIsoDate() } } })
    httpRequest({ Url = F.webhook, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
end

-- called by the automatic strategy when a match is over (coins are known by then)
local function onMatchResult(run, map, difficulty)
    S.matches = (S.matches or 0) + 1
    if run.win then S.wins = (S.wins or 0) + 1 else S.losses = (S.losses or 0) + 1 end
    S.coinsGained = (S.coinsGained or 0) + (run.coins or 0)
    saveSession()
    sendWebhook((run.win and "Victory" or "Defeat") .. " — " .. tostring(map), {
        { "Difficulty", difficulty }, { "Waves", ("%d / %d"):format(run.waves or 0, run.totalWaves or 0) },
        { "Base health", run.hp or 0 }, { "Time", ("%.1f min"):format(run.minutes or 0) },
        { "Coins", run.coins or "—" }, { "Gems", run.gems or "—" },
        { "Session", sessionText(), false },
    }, run.win and 0x9CC3A5 or 0xD9776A)
end

---------------------------------------------------------------- game speed (only when the time scale is already unlocked)
task.spawn(function()
    if LOBBY then return end
    local tries = 0
    while alive() do
        if F.maxSpeed and GameState and GameState.GameStarted and GameState.TimeScaleLocked == false and not GameState.TimeScaleDisabled then
            local ts = tonumber(GameState.TimeScale) or 1
            if ts < 2 and tries < 4 then
                tries = tries + 1
                pcall(function() Network.Channel("TicketsManager"):FireServer("CycleTimeScale") end)
            elseif ts >= 2 then
                tries = 0
            end
        end
        task.wait(5)
    end
end)

---------------------------------------------------------------- free rewards: playtime chests, achievements
task.spawn(function()
    task.wait(10)
    local claimedAchievements = false
    while alive() do
        if F.autoClaim then
            pcall(function()
                local ch = NewNetwork.Channel("PlaytimeRewards")
                for i = 1, 6 do pcall(function() ch:invokeServer("ClaimReward", i) end) task.wait(0.3) end
            end)
            if LOBBY and not claimedAchievements then
                claimedAchievements = true
                pcall(function()
                    local ch = NewNetwork.Channel("Achievements")
                    local n = 0
                    for _, m in ipairs(RS.Content.Achievement:GetDescendants()) do
                        if m:IsA("ModuleScript") and n < 400 then
                            n = n + 1
                            pcall(function() ch:invokeServer("Claim", m.Name) end)
                            task.wait(0.1)
                        end
                    end
                end)
            end
        end
        task.wait(180)
    end
end)

conn(plr.Idled:Connect(function()
    if not F.antiAfk then return end
    local VU = game:GetService("VirtualUser")
    VU:CaptureController()
    VU:ClickButton2(Vector2.new())
end))

---------------------------------------------------------------- automatic strategy
-- Match-only modules can wait indefinitely for assets absent in the lobby.
if not LOBBY then
    pcall(function() Auto = loadstring(game:HttpGet(BASE .. "games/tds_auto.lua"), "=tds_auto")()(Plans) end)
end
if not alive() then return end
local bot
local startSource

function startSource()
    if bot then bot:stop() bot = nil T.bot = nil end
    PLAY.on = false
    PLAY.session = PLAY.session + 1
    if LOBBY then return end
    if F.source == "Auto" then
        if not Auto then status = "Auto strategy failed to load" return end
        bot = Auto.new({ invoke = invoke, difficulty = Plans.difficulty(F), goal = F.goal, opening = F.opening, learnMode = F.learnMode,
            strat = Plans.strat(F.strat), stratActions = Plans.strat(F.strat) and Plans.stratActions(Plans.strat(F.strat)),
            log = function(t) status = t end, onResult = onMatchResult })
        T.bot = bot
        bot:start()
    elseif F.source == "Recorded" and F.strategy ~= "" then
        local session = PLAY.session
        task.spawn(function()
            task.wait(3)
            if not alive() or PLAY.session ~= session then return end
            PLAY.on = true
            playStrategy()
        end)
    end
end

---------------------------------------------------------------- menu
local function change(key,value)
    F[key]=value
    if key=="source" or key=="joinMode" or key=="difficulty" or key=="autoJoin" then resetLineup() end
    if key=="afterGame" and value=="New map" and F.goal~="Event" then
        F.autoJoin,F.autoReady=true,true
    end
    if key=="joinMode" or key=="difficulty" or key=="source" then
        F.goal="Custom"
        if key=="joinMode" and value=="hardcore" then F.autoDifficulty=false end
    end
    saveSettings()
    if key=="source" or key=="joinMode" or key=="difficulty" then startSource() end
    if bot and (key=="opening" or key=="learnMode") then bot[key]=value end
end
local function startFarm(goal)
    if REC.on then status="Save the recording before starting." return end
    if not LOBBY and not Auto then status="Auto strategy unavailable" return end
    resetLineup()
    Plans.apply(F,goal)
    saveSettings()
    startSource()
    status=LOBBY and "Checking tower loadout..." or "Using current towers. Loadout applies in the lobby."
end
local function stopFarm()
    resetLineup()
    Plans.stop(F)
    saveSettings()
    startSource()
    status="Farm stopped"
end
local function record(b)
    if LOBBY then status="Recording works in a match" return end
    if REC.on then
        stopRecording()
        b.Text="Start recording"
    else
        if bot or PLAY.on then stopFarm() end
        startRecording()
        if REC.on then b.Text="Stop recording and save" end
    end
end
local function play()
    if LOBBY then status="Strategies play in a match" return end
    if REC.on then status="Save the recording before playing." return end
    if bot then stopFarm() end
    PLAY.on=true
    task.spawn(playStrategy)
end
local function stopPlay()
    PLAY.on=false
    PLAY.session+=1
    status="Playback stopped"
end
local function test(b)
    if F.webhook=="" then b.Text="Add a webhook first" else
        sendWebhook("Vesper test",{{"Status","Webhook works"},{"Session",sessionText(),false}})
        b.Text="Check Discord"
    end
    task.wait(2)
    if alive() then b.Text="Send test message" end
end
local function scan(b)
    b.Text="Scanning..."
    local ok=pcall(function() loadstring(game:HttpGet(BASE.."universal_scan.lua"),"=universal_scan")() end)
    b.Text=ok and "Saved to Pollenix_dumps" or "Scan failed (F9)"
    task.wait(4)
    if alive() then b.Text="Scan this game" end
end
local w = UI.window({
    settings=F, plans=Plans, set=change, start=startFarm, stop=stopFarm,
    close=function() T.stop() end, record=record, play=play, stopPlay=stopPlay,
    test=test, scan=scan, reset=resetSession,
})
T.window=w
task.spawn(function()
    while alive() do
        if os.time()-(S.last or 0)>=30 then saveSession() end
        local session,c,g=sessionStats()
        local data={
            phase=LOBBY and "Lobby" or ("Wave %d   /   $%d"):format(wave(),cash()),
            lineup=lineup,
            status=((F.strat~="" and Plans.strat(F.strat)) and (Plans.strat(F.strat).title.."\n") or (F.goal.."\n"))..status,
            session=session,coins=c,gems=g,results=("%d / %d"):format(S.wins,S.losses),
        }
        w:refresh(data)
        task.wait(1)
    end
end)

---------------------------------------------------------------- staying online while a farm runs
-- A lost connection / kick (not our own teleports, which also raise "DisconnectClientInitiated") sends the
-- account back to the lobby after a few seconds; the hub loads again there (queue_on_teleport) and the saved
-- farm goes on. A match that is still loading after 90 s does the same.
local function farming() return F.source=="Auto" and F.autoJoin and (F.goal=="Coins" or F.goal=="Gems") end
local function backToLobby(why)
    if T.rejoining or not farming() then return end
    T.rejoining=true
    status="Rejoining the lobby ("..why..")"
    task.delay(5,function()
        if not alive() then return end
        pcall(function() game:GetService("TeleportService"):Teleport(3260590327,plr) end)
        task.delay(30,function() T.rejoining=false end)
    end)
end
pcall(function()
    conn(game:GetService("GuiService").ErrorMessageChanged:Connect(function(msg)
        msg=tostring(msg or "")
        if msg=="" or msg:find("Initiated") or plr:GetAttribute("Teleporting")==true then return end
        backToLobby("disconnected")
    end))
end)
if not LOBBY then
    task.spawn(function()
        local since
        while alive() do
            local loading=plr:GetAttribute("Loading")==true
            if loading then since=since or os.clock() else since=nil end
            if since and os.clock()-since>90 then backToLobby("stuck loading") since=nil end
            task.wait(2)
        end
    end)
end

-- strategy source at match start
if LOBBY and F.source=="Auto" and Plans.get(F.goal) then status="Checking tower loadout..." end
startSource()

function T.stop()
    T.running = false
    saveSession()
    REC.on = false
    PLAY.on = false
    if bot then bot:stop() end
    for _, c in ipairs(T.conns) do pcall(function() c:Disconnect() end) end
    pcall(function() w:destroy() end)
end
