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

-- Your Hive Balloon: returns (pollen, part, blessing) read straight off the balloon.
-- workspace.Balloons.HiveBalloons.HiveBalloonInstance.BalloonBody: the "Bar" label is the POLLEN in the
-- balloon ("448,015,101"), "BlessingBar" is "🎈 Blessing x20" (verified in game). Only the balloon over
-- YOUR hive counts (other players' balloons are in the same folder).
function S.balloon()
    local bals = workspace:FindFirstChild("Balloons")
    local hb = bals and bals:FindFirstChild("HiveBalloons")
    if not hb then return nil end
    local home
    pcall(function() local m = S.myHive(); home = m and m:GetPivot().Position end)
    home = home or S.hivePosition()
    for _, d in ipairs(hb:GetDescendants()) do
        if d:IsA("BasePart") and d.Name == "BalloonBody" and (not home or (d.Position - home).Magnitude < 80) then
            local pollen, blessing
            for _, g in ipairs(d:GetDescendants()) do
                if g:IsA("TextLabel") and g.Parent then
                    if g.Parent.Name == "Bar" then pollen = tonumber((tostring(g.Text):gsub("[^%d]", ""))) end
                    if g.Parent.Name == "BlessingBar" then blessing = tonumber(tostring(g.Text):match("x%s*(%d+)")) end
                end
            end
            return pollen, d, blessing
        end
    end
    return nil
end

-- Find the player's own hive position (from workspace.Honeycombs, Owner == LocalPlayer).
-- where to stand at your hive: the round platform in front of it (Honeycombs.<hive>.Platform -> HivePlatforms.<n>,
-- part "Circle"; same link the hide-name feature uses). Returns the top centre of the pad; the hive model's
-- position is only a fallback.
local function partTop(p)
    local cf, sz = p.CFrame, p.Size
    local half = 0.5 * (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z)
    return Vector3.new(p.Position.X, p.Position.Y + half, p.Position.Z)
end
function S.myHive()
    local hc = workspace:FindFirstChild("Honeycombs")
    for _, h in ipairs(hc and hc:GetChildren() or {}) do
        local o = h:FindFirstChild("Owner")
        if o and o.Value == plr then return h end
    end
    for _, d in ipairs(hc and hc:GetDescendants() or {}) do
        if d:IsA("ObjectValue") and d.Name == "Owner" and d.Value == plr then return d.Parent end
    end
end
function S.hivePosition()
    local model = S.myHive()
    if not model then return nil end
    local pad
    pcall(function()
        -- the platform that points back at our hive / at us (verified: Hive5's own "Platform" value pointed
        -- at the NEXT hive's platform, so trips landed on the neighbour's pad)
        local plat
        local hp = workspace:FindFirstChild("HivePlatforms")
        for _, m in ipairs(hp and hp:GetChildren() or {}) do
            local h, pr = m:FindFirstChild("Hive"), m:FindFirstChild("PlayerRef")
            if (h and h.Value == model) or (pr and pr.Value == plr) then plat = m; break end
        end
        local pv = model:FindFirstChild("Platform")
        plat = plat or (pv and pv.Value)
        pad = plat and (plat:FindFirstChild("Circle") or plat:FindFirstChildWhichIsA("BasePart", true))
        if plat and plat:IsA("BasePart") and not pad then pad = plat end
    end)
    if pad then return partTop(pad) + Vector3.new(0, 0.5, 0) end
    local ok, cf = pcall(function() return model:GetPivot() end)
    if ok then return cf.Position + Vector3.new(0, 3, 0) end
    local part = model:FindFirstChildWhichIsA("BasePart")
    if part then return part.Position + Vector3.new(0, 3, 0) end
    return nil
end

return S
end
