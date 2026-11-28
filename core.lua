return function(req)
    local Map, Move, A, S, Cfg = req("map"), req("movement"), req("actions"), req("state"), req("config")
    local Core = { running=false }
    local lastDisp = 0
    local function applyCfg() Move.speed = Cfg.moveSpeed; Move.hoverY = Cfg.hoverY; Move.noclip = Cfg.noclip end

    local function pattern(f, rows)
        local half = f.size*0.5; local pts, dir = {}, 1
        local x0,x1 = f.pos.X-half.X, f.pos.X+half.X
        for i=0,rows do
            local z = f.pos.Z-half.Z + f.size.Z*i/rows
            if dir>0 then pts[#pts+1]=Vector3.new(x0,f.pos.Y,z); pts[#pts+1]=Vector3.new(x1,f.pos.Y,z)
            else pts[#pts+1]=Vector3.new(x1,f.pos.Y,z); pts[#pts+1]=Vector3.new(x0,f.pos.Y,z) end
            dir=-dir
        end
        return pts
    end

    -- token detekce (z reference): tokeny jsou v workspace.Collectibles
    local function isToken(o)
        if not (o and o.Parent) then return false end
        if o.Name ~= "C" then return false end
        if not o:IsA("BasePart") then return false end
        if o.Orientation.Z ~= 0 then return false end
        if not o:FindFirstChild("Sparkles") then return false end
        return true
    end
    -- je bod uvnitř pole (s tolerancí)?
    local function inField(pos, f, pad)
        pad = pad or 6
        local h = f.size*0.5
        return math.abs(pos.X - f.pos.X) <= h.X+pad and math.abs(pos.Z - f.pos.Z) <= h.Z+pad
    end
    -- nejbližší token v poli
    local function nearestToken(f, from)
        local best, bd
        local col = workspace:FindFirstChild("Collectibles")
        if not col then return nil end
        for _, o in ipairs(col:GetChildren()) do
            if isToken(o) and inField(o.Position, f, 10) then
                local d = (o.Position-from).Magnitude
                if not bd or d < bd then bd, best = d, o end
            end
        end
        return best
    end

    local function farmOnce(f)
        -- projdi zigzag pattern; u každého bodu seberu tokeny poblíž + ToolCollect
        for _, p in ipairs(pattern(f, Cfg.rows)) do
            if not Core.running then return end
            Move.tweenTo(p)
            -- seek: pokud je poblíž token, leť rovnou na něj (efektivnější sběr)
            local tk = nearestToken(f, S.position() or p)
            if tk then Move.tweenTo(tk.Position) end
            A.collect()
            if S.bagFull(Cfg.convertAt) then return "full" end
            task.wait(Cfg.loopWait)
        end
    end

    local function convert()
        local pos = S.position(); if not pos then return end
        Move.tweenTo(Map.nearestConverter(pos))   -- "convert honey" = dojeď na Instant Converter
        task.wait(2)
    end

    function Core.run()
        Core.running = true
        applyCfg()
        if Cfg.redeemOnStart then pcall(A.redeemAll) end
        pcall(A.getCollector); pcall(A.getAccessories)
        while Core.running do
            local f = Map.fields[Cfg.field]
            if not f then warn("[macro] pole '"..tostring(Cfg.field).."' neni v map.fields"); task.wait(2)
            else
                local res = farmOnce(f)
                if res == "full" then convert() end
                for _,a in ipairs(Cfg.actives) do pcall(A.useActive, a) end
                if Cfg.useDispensers and os.clock()-lastDisp > Cfg.dispenserEvery then
                    lastDisp = os.clock(); for _,d in ipairs(A.DISPENSERS) do A.useToy(d); task.wait(0.3) end
                end
            end
            task.wait(0.1)
        end
    end
    function Core.start() if not Core.running then task.spawn(Core.run) end end
    function Core.stop() Core.running = false end
    -- L1 test: tween přes 3 pole, ať ověříš pohyb
    function Core.testMove()
        applyCfg()
        for _, name in ipairs({"Sunflower Field","Blue Flower Field","Pine Tree Forest"}) do
            local f = Map.fields[name]; if f then warn("[test] -> "..name); Move.tweenTo(f.pos); task.wait(1) end
        end
        warn("[test] hotovo")
    end
    return Core
end
