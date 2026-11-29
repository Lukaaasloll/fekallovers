-- core.lua — farm loop (field roam + token collect + convert), built on our map + captured protocol
return function(req)
local Map, Move, A, S, Cfg = req("map"), req("movement"), req("actions"), req("state"), req("config")
local Core = { running = false, lastDispenser = 0 }

-- ===== autofarm (ported from beecon's logic, rebuilt cleanly) =====
local MAXDIST = 120   -- collect collectibles within this range (beecon uses ~100)

-- field position+size LIVE from workspace.FlowerZones (fallback to our map coords)
local function fieldInfo(name)
    local fz = workspace:FindFirstChild("FlowerZones")
    local part = fz and fz:FindFirstChild(name)
    if part then return part.Position, part.Size end
    local f = Map.fields[name]
    if f then return f.pos, f.size end
end

local function isInField(pos, center, size, pad)
    pad = pad or 8
    return math.abs(pos.X - center.X) <= size.X / 2 + pad
       and math.abs(pos.Z - center.Z) <= size.Z / 2 + pad
end

local function randPoint(center, size)
    return Vector3.new(center.X - size.X / 2 + math.random() * size.X, center.Y, center.Z - size.Z / 2 + math.random() * size.Z)
end

-- beecon IsToken: Orientation.Z==0, Sparkles, Name "C", BasePart
local function isToken(o)
    return o ~= nil and o.Parent ~= nil and o:IsA("BasePart") and o.Name == "C"
        and o.Orientation.Z == 0 and o:FindFirstChild("Sparkles") ~= nil
end

-- fly to a collectible and collect it (beecon's farm(): approach until close or gone)
local function gather(o)
    if not o then return end
    Move.tweenTo(o.Position)
    local t0 = os.clock()
    while Core.running and o and o.Parent do
        local hrp = S.position(); if not hrp then break end
        if (o.Position - hrp).Magnitude <= 6 then break end
        A.collect()
        if os.clock() - t0 > 2.5 then break end
        task.wait(0.05)
    end
    A.collect()
end

-- collect all nearby tokens in the field
local function collectNearby()
    local col = workspace:FindFirstChild("Collectibles"); if not col then return end
    local hrp = S.position(); if not hrp then return end
    for _, o in ipairs(col:GetChildren()) do
        if not Core.running then return end
        if isToken(o) and (o.Position - hrp).Magnitude <= MAXDIST then
            gather(o)
            if S.bagFull(Cfg.convertAt) then return "full" end
        end
    end
end

-- convert: Hive (ToggleHoneyMaking, wait until empty) or Converter fallback
local function convert()
    local hrp = S.position(); if not hrp then return end
    if Cfg.convertMode == "Converter" then
        Move.tweenTo(Map.nearestConverter(hrp)); task.wait(2); return
    end
    local hive = S.hivePosition()
    if hive then
        Move.tweenTo(hive); task.wait(0.4)
        if not S.isMakingHoney() then A.toggleHoney() end
        local t0 = os.clock()
        repeat task.wait(1) local cur = select(1, S.pollen()) until (not cur) or cur == 0 or os.clock() - t0 > 45
    else
        Move.tweenTo(Map.nearestConverter(hrp)); task.wait(2)
    end
end

function Core.run()
    Core.running = true
    if Cfg.redeemOnStart then pcall(A.redeemAll) end
    local sprinkleAt = 0
    while Core.running do
        local center, size = fieldInfo(Cfg.field)
        if not center then
            warn("[KittySense] unknown field: " .. tostring(Cfg.field)); task.wait(2)
        else
            local hrp = S.position()
            if not (hrp and isInField(hrp, center, size, 8)) then
                -- fly straight to the field CENTER and drop a sprinkler there
                Move.tweenTo(center)
                if Cfg.useSprinkler then A.placeSprinkler(); sprinkleAt = os.clock() end
            else
                -- refresh sprinkler at center periodically
                if Cfg.useSprinkler and os.clock() - sprinkleAt > 25 then
                    Move.tweenTo(center); A.placeSprinkler(); sprinkleAt = os.clock()
                end
                local r = collectNearby()
                if r == "full" or S.bagFull(Cfg.convertAt) then
                    if Cfg.autoConvert then convert() end
                else
                    Move.tweenTo(randPoint(center, size))  -- spread out for more tokens
                end
                for _, a in ipairs(Cfg.actives or {}) do pcall(A.useActive, a) end
            end
        end
        task.wait(0.1)
    end
end

function Core.start() if not Core.running then task.spawn(Core.run) end end
function Core.stop() Core.running = false end
function Core.toggle(on) if on then Core.start() else Core.stop() end end

-- best fields for the player's hive color (from the map's per-field colors)
local COLOR = { Blue = "blue", Red = "red", White = "white" }
function Core.bestFields()
    local want = COLOR[Cfg.hiveColor] or "blue"
    local out = {}
    for name, f in pairs(Map.fields) do if f.color == want then out[#out + 1] = name end end
    table.sort(out)
    return out
end

local NPCS = { "Black Bear", "Brown Bear", "Mother Bear", "Panda Bear", "Science Bear", "Polar Bear",
    "Spirit Bear", "Bucko Bee", "Riley Bee", "Honey Bee", "Dapper Bear", "Gummy Bear", "Onett" }

-- ===== live toggled workers (independent of the main farm loop) =====

-- Auto Dig: constant ToolCollect
task.spawn(function()
    while true do
        if Cfg.flags.autodig then pcall(A.collect) end
        task.wait(0.3)
    end
end)

-- Auto Claim Hive
task.spawn(function()
    while true do
        if Cfg.flags.autohive then pcall(A.claimHive, 1) end
        task.wait(6)
    end
end)

-- Items (actives): use each enabled item on a cooldown
task.spawn(function()
    while true do
        for k, v in pairs(Cfg.flags) do
            if v and type(k) == "string" and k:sub(1, 5) == "item_" then pcall(A.useActive, k:sub(6)); task.wait(0.3) end
        end
        task.wait(45)
    end
end)

-- Dispensers: visit each on a long cooldown
task.spawn(function()
    while true do
        if Cfg.useDispensers then
            for _, d in ipairs(A.DISPENSERS) do pcall(A.useToy, d); task.wait(1) end
        end
        task.wait(Cfg.dispenserEvery or 300)
    end
end)

-- Stickers: auto stack
task.spawn(function()
    while true do
        if Cfg.flags.autostack then
            pcall(A.useToy, "Sticker Stack"); task.wait(1)
            pcall(A.stickerStack, Cfg.flags.stackMethod or "Tickets")
        end
        task.wait(120)
    end
end)

-- Planters: auto-collect ready planters (slots 1..8)
task.spawn(function()
    while true do
        if Cfg.flags.autoplanters then
            for i = 1, 8 do pcall(A.collectPlanter, i); task.wait(0.2) end
        end
        task.wait(Cfg.flags.harvestEvery and Cfg.flags.harvestEvery * 3600 or 1800)
    end
end)

-- Auto-claim an empty hive on load (like Macroware) — only if we don't already own one
task.spawn(function()
    if not Cfg.autoClaimHive then return end
    task.wait(3)
    if S.hivePosition() then return end
    local hc = workspace:FindFirstChild("Honeycombs")
    if not hc then return end
    for _, m in ipairs(hc:GetChildren()) do
        local owner = m:FindFirstChildWhichIsA("ObjectValue")
        local empty = (not owner) or (owner.Value == nil)
        if empty then
            local slot = tonumber(m.Name)
            local part = m:FindFirstChildWhichIsA("BasePart") or (m.PrimaryPart)
            if part then pcall(function() Move.tweenTo(part.Position) end); task.wait(0.5) end
            pcall(A.claimHive, slot or 1)
            task.wait(1.5)
            if S.hivePosition() then break end
        end
    end
end)

-- Quests: accept + claim (captured flow: npcState Start -> GiveQuestFromPool -> CompleteQuestFromPool)
local REPEAT_NPCS = { "Polar Bear", "Bucko Bee", "Riley Bee", "Honey Bee" } -- repeatable quest givers
local isRepeat = {} for _, n in ipairs(REPEAT_NPCS) do isRepeat[n] = true end
local function doQuest(npc)
    pcall(A.completeQuest, npc)          -- claim if current one is done
    task.wait(0.2)
    pcall(A.npcState, npc, 2, "Start")   -- open dialogue
    task.wait(0.2)
    pcall(A.getQuest, npc)               -- GiveQuestFromPool(npc) = accept
    task.wait(0.3)
end
task.spawn(function()
    while true do
        if Cfg.flags.autoquests then
            for _, npc in ipairs(NPCS) do
                -- repeatable givers are handled ONLY by the Auto Repeatable Quests loop below
                if not isRepeat[npc] and (Cfg.flags.acceptall or Cfg.flags["quest_" .. npc]) then doQuest(npc) end
            end
        end
        if Cfg.flags.repeatquests then
            for _, npc in ipairs(REPEAT_NPCS) do doQuest(npc) end -- keep re-accepting repeatables
        end
        task.wait(15)
    end
end)

return Core
end
