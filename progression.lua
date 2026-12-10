-- progression.lua — Auto Progression: farm the best field you have unlocked for your hive colour and
-- keep the story quests going. Nothing here buys anything.
-- Field value = the game's own field data (FlowerZones attributes): GeneralMultiplier x the share of
-- flowers in your hive colour. Zones unlock by bee count (5 / 10 / 15 / 25 / 35 bee gates).
return function(req)
local SID = getgenv and getgenv().PollenixSID
local Cfg = req("config")
local P = { status = "off" }

local ZONES = {
    { 0,  { "Sunflower Field", "Dandelion Field", "Mushroom Field", "Blue Flower Field", "Clover Field" } },
    { 5,  { "Spider Field", "Strawberry Field", "Bamboo Field" } },
    { 10, { "Pineapple Patch", "Stump Field" } },
    { 15, { "Cactus Field", "Pumpkin Patch", "Pine Tree Forest", "Rose Field" } },
    { 25, { "Mountain Top Field" } },
    { 35, { "Coconut Field", "Pepper Patch" } },
}
-- story quest givers, in the order the game opens them
local STORY = { "Black Bear", "Brown Bear", "Mother Bear", "Panda Bear", "Science Bear", "Polar Bear", "Spirit Bear" }

-- field data lives in Value objects under each FlowerZones part (GeneralMultiplier, Red, Blue, ...)
local function fval(f, name)
    local v = f:FindFirstChild(name)
    if v and v:IsA("ValueBase") then return v.Value end
    return f:GetAttribute(name)
end
P.fval = fval

function P.beeCount()
    local n = 0
    pcall(function()
        local st = require(game:GetService("ReplicatedStorage").ClientStatCache):Get()
        for _, col in pairs(st.Honeycomb or {}) do
            if type(col) == "table" then
                for _, cell in pairs(col) do if type(cell) == "table" and cell.Type then n = n + 1 end end
            end
        end
    end)
    return n
end

function P.unlockedZone(bees)
    local z = 0
    for _, zone in ipairs(ZONES) do if bees >= zone[1] then z = zone[1] end end
    return z
end

-- { {field, score}, ... } best first, unlocked fields only
function P.rank(color, bees)
    local out = {}
    local fz = workspace:FindFirstChild("FlowerZones")
    if not fz then return out end
    local cap = color:sub(1, 1):upper() .. color:sub(2)
    for _, zone in ipairs(ZONES) do
        if bees >= zone[1] then
            for _, name in ipairs(zone[2]) do
                local f = fz:FindFirstChild(name)
                if f then
                    local mult = tonumber(fval(f, "GeneralMultiplier")) or 1
                    local share = tonumber(fval(f, cap)) or 0
                    local size = f.Size.X * f.Size.Z * (fval(f, "Circle") and 0.785 or 1)   -- round fields (Stump)
                    out[#out + 1] = { name, mult * share, size }
                end
            end
        end
    end
    table.sort(out, function(a, b) if math.abs(a[2] - b[2]) > 1e-6 then return a[2] > b[2] end return a[3] > b[3] end)
    return out
end

function P.best()
    local core = getgenv and getgenv().Pollenix
    local color = (core and core.hiveColor and core.hiveColor()) or "blue"
    local bees = P.beeCount()
    local r = P.rank(color, bees)
    return r[1] and r[1][1], color, bees, r
end

local turnedOn = {}
local lastRun = -1e9
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.autoprog and os.clock() - lastRun < 60 then
            -- (checked every 5 s, acts once a minute)
        elseif Cfg.flags.autoprog then
            lastRun = os.clock()
            local ok, best, color, bees = pcall(P.best)
            if ok and best then
                local msg = ("%d bees (zone %d), %s hive -> best field %s"):format(bees, P.unlockedZone(bees), color, best)
                if Cfg.field ~= best then
                    Cfg.field = best
                    msg = msg .. " (switched)"
                end
                -- keep the story going: story quest givers + the quest tasks the farm can do
                for _, npc in ipairs(STORY) do
                    local k = "quest_" .. npc
                    if not Cfg.flags[k] then Cfg.flags[k] = true; turnedOn[k] = true end
                end
                for _, k in ipairs({ "autoquests", "qtask_Collect Pollen", "qtask_Defeat Monsters", "qtask_Collect Goo" }) do
                    if not Cfg.flags[k] then Cfg.flags[k] = true; turnedOn[k] = true end
                end
                P.status = os.date("%H:%M ") .. msg
            end
        elseif next(turnedOn) then
            -- switched off: undo only what progression turned on itself
            for k in pairs(turnedOn) do Cfg.flags[k] = false end
            turnedOn = {}
            P.status = "off"
        end
        if not Cfg.flags.autoprog then lastRun = -1e9 end
        task.wait(5)
    end
end)

return P
end
