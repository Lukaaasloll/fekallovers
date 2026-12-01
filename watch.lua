-- watch.lua — background event logger for KittySense. Run it once, farm normally (macro or by
-- hand), and every NEW kind of event object that shows up gets written to KittySense_watch.txt
-- (coconuts, showers, meteors, leaves, puppy ball, crosshairs, boosts, ...). Each kind is
-- logged once with its details, so the file stays short. Stop: KSWATCH.stop()
-- Run:  loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/watch.lua"))()
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local plr = Players.LocalPlayer
local FILE = "KittySense_watch.txt"

if getgenv().KSWATCH then pcall(getgenv().KSWATCH.stop) end
local W = { conns = {}, seen = {}, lines = {}, on = true }
getgenv().KSWATCH = W

local function save()
    pcall(function() writefile(FILE, table.concat(W.lines, "\n")) end)
end
local function add(s) W.lines[#W.lines + 1] = s end

local function v3(v) return string.format("%.0f,%.0f,%.0f", v.X, v.Y, v.Z) end

local function describe(inst, d, pre, budget)
    if budget.n <= 0 then return end
    budget.n = budget.n - 1
    local s = pre .. inst.Name .. " [" .. inst.ClassName .. "]"
    pcall(function()
        if inst:IsA("BasePart") then
            s = s .. " size=" .. v3(inst.Size) .. " color=" .. inst.BrickColor.Name
                .. " transp=" .. string.format("%.2f", inst.Transparency)
        end
        if inst:IsA("Decal") or inst:IsA("Texture") then s = s .. " tex=" .. inst.Texture end
        if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then s = s .. " img=" .. inst.Image end
        if inst:IsA("TextLabel") or inst:IsA("TextButton") then s = s .. " text=" .. inst.Text:gsub("\n", " | ") end
        if inst:IsA("ValueBase") then s = s .. " val=" .. tostring(inst.Value) end
        if inst:IsA("ParticleEmitter") then s = s .. " tex=" .. inst.Texture end
        local a = {}
        for k, v in pairs(inst:GetAttributes()) do a[#a + 1] = k .. "=" .. tostring(v) end
        if #a > 0 then s = s .. " {" .. table.concat(a, ", ") .. "}" end
    end)
    add(s)
    if d <= 0 then return end
    for _, c in ipairs(inst:GetChildren()) do describe(c, d - 1, pre .. "  ", budget) end
end

local function where(inst)
    local p = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
    local pos
    pcall(function() pos = inst:IsA("BasePart") and inst.Position or (inst:IsA("Model") and inst:GetPivot().Position) end)
    local s = ""
    if pos then
        s = " at " .. v3(pos)
        if p then s = s .. string.format(" (%.0f studs from you)", (pos - p.Position).Magnitude) end
        local fz = workspace:FindFirstChild("FlowerZones")
        if fz then
            for _, f in ipairs(fz:GetChildren()) do
                if f:IsA("BasePart") and math.abs(pos.X - f.Position.X) <= f.Size.X / 2
                    and math.abs(pos.Z - f.Position.Z) <= f.Size.Z / 2 then s = s .. " in " .. f.Name end
            end
        end
    end
    return s
end

-- noisy things we already understand
local SKIP = { C = true, Bubble = true, Pollen = true }
-- already logged in the first run (Dec 2026) - keep the file short
for _, n in ipairs({ "WarningDisk", "Ripple", "Smoke Puff", "Star", "Orb", "BalloonBody", "Part", "Claw",
    "PetalShuriken", "PetalPart", "The Supreme Saturator", "Bloom", "DustBunnyInstance", "Coconut",
    "Shockwave", "SignStation", "AreaRing", "Diamond", "HoneyGlob", "Gumdrop", "CloudInstance", "Gust",
    "TennisBall", "TornadoInstance", "Star Shower Guide", "PartyPopperModel", "PollenHazePlane", "HazeField",
    "Flm", "Sprout", "Spotlight", "Bean Bug", "Jelly Bean", "Giftbox", "SnowEmitter", "Thorn", "SporeCloud",
    "Mantis", "Spider", "Ladybug", "Rhino Beetle", "Scorpion", "Werewolf", "King Beetle", "Tunnel Bear",
    "Stump Snail", "Coconut Crab", "Mondo Chick", "CrabModel", "PuffballMushroomModelCommon",
    "IntroSound", "WeatherSound" }) do SKIP[n] = true end

local function log(folder, inst)
    local nm = inst.Name:gsub("%s*%(Lvl %d+%)", ""):gsub("%d+$", "")  -- Flm1..Flm58, "(Lvl 5)"
    if not W.on or SKIP[nm] then return end
    local key = folder .. "/" .. nm .. "/" .. inst.ClassName
    if W.seen[key] then return end
    W.seen[key] = true
    task.wait(0.2)  -- let it finish building
    if not inst.Parent then add(""); add(os.date("%H:%M:%S") .. "  " .. key .. "  (gone within 0.2s)"); save() return end
    add(""); add(os.date("%H:%M:%S") .. "  NEW " .. key .. where(inst))
    describe(inst, 3, "  ", { n = 40 })
    save()
    print("[KSWATCH] new: " .. key)
end

local function watch(folderName, parent)
    local f = parent:FindFirstChild(folderName)
    if not f then return end
    table.insert(W.conns, f.ChildAdded:Connect(function(c) task.spawn(log, folderName, c) end))
end

-- event containers: Particles (coconut disks, crosshairs, fuzz...), Happenings, FlyingEntities,
-- BoostBalls, Clouds, PlayerFlames, Monsters, Sprouts, Camera (duped tokens), Balloons,
-- and the workspace root itself (meteors etc. may land there)
for _, n in ipairs({ "Particles", "Happenings", "FlyingEntities", "BoostBalls", "Clouds", "PlayerFlames",
    "Monsters", "Sprouts", "Gadgets", "Platforms", "Stations", "TreasureCollectibles", "Indicators" }) do
    watch(n, workspace)
end
local hap = workspace:FindFirstChild("Happenings")
if hap then for _, c in ipairs(hap:GetChildren()) do watch(c.Name, hap) end end
if workspace.CurrentCamera then
    table.insert(W.conns, workspace.CurrentCamera.ChildAdded:Connect(function(c) task.spawn(log, "Camera", c) end))
    local d = workspace.CurrentCamera:FindFirstChild("DupedTokens")
    if d then watch("DupedTokens", workspace.CurrentCamera) end
end
table.insert(W.conns, workspace.ChildAdded:Connect(function(c)
    if c:IsA("Model") and (Players:GetPlayerFromCharacter(c) or Players:FindFirstChild(c.Name)) then return end
    task.spawn(log, "workspace", c)
end))

-- unknown tokens (new decal ids) appearing in Collectibles
local col = workspace:FindFirstChild("Collectibles")
if col then
    table.insert(W.conns, col.ChildAdded:Connect(function(c)
        task.wait(0.1)
        local d = c:FindFirstChild("FrontDecal")
        if d then
            local id = d.Texture:match("(%d+)%s*$") or d.Texture
            local key = "token/" .. id
            if not W.seen[key] then
                W.seen[key] = true
                add(""); add(os.date("%H:%M:%S") .. "  TOKEN " .. id .. " color=" .. c.BrickColor.Name .. where(c))
                save()
            end
        end
    end))
end

-- buffs: field boosts etc. show up as entries in stats.Modifiers (e.g. PollenBonus with a
-- Zone). Every 15 s each modifier entry is flattened to one line; new lines get logged.
local function flat(t, pre, out, depth)
    if depth > 4 then return end
    for k, v in pairs(t) do
        if type(v) == "table" then flat(v, pre .. tostring(k) .. ".", out, depth + 1)
        else out[#out + 1] = pre .. tostring(k) .. "=" .. tostring(v) end
    end
end
local function entries(st)
    local out = {}
    local mods = type(st) == "table" and st.Modifiers
    if type(mods) ~= "table" then return out end
    for typ, list in pairs(mods) do
        if type(list) == "table" then
            for _, m in pairs(list) do
                local parts = {}
                if type(m) == "table" then flat(m, "", parts, 1) else parts[1] = tostring(m) end
                table.sort(parts)
                out[tostring(typ) .. ": " .. table.concat(parts, " ")] = true
            end
        end
    end
    return out
end
task.spawn(function()
    local first, dumped = true, false
    while W.on do
        local ok, st = pcall(function() return RS.Events.RetrievePlayerStats:InvokeServer() end)
        if ok and type(st) == "table" then
            if not dumped and type(st.Modifiers) == "table" then
                -- one-time shape sample so we know the structure
                dumped = true
                add(""); add("MODIFIERS SAMPLE")
                local n = 0
                for typ, list in pairs(st.Modifiers) do
                    n = n + 1; if n > 6 then break end
                    local parts = {}; flat(type(list) == "table" and list or { list }, "", parts, 1)
                    add("  " .. tostring(typ) .. " -> " .. table.concat(parts, " "):sub(1, 400))
                end
                save()
            end
            local new = {}
            for k in pairs(entries(st)) do
                if not W.seen["buff/" .. k] then
                    W.seen["buff/" .. k] = true
                    if not first then new[#new + 1] = k end
                end
            end
            for k, v in pairs(type(st.EventTimes) == "table" and st.EventTimes or {}) do
                if not W.seen["event/" .. tostring(k)] then
                    W.seen["event/" .. tostring(k)] = true
                    new[#new + 1] = "EventTimes." .. tostring(k) .. " = " .. tostring(v)
                end
            end
            if #new > 0 then
                add(""); add(os.date("%H:%M:%S") .. "  BUFFS")
                for _, k in ipairs(new) do add("  " .. k:sub(1, 400)) end
                save()
            end
            first = false
        end
        task.wait(15)
    end
end)

function W.stop()
    W.on = false
    for _, c in ipairs(W.conns) do pcall(function() c:Disconnect() end) end
    save()
    print("[KSWATCH] stopped, " .. #W.lines .. " lines in " .. FILE)
end

add("KittySense watch started " .. os.date("%Y-%m-%d %H:%M:%S"))
save()
print("[KSWATCH] running - farm normally, events get logged to " .. FILE .. " (KSWATCH.stop() to stop)")
