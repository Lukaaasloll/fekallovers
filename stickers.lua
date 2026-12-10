-- stickers.lua — free sticker pickups.
-- Hidden stickers: the server puts sticker parts around the map (workspace.HiddenStickers, each with a
-- ClickDetector, reach 50 studs). Clicking one is exactly what the game's own HiddenStickers client
-- does, so we fly next to it and click it. "Seeker" stickers are only clickable with the Sticker-Seeker
-- collector equipped (their reach is 0 otherwise) - those are left alone.
-- Nothing here spends tickets or donates stickers to the Sticker Stack (that removes them for good).
return function(req)
local SID = getgenv and getgenv().PollenixSID
local Move, S, Cfg = req("movement"), req("state"), req("config")
local Combat = req("combat")
local St = { picked = 0, last = "", skip = {} }
local function live() return not getgenv or getgenv().PollenixSID == SID end

local function clickable(p)
    local cd = p:FindFirstChildOfClass("ClickDetector")
    return cd and cd.MaxActivationDistance > 0 and cd or nil
end

-- clickable hidden stickers, nearest first
function St.list()
    local out = {}
    local hs = workspace:FindFirstChild("HiddenStickers")
    local here = S.position and S.position()
    for _, p in ipairs(hs and hs:GetChildren() or {}) do
        if p:IsA("BasePart") and clickable(p) and os.clock() >= (St.skip[p] or 0) then
            out[#out + 1] = p
        end
    end
    if here then table.sort(out, function(a, b) return (a.Position - here).Magnitude < (b.Position - here).Magnitude end) end
    return out
end

local function click(cd)
    if fireclickdetector then
        local ok = pcall(fireclickdetector, cd)
        if ok then return true end
    end
    if getconnections then
        for _, c in ipairs(getconnections(cd.MouseClick)) do
            pcall(function() c:Fire(game.Players.LocalPlayer) end)
        end
        return true
    end
    return false
end

-- fly to one sticker, click it, wait until the server removes it
function St.grab(p)
    local cd = clickable(p)
    if not cd then return false end
    Move.tweenTo(p.Position + Vector3.new(0, 2, 0))
    task.wait(0.3)
    local t0 = os.clock()
    while p.Parent and os.clock() - t0 < 4 do
        click(cd)
        task.wait(0.8)
    end
    if p.Parent then
        St.skip[p] = os.clock() + 900       -- didn't take: leave it for 15 min
        St.last = "couldn't pick a sticker at " .. tostring(p.Position)
        return false
    end
    St.picked = St.picked + 1
    St.last = "picked a hidden sticker"
    return true
end

-- one pass over every clickable sticker (pauses the farm meanwhile)
function St.collectAll()
    local list = St.list()
    if #list == 0 then return 0 end
    local core = getgenv and getgenv().Pollenix
    local back = S.position and S.position()
    if core then core.paused = true end
    local n = 0
    pcall(function()
        for _, p in ipairs(list) do
            if not (live() and S.alive()) then break end
            if p.Parent and St.grab(p) then n = n + 1 end
        end
        if back then Move.tweenTo(back) end
    end)
    if core then core.paused = false end
    return n
end

-- self-starting loop: every 2 minutes when the farm isn't busy with something else
task.spawn(function()
    local lastPass = 0
    while live() do
        task.wait(5)
        local core = getgenv and getgenv().Pollenix
        local busy = Combat.busy or (core and (core.paused or core.converting or core.roboRound))
        if Cfg.flags.hiddenstickers and S.alive() and not busy and os.clock() - lastPass > 120 then
            lastPass = os.clock()
            pcall(St.collectAll)
        end
    end
end)

return St
end
