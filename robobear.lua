-- robobear.lua — Robo Bear Challenge automation (fully reads the menu & picks the best)
-- GUI mapped from capture:
--   MainFrame.CogsTxt                              = "Cogs: NN"
--   MainFrame.Box.QuestSelectScreen.ButtonFrame.Button1/Button2 (TaskLbl*, RewardLbl)
--   MainFrame.Box.BeeSelectScreen.ButtonFrame.Button1..3        (Text1 = "★ Name (Lvl N)")
--   MainFrame.Box.UpgradeSelectScreen.ButtonFrame.Button1..3    (TextTitle, TextBuffs, TextCost)
--   MainFrame.Box.*.StartRoundButton / RerollButton
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local A = req("actions")
local Move = req("movement")
local Map = req("map")
local Cfg = req("config")
local Players = game:GetService("Players")
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local RB = { running = false }
local function rbOn() return RB.running and (not getgenv or getgenv().PollenixSID == SID) end

local function digits(s) return tonumber(((tostring(s)):gsub("%D", ""))) end

-- ===== challenge state straight from the game's data (stats.RoboChallenges.ActiveChallenge) =====
local statsCache, statsAt = nil, -1e9
function RB.stats(maxAge)
    if os.clock() - statsAt > (maxAge or 3) then
        local ok, st = pcall(A.getStats)
        if ok and type(st) == "table" then statsCache, statsAt = st, os.clock() end
    end
    return statsCache
end
function RB.challenge()
    local st = RB.stats()
    local rc = st and st.RoboChallenges
    local ch = type(rc) == "table" and rc.ActiveChallenge
    return (type(ch) == "table" and next(ch) ~= nil) and ch or nil, st
end
function RB.passes()
    local st = RB.stats(30)
    return st and st.Eggs and tonumber(st.Eggs.RoboPass) or 0
end
-- a round is being played: quest picked, round not finished
function RB.inRound(ch)
    return ch ~= nil and (ch.RoundState == "Running" or (ch.PickedQuest == true and ch.RoundFinished == false))
