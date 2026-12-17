-- Track a single account's hive balloon. An interrupted or stalled visit must
-- respect the configured interval too, including checks on ordinary bag trips.
return function(req)
local S, Cfg, A = req("state"), req("config"), req("actions")
local Report = req("nightreport")
local B = {status = "waiting"}
local lastVisit = os.clock()

function B.due(grace)
    if not Cfg.flags.convballoon then return false end
    local every = math.max(1, tonumber(Cfg.flags.balloonAt) or 30) * 60
    if os.clock() - lastVisit < every - math.min(grace, every * 0.1) then return false end
    local amount, part = S.balloon()
    return part ~= nil and (amount or 0) > 0
end

function B.finish(reason)
    lastVisit, B.status = os.clock(), reason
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
