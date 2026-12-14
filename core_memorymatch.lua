-- core_memorymatch.lua — Memory Match: walk onto the pad, start it, solve the board
-- (split out of core.lua; shares the core's state and helpers through ctx, see the end of core.lua)
return function(req) return function(ctx)
local Hive, Core, Move, loop, SID, Cfg, Combat, S = ctx.Hive, ctx.Core, ctx.Move, ctx.loop, ctx.SID, ctx.Cfg, ctx.Combat, ctx.S

-- Memory Match: auto-solve the open board (GUI solver, read-all + flip-and-remember)
local Mem = req("memory")
-- Auto start like a player: fly onto the toy's platform (the game shows the "Spend X Honey to
-- Play" prompt only to someone standing there), start it, wait for the board, solve it.
-- Started from far away the game takes the honey but never opens the board, so: on the pad only.
local MM_ORDER = { "Memory Match", "Mega Memory Match", "Night Memory Match", "Extreme Memory Match" }
local MM_CD = { ["Memory Match"] = 7200, ["Mega Memory Match"] = 14400, ["Night Memory Match"] = 28800, ["Extreme Memory Match"] = 28800 }
local mmTried, mmWait, mmFails = {}, {}, {}
local function mmReady(name)
    local st = Hive.stats(30)
    local last = st and st.ToyTimes and tonumber(st.ToyTimes[name])
    if os.time() - (mmTried[name] or 0) < (mmWait[name] or 600) then return false end   -- 10 min between attempts
    return not last or os.time() - last >= (MM_CD[name] or 7200) + 30
end
local function boardOpen() return Mem.isOpen() end  -- visible incl. all parents
local function playMemoryMatch(name)
    local toys = workspace:FindFirstChild("Toys")
    local toy = toys and toys:FindFirstChild(name)
    local pad = toy and (toy:FindFirstChild("Platform") or toy:FindFirstChildWhichIsA("BasePart", true))
    if not pad then return end
    mmTried[name], mmWait[name] = os.time(), 600
    local shown = false
    local dbg = Mem.dbg or function() end
    local function lastPlayed()
        local st = Hive.stats(0)
        return st and st.ToyTimes and tonumber(st.ToyTimes[name])
    end
    local before = lastPlayed()
    dbg("start " .. name)
    pcall(function()
        -- always fly to the pad: with Movement Method "Walk" it glided off the Night pad, died on the way
        -- and then walked into the tunnel behind the Ticket shop looking for a way up to the Extreme pad (14.12.)
        local go = Move.fly or Move.tweenTo
        go(pad.Position + Vector3.new(0, 3, 0)); task.wait(1.2)  -- stand on the pad
        -- press E like a player (the "Spend X Honey to Play ..." prompt): the game's client opens
        -- the board itself; firing ToyEvent directly only charges honey (verified)
        local sg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
        local btn = sg and sg:FindFirstChild("ActivateButton")
        local tw = os.clock()
        while btn and not btn.Visible and os.clock() - tw < 3 do task.wait(0.2) end
        dbg(("on pad, prompt %s"):format(btn and btn.Visible and "visible" or "not shown"))
        shown = btn and btn.Visible or false
        if btn and btn.Visible then
            local vim = game:GetService("VirtualInputManager")
            pcall(function() vim:SendKeyEvent(true, Enum.KeyCode.E, false, game) end)
            task.wait(0.1)
            pcall(function() vim:SendKeyEvent(false, Enum.KeyCode.E, false, game) end)
        end
        local t0 = os.clock()
        while os.clock() - t0 < 8 and not boardOpen() do task.wait(0.25) end
        if not boardOpen() then
            task.wait(1.5)
            local now = lastPlayed()
            -- not charged after the prompt showed: a hiccup, try again in 2 min; no prompt at all (not on the pad,
            -- not enough honey, ...) or again and again: wait longer each time (10, 20, 30 min)
            mmFails[name] = (mmFails[name] or 0) + 1
            mmWait[name] = (now == before and shown and mmFails[name] == 1) and 120 or 600 * math.min(mmFails[name], 3)
            dbg(("board did not open (%s), next try in %d min"):format(now ~= before and "honey taken" or "not charged", math.floor(mmWait[name] / 60)))
        else
            mmFails[name] = 0
        end
        if boardOpen() then
            Core.mmPlayed = (Core.mmPlayed or 0) + 1
            -- our menu must not cover the board (the solver clicks the tiles with the mouse)
            local hidden = {}
            for _, root in ipairs({ gethui and gethui() or game:GetService("CoreGui"), game:GetService("Players").LocalPlayer.PlayerGui }) do
                for _, g in ipairs(root:GetChildren()) do
                    if (g.Name == "Pollenix" or g.Name == "KittySense") and g:IsA("ScreenGui") and g.Enabled then g.Enabled = false; hidden[#hidden + 1] = g end
                end
            end
            local t1 = os.clock()
            while boardOpen() and os.clock() - t1 < 240 do pcall(Mem.solve); task.wait(1) end
            for _, g in ipairs(hidden) do g.Enabled = true end
            dbg(("%s finished in %d s"):format(name, math.floor(os.clock() - t1)))
        end
    end)
end
loop(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.memorymatch then
            if boardOpen() then
                pcall(Mem.solve)
            elseif not Core.roboRound and not Combat.busy and not Core.converting and S.alive() then
                -- every ready one in a row (like Macroware), then back to the farm - not field / toy / field / toy
                local want = Cfg.flags.mmType or "Memory Match"
                for _, name in ipairs(MM_ORDER) do
                    if (want == "All" or want == name) and mmReady(name) and S.alive() then
                        Core.paused, Core.pauseWhat = true, "Playing " .. name
                        Core.questStatus = "Memory Match: " .. name
                        playMemoryMatch(name)
                    end
                end
                Core.paused = false
            end
        end
        task.wait(5)
    end
end)

end end
