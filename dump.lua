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
        if screen:IsA("ScreenGui") and screen.Enabled and screen.Name ~= "KittySense" then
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

warn("=== KittySense GUI dumper ready <3  — open a menu, then call KSDUMP.gui() ===")
