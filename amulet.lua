-- amulet.lua — Auto Star Amulet: roll the generator, read the offer, keep or reroll.
-- From the in-game scan: the offer is stats.IncomingAmulets[kind] (Type = name) and
-- PlayerGui.ScreenGui.RewardsPopUp.AmuletFrame shows Title / InfoOld / InfoNew, e.g.
--   InfoNew = " | x2.5 Capacity | +14% Pollen | +56% Blue Pollen | +Passive: Gummy Star"
-- Accept = ClientAcceptAmulet(kind, name, <offer lines>), Reject = ClientRejectAmulet(kind, name).
-- Never accepts unless "Auto Claim Matching Amulet" is on; with it off a match stops the
-- loop and leaves the offer for you to decide.
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local A, Cfg = req("actions"), req("config")
local Hive = req("hive")
local plr = game:GetService("Players").LocalPlayer
local M = { status = "None" }

local function frame()
    local ok, f = pcall(function() return plr.PlayerGui.ScreenGui.RewardsPopUp.AmuletFrame end)
    return ok and f or nil
end

local function lines(text)
    local out = {}
    for part in tostring(text or ""):gmatch("[^|\r\n]+") do
        local s = part:gsub("^%s+", ""):gsub("%s+$", "")
        if s ~= "" then out[#out + 1] = s end
    end
    return out
end

-- current offer: { kind = "Star", name = "Supreme Star Amulet", lines = {...} } or nil
function M.offer()
    local st = Hive.stats(0)
    local inc = st and st.IncomingAmulets
    if not inc then return nil end
    for kind, data in pairs(inc) do
        if type(data) == "table" then
            local f = frame()
            local ls = f and f:FindFirstChild("InfoNew") and lines(f.InfoNew.Text) or {}
            local old = f and f:FindFirstChild("InfoOld") and lines(f.InfoOld.Text) or {}
            return { kind = kind, name = data.Type or (kind .. " Amulet"), lines = ls, old = old }
        end
    end
    return nil
end

local function buffName(line) return (line:gsub("^[%+x%d%.%%]+%s*", "")) end

-- "+56% Blue Pollen" -> 56, "x1.15 Convert Rate" -> 15 (percent over x1)
local function buffValue(line)
    local x = line:match("^x([%d%.]+)")
    if x then return (tonumber(x) - 1) * 100 end
    return tonumber(line:match("^%+([%d%.]+)%%")) or tonumber(line:match("^%+([%d%.]+)%s")) or 0
end

local function parse(ls)
    local passives, buffs = {}, {}
    for _, l in ipairs(ls or {}) do
        local p = l:match("^%+Passive:%s*(.+)$")
        if p then passives[#passives + 1] = p else buffs[buffName(l)] = buffValue(l) end
    end
    return passives, buffs
end

-- "X/5": how many of the amulet's 5 random stat lines (Capacity is the guaranteed one, not counted) are the
-- right ones for your hive colour - community SSA lists:
--   Blue:  Blue Pollen, Convert Rate, Bee Ability Rate, Pollen, Critical Chance (blue hive guide; never keep one
--          without both Blue Pollen and Convert Rate)
--   Red:   Red Pollen, Critical Chance, Pollen, Instant Conversion, Bee Ability Rate (or Bee Gather Pollen)
--   White: White Pollen, Pollen, Critical Chance, Bee Ability Rate, Bee Gather Pollen
-- Passives are chosen separately.
local GOOD = {
    Blue = { ["Blue Pollen"] = true, ["Convert Rate"] = true, ["Bee Ability Rate"] = true, ["Critical Chance"] = true, ["Pollen"] = true },
    Red = { ["Red Pollen"] = true, ["Critical Chance"] = true, ["Pollen"] = true, ["Instant Conversion"] = true, ["Bee Ability Rate"] = true, ["Bee Gather Pollen"] = true },
    White = { ["White Pollen"] = true, ["Pollen"] = true, ["Critical Chance"] = true, ["Bee Ability Rate"] = true, ["Bee Gather Pollen"] = true },
}
M.GOOD = GOOD
M.parse = function(ls) return parse(ls) end
-- stats an amulet for that colour must have to be kept at all
local MUST = { Blue = { "Blue Pollen", "Convert Rate" } }
function M.goodCount(ls, hive)
    local set = GOOD[hive or ""]; if not set then return 0 end
    local _, buffs = parse(ls)
    local n = 0
    for name in pairs(buffs) do if set[name] then n = n + 1 end end
    return n
end
-- is anything asked for at all? With every filter on "Any" every roll would "match" and the loop
-- stopped after one roll (reported: had to press Start again and again)
function M.hasCriteria()
    local f = Cfg.flags
    return f.amuletTwoPassives or f.amuletBeatCurrent
        or (f.amuletPassive and f.amuletPassive ~= "Any")
        or (f.amuletBuffs and f.amuletBuffs ~= "Any") or (f.amuletBuffs2 and f.amuletBuffs2 ~= "Any")
        or (tonumber(f.amuletBuffMin) or 0) > 0
        or (GOOD[f.amuletHive or ""] and (tonumber(f.amuletGoodMin) or 0) > 0)
end

-- does the offer satisfy Passives / Buffs / Min value / Require two passives / Beat current?
function M.matches(o)
    local f = Cfg.flags
    local passives, buffs = parse(o.lines)
    local oldPassives, oldBuffs = parse(o.old)
    if f.amuletTwoPassives and #passives < 2 then return false end
    -- X/5 good stat lines for the chosen hive colour
    local need = tonumber(f.amuletGoodMin) or 0
    if GOOD[f.amuletHive or ""] and need > 0 and M.goodCount(o.lines, f.amuletHive) < need then return false end
    for _, m in ipairs(MUST[f.amuletHive or ""] or {}) do if not buffs[m] then return false end end
    local want = f.amuletPassive
    if want == "Any passive" then
        if #passives == 0 then return false end
    elseif want and want ~= "Any" then
        local hit = false
        for _, p in ipairs(passives) do if p == want then hit = true end end
        if not hit then return false end
    end
    local minv = tonumber(f.amuletBuffMin) or 0
    local better = false
    for _, wb in ipairs({ f.amuletBuffs, f.amuletBuffs2 }) do
        if wb and wb ~= "Any" then
            local v = buffs[wb]
            if not v then return false end
            if wb ~= "Capacity" and v + 1e-6 < minv then return false end
            if f.amuletBeatCurrent then
                local ov = oldBuffs[wb] or -1
                if v + 1e-6 < ov then return false end
                if v > ov + 1e-6 then better = true end
            end
        end
    end
    if f.amuletBeatCurrent then
        -- never lose a passive the current amulet has
        for _, op in ipairs(oldPassives) do
            local keep = false
            for _, p in ipairs(passives) do if p == op then keep = true end end
            if not keep then return false end
        end
        if #passives > #oldPassives then better = true end
        if not better then return false end
    end
    return true
end

function M.accept(o) pcall(A.acceptAmulet, o.kind, o.name, table.unpack(o.lines)) end
function M.reject(o) pcall(A.rejectAmulet, o.kind, o.name) end

-- tiers (wiki): Diamond 1B, 1/100 passive (Guiding Star / Star Shower); Supreme 10B,
-- guaranteed passive (Guiding Star, Star Shower, Gummy Star, Pop Star, Scorching Star,
-- Star Saw), 1/50 for a second one
local function generator()
    return (Cfg.flags.amulet or "Bronze Star Amulet") .. " Generator"
end

local function waitOffer(timeout)
    local t0 = os.clock()
    while os.clock() - t0 < timeout do
        local o = M.offer()
        if o then return o end
        task.wait(0.5)
    end
end

local function waitCleared(timeout)
    local t0 = os.clock()
    while os.clock() - t0 < timeout do
        if not M.offer() then return true end
        task.wait(0.5)
    end
end

task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.amuletRun and Cfg.flags.amulet500b then
            -- the 500B guaranteed-double-passive roll is a separate option we haven't captured
            M.status = "Roll for 500B isn't captured yet - turn it off to roll normally"
            Cfg.flags.amuletRun = false
        end
        if Cfg.flags.amuletRun and not M.hasCriteria() then
            M.status = "Pick what you want first (passive / buff / beat current) - every roll would match"
            Cfg.flags.amuletRun = false
        end
        if Cfg.flags.amuletRun then
            local rolls = 0
            while Cfg.flags.amuletRun do
                local o = M.offer()
                local cap = tonumber(Cfg.flags.amuletMaxRolls) or 100
                if not o and cap > 0 and rolls >= cap then
                    M.status = ("Stopped after %d rolls (Max Rolls) - no match"):format(rolls)
                    break
                end
                if not o then
                    M.status = ("Rolling %s... (%d so far)"):format(generator(), rolls)
                    pcall(A.useToy, generator())
                    rolls = rolls + 1
                    o = waitOffer(10)
                    if not o then
                        M.status = "No offer after rolling (honey / cooldown?) - stopped"
                        break
                    end
                end
                if M.matches(o) then
                    if Cfg.flags.amuletAutoClaim then
                        M.accept(o); waitCleared(8)
                        M.status = ("Claimed %s after %d rolls"):format(o.name, rolls)
                    else
                        M.status = ("Match found (%s) - waiting for you to claim"):format(o.name)
                    end
                    break
                else
                    M.status = ("Roll %d: no match, rerolling"):format(rolls)
                    M.reject(o); waitCleared(8)
                end
                task.wait(0.5)
            end
            Cfg.flags.amuletRun = false
        end
        task.wait(1)
    end
end)

return M
end
