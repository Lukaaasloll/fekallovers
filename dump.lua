-- KittySense GUI dumper — prints visible menu structure + text so we can build smart selection
-- Run it, OPEN a menu in-game (e.g. the Robo Bear challenge menu), then call:
--   KSDUMP.gui()            -- dump all visible GUI with text
--   KSDUMP.find("robo")     -- dump only elements whose name/text contains "robo"
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/dump.lua"))()
local Players = game:GetService("Players")
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local KSDUMP = {}
getgenv().KSDUMP = KSDUMP

local function txt(o)
    if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
        local t = o.Text
        if t and t ~= "" then return t end
    end
    return nil
end

local function walk(inst, depth, filter, out)
    for _, c in ipairs(inst:GetChildren()) do
        if c:IsA("GuiObject") then
            local vis = c.Visible
            local t = txt(c)
            local show = vis
            if filter then
                local hay = (c.Name .. " " .. (t or "")):lower()
                show = show and hay:find(filter, 1, true) ~= nil
            end
            if show then
                out[#out + 1] = ("%s%s [%s]%s"):format(("  "):rep(depth), c.Name, c.ClassName, t and (" = " .. t) or "")
            end
            if vis and depth < 12 then walk(c, depth + 1, filter, out) end
        end
    end
end

function KSDUMP.gui(filter)
    local out = { "===== KittySense GUI dump =====" }
    for _, screen in ipairs(pg:GetChildren()) do
        if screen:IsA("ScreenGui") and screen.Enabled and screen.Name ~= "Pollenix" and screen.Name ~= "KittySense" then
            local sub = {}
            walk(screen, 1, filter and filter:lower() or nil, sub)
            if #sub > 0 then
                out[#out + 1] = ("[%s]"):format(screen.Name)
                for _, l in ipairs(sub) do out[#out + 1] = l end
            end
        end
    end
    out[#out + 1] = "===== end ====="
    local s = table.concat(out, "\n")
    print(s)
    if writefile then pcall(writefile, "KittySense_gui.txt", s) end
end

function KSDUMP.find(sub) KSDUMP.gui(sub) end

-- dump player data (bees -> hive color, planters owned, active planters)
local function pv(v, depth, out, prefix)
    local t = typeof(v)
    if t == "table" then
        local n = 0
        for k, val in pairs(v) do
            n += 1
            if n > 40 then out[#out + 1] = prefix .. "..."; break end
            if typeof(val) == "table" and depth < 3 then
                out[#out + 1] = ("%s%s:"):format(prefix, tostring(k))
                pv(val, depth + 1, out, prefix .. "  ")
            else
                out[#out + 1] = ("%s%s = %s"):format(prefix, tostring(k), tostring(val))
            end
        end
        if n == 0 then out[#out + 1] = prefix .. "(empty)" end
    else
        out[#out + 1] = prefix .. tostring(v)
    end
end

function KSDUMP.stats(what)
    local ev = game:GetService("ReplicatedStorage"):FindFirstChild("Events")
    local r = ev and ev:FindFirstChild("RetrievePlayerStats")
    if not r then warn("[KSDUMP] no RetrievePlayerStats") return end
    local ok, data = pcall(function() return r:InvokeServer() end)
    if not ok or typeof(data) ~= "table" then warn("[KSDUMP] invoke failed: " .. tostring(data)) return end
    local out = { "===== KittySense player stats dump =====" }
    if what then
        out[#out + 1] = "(filter: " .. what .. ")"
        for k, v in pairs(data) do
            if tostring(k):lower():find(what:lower(), 1, true) then
                out[#out + 1] = tostring(k) .. ":"; pv(v, 1, out, "  ")
            end
        end
    else
        for k, v in pairs(data) do
            out[#out + 1] = ("%s  <%s>"):format(tostring(k), typeof(v))
        end
        out[#out + 1] = "(top-level keys only — call KSDUMP.stats(\"bee\") / KSDUMP.stats(\"planter\") / KSDUMP.stats(\"hive\") to drill in)"
    end
    out[#out + 1] = "===== end ====="
    local s = table.concat(out, "\n")
    print(s)
    if writefile then pcall(writefile, "KittySense_stats.txt", s) end
end

-- dump NPC / interactable positions by name, for Auto Quest & teleports
function KSDUMP.npcs()
    local NAMES = {
        "Black Bear","Brown Bear","Mother Bear","Panda Bear","Science Bear","Polar Bear",
        "Spirit Bear","Gummy Bear","Dapper Bear","Bucko Bee","Riley Bee","Honey Bee",
        "Onett","Gifted Vicious Bee","Stick Bug","Robo Bear","Wind Shrine","Blender",
        "Memory Match","Ticket Tent","Star Hall","Blue HQ","Red HQ","Mountain Top Shop",
    }
    local out = { "===== KittySense NPCs =====" }
    for _, name in ipairs(NAMES) do
        local m = workspace:FindFirstChild(name, true)
        if m then
            local ok, cf = pcall(function() return m.GetPivot and m:GetPivot() or (m:IsA("BasePart") and m.CFrame) end)
            local p = ok and cf and cf.Position
            if p then out[#out + 1] = ("%-24s | %.1f, %.1f, %.1f"):format(name, p.X, p.Y, p.Z)
            else out[#out + 1] = ("%-24s | found (no pivot)"):format(name) end
        end
    end
    out[#out + 1] = "===== end ====="
    local s = table.concat(out, "\n")
    print(s)
    if writefile then pcall(writefile, "KittySense_npcs.txt", s) end
end

warn("=== KittySense dumper ready <3  — KSDUMP.gui() / KSDUMP.stats() / KSDUMP.npcs() ===")
