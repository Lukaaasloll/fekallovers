-- KittySense movement capture — measures how a macro MOVES the character (client-side).
-- Run this, then let Macroware/atlas move around (farm a bit). Then call MVCAP.summary().
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/mcap.lua"))()
-- It only SAMPLES your character's position each frame (no remote hooks), so it can't break the game.
-- Optional: MVCAP.hookTweens()  -> also detect if it uses TweenService (yield-safe hook).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local plr = Players.LocalPlayer

local MVCAP = {
    samples = 0, sumSpeed = 0, peak = 0,
    minY = math.huge, maxY = -math.huge,
    climb = 0, cruise = 0, teleports = 0,
    usedTween = false, tweenSpeeds = {},
    running = true,
}
getgenv().MVCAP = MVCAP

local function hrp()
    local c = plr.Character
    return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end

local lastPos, lastT
RunService.RenderStepped:Connect(function()
    if not MVCAP.running then return end
    local root = hrp()
    if not root then lastPos = nil; return end
    local p, now = root.Position, os.clock()
    if lastPos and lastT then
        local dt = now - lastT
        if dt > 0 then
            local delta = p - lastPos
            local d = delta.Magnitude
            local sp = d / dt
            if d > 40 then
                MVCAP.teleports += 1                 -- single-frame jump = teleport, not a glide
            elseif sp > 3 then                       -- actually moving
                MVCAP.samples += 1
                MVCAP.sumSpeed += sp
                if sp > MVCAP.peak then MVCAP.peak = sp end
                if p.Y < MVCAP.minY then MVCAP.minY = p.Y end
                if p.Y > MVCAP.maxY then MVCAP.maxY = p.Y end
                local horiz = Vector3.new(delta.X, 0, delta.Z).Magnitude
                local vert = math.abs(delta.Y)
                if vert > horiz then MVCAP.climb += 1 else MVCAP.cruise += 1 end
            end
        end
    end
    lastPos, lastT = p, now
end)

function MVCAP.hookTweens()
    if not (hookmetamethod and getnamecallmethod) then warn("[MVCAP] executor lacks hookmetamethod") return end
    local TweenService = game:GetService("TweenService")
    local old
    old = hookmetamethod(game, "__namecall", function(self, ...)
        if MVCAP.running and getnamecallmethod() == "Create" and self == TweenService then
            local a = { ... }
            local inst, info, goal = a[1], a[2], a[3]
            local root = hrp()
            if inst == root and typeof(goal) == "table" and (goal.CFrame or goal.Position) and root then
                MVCAP.usedTween = true
                local target = goal.Position or (goal.CFrame and goal.CFrame.Position)
                if target and typeof(info) == "TweenInfo" and info.Time > 0 then
                    local dist = (target - root.Position).Magnitude
                    MVCAP.tweenSpeeds[#MVCAP.tweenSpeeds + 1] = dist / info.Time
                end
            end
        end
        return old(self, ...)
    end)
    warn("[MVCAP] TweenService detection ON")
end

function MVCAP.summary()
    local avg = MVCAP.samples > 0 and (MVCAP.sumSpeed / MVCAP.samples) or 0
    local _, hum = hrp()
    local walk = hum and hum.WalkSpeed or 0
    local noclip = false
    local c = plr.Character
    if c then for _, pt in ipairs(c:GetDescendants()) do if pt:IsA("BasePart") and not pt.CanCollide then noclip = true break end end end
    local method = MVCAP.usedTween and "TweenService" or (MVCAP.teleports > MVCAP.samples and "Teleport/CFrame jumps" or "Per-frame CFrame glide")
    local tweenAvg = 0
    if #MVCAP.tweenSpeeds > 0 then local s = 0; for _, v in ipairs(MVCAP.tweenSpeeds) do s += v end; tweenAvg = s / #MVCAP.tweenSpeeds end
    local lines = {
        "===== KittySense movement capture =====",
        ("Method:        %s"):format(method),
        ("Avg speed:     %.1f studs/s"):format(avg),
        ("Peak speed:    %.1f studs/s"):format(MVCAP.peak),
        ("Tween speed:   %.1f studs/s  (%d tweens seen)"):format(tweenAvg, #MVCAP.tweenSpeeds),
        ("Altitude Y:    %.1f .. %.1f"):format(MVCAP.minY == math.huge and 0 or MVCAP.minY, MVCAP.maxY == -math.huge and 0 or MVCAP.maxY),
        ("Climb frames:  %d   Cruise frames: %d"):format(MVCAP.climb, MVCAP.cruise),
        ("Teleport jumps: %d"):format(MVCAP.teleports),
        ("WalkSpeed:     %d"):format(walk),
        ("Noclip:        %s"):format(tostring(noclip)),
        "=======================================",
    }
    local s = table.concat(lines, "\n")
    print(s)
    if writefile then pcall(writefile, "KittySense_movement.txt", s) end
end

function MVCAP.reset()
    MVCAP.samples, MVCAP.sumSpeed, MVCAP.peak = 0, 0, 0
    MVCAP.minY, MVCAP.maxY = math.huge, -math.huge
    MVCAP.climb, MVCAP.cruise, MVCAP.teleports = 0, 0, 0
    MVCAP.tweenSpeeds = {}
    warn("[MVCAP] reset")
end
function MVCAP.stop() MVCAP.running = false; warn("[MVCAP] stopped") end

warn("=== KittySense movement capture ready <3  — move around, then call MVCAP.summary() ===")