end
-- unfinished tasks of the current round as quest-style descriptions
-- (progress = stats.Totals.<Pollen|Goo>.Zones[zone] - task.StartValue)
function RB.roundTasks()
    local ch, st = RB.challenge()
    -- the quest is known as soon as it's picked: also while choosing the bee / upgrades, so the
    -- farm already flies to the round's field (before, it farmed the default field until "Running")
    -- (RoundFinished stays true from the previous round while the next one runs - verified - so
    -- go by RoundState only)
    local picked = ch and type(ch.ActiveQuest) == "table"
        and (ch.RoundState == "Running" or ch.RoundState == "ChoosingBees" or ch.RoundState == "ChoosingUpgrades")
    if not picked then return nil end
    local tot = (st and st.Totals) or {}
    local out = {}
    for _, t in ipairs(ch.ActiveQuest.Tasks or {}) do
        local have
        local kind = (t.Type == "Collect Goo") and "Goo" or "Pollen"
        local bucket = tot[kind]
        if t.Type == "Collect Pollen" or t.Type == "Collect Goo" then
            if t.Zone then have = bucket and bucket.Zones and bucket.Zones[t.Zone]
            elseif t.Color then have = bucket and bucket.Colors and bucket.Colors[t.Color]
            else have = bucket and bucket.All end
        end
        local done = tonumber(have) and tonumber(t.StartValue) and tonumber(t.Amount)
            and (have - t.StartValue) >= t.Amount
        if not done then
            local desc
            if t.Type == "Collect Pollen" or t.Type == "Collect Goo" then
                desc = ("Collect %s %s%s%s"):format(tostring(t.Amount or ""), t.Color and (t.Color .. " ") or "",
                    kind, t.Zone and (" from the " .. t.Zone .. ".") or ".")
            elseif t.Type == "Defeat Monsters" and t.MonsterType then
                desc = ("Defeat %s %ss."):format(tostring(t.Amount or ""), t.MonsterType)
            else
                desc = tostring(t.Description or t.Type or "?")
            end
            out[#out + 1] = desc
        end
    end
    return out
end

local function findMain()
    for _, sg in ipairs(pg:GetChildren()) do
        if sg:IsA("ScreenGui") then
            for _, mf in ipairs(sg:GetDescendants()) do
                if mf.Name == "MainFrame" and mf:FindFirstChild("Box") and mf:FindFirstChild("CogsTxt") then
                    return mf
                end
            end
        end
    end
end

local function cogsOf(mf)
    local c = mf:FindFirstChild("CogsTxt")
    return (c and digits(c.Text)) or 0
end

-- which select screen is currently showing
local function activeScreen(mf)
    local box = mf:FindFirstChild("Box"); if not box then return nil end
    for _, name in ipairs({ "QuestSelectScreen", "BeeSelectScreen", "UpgradeSelectScreen" }) do
        local s = box:FindFirstChild(name)
        if s and s.Visible then return name, s end
    end
    -- fallback: first one that exists
    for _, name in ipairs({ "QuestSelectScreen", "BeeSelectScreen", "UpgradeSelectScreen" }) do
        local s = box:FindFirstChild(name); if s then return name, s end
    end
end

local function buttonFrame(screen) return screen:FindFirstChild("ButtonFrame") end
local function startRound(screen)
    local b = screen:FindFirstChild("StartRoundButton")
    -- StartRound uses the same server call as round start
    A.robo.round()
    return b ~= nil
end

-- QUEST: higher cog reward wins; tie -> pollen-only (farm does it for free)
function RB.pickQuest(s)
    local bf = buttonFrame(s); if not bf then return end
    local best, bestR
    for i = 1, 2 do
        local b = bf:FindFirstChild("Button" .. i)
        if b then
            local r = b:FindFirstChild("RewardLbl")
            local reward = r and digits(r.Text) or 0
            if not bestR or reward > bestR then bestR, best = reward, i end
        end
    end
    if best then A.robo.quest(best) end
end

-- BEE: prefer gifted (★), then highest level
function RB.pickBee(s)
    local bf = buttonFrame(s); if not bf then return end
    local best, bestScore
    for i = 1, 5 do
        local b = bf:FindFirstChild("Button" .. i)
        if b then
            local t = b:FindFirstChild("Text1")
            local txt = t and t.Text or ""
            if txt ~= "" then
                local gifted = txt:find("★") ~= nil
                local lvl = tonumber(txt:match("[Ll]vl%s*(%d+)")) or 0
                local sc = (gifted and 1000 or 0) + lvl
                if not bestScore or sc > bestScore then bestScore, best = sc, i end
            end
        end
    end
    if best then A.robo.bee(best) end
end

-- UPGRADE: score affordable upgrades by value (cogs/pollen gains), buy the best; else start round
local function upgradeValue(buffs)
    buffs = (buffs or ""):lower()
    local v = 0
    if buffs:find("cogs per round") then v = v + 60 end
    if buffs:find("gather pollen") then v = v + 40 end
    if buffs:find("ability pollen") then v = v + 25 end
    if buffs:find("convert rate") then v = v + 20 end
    if buffs:find("bee attack") then v = v + 10 end
    if buffs:find("dodge") then v = v + 5 end
    if buffs:find("capacity") then v = v + 8 end
    return v
end
function RB.handleUpgrade(mf, s)
    local bf = buttonFrame(s); if not bf then startRound(s); return end
    local cogs = cogsOf(mf)
    local best, bestScore, bestCost
    for i = 1, 3 do
        local b = bf:FindFirstChild("Button" .. i)
        if b then
            local cost = (b:FindFirstChild("TextCost") and digits(b.TextCost.Text)) or 9999
            local buffs = b:FindFirstChild("TextBuffs") and b.TextBuffs.Text or ""
            if cost <= cogs then
                local sc = upgradeValue(buffs) - cost * 0.1
                if not bestScore or sc > bestScore then bestScore, best, bestCost = sc, i, cost end
            end
        end
    end
    if best and bestScore and bestScore > 0 then
        A.robo.upgrade(best)
        return true   -- bought one; loop will re-read remaining cogs
    else
        startRound(s) -- nothing worth buying / can't afford -> go
        return false
    end
end

-- Robo Bear NPC: the next round is started through its dialogue, which needs you next to it
local function roboBearPos()
    local npcs = workspace:FindFirstChild("NPCs")
    local npc = npcs and npcs:FindFirstChild("Robo Bear")
    if not npc then return nil end
    local ok, p = pcall(function() return npc:IsA("Model") and npc:GetPivot().Position or npc.Position end)
    return ok and p or nil
end
local function startNextRound(newChallenge)
    local pos = roboBearPos()
    local core = getgenv and getgenv().Pollenix
    local hrp = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if pos and hrp and (hrp.Position - pos).Magnitude > 25 then
        if core then core.paused = true end
        pcall(Move.tweenTo, pos + Vector3.new(0, 3, 8))
    end
    if newChallenge then A.robo.begin() else A.robo.start() end
    task.wait(2)
    if core then core.paused = false end
end
-- hive color: the color you've collected the most pollen of (stats.Totals.Pollen.Colors),
-- falls back to the Hive Color setting
function RB.hiveColor()
    local core = getgenv and getgenv().Pollenix
    if core and core.hiveColor then
        local ok, c = pcall(core.hiveColor)
        if ok and c then return c end
    end
    return RB.hiveColorFromTotals()
end
function RB.hiveColorFromTotals()
    local st = RB.stats(60)
    local c = st and st.Totals and st.Totals.Pollen and st.Totals.Pollen.Colors
    local best, bv
    if type(c) == "table" then
        for _, col in ipairs({ "Blue", "Red", "White" }) do
            local v = tonumber(c[col]) or 0
            if not bv or v > bv then best, bv = col, v end
        end
    end
    return (best or Cfg.hiveColor or "Blue"):lower()
end
-- quest: matches your hive color first, then the cog reward; tasks the macro can't do cost a lot
local function questScore(q)
    if type(q) ~= "table" then return -1e9 end
    local hive = RB.hiveColor()
    local sc = tonumber(q.Reward) or 0
    for _, t in ipairs(q.Tasks or {}) do
        local ty = t.Type
        if ty == "Collect Pollen" or ty == "Collect Goo" then
            local col = t.Color and t.Color:lower()
            if not col and t.Zone and Map.fields[t.Zone] then col = Map.fields[t.Zone].color end
            local amt = (tonumber(t.Amount) or 0) / 100000   -- bigger amounts take longer
            if ty == "Collect Goo" then sc = sc - 10 - amt * 3   -- goo comes only from Gummy abilities
            elseif col == hive then sc = sc + 40 - amt * 2
            elseif col == "white" or col == nil then sc = sc - 10 - amt * 4
            else sc = sc - 60 - amt * 6 end
        elseif ty ~= "Defeat Monsters" then
            sc = sc - 100
        end
    end
    return sc
end

-- rewards: the game shows an end screen whose StartRoundButton reads "CLAIM REWARDS!"; clicking it
-- sends RoboBearClaimRewards AND closes the screen. Firing the remote right when the challenge
-- vanished from the stats was too early (rewards stayed unclaimed - reported). So: wait for the
-- game's RoboBearChallengeEnd event / the end screen, press that button like a player, retry.
local function claimButton()
    for _, d in ipairs(pg:GetDescendants()) do
        if d.Name == "StartRoundButton" and d:IsA("GuiButton") then
            local t = d:FindFirstChild("Text1", true)
            if t and tostring(t.Text):upper():find("CLAIM") then
                local n, vis = d, true
                while n and n ~= pg do
                    if (n:IsA("GuiObject") and not n.Visible) or (n:IsA("ScreenGui") and not n.Enabled) then vis = false end
                    n = n.Parent
                end
                if vis then return d end
            end
        end
    end
end
function RB.claim()
    local pressed = false
    for i = 1, 6 do
        local btn = claimButton()
        if btn and getconnections then
            for _, c in ipairs(getconnections(btn.MouseButton1Click)) do pcall(function() c:Fire() end) end
            pressed = true
        elseif i == 1 then
            pcall(A.robo.claim)            -- no end screen (yet): the bare remote once
        end
        task.wait(2)
        if pressed and not claimButton() then RB.lastClaim = os.date("%H:%M:%S"); return true end
    end
    return false
end
pcall(function()
    local ev = game:GetService("ReplicatedStorage").Events:FindFirstChild("RoboBearChallengeEnd")
    if ev then
        local conn
        conn = ev.OnClientEvent:Connect(function()
            if getgenv and getgenv().PollenixSID ~= SID then conn:Disconnect(); return end
            if not Cfg.flags.robobear then return end
            task.delay(2.5, RB.claim)
        end)
    end
end)

function RB.run()
    RB.running = true
    local noChal, hadChal, bought = 0, false, 0
    while rbOn() do
        local ch = RB.challenge()
        local state = ch and ch.RoundState
        if not ch then
            -- no challenge: claim the last one's rewards, start a new one if we have a Robo Pass
            if hadChal or noChal == 0 then task.wait(2.5); pcall(RB.claim); hadChal = false end  -- "CLAIM REWARDS!"
            noChal += 1
            -- "Max Challenges" (0 = no limit): how many new challenges (= Robo Passes) this session may start
            local cap = tonumber(Cfg.flags.roboMax) or 0
            local allowed = cap <= 0 or (RB.startedCount or 0) < cap
            if RB.passes() > 0 and allowed and noChal % 10 == 1 and not (getgenv and getgenv().PXT_NONEW) then
                RB.startedCount = (RB.startedCount or 0) + 1
                startNextRound(true)
            end
            if noChal > 40 then break end
            task.wait(1.5)
        elseif RB.inRound(ch) then
            hadChal, noChal, bought = true, 0, 0
            task.wait(2)                    -- the farm/quest loop plays the round (RB.roundTasks)
        elseif state == "ChoosingQuest" then
            hadChal = true
            local best, bestSc = 1, -1e9
            for i, q in ipairs(ch.ActiveQuestOptions or {}) do
                local sc = questScore(q)
                if sc > bestSc then best, bestSc = i, sc end
            end
            A.robo.quest(best); task.wait(1.5)
        elseif state == "ChoosingBees" then
            hadChal = true
            local mf = findMain()
            local _, scr = nil, nil
            if mf then _, scr = activeScreen(mf) end
            if scr and scr.Name == "BeeSelectScreen" and scr.Visible then RB.pickBee(scr) else A.robo.bee(1) end
            task.wait(1.5)
        elseif state == "ChoosingUpgrades" and getgenv and getgenv().PXT_HOLDUPG then
            hadChal = true; task.wait(1)   -- dev: let a human pick (to capture the call)
        elseif state == "ChoosingUpgrades" then
            hadChal = true
            -- buy the best affordable upgrade: Overfit of your hive color > pollen > cogs > rest;
            -- Overfit of another color is skipped (it boosts the wrong pollen)
            local cogs = tonumber(ch.TotalCogs) or 0
            local hive = RB.hiveColor()
            local pick, pickSc
            for i, o in ipairs(ch.ActiveUpgradeOptions or {}) do
                if type(o) == "table" and o[3] ~= true and tonumber(o[2]) and o[2] <= cogs then
                    local n = tostring(o[1]):lower()
                    local sc
                    if n:find("overfit") then sc = n:find(hive, 1, true) and 100 or nil
                    elseif n:find("iterate") then sc = 80
                    elseif n:find("credit") then sc = 70
                    elseif n:find("bandwidth") or n:find("defragment") then sc = 50
                    else sc = 30 end
                    if sc then sc = sc - o[2] * 0.5 end
                    if sc and (not pickSc or sc > pickSc) then pick, pickSc = i, sc end
                end
            end
            if pick and bought < 4 then
                A.robo.upgrade(pick); bought += 1
            else
                A.robo.round(); bought = 0
            end
            task.wait(1.5)
        else
            -- "Complete" (round done) or anything else: go talk to Robo Bear for the next round
            hadChal, noChal = true, 0
            startNextRound()
            task.wait(3)
        end
        RB.stats(0)  -- refresh right after acting
    end
    RB.running = false
end

function RB.start() if not rbOn() then task.spawn(RB.run) end end
function RB.stop() RB.running = false end

return RB
end
