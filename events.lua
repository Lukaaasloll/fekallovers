-- events.lua — in-field extras run between pattern steps: falling coconuts, precise
-- crosshairs, fuzzy bombs, follow player. Object names from workspace.Particles:
--   "WarningDisk" = shadow of a falling coconut, "Crosshair" = Precise Bee target
--   (Lime green / Flint = not usable, Forest green = done), "DustBunnyInstance".Plane = fuzz
--   "Star"/"Star Shower Guide" = Star Shower, workspace "TennisBall" = Puppy Ball (Fetch)
-- (all seen in watch.lua logs). Meteors / leaves / boosted fields still need a log.
return function(req)
local S, Cfg = req("state"), req("config")
local E = {}

local function inField(pos, center, size, pad)
    pad = pad or 0
    return math.abs(pos.X - center.X) <= size.X / 2 + pad and math.abs(pos.Z - center.Z) <= size.Z / 2 + pad
end

local function moveTo(pt)
    local _, _, hum = S.char()
    if hum then hum:MoveTo(pt) end
end

-- walk to obj and stay on it until done() or timeout
local function standOn(obj, done, timeout)
    local t0 = os.clock()
    while obj.Parent and S.alive() and os.clock() - t0 < timeout do
        moveTo(obj.Position)
        if done and done(obj) then break end
        task.wait(0.1)
    end
end

local function particles() return workspace:FindFirstChild("Particles") end

-- how far an event may pull us: Nearest = close by, Stay in Field = field only, Follow = anywhere near
local function allowed(pos, p, center, size)
    local m = Cfg.flags.showerMethod or "Nearest"
    if m == "Stay in Field" then return inField(pos, center, size) end
    if m == "Follow" then return (pos - p).Magnitude <= 120 end
    return (pos - p).Magnitude <= 50 and inField(pos, center, size, 15)
end

local function nearest(list, p)
    local best, bd
    for _, o in ipairs(list) do
        local d = (o.Position - p).Magnitude
        if not bd or d < bd then best, bd = o, d end
    end
    return best
end

-- coconuts: stand in the disk until the coconut lands (disk removed)
function E.coconuts(center, size)
    if not (Cfg.flags.coconuts or Cfg.flags.coconutcombo) then return end
    local par = particles(); if not par then return end
    local p = S.position(); if not p then return end
    local list = {}
    for _, o in ipairs(par:GetChildren()) do
        if o.Name == "WarningDisk" and o:IsA("BasePart") and allowed(o.Position, p, center, size) then
            list[#list + 1] = o
        end
    end
    while #list > 0 and S.alive() do
        local o = nearest(list, S.position() or p)
        standOn(o, nil, 6)
        local rest = {}
        for _, x in ipairs(list) do if x ~= o and x.Parent then rest[#rest + 1] = x end end
        list = rest
        task.wait(0.1)
    end
end

-- precise crosshairs: walk into usable ones until they turn Forest green / vanish
local BAD = { ["Lime green"] = true, ["Flint"] = true, ["Forest green"] = true }
function E.crosshairs(center, size)
    local mode = Cfg.flags.crosshairMode or "Off"
    if not Cfg.flags.smartcross and mode == "Off" then return end
    local par = particles(); if not par then return end
    local p = S.position(); if not p then return end
    local list = {}
    for _, o in ipairs(par:GetChildren()) do
        if o.Name == "Crosshair" and o:IsA("BasePart") and not BAD[o.BrickColor.Name]
            and inField(o.Position, center, size, 10) then list[#list + 1] = o end
    end
    if #list == 0 then return end
    local pick
    if mode == "Densest" then
        local bn = -1
        for _, o in ipairs(list) do
            local n = 0
            for _, x in ipairs(list) do if (x.Position - o.Position).Magnitude <= 12 then n = n + 1 end end
            if n > bn then pick, bn = o, n end
        end
    else
        pick = nearest(list, p)
    end
    standOn(pick, function(o) return BAD[o.BrickColor.Name] end, 8)
end

-- fuzzy bombs (Fuzzy Bee): pop the fuzz clouds near us
function E.fuzzy(center, size)
    if not Cfg.flags.fuzzybombs then return end
    local par = particles(); if not par then return end
    local p = S.position(); if not p then return end
    for _, o in ipairs(par:GetChildren()) do
        local pl = o.Name == "DustBunnyInstance" and o:FindFirstChild("Plane")
        if pl and pl:IsA("BasePart") and (pl.Position - p).Magnitude <= 40 and inField(pl.Position, center, size, 5) then
            standOn(pl, nil, 3)
        end
    end
end

-- Star Shower (passive): falling "Star" MeshParts + a "Star Shower Guide"; touch the stars
function E.showers(center, size)
    if not Cfg.flags.showers then return end
    local par = particles(); if not par then return end
    local p = S.position(); if not p then return end
    local list, guide = {}, nil
    for _, o in ipairs(par:GetChildren()) do
        if o:IsA("BasePart") and allowed(o.Position, p, center, size) then
            if o.Name == "Star" and o:IsA("MeshPart") then list[#list + 1] = o
            elseif o.Name == "Star Shower Guide" then guide = o end
        end
    end
    if #list == 0 and guide and Cfg.flags.showerMethod == "Follow" then
        standOn(guide, nil, 4)
        return
    end
    while #list > 0 and S.alive() do
        local o = nearest(list, S.position() or p)
        local g = Vector3.new(o.Position.X, p.Y, o.Position.Z)  -- go under it, it falls onto us
        local t0 = os.clock()
        while o.Parent and S.alive() and os.clock() - t0 < 4 do moveTo(g); task.wait(0.1) end
        local rest = {}
        for _, x in ipairs(list) do if x ~= o and x.Parent then rest[#rest + 1] = x end end
        list = rest
    end
end

-- Puppy Ball (Fetch): workspace.TennisBall, run into it
function E.puppyball(center, size)
    if not Cfg.flags.puppyball then return end
    local p = S.position(); if not p then return end
    for _, o in ipairs(workspace:GetChildren()) do
        if o.Name == "TennisBall" and o:IsA("BasePart") and (o.Position - p).Magnitude <= 60
            and inField(o.Position, center, size, 10) then
            standOn(o, nil, 3)
        end
    end
end

-- Follow Player: center the pattern on that player while they are in our field
function E.followBase(center, size)
    local name = Cfg.flags.followPlayer
    if not name or name == "Off" then return end
    local pl = game:GetService("Players"):FindFirstChild(name)
    local hrp = pl and pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
    if hrp and inField(hrp.Position, center, size) then
        return Vector3.new(hrp.Position.X, center.Y, hrp.Position.Z)
    end
end

-- everything at once, called after each pattern step
function E.step(center, size)
    pcall(E.coconuts, center, size)
    pcall(E.crosshairs, center, size)
    pcall(E.fuzzy, center, size)
    pcall(E.showers, center, size)
    pcall(E.puppyball, center, size)
end

return E
end
