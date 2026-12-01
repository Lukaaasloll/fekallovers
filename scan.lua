-- scan.lua — one-shot game scan for KittySense: collects everything the remaining
-- features need (hive cells, stats keys, planters, quests, amulet GUI, timers, monster
-- names, special tokens, world folders) and copies one report to the clipboard.
-- Run:  loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/scan.lua"))()
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local plr = Players.LocalPlayer
local out = {}
local function add(s) out[#out + 1] = tostring(s) end
local function sect(s) add(""); add("==== " .. s .. " ====") end
local function attrs(inst)
    local t = {}
    pcall(function() for k, v in pairs(inst:GetAttributes()) do t[#t + 1] = k .. "=" .. tostring(v) end end)
    return #t > 0 and (" {" .. table.concat(t, ", ") .. "}") or ""
end
local function txt(inst)
    if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
        return inst.Text ~= "" and (" = " .. inst.Text:gsub("\n", " | ")) or ""
    elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
        return inst.Image ~= "" and (" img=" .. inst.Image) or ""
    elseif inst:IsA("ValueBase") then
        return " val=" .. tostring(inst.Value)
    end
    return ""
end
local function tree(root, depth, maxLines)
    local n = 0
    local function walk(inst, d, pre)
        if n >= maxLines then return end
        n = n + 1
        add(pre .. inst.Name .. " [" .. inst.ClassName .. "]" .. txt(inst) .. attrs(inst))
        if d < depth then for _, c in ipairs(inst:GetChildren()) do walk(c, d + 1, pre .. "  ") end end
    end
    walk(root, 0, "")
end

-- 1. world folders
sect("workspace top-level")
for _, c in ipairs(workspace:GetChildren()) do
    if not c:IsA("Terrain") and not c:IsA("Camera") then add(c.Name .. " [" .. c.ClassName .. "] (" .. #c:GetChildren() .. ")") end
end

-- 2. monsters (names include level?)
sect("Monsters")
local seen = {}
local mf = workspace:FindFirstChild("Monsters")
if mf then for _, m in ipairs(mf:GetChildren()) do if not seen[m.Name] then seen[m.Name] = true; add(m.Name .. attrs(m)) end end end

-- 3. monster spawners / boss timers
sect("MonsterSpawners (timers)")
local ms = workspace:FindFirstChild("MonsterSpawners")
if ms then
    for _, sp in ipairs(ms:GetChildren()) do
        local t = ""
        for _, d in ipairs(sp:GetDescendants()) do
            if d:IsA("TextLabel") and d.Name == "TimerLabel" then t = " timer=" .. d.Text .. " visible=" .. tostring(d.Visible) end
        end
        add(sp.Name .. t)
    end
end

-- 4. puffshrooms, sprouts
for _, nm in ipairs({ "Puffshrooms", "Sprouts" }) do
    sect(nm)
    local f = workspace:FindFirstChild(nm)
    if f then for i, c in ipairs(f:GetChildren()) do if i > 5 then break end tree(c, 2, 25) end end
end

-- 5. token types currently on the map (FrontDecal texture -> count)
sect("Collectibles decals")
local col = workspace:FindFirstChild("Collectibles")
local dec = {}
if col then
    for _, o in ipairs(col:GetChildren()) do
        local fd = o:FindFirstChild("FrontDecal")
        local k = (fd and fd.Texture or "?") .. " | color=" .. tostring(o:IsA("BasePart") and o.BrickColor.Name or "?")
        dec[k] = (dec[k] or 0) + 1
    end
end
for k, v in pairs(dec) do add(v .. "x " .. k) end

-- 6. my hive (cells structure for Royal Jelly / bee selector)
sect("My hive")
local hc = workspace:FindFirstChild("Honeycombs")
if hc then
    for _, h in ipairs(hc:GetChildren()) do
        local o = h:FindFirstChild("Owner")
        if o and o.Value == plr then
            add("hive " .. h.Name)
            tree(h, 2, 40)
            local cells = h:FindFirstChild("Cells")
            if cells then
                local c1 = cells:GetChildren()[1]
                if c1 then add("-- first cell:"); tree(c1, 3, 40) end
            end
        end
    end
end

-- 7. player stats (keys only; tables list their sub-keys)
sect("Player stats")
pcall(function()
    local st = RS.Events.RetrievePlayerStats:InvokeServer()
    if type(st) == "table" then
        for k, v in pairs(st) do
            if type(v) == "table" then
                local sub, n = {}, 0
                for kk, vv in pairs(v) do
                    n = n + 1
                    if n <= 12 then sub[#sub + 1] = tostring(kk) .. (type(vv) ~= "table" and ("=" .. tostring(vv)) or "{}") end
                end
                add(tostring(k) .. " {" .. n .. "}: " .. table.concat(sub, ", "))
            else
                add(tostring(k) .. " = " .. tostring(v))
            end
        end
    end
end)

-- 7b. amulets in full (pending offer + current), nested tables expanded
sect("Amulets (stats, full)")
local function dumpT(t, pre, depth)
    if depth > 5 then add(pre .. "...") return end
    for k, v in pairs(t) do
        if type(v) == "table" then add(pre .. tostring(k) .. ":"); dumpT(v, pre .. "  ", depth + 1)
        else add(pre .. tostring(k) .. " = " .. tostring(v)) end
    end
end
pcall(function()
    local st = RS.Events.RetrievePlayerStats:InvokeServer()
    add("-- IncomingAmulets"); dumpT(st.IncomingAmulets or {}, "  ", 1)
    add("-- Amulets"); dumpT(st.Amulets or {}, "  ", 1)
end)
sect("AmuletFrame (full)")
pcall(function()
    local af = plr.PlayerGui.ScreenGui.RewardsPopUp.AmuletFrame
    add("visible=" .. tostring(af.Visible))
    tree(af, 8, 150)
end)

-- 8. quest menu (verifies the quest-task reader)
sect("Quest menu")
pcall(function()
    local fr = plr.PlayerGui.ScreenGui.Menus.Children.Quests.Content.Frame
    for _, d in ipairs(fr:GetDescendants()) do
        if d.Name == "TitleBar" or d.Name == "Description" then add(d.Name .. " = " .. tostring(d.Text)) end
        if d.Name == "BarColorChange" then add("   (task done)") end
    end
end)

-- 9. amulet / planter / bee GUI bits
sect("GUI: amulet / planter / bee")
for _, d in ipairs(plr.PlayerGui:GetDescendants()) do
    local n = d.Name:lower()
    if n:find("amulet") or n:find("planter") or n:find("beeinfo") then
        add(d:GetFullName() .. " [" .. d.ClassName .. "]" .. txt(d))
    end
end

-- 10. folders the teleports read
sect("Teleport folders")
for _, nm in ipairs({ "FlowerZones", "NPCs", "Toys", "Shops", "Decorations", "Planters", "Balloons", "Clouds" }) do
    local f = workspace:FindFirstChild(nm)
    if f then
        local names = {}
        for i, c in ipairs(f:GetChildren()) do if i <= 40 then names[#names + 1] = c.Name end end
        add(nm .. " (" .. #f:GetChildren() .. "): " .. table.concat(names, ", "))
    else
        add(nm .. ": (missing)")
    end
end

local report = table.concat(out, "\n")
pcall(function() writefile("KittySense_scan.txt", report) end)
local cb = setclipboard or toclipboard or writeclipboard
if cb then pcall(cb, report) end
print("[KittySense] scan done: " .. #out .. " lines — copied to clipboard and saved to KittySense_scan.txt")
