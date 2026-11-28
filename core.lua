-- core.lua — farm loop (field roam + token collect + convert), built on our map + captured protocol
return function(req)
local Map, Move, A, S, Cfg = req("map"), req("movement"), req("actions"), req("state"), req("config")
local Core = { running = false, lastDispenser = 0 }

-- random point inside a field's bounds
local function randPoint(f)
    local s, p = f.size, f.pos
    return Vector3.new(p.X - s.X / 2 + math.random() * s.X, p.Y, p.Z - s.Z / 2 + math.random() * s.Z)
end
local function inField(pos, f, pad)
    pad = pad or 0
    return math.abs(pos.X - f.pos.X) <= f.size.X / 2 + pad
       and math.abs(pos.Z - f.pos.Z) <= f.size.Z / 2 + pad
end

-- token detection (BSS collectibles)
local function isToken(o)
    if not (o and o.Parent and o:IsA("BasePart")) then return false end
    if o.Name ~= "C" then return false end
    if o.Orientation.Z ~= 0 then return false end
    return o:FindFirstChild("Sparkles") ~= nil or o:FindFirstChildWhichIsA("Decal") ~= nil
end

local function collectTokens(f)
    local col = workspace:FindFirstChild("Collectibles")
    local hrp = S.position()
    if not (col and hrp) then return end
    for _, o in ipairs(col:GetChildren()) do
        if not Core.running then return end
        if isToken(o) and inField(o.Position, f, 12) and (o.Position - hrp).Magnitude <= 140 then
            Move.skimTo(o.Position)
            A.collect()
            if S.bagFull(Cfg.convertAt) then return "full" end
        end
    end
end

-- convert: Hive (toggle honey making, wait until empty) or Converter (map coords) fallback
local function convert()
    local hrp = S.position(); if not hrp then return end
    if Cfg.convertMode == "Converter" then
        Move.tweenTo(Map.nearestConverter(hrp))
        task.wait(2)
        return
    end
    local hive = S.hivePosition()
    if hive then
        Move.tweenTo(hive)
        task.wait(0.4)
        if not (S.isMakingHoney()) then A.toggleHoney() end
        local t0 = os.clock()
        repeat
            task.wait(1)
            local cur = select(1, S.pollen())
        until (not cur) or cur == 0 or os.clock() - t0 > 45
    else
        -- no hive found: fall back to instant converter
        Move.tweenTo(Map.nearestConverter(hrp))
        task.wait(2)
    end
end

local function maybeDispensers()
    if not Cfg.useDispensers then return end
    if os.clock() - Core.lastDispenser < Cfg.dispenserEvery then return end
    Core.lastDispenser = os.clock()
    -- dispensers are visited by name via toys/teleports in a later layer; skip if not wired yet
end

local function farmOnce(f)
    local sprinkled = false
    Move.tweenTo(f.pos)  -- fly into the field (arc at altitude)
    for _ = 1, Cfg.rows * 2 do
        if not Core.running then return end
        Move.skimTo(randPoint(f))  -- roam low inside the field
        if Cfg.useSprinkler and not sprinkled then A.placeSprinkler(); sprinkled = true end
        A.collect()
        if collectTokens(f) == "full" or S.bagFull(Cfg.convertAt) then return "full" end
        task.wait(Cfg.loopWait)
    end
end

function Core.run()
    Core.running = true
    if Cfg.redeemOnStart then pcall(A.redeemAll) end
    while Core.running do
        local f = Map.fields[Cfg.field]
        if not f then
            warn("[KittySense] field not set or unknown: " .. tostring(Cfg.field))
            task.wait(2)
        else
            if farmOnce(f) == "full" and Cfg.autoConvert then convert() end
            for _, a in ipairs(Cfg.actives) do pcall(A.useActive, a) end
            maybeDispensers()
        end
        task.wait(0.1)
    end
end

function Core.start() if not Core.running then task.spawn(Core.run) end end
function Core.stop() Core.running = false end
function Core.toggle(on) if on then Core.start() else Core.stop() end end

-- live toggled workers (run independently of the main farm loop)
task.spawn(function()
    while true do
        if Cfg.flags.autodig then pcall(A.collect) end
        task.wait(0.3)
    end
end)
task.spawn(function()
    while true do
        if Cfg.flags.autohive then pcall(A.claimHive, 1) end
        task.wait(6)
    end
end)

return Core
end
