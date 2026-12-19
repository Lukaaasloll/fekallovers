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

-- nil means the mob has not chosen a player yet. Field farming may
-- approach it, while the boss selector still checks the spawn timer.
function S.mobTarget(model)
    for _,key in ipairs({"Target","Owner","Player"}) do
        local ref = model:FindFirstChild(key)
        local v = ref and (ref:IsA("ObjectValue") or ref:IsA("StringValue")) and ref.Value or nil
        if v == nil or v == "" then v = model:GetAttribute(key) end
        if v ~= nil and v ~= "" then
            if typeof(v) == "Instance" then
                return v == plr or v == plr.Character or (plr.Character ~= nil and v:IsDescendantOf(plr.Character))
            end
            local name = tostring(v)
            return name == plr.Name or name == tostring(plr.UserId) or name == plr.DisplayName
        end
    end
end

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

-- Only trust the reverse platform links. A hive's Platform value can point at its neighbour.
local function ownedPad(model)
    if not model then return end
    local hp = workspace:FindFirstChild("HivePlatforms")
    for _, platform in ipairs(hp and hp:GetChildren() or {}) do
        local hive = platform:FindFirstChild("Hive")
        local owner = platform:FindFirstChild("PlayerRef")
        if (hive and hive.Value == model) or ((not hive or not hive.Value) and owner and owner.Value == plr) then
            return platform:FindFirstChild("Circle")
        end
    end
end

-- The live Balloon Blessing lasts one hour. Its bar shows the remaining
-- fraction, independent of how often the script was reloaded.
function S.blessingAge()
    local screen = plr.PlayerGui:FindFirstChild("ScreenGui")
    for _,grid in ipairs(screen and screen:GetChildren() or {}) do
        if grid.Name == "TileGrid" then
            for _,tile in ipairs(grid:GetChildren()) do
                local icon = tile:FindFirstChild("Icon",true)
                if icon and tostring(icon.Image):match("%d+$") == "8083443467" then
                    local bar = tile:FindFirstChild("Bar",true)
                    local left = bar and bar.Size.Y.Scale
                    if left and left > 0 and left <= 1 then return (1-left)*3600 end
                end
            end
        end
    end
end

-- Your Hive Balloon: returns (pollen, part, blessing) read straight off the balloon.
-- workspace.Balloons.HiveBalloons.HiveBalloonInstance.BalloonBody: the "Bar" label is the POLLEN in the
-- balloon ("448,015,101"), "BlessingBar" is "🎈 Blessing x20" (verified in game). Only the balloon over
-- YOUR hive counts (other players' balloons are in the same folder).
function S.balloon()
    local bals = workspace:FindFirstChild("Balloons")
    local hb = bals and bals:FindFirstChild("HiveBalloons")
    if not hb then return nil end
    local pad = ownedPad(S.myHive())
    if not pad then return nil end
    -- Roots are aligned with the pad's X, about 15 studs in front of it. Adjacent
    -- pads are 36.6 studs apart. Ignore height, which changes as the balloon grows.
    for _, model in ipairs(hb:GetChildren()) do
        local d = model:FindFirstChild("BalloonBody")
        local root = model:FindFirstChild("BalloonRoot") or d
        if d and d:IsA("BasePart") and root:IsA("BasePart")
            and math.abs(root.Position.X - pad.Position.X) < 12
            and math.abs(root.Position.Z - pad.Position.Z) < 28 then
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
        pad = ownedPad(model)
        if pad then return end
        local pv = model:FindFirstChild("Platform")
        local plat = pv and pv.Value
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
