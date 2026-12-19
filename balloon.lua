-- Track a single account's hive balloon. An interrupted or stalled visit must
-- respect the configured interval too, including checks on ordinary bag trips.
return function(req)
local S, Cfg, A = req("state"), req("config"), req("actions")
local Report = req("nightreport")
local B = {status = "waiting"}
-- A hot reload must not buy another full interval. Preserve failed-visit
-- cooldowns too, and use the live buff to recover the clock on a cold start.
local env = getgenv and getgenv() or {}
local user = game and game:GetService("Players").LocalPlayer.UserId
local timer = env.PollenixBalloonTimer
if not timer or timer.user ~= user then
    timer = {user=user, at=os.clock()}
    env.PollenixBalloonTimer = timer
end

-- The bar also changes after manual conversions. Cache the expiry, not a
-- frozen duration, so the UI can count down without scanning every frame.
function B.remaining()
    local now = os.clock()
    if not timer.readAt or now-timer.readAt>=5 then
        timer.readAt = now
        local ok, age = pcall(S.blessingAge)
        if ok and type(age)=="number" and age>=0 and age<3600 then
            local expiry = now + 3600 - age
            if not timer.synced or (timer.expires and expiry>timer.expires+60 and age<60) then
                timer.at, timer.synced = now-age,true
            end
            timer.expires = expiry
            if expiry-now>180 then timer.expiryHandled=nil end
        else
            timer.expires = nil
        end
    end
    return timer.expires and math.max(0,math.ceil(timer.expires-now))
end

function B.due(grace)
    if not Cfg.flags.convballoon then return false end
    local every = math.max(1, tonumber(Cfg.flags.balloonAt) or 30) * 60
    local now = os.clock()
    local left = B.remaining()
    local expiring = left and left<=180 and not timer.expiryHandled and not timer.failed
    if not expiring and now - timer.at < every - math.min(grace or 0, every * 0.1) then return false end
    local amount, part = S.balloon()
    return part ~= nil and (amount or 0) > 0
end

function B.finish(reason)
    timer.at, timer.synced, B.status = os.clock(), true, reason
    timer.failed = reason~="empty"
    timer.expiryHandled = true
    Report.record("balloons",reason,"visits")
end

-- Only continue waiting while the balloon itself is draining. Honey can
-- increase from unrelated sources, even when the character has left the pad.
function B.drain(active)
    local start = os.clock()
    local previous, progress, retried = nil, start, false
    local lastDrop, lastGain, balance = -math.huge, -math.huge, nil
    B.status = "converting"
    while Cfg.flags.convballoon and active() do
        local amount, part = S.balloon()
        if not part or amount == 0 then return B.finish("empty") end
        local now = os.clock()
        if now - start >= 600 then return B.finish("time limit") end
        local making = S.isMakingHoney()
        local honey = S.honey()
        if honey and balance and honey > balance then lastGain = now end
        balance = honey
        if amount then
            -- Idle balloons also shrink once every ~10 s. Count a falling
            -- reading only with another recent drop or actual honey production.
            if previous and amount < previous then
                if making ~= false and (now-lastDrop <= 6 or now-lastGain <= 3) then
                    progress, retried = now, false
                end
                lastDrop = now
            end
            previous = amount
        end
        if now - progress >= 15 then return B.finish("no progress") end
        if not retried and now - progress >= 4 and making == false then
            retried = true
            pcall(A.toggleHoney)
        end
        task.wait(1)
    end
    B.finish("interrupted")
end

return B
end
