-- robobear.lua — Robo Bear Challenge automation (reads the menu, picks the best quest)
-- GUI mapped from capture: MainFrame.Box.QuestSelectScreen.ButtonFrame.Button1/Button2
return function(req)
local A, Move, State, Cfg = req("actions"), req("movement"), req("state"), req("config")
local Players = game:GetService("Players")
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local RB = { running = false }

-- locate the Robo Bear MainFrame (the one that has Box.QuestSelectScreen)
local function findMain()
    for _, sg in ipairs(pg:GetChildren()) do
        if sg:IsA("ScreenGui") then
            for _, mf in ipairs(sg:GetDescendants()) do
                if mf.Name == "MainFrame" and mf:FindFirstChild("Box") then
                    local box = mf.Box
                    if box:FindFirstChild("QuestSelectScreen") then return mf end
                end
            end
        end
    end
end

local function digits(s) return tonumber(((tostring(s)):gsub("%D", ""))) end

-- read a quest button: reward cogs + whether it's pollen-only (easy for a farm macro)
local function readButton(btn)
    if not btn then return nil end
    local reward = 0
    local r = btn:FindFirstChild("RewardLbl")
    if r then reward = digits(r.Text) or 0 end
    local tasks, pollenOnly = {}, true
    for _, c in ipairs(btn:GetChildren()) do
        if c:IsA("TextLabel") and c.Name:match("^TaskLbl") then
            tasks[#tasks + 1] = c.Text
            if not c.Text:lower():find("pollen") then pollenOnly = false end
        end
    end
    return { reward = reward, tasks = tasks, pollenOnly = pollenOnly }
end

-- pick the best quest: prefer higher cog reward; tie-break to pollen-only (farm does that for free)
function RB.pickQuest()
    local mf = findMain(); if not mf then return false end
    local bf = mf.Box.QuestSelectScreen:FindFirstChild("ButtonFrame"); if not bf then return false end
    local b1 = readButton(bf:FindFirstChild("Button1"))
    local b2 = readButton(bf:FindFirstChild("Button2"))
    if not (b1 and b2) then return false end
    local idx
    if b1.reward ~= b2.reward then
        idx = (b1.reward > b2.reward) and 1 or 2
    else
        idx = (b1.pollenOnly and not b2.pollenOnly) and 1 or (b2.pollenOnly and not b1.pollenOnly) and 2 or 1
    end
    A.robo.quest(idx)
    return true, idx
end

-- best-effort bee / upgrade selection (their select GUIs still need a dump — pick first available)
function RB.pickBees(n) for i = 1, (n or 5) do A.robo.bee(i); task.wait(0.2) end end
function RB.pickUpgrade(i) A.robo.upgrade(i or 1) end

-- full run: talk -> start -> pick quest -> start round -> (farm collects pollen) -> finish
function RB.run(opts)
    opts = opts or {}
    RB.running = true
    A.robo.start()
    task.wait(1.5)
    RB.pickQuest()
    task.wait(1)
    if opts.pickBees ~= false then RB.pickBees(opts.bees or 5) end
    task.wait(0.5)
    A.robo.round()
    -- during the round the normal farm loop collects pollen; this module just drives the menu.
    -- upgrade prompts between rounds: pick the configured upgrade index.
    for _ = 1, (opts.rounds or 6) do
        if not RB.running then break end
        task.wait(opts.roundWait or 20)
        pcall(RB.pickUpgrade, opts.upgrade or 1)
        pcall(function() A.robo.round() end)
    end
    RB.running = false
end

function RB.start(opts) if not RB.running then task.spawn(RB.run, opts) end end
function RB.stop() RB.running = false end

return RB
end
