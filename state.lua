-- state.lua — live game state reading (pollen, capacity, hive, character)
return function(req)
local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local S = {}

function S.char()
    local c = plr.Character
    return c, c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end
function S.position() local _, hrp = S.char(); return hrp and hrp.Position end
function S.alive() local _, hrp, h = S.char(); return hrp ~= nil and h ~= nil and h.Health > 0 end

local function num(s) return tonumber(((tostring(s)):gsub("[^%d]", ""))) end

-- Pollen / capacity from the HUD meter (exact path), with a GUI scan fallback.
function S.pollen()
    local ok, cur, cap = pcall(function()
        local t = plr.PlayerGui.ScreenGui.MeterHUD.PollenMeter.Bar.TextLabel.Text
        local a, b = t:match("([^/]+)/([^/]+)")
        return num(a), num(b)
    end)
    if ok and cur and cap and cap > 0 then return cur, cap end
    local fc, fm
    for _, d in ipairs(plr.PlayerGui:GetDescendants()) do
        if d:IsA("TextLabel") then
            local a, b = d.Text:match("([%d%.,]+)%s*/%s*([%d%.,]+)")
            if a and b then
                local ca, cb = num(a), num(b)
                if ca and cb and cb > 0 and cb >= ca and (not fm or cb > fm) then fc, fm = ca, cb end
            end
        end
    end
    return fc, fm
end

-- current honey (from the HoneyMeter HUD), with a GUI scan fallback
function S.honey()
    local ok, v = pcall(function()
        return num(plr.PlayerGui.ScreenGui.MeterHUD.HoneyMeter.Bar.TextLabel.Text)
    end)
    if ok and v then return v end
    for _, d in ipairs(plr.PlayerGui:GetDescendants()) do
        if d:IsA("TextLabel") and d.Parent and d.Parent.Name == "Bar"
            and d.Parent.Parent and d.Parent.Parent.Name == "HoneyMeter" then
            return num(d.Text)
        end
    end
    return nil
end

function S.bagFull(threshold)
    local c, m = S.pollen()
    if not (c and m) then return false end
    return c >= m * (threshold or 0.97), c, m
end

-- Is the player currently making honey? (ActivateButton toggles between Make Honey / Making)
function S.isMakingHoney()
    local ok, txt = pcall(function()
        return plr.PlayerGui.ScreenGui.ActivateButton.TextBox.Text
    end)
    if not ok then return nil end
    return txt ~= "Make Honey"
end

-- parse a time string ("30:00", "1:05:00", "30m", "30 min", "30") into minutes
local function toMinutes(s)
    s = tostring(s)
    local h, m, sec = s:match("(%d+):(%d+):(%d+)")
    if h then return tonumber(h) * 60 + tonumber(m) + tonumber(sec) / 60 end
    local mm, ss = s:match("(%d+):(%d+)")
    if mm then return tonumber(mm) + tonumber(ss) / 60 end
    local n = s:match("([%d%.]+)")
    return n and tonumber(n) or nil
end

-- Active Convert (Hive) Balloon: returns (minutes, part) read straight off the balloon.
-- beecon: workspace.Balloons.HiveBalloons -> BalloonBody; the Bar TextLabel shows the
-- blessing time the balloon will grant. We read that time (in minutes).
function S.balloon()
    local bals = workspace:FindFirstChild("Balloons")
    local hb = bals and bals:FindFirstChild("HiveBalloons")
    if not hb then return nil end
    for _, d in ipairs(hb:GetDescendants()) do
        if d:IsA("BasePart") and d.Name == "BalloonBody" then
            local minutes
            for _, g in ipairs(d:GetDescendants()) do
                if g:IsA("TextLabel") and g.Parent and g.Parent.Name == "Bar" then
                    minutes = toMinutes(g.Text)
                end
            end
            return minutes, d
        end
    end
    return nil
end

-- Find the player's own hive position (from workspace.Honeycombs, Owner == LocalPlayer).
function S.hivePosition()
    local hc = workspace:FindFirstChild("Honeycombs")
    if not hc then return nil end
    for _, d in ipairs(hc:GetDescendants()) do
        if d:IsA("ObjectValue") and d.Name == "Owner" and d.Value == plr then
            local model = d.Parent
            local ok, cf = pcall(function() return model:GetPivot() end)
            if ok then return cf.Position + Vector3.new(0, 3, 0) end
            local part = model:FindFirstChildWhichIsA("BasePart")
            if part then return part.Position + Vector3.new(0, 3, 0) end
        end
    end
    return nil
end

return S
end
