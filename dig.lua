-- Collection is independent of the local arm animation. Never synthesize input.
return function(req)
local S, Cfg = req("state"), req("config")
return function(sendCollect)
    local nextDig = 0
    local owner, source, track

    local function release()
        local old = track
        owner, source, track = nil, nil, nil
        if old then old:Destroy() end
    end

    local function swing()
        local char, _, hum = S.char()
        if not char or not hum or hum.Health <= 0 then return end
        local animator = hum:FindFirstChildOfClass("Animator")
        local animate = char:FindFirstChild("Animate")
        local slash = animate and animate:FindFirstChild("toolslash")
        local anim = slash and slash:FindFirstChild("ToolSlashAnim")
        if not animator or not anim or not anim:IsA("Animation") then return end
        if animator ~= owner or anim ~= source then
            release()
            local loaded = animator:LoadAnimation(anim)
            loaded.Looped = false
            loaded.Priority = Enum.AnimationPriority.Action
            owner, source, track = animator, anim, loaded
        end
        -- Let a manual swing finish. Never stop or restart another track.
        if track.IsPlaying then return end
        for _, other in ipairs(animator:GetPlayingAnimationTracks()) do
            if other ~= track and other.IsPlaying and other.Animation
                and other.Animation.AnimationId == anim.AnimationId then return end
        end
        track:Play(0.05)
    end

    local function collect()
        local now = os.clock()
        if now < nextDig then return end
        nextDig = now + 0.5
        sendCollect()
        -- Rig loading or a failed animation must not interrupt pollen collection.
        if Cfg.flags.autodig then pcall(swing) end
    end
    return collect, release
end
end
