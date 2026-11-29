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

-- zigzag walking pattern across the field (we WALK, not fly; auto-dig collects tokens we pass)
local function buildPattern(center, size, rows)
    rows = math.max(rows or 10, 2)
    local pts = {}
    local x0, x1 = center.X - size.X / 2, center.X + size.X / 2
    local z0 = center.Z - size.Z / 2
    local stepZ = size.Z / rows
    for i = 0, rows do
        local z = z0 + i * stepZ
        if i % 2 == 0 then
            pts[#pts + 1] = Vector3.new(x0, center.Y, z); pts[#pts + 1] = Vector3.new(x1, center.Y, z)
        else
            pts[#pts + 1] = Vector3.new(x1, center.Y, z); pts[#pts + 1] = Vector3.new(x0, center.Y, z)
        end
    end
    return pts
end

-- walk to a point (Humanoid:MoveTo) while continuously collecting (auto-dig)
local function walkTo(pt)
    local _, hrp, hum = S.char()
    if not (hrp and hum) then return end
    hum:MoveTo(pt)
    local t0 = os.clock()
    while Core.running do
        local p = S.position(); if not p then break end
        pcall(A.collect) -- auto-dig while walking over tokens
        if (Vector3.new(pt.X, 0, pt.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude <= 4 then break end
        if os.clock() - t0 > 10 then break end
        task.wait(0.1)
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
    while Core.running do
        local center, size = fieldInfo(Cfg.field)
        if not center then
            warn("[KittySense] unknown field: " .. tostring(Cfg.field)); task.wait(2)
        else
            -- 1) fly cleanly to the field CENTER
            Move.tweenTo(center)
            -- 2) place the sprinkler at the center
            if Cfg.useSprinkler then pcall(A.placeSprinkler); task.wait(0.4) end
            -- 3) WALK a zigzag pattern across the field, auto-digging tokens we pass
            for _, pt in ipairs(buildPattern(center, size, Cfg.rows or 10)) do
                if not Core.running then break end
                walkTo(pt)
                if S.bagFull(Cfg.convertAt) then break end
            end
            -- 4) convert when the bag is full
            if Cfg.autoConvert and S.bagFull(Cfg.convertAt) then convert() end
            for _, a in ipairs(Cfg.actives or {}) do pcall(A.useActive, a) end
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
