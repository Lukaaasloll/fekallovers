-- Vesper: TDS stats for Vesper Hub. Reads (never changes) your coins, gems, level, wins/losses and the
-- current match, and writes them to workspace/Pollenix_bridge/tds_<Name>.json every 5 s for the Hub.
-- Follows you through lobby <-> match teleports by itself.
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/tds_stats.lua"))()
local LOADER = 'loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/tds_stats.lua"))()'
local LOBBY = 3260590327

local env = (getgenv and getgenv()) or _G
if env.VesperTdsStats then return end
env.VesperTdsStats = true

if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local lp = Players.LocalPlayer
while not lp do task.wait(0.5); lp = Players.LocalPlayer end

local DIR = "Pollenix_bridge"
pcall(function() if not isfolder(DIR) then makefolder(DIR) end end)
local FILE = DIR .. "/tds_" .. lp.Name .. ".json"

-- keep running after the next teleport (lobby -> match -> lobby)
local queue = (syn and syn.queue_on_teleport) or queue_on_teleport or (fluxus and fluxus.queue_on_teleport)
if queue then
    pcall(queue, LOADER)
    lp.OnTeleport:Connect(function(state)
        if state == Enum.TeleportState.Started then pcall(queue, LOADER) end
    end)
end

local KNOWN = {Coins = true, Gems = true, Level = true, Experience = true, Triumphs = true, Wins = true, Loses = true,
               Cash = true, ChallengeTimestamp = true, Tutorial = true, Rank = true}

local function v(o)
    if not o then return nil end
    local ok, r = pcall(function() return o.Value end)
    return ok and r or nil
end
local function child(root, ...)
    local o = root
    for _, n in ipairs({...}) do
        if not o then return nil end
        o = o:FindFirstChild(n)
    end
    return o
end
local function guiText(...)
    local o = child(lp:FindFirstChild("PlayerGui"), ...)
    if not o then return nil end
    local ok, t = pcall(function() return o.Text end)
    return ok and t or nil
end
local function guiVisible(...)
    local o = child(lp:FindFirstChild("PlayerGui"), ...)
    if not o then return false end
    local seen = true
    pcall(function()
        local p = o
        while p and p:IsA("GuiObject") do
            if not p.Visible then seen = false break end
            p = p.Parent
        end
    end)
    return seen
end
local function nums(text)          -- "31 / 45" -> 31, 45 ; "$3,416" -> 3416
    if not text then return nil end
    text = text:gsub("<[^>]->", ""):gsub(",", "")
    local a, b = text:match("(%d+)%s*/%s*(%d+)")
    if a then return tonumber(a), tonumber(b) end
    return tonumber(text:match("%d+"))
end

local started = os.time()
local function snapshot()
    local d = {
        v = 1, player = lp.Name, userId = lp.UserId, place = game.PlaceId, job = game.JobId,
        where = (game.PlaceId == LOBBY) and "lobby" or (RS:FindFirstChild("State") and "match" or "other"),
        t = os.time(), started = started,
        coins = v(lp:FindFirstChild("Coins")), gems = v(lp:FindFirstChild("Gems")),
        level = v(lp:FindFirstChild("Level")), xp = v(lp:FindFirstChild("Experience")),
        triumphs = v(lp:FindFirstChild("Triumphs")), loses = v(lp:FindFirstChild("Loses")),
        wins = v(lp:FindFirstChild("Wins")),
    }
    local need = nums(guiText("ReactGameNewRewards", "Frame", "gameOver", "RewardsScreen", "other", "level", "frame", "requiredExp"))
    if need and need > 0 then d.xpNeed = need end
    -- other counters on the player (tickets, event currency, quests) and event progress
    local items = {}
    for _, c in ipairs(lp:GetChildren()) do
        if (c:IsA("IntValue") or c:IsA("NumberValue")) and not KNOWN[c.Name] then items[c.Name] = c.Value end
    end
    for k, a in pairs(lp:GetAttributes()) do
        if type(a) == "number" then items[k] = a end
    end
    d.items = items
    local nights = lp:FindFirstChild("Nights")
    if nights then
        local n = {}
        for k, a in pairs(nights:GetAttributes()) do if type(a) == "number" then n[k] = a end end
        d.nights = n
    end
    if d.where == "match" then
        local st = RS:FindFirstChild("State")
        local wave, maxWave = nums(guiText("ReactGameTopGameDisplay", "Frame", "wave", "container", "value"))
        local m = {
            mode = v(child(st, "Mode")), difficulty = v(child(st, "Difficulty")), map = v(child(st, "Map")),
            wave = v(child(st, "Wave")), shownWave = wave, maxWave = maxWave,
            hp = v(child(st, "Health", "Current")), hpMax = v(child(st, "Health", "Max")),
            timer = v(child(st, "Timer", "Time")), timescale = v(child(st, "TimeScale")),
            cash = v(lp:FindFirstChild("Cash")),
            triumph = v(workspace:FindFirstChild("Triumph")) == true,
            over = guiVisible("ReactGameNewRewards", "Frame", "gameOver"),
        }
        pcall(function()
            local tp = RS:FindFirstChild("TeleportData")
            if tp then m.event = tp:GetAttribute("Mode") end
        end)
        d.match = m
    end
    return d
end

task.spawn(function()
    while true do
        local ok, d = pcall(snapshot)
        if ok and d then pcall(writefile, FILE, Http:JSONEncode(d)) end
        task.wait(5)
    end
end)
pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", {Title = "Vesper", Text = "TDS stats -> Vesper Hub", Duration = 4})
end)
