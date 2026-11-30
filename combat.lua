-- combat.lua — auto-kill mobs (spawners) + bosses. Built on our mob map + captured protocol.
return function(req)
local Map, Move, A, S, Cfg = req("map"), req("movement"), req("actions"), req("state"), req("config")
local C = { running = false }
local lastStinger = 0

-- find active monsters in the world (BSS uses workspace.Monsters)
local function monsters()
    local out = {}
    local folder = workspace:FindFirstChild("Monsters")
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
            local hum = m:FindFirstChildOfClass("Humanoid")
            if root and hum and hum.Health > 0 then
                out[#out + 1] = { model = m, root = root, hum = hum, name = m.Name }
            end
        end
    end
    return out
end

local function enabled(name)
    for k, v in pairs(Cfg.flags) do
        if v and (k == "mob_" .. name or k == "boss_" .. name) then return true end
    end
    return false
end

-- attack one monster: hover above it, sprinkler + collect while it dies
local function attack(mon)
    local t0 = os.clock()
    -- use Stinger on the selected boss (throttled; Stinger has its own long cooldown)
    local useStinger = Cfg.flags.stingerBoss and Cfg.flags.stingerBoss ~= ""
        and mon.name:lower():find(Cfg.flags.stingerBoss:lower(), 1, true) ~= nil
    -- convert honey while killing the Snail (keeps honey-making up during the long fight)
    if Cfg.flags.convertsnail and mon.name:lower():find("snail", 1, true) then
        if not S.isMakingHoney() then pcall(A.toggleHoney) end
    end
    while C.running and mon.hum.Health > 0 and mon.root and mon.root.Parent do
        Move.tweenTo(mon.root.Position + Vector3.new(0, 6, 0))
        if useStinger and os.clock() - lastStinger > 20 then
            pcall(A.useActive, "Stinger"); lastStinger = os.clock()
        end
        A.placeSprinkler()
        A.collect()
        if os.clock() - t0 > 30 then break end
        task.wait(0.25)
    end
    -- sweep tokens the kill dropped
    for _ = 1, 6 do if not C.running then break end A.collect(); task.wait(0.2) end
end

function C.run()
    C.running = true
    while C.running do
        local list = monsters()
        local target
        for _, m in ipairs(list) do
            if enabled(m.name) then target = m; break end
        end
        if target then
            attack(target)
        else
            task.wait(1)
        end
        task.wait(0.2)
    end
end

function C.start() if not C.running then task.spawn(C.run) end end
function C.stop() C.running = false end
function C.anyEnabled()
    for k, v in pairs(Cfg.flags) do if v and (k:sub(1, 4) == "mob_" or k:sub(1, 5) == "boss_") then return true end end
    return false
end

return C
end
