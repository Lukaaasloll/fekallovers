-- core_guard.lua — resilience: anti-AFK, void/stuck watchdog, performance (hide FX / tokens), anonymous name, auto-reconnect, auto-claim hive
-- (split out of core.lua; shares the core's state and helpers through ctx, see the end of core.lua)
return function(req) return function(ctx)
local SID, Core, S, Combat, Move, fieldInfo, Cfg, loop, A = ctx.SID, ctx.Core, ctx.S, ctx.Combat, ctx.Move, ctx.fieldInfo, ctx.Cfg, ctx.loop, ctx.A

-- ===== resilience (keep the farm alive through hours of AFK) =====

-- Anti-AFK: defeat the 20-minute idle kick
task.spawn(function()
    local ok, VU = pcall(function() return game:GetService("VirtualUser") end)
    if not ok or not VU then return end
    game:GetService("Players").LocalPlayer.Idled:Connect(function()
        pcall(function() VU:CaptureController(); VU:ClickButton2(Vector2.new()) end)
    end)
end)

task.spawn(function()
    while not getgenv or getgenv().PollenixSID == SID do
        if Core.running then pcall(Core.fieldMotion.sample, Core, Combat) end
        task.wait(0.5)
    end
end)

-- Void / stuck watchdog: if we fall through the map (or get stuck), return to the hive
task.spawn(function()
    local lastPos, stuckT = nil, 0
    while (not getgenv or getgenv().PollenixSID == SID) do
        task.wait(2)
        if Core.running and S.alive() and not Combat.busy and not Core.converting and not Core.paused then
            local p = S.position()
            if p then
                if p.Y < -50 then
                    local hive = S.hivePosition()
                    if hive then pcall(function() Move.tweenTo(hive) end) end
                elseif Core.waitingForFireflies or Move.travelGen or Core.roboRound then
                    -- Standing on the last landing field between swarms is intentional.
                    stuckT = 0
                elseif lastPos and (p - lastPos).Magnitude < 1 then
                    stuckT = stuckT + 2
                    if stuckT >= 12 then  -- no movement for 12s while farming
                        local field = Core.farmField()
                        local c = field and fieldInfo(field)
                        if c and not Move.travelGen then
                            Core.fieldMotion.incident("watchdog return to center")
                            Core.fieldMotion.attempts += 1
                            pcall(function() Move.tweenTo(c) end)
                        end
                        stuckT = 0
                    end
                else
                    stuckT = 0
                end
                lastPos = p
            end
        else
            stuckT = 0
        end
    end
end)

-- Performance: hide FX / save CPU (token Sparkles instances stay, just disabled — safe)
local function hidePart(p) pcall(function() p.LocalTransparencyModifier = 1 end) end
local function hideTree(root)
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then hidePart(d) end
    end
    if root:IsA("BasePart") then hidePart(root) end
end
local hiddenFx = setmetatable({}, {__mode="k"})
local function restoreFx()
    for d in pairs(hiddenFx) do
        pcall(function() if d.Parent then d.Enabled = true end end)
        hiddenFx[d] = nil
    end
end
local function fxOff(d)
    local f = Cfg.flags
    if (f.hidefx or f.savecpu) and (d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam")
        or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles")) then
        pcall(function() if d.Enabled then hiddenFx[d] = true; d.Enabled = false end end)
    end
end
task.spawn(function()
    -- full workspace sweep only when the toggle turns on (100k+ objects), afterwards just new ones
    local swept, quality, nextHide = false, nil, 0
    local function restoreQuality()
        if quality then pcall(function() settings().Rendering.QualityLevel = quality end); quality = nil end
    end
    local connection = workspace.DescendantAdded:Connect(function(d)
        if getgenv and getgenv().PollenixSID ~= SID then return end
        if swept and (Cfg.flags.hidefx or Cfg.flags.savecpu) then fxOff(d) end
    end)
    while (not getgenv or getgenv().PollenixSID == SID) do
        local f = Cfg.flags
        if (f.hidefx or f.savecpu) and not swept then
            for i, d in ipairs(workspace:GetDescendants()) do
                fxOff(d)
                if i % 5000 == 0 then
                    task.wait()
                    if getgenv and getgenv().PollenixSID ~= SID then break end
                end
            end
            swept = true
        elseif swept and not (f.hidefx or f.savecpu) then
            swept = false
            restoreFx()
        end
        if f.savecpu and not quality then
            pcall(function()
                quality = settings().Rendering.QualityLevel
                settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
            end)
        elseif not f.savecpu then restoreQuality() end
        if os.clock() < nextHide then task.wait(2); continue end
        nextHide = os.clock() + 10
        if f.hidefrogs then
            local fr = workspace:FindFirstChild("Frogs")
            if fr then hideTree(fr) end
        end
        if f.hidedeco then
            local deco = workspace:FindFirstChild("Decorations")
            if deco then hideTree(deco) end
        end
        task.wait(2)
    end
    connection:Disconnect()
    restoreFx()
    restoreQuality()
end)
-- Hide Tokens: tokens spawn constantly, so this runs every second (collection uses
-- positions, not visibility, so farming is unaffected)
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.hidetokens then
            local c = workspace:FindFirstChild("Collectibles")
            if c then hideTree(c) end
        end
        task.wait(1)
    end
end)

-- Anonymous name: hide the character's name (blank, or a custom anonname).
-- "Hide name on Hive" also rewrites the two hive signs (client side only, only you see it):
--   Honeycombs.<hive>.Display.Gui.Frame.OwnerName and HivePlatforms.<platform>.Circle.SurfaceGui.TextLabel
local anonOrig, anonHooked = {}, {}
local function anonLabels()
    local me = game:GetService("Players").LocalPlayer
    local out = {}
    local hc = workspace:FindFirstChild("Honeycombs")
    for _, h in ipairs(hc and hc:GetChildren() or {}) do
        local o = h:FindFirstChild("Owner")
        if o and o.Value == me then
            local d = h:FindFirstChild("Display")
            local l = d and d:FindFirstChild("OwnerName", true)
            if l and l:IsA("TextLabel") then out[#out + 1] = l end
            local plat
            local hp0 = workspace:FindFirstChild("HivePlatforms")
            for _, m in ipairs(hp0 and hp0:GetChildren() or {}) do
                local hv, pr = m:FindFirstChild("Hive"), m:FindFirstChild("PlayerRef")
                if (hv and hv.Value == h) or (pr and pr.Value == me) then plat = m; break end
            end
            if not plat then local pv = h:FindFirstChild("Platform"); plat = pv and pv.Value end
            local c = plat and plat:FindFirstChild("Circle")
            local t = c and c:FindFirstChildWhichIsA("SurfaceGui", true)
            t = t and t:FindFirstChildWhichIsA("TextLabel", true)
            if t then out[#out + 1] = t end
        end
    end
    -- fallback: any sign that still shows our name on a hive platform
    local hp = workspace:FindFirstChild("HivePlatforms")
    for _, d in ipairs(hp and hp:GetDescendants() or {}) do
        if d:IsA("TextLabel") and (d.Text == me.Name or d.Text == me.DisplayName) then out[#out + 1] = d end
    end
    return out
end
local function anonText()
    local nm = Cfg.flags.anonname
    return (nm and nm ~= "") and nm or ""
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        local on = Cfg.flags.anonmode or Cfg.flags.hidename
        if on then
            local _, _, h = S.char()
            if h then pcall(function() h.DisplayName = anonText() ~= "" and anonText() or " " end) end
        end
        pcall(function()
            for _, l in ipairs(anonLabels()) do
                if anonOrig[l] == nil then anonOrig[l] = l.Text end
                if not anonHooked[l] then
                    anonHooked[l] = true
                    -- the game rewrites the sign on hive/level updates: put ours back at once
                    l:GetPropertyChangedSignal("Text"):Connect(function()
                        if getgenv and getgenv().PollenixSID ~= SID then return end
                        local want = (Cfg.flags.anonmode or Cfg.flags.hidename) and anonText() or nil
                        if want and l.Text ~= want then anonOrig[l] = l.Text; l.Text = want end
                    end)
                end
                local want = on and anonText() or anonOrig[l]
                if want and l.Text ~= want then l.Text = want end
            end
        end)
        task.wait(1)
    end
end)

-- Auto-reconnect: on a disconnect error, rejoin the same server
task.spawn(function()
    local GuiService = game:GetService("GuiService")
    local TPS = game:GetService("TeleportService")
    local me = game:GetService("Players").LocalPlayer
    pcall(function()
        local trying = false
        GuiService.ErrorMessageChanged:Connect(function(msg)
        if getgenv and getgenv().PollenixSID ~= SID then return end
            if not (Cfg.flags.reconnect and msg and #tostring(msg) > 0) or trying then return end
            trying = true
            task.spawn(function()
                -- only ever try to get back into THIS server: the client can't tell a private server apart
                -- (PrivateServerId/OwnerId read empty on the client - verified), so falling back to a public
                -- server could throw you out of your own. "Reconnect: Allow Public Server" turns the fallback on.
                local private = not Cfg.flags.reconnectPublic
                for i = 1, 30 do
                    if private or i <= 3 then pcall(function() TPS:TeleportToPlaceInstance(game.PlaceId, game.JobId, me) end)
                    else pcall(function() TPS:Teleport(game.PlaceId, me) end) end
                    task.wait(10)
                end
                trying = false
            end)
        end)
    end)
end)

-- Auto-claim an empty hive (on load, and whenever "Auto Claim Hive" is on and we have none).
-- Honeycombs children are "Hive1".."Hive6" with a HiveID value; claim from the RIGHT
-- (slot 6, ticket-shop side) toward the left, skipping hives that already have an owner.
local function hiveSlot(m)
    local id = m:FindFirstChild("HiveID")
    return (id and tonumber(id.Value)) or tonumber(m.Name:match("(%d+)$"))
end
local function claimFreeHive()
    if S.hivePosition() then return true end
    local hc = workspace:FindFirstChild("Honeycombs"); if not hc then return false end
    local combs = hc:GetChildren()
    table.sort(combs, function(a, b) return (hiveSlot(a) or 0) > (hiveSlot(b) or 0) end)
    for _, m in ipairs(combs) do
        local owner = m:FindFirstChild("Owner", true)
        local slot = hiveSlot(m)
        if slot and ((not owner) or owner.Value == nil) then
            local part = m:FindFirstChildWhichIsA("BasePart", true)
            if part then pcall(function() Move.tweenTo(part.Position) end); task.wait(0.5) end
            pcall(A.claimHive, slot)
            task.wait(1.5)
            if S.hivePosition() then return true end
        end
    end
    return false
end
task.spawn(function()
    task.wait(3)
    if Cfg.autoClaimHive then pcall(claimFreeHive) end
    while (not getgenv or getgenv().PollenixSID == SID) do
        task.wait(10)
        if Cfg.flags.autohive and S.alive() and not S.hivePosition() then pcall(claimFreeHive) end
    end
end)

end end
