-- pxtest.lua — dev test harness: (re)loads Pollenix from getgenv().PollenixBase, shows a status
-- panel (farm state, monsters, quest, warnings) and switches on the toggles in getgenv().PXT_ON.
local root = (gethui and gethui()) or game:GetService("CoreGui")
if root:FindFirstChild("PXTest") then root.PXTest:Destroy() end
local ok = pcall(function() loadstring(game:HttpGet(getgenv().PollenixBase .. "loader.lua"))() end)
task.wait(4)
local g = Instance.new("ScreenGui"); g.Name = "PXTest"; g.DisplayOrder = 1000; g.Parent = root
local L = Instance.new("TextLabel"); L.Size = UDim2.fromOffset(620, 520); L.Position = UDim2.new(1, -640, 0, 120)
L.BackgroundColor3 = Color3.new(0, 0, 0); L.BackgroundTransparency = 0.3; L.TextColor3 = Color3.new(1, 1, 1)
L.Font = Enum.Font.Code; L.TextSize = 15; L.TextXAlignment = Enum.TextXAlignment.Left; L.TextYAlignment = Enum.TextYAlignment.Top
L.TextWrapped = true; L.Parent = g
local errs = {}
local PXT = { errs = errs }
getgenv().PXT = PXT
game:GetService("LogService").MessageOut:Connect(function(m, t)
    if t == Enum.MessageType.MessageError or t == Enum.MessageType.MessageWarning then
        table.insert(errs, 1, os.date("%H:%M:%S") .. " " .. m:sub(1, 200)); if #errs > 14 then table.remove(errs) end
    end
end)
local gui = (root:FindFirstChild("Pollenix") or root:FindFirstChild("KittySense"))
function PXT.log(s) table.insert(errs, 1, os.date("%H:%M:%S") .. " " .. s) if #errs > 14 then table.remove(errs) end end
function PXT.click(b) for _, c in ipairs(getconnections(b.MouseButton1Click)) do c:Fire() end end
function PXT.row(label)
    for _, d in ipairs(gui:GetDescendants()) do
        if d:IsA("TextLabel") and d.Text == label and d.Parent:IsA("Frame") and d.Parent.Parent:IsA("ScrollingFrame") then return d.Parent end
    end
end
function PXT.toggle(label)
    local r = PXT.row(label)
    if r then for _, b in ipairs(r:GetChildren()) do if b:IsA("TextButton") and b.Text == "" then PXT.click(b) return true end end end
    PXT.log("no toggle " .. label)
end
local C, Cfg = getgenv().Pollenix, getgenv().PollenixCfg
task.spawn(function()
    local last, lq, lf = "", "", ""
    local plr = game.Players.LocalPlayer
    while g.Parent do
        local p = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        local h = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
        local pol = "" pcall(function() pol = plr.PlayerGui.ScreenGui.MeterHUD.PollenMeter.Bar.TextLabel.Text end)
        local mons = {} local mf = workspace:FindFirstChild("Monsters")
        if mf then for _, m in ipairs(mf:GetChildren()) do mons[#mons + 1] = m.Name end end
        local s = table.concat(mons, ",") if s ~= last then last = s PXT.log("[MON] " .. (s == "" and "-" or s)) end
        local q = tostring(C.questStatus) .. " | qField=" .. tostring(C.questField)
        if q ~= lq then lq = q PXT.log("[Q] " .. q:sub(1, 150)) end
        local tk = "" pcall(function() for _, d in ipairs(gui:GetDescendants()) do if d:IsA("TextLabel") and d.Text:find("^Current Task") then tk = d.Text end end end)
        if tk ~= lf then lf = tk PXT.log("[TASK] " .. tk) end
        L.Text = string.format("PX TEST %s  load=%s\nrunning=%s conv=%s paused=%s\nfield=%s ws=%s hp=%s\npos=%s\npollen=%s\n--- log ---\n%s",
            os.date("%H:%M:%S"), tostring(ok), tostring(C.running), tostring(C.converting), tostring(C.paused), tostring(Cfg.field),
            tostring(h and math.floor(h.WalkSpeed)), tostring(h and math.floor(h.Health)),
            p and string.format("%.0f,%.0f,%.0f", p.Position.X, p.Position.Y, p.Position.Z) or "-", pol, table.concat(errs, "\n"))
        task.wait(1)
    end
end)
Cfg.flags.walkspeed = 70
for _, t in ipairs(getgenv().PXT_ON or {}) do PXT.toggle(t) end
PXT.log("loaded " .. tostring(getgenv().PollenixBase):match("fekallovers/(%w%w%w%w%w%w%w)") .. " on: " .. table.concat(getgenv().PXT_ON or {}, ", "))
