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
local Players = game:GetService("Players")
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local RB = { running = false }
local function rbOn() return RB.running and (not getgenv or getgenv().PollenixSID == SID) end

local function digits(s) return tonumber(((tostring(s)):gsub("%D", ""))) end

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

function RB.run()
    RB.running = true
    A.robo.start()
    local idle, lastBuy = 0, 0
    while rbOn() do
        local mf = findMain()
        if mf then
            idle = 0
            local name, s = activeScreen(mf)
            if name == "QuestSelectScreen" then
                RB.pickQuest(s); task.wait(1.2)
            elseif name == "BeeSelectScreen" then
                RB.pickBee(s); task.wait(1.2)
            elseif name == "UpgradeSelectScreen" then
                local bought = RB.handleUpgrade(mf, s)
                task.wait(bought and 0.8 or 1.5)
                lastBuy = bought and (lastBuy + 1) or 0
                if lastBuy >= 4 then startRound(s); lastBuy = 0 end -- safety: don't buy forever
            else
                task.wait(1)
            end
        else
            idle += 1
            if idle > 20 then break end -- challenge ended / menu gone
            task.wait(1)
        end
    end
    RB.running = false
end

function RB.start() if not rbOn() then task.spawn(RB.run) end end
function RB.stop() RB.running = false end

return RB
end
