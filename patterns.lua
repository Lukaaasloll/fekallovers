-- patterns.lua — Natro-style farm patterns, ported to internal waypoints (MoveTo).
-- Faithful transcription of Natro's pattern key-sequences. Walk(n) = n*4 studs.
return function(req)
local V = Vector3.new
local STUD = 4
local SIZE = { XS = 0.25, S = 0.5, M = 1, L = 1.5, XL = 2 }
local DIR = { TCFB = { 0, 1 }, AFCFB = { 0, -1 }, TCLR = { 1, 0 }, AFCLR = { -1, 0 }, Fwd = { 0, 1 } }

-- key-state walker: tracks which direction keys are "down"; walk(n) moves cursor by the
-- normalized sum of down-keys * n*STUD, recording a waypoint. iLR/iFB flip axes (invert).
local function newWalker(iLR, iFB)
    local down, cx, cz, pts = {}, 0, 0, {}
    local lrs = iLR and -1 or 1
    local fbs = iFB and -1 or 1
    local W = {}
    function W.d(k) down[k] = true end
    function W.u(k) down[k] = nil end
    function W.w(n)
        local dx, dz = 0, 0
        for k in pairs(down) do local d = DIR[k]; if d then dx = dx + d[1]; dz = dz + d[2] end end
        local mag = math.sqrt(dx * dx + dz * dz)
        if mag > 0 then
            local len = n * STUD
            cx = cx + (dx / mag) * len * lrs
            cz = cz + (dz / mag) * len * fbs
            pts[#pts + 1] = V(cx, 0, cz)
        end
    end
    W.pts = pts
    return W
end

local P = {}

P.Stationary = function() return { V(0, 0, 0) } end

P.Lines = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    for _ = 1, reps do
        w.d("TCFB"); w.w(11 * s); w.u("TCFB"); w.d("TCLR"); w.w(1); w.u("TCLR")
        w.d("AFCFB"); w.w(11 * s); w.u("AFCFB"); w.d("TCLR"); w.w(1); w.u("TCLR")
    end
    for _ = 1, reps do
        w.d("TCFB"); w.w(11 * s); w.u("TCFB"); w.d("AFCLR"); w.w(1); w.u("AFCLR")
        w.d("AFCFB"); w.w(11 * s); w.u("AFCFB"); w.d("AFCLR"); w.w(1); w.u("AFCLR")
    end
    return w.pts
end

P.Snake = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    for _ = 1, reps do
        w.d("TCLR"); w.w(11 * s); w.u("TCLR"); w.d("TCFB"); w.w(1); w.u("TCFB")
        w.d("AFCLR"); w.w(11 * s); w.u("AFCLR"); w.d("TCFB"); w.w(1); w.u("TCFB")
    end
    for _ = 1, reps do
        w.d("TCLR"); w.w(11 * s); w.u("TCLR"); w.d("AFCFB"); w.w(1); w.u("AFCFB")
        w.d("AFCLR"); w.w(11 * s); w.u("AFCLR"); w.d("AFCFB"); w.w(1); w.u("AFCFB")
    end
    return w.pts
end

P.Squares = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    for i = 1, reps do
        local n = 5 * s + i
        w.d("TCFB"); w.w(n); w.u("TCFB"); w.d("TCLR"); w.w(n); w.u("TCLR")
        w.d("AFCFB"); w.w(n); w.u("AFCFB"); w.d("AFCLR"); w.w(n); w.u("AFCLR")
    end
    return w.pts
end

local function diag(s2) return math.sqrt(2 * s2 * s2) end -- Walk for a diagonal of s2 per axis

P.XSnake = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    for _ = 1, reps do
        w.d("TCLR"); w.w(4 * s); w.u("TCLR"); w.d("TCFB"); w.w(2 * s); w.u("TCFB")
        w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("TCFB"); w.w(2 * s); w.u("TCFB")
        w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("AFCLR"); w.d("AFCFB"); w.w(diag(8 * s)); w.u("AFCLR"); w.u("AFCFB")
        w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("TCFB"); w.w(2 * s); w.u("TCFB")
        w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("TCFB"); w.w(6.7 * s); w.u("TCFB")
        w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("AFCFB"); w.w(2 * s); w.u("AFCFB")
        w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("AFCFB"); w.w(2 * s); w.u("AFCFB")
        w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("AFCFB"); w.w(2 * s); w.u("AFCFB")
        w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("AFCFB"); w.w(3 * s); w.u("AFCFB")
        w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("TCFB"); w.d("AFCLR"); w.w(diag(4 * s)); w.u("TCFB"); w.u("AFCLR")
    end
    return w.pts
end

P.CornerXSnake = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    w.d("TCLR"); w.w(4 * s); w.u("TCLR"); w.d("TCFB"); w.w(2 * s); w.u("TCFB")
    w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("TCFB"); w.w(2 * s); w.u("TCFB")
    w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("AFCLR"); w.d("AFCFB"); w.w(diag(8 * s)); w.u("AFCLR"); w.u("AFCFB")
    w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("TCFB"); w.w(2 * s); w.u("TCFB")
    w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("TCFB"); w.w(6.7 * s + 10); w.u("TCFB")
    w.d("AFCLR"); w.w(6 + reps); w.d("TCFB"); w.w(3); w.u("AFCLR"); w.u("TCFB")
    w.d("TCLR"); w.w(2 + reps); w.u("TCLR"); w.d("AFCFB"); w.w(5); w.u("AFCFB")
    w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("AFCFB"); w.w(2 * s); w.u("AFCFB")
    w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("AFCFB"); w.w(2 * s); w.u("AFCFB")
    w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("AFCFB"); w.w(2 * s); w.u("AFCFB")
    w.d("AFCLR"); w.w(8 * s); w.u("AFCLR"); w.d("AFCFB"); w.w(3 * s); w.u("AFCFB")
    w.d("TCLR"); w.w(8 * s); w.u("TCLR"); w.d("TCFB"); w.d("AFCLR"); w.w(diag(4 * s)); w.u("TCFB"); w.u("AFCLR")
    return w.pts
end

P.e_lol = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    local sp = 274 * 9 / 2000            -- spacing (Walk units)
    local long = 1094 * 9 / 2000         -- long leg per size (facingcorner = 0)
    w.d("TCLR"); w.w(sp * (reps * 2 + 1)); w.u("TCLR"); w.d("AFCFB"); w.w(5 * s); w.u("AFCFB")
    for _ = 1, reps do
        w.d("AFCLR"); w.w(sp); w.u("AFCLR"); w.d("TCFB"); w.w(5 * s); w.u("TCFB")
        w.d("AFCLR"); w.w(sp); w.u("AFCLR"); w.d("AFCFB"); w.w(long * s); w.u("AFCFB")
    end
    w.d("TCLR"); w.w(sp * (reps * 2 + 0.5)); w.u("TCLR"); w.d("TCFB"); w.w(5 * s); w.u("TCFB")
    for _ = 1, reps do
        w.d("AFCLR"); w.w(sp); w.u("AFCLR"); w.d("AFCFB"); w.w(long * s); w.u("AFCFB")
        w.d("AFCLR"); w.w(sp * 1.5); w.u("AFCLR"); w.d("TCFB"); w.w(5 * s); w.u("TCFB")
    end
    return w.pts
end

P.Fork = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    local gap = 0.75
    local d2 = gap * math.sqrt(2)
    local len = (40 - gap * 16 - d2 * 4) / 6
    w.d("TCLR"); w.d("AFCFB"); w.w(d2 * 2); w.u("AFCFB")
    w.w(((reps - 1) * 4 + 2) * gap)   -- TCLR still down
    w.d("TCFB"); w.w(d2 * 2); w.u("TCLR")  -- TCLR+TCFB diagonal, then release TCLR (TCFB stays)
    for _ = 1, reps do
        w.w(len * s)                   -- TCFB down
        w.u("TCFB"); w.d("AFCLR"); w.w(gap * 2); w.u("AFCLR")
        w.d("AFCFB"); w.w(len * s); w.u("AFCFB"); w.d("AFCLR"); w.w(gap * 2); w.u("AFCLR"); w.d("TCFB")
    end
    w.w(len * s); w.u("TCFB"); w.d("AFCLR"); w.w(gap * 2); w.u("AFCLR")
    w.d("AFCFB"); w.w(len * s); w.u("AFCFB")
    return w.pts
end

P.SuperCat = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    for _ = 1, reps do
        w.d("TCLR"); w.w(1.25 * s); w.u("TCLR"); w.d("TCFB"); w.w(7 * s); w.u("TCFB")
        w.d("TCLR"); w.w(1.25 * s); w.u("TCLR"); w.d("AFCFB"); w.w(6.66 * s); w.u("AFCFB")
        w.d("TCLR"); w.w(1.25 * s); w.u("TCLR"); w.d("TCFB"); w.w(7 * s); w.u("TCFB")
        w.d("TCLR"); w.w(2 * s); w.u("TCLR"); w.d("AFCFB"); w.w(6.5 * s); w.u("AFCFB")
    end
    for _ = 1, reps do
        w.d("AFCLR"); w.w(1.25 * s); w.u("AFCLR"); w.d("TCFB"); w.w(7 * s); w.u("TCFB")
        w.d("AFCLR"); w.w(1 * s); w.u("AFCLR"); w.d("AFCFB"); w.w(6.66 * s); w.u("AFCFB")
        w.d("AFCLR"); w.w(1.25 * s); w.u("AFCLR"); w.d("TCFB"); w.w(7 * s); w.u("TCFB")
        w.d("AFCLR"); w.w(1.25 * s); w.u("AFCLR"); w.d("AFCFB"); w.w(6.5 * s); w.u("AFCFB")
    end
    return w.pts
end

P.Diamond = function(reps, s, iLR, iFB)
    local w = newWalker(iLR, iFB)
    for _ = 1, reps do
        w.d("TCFB"); w.d("TCLR"); w.w(diag(6 * s)); w.u("TCFB"); w.u("TCLR")
        w.d("AFCFB"); w.d("TCLR"); w.w(diag(6 * s)); w.u("AFCFB"); w.u("TCLR")
        w.d("AFCFB"); w.d("AFCLR"); w.w(diag(6 * s)); w.u("AFCFB"); w.u("AFCLR")
        w.d("TCFB"); w.d("AFCLR"); w.w(diag(6 * s)); w.u("TCFB"); w.u("AFCLR")
    end
    return w.pts
end

-- build world-local offsets for a pattern config
function P.build(cfg)
    local fn = P[cfg.pattern] or P.Snake
    local s = SIZE[cfg.size] or 1
    return fn(cfg.reps or 3, s, cfg.iLR, cfg.iFB)
end

-- sprinkler offset (field-local) from SprinklerLoc + SprinklerDist (tiles -> studs)
local LOC = {
    ["Center"] = { 0, 0 }, ["Left"] = { -1, 0 }, ["Right"] = { 1, 0 }, ["Upper"] = { 0, 1 }, ["Lower"] = { 0, -1 },
    ["Upper Left"] = { -1, 1 }, ["Upper Right"] = { 1, 1 }, ["Lower Left"] = { -1, -1 }, ["Lower Right"] = { 1, -1 },
}
function P.sprinklerOffset(cfg)
    local l = LOC[cfg.sprLoc or "Center"] or { 0, 0 }
    local d = (cfg.sprDist or 0) * STUD
    return V(l[1] * d, 0, l[2] * d)
end

-- per-field presets (from your Natro configs), keyed by our map field names
P.presets = {
    ["Sunflower Field"]   = { pattern="Squares",      size="M",  reps=4, iLR=true,  sprLoc="Left",        sprDist=8 },
    ["Clover Field"]      = { pattern="Lines",        size="S",  reps=5, iLR=false, sprLoc="Upper Left",  sprDist=10 },
    ["Dandelion Field"]   = { pattern="XSnake",       size="M",  reps=6, iLR=true,  sprLoc="Center",      sprDist=10 },
    ["Mushroom Field"]    = { pattern="CornerXSnake", size="M",  reps=3, iLR=true,  sprLoc="Upper",       sprDist=6 },
    ["Blue Flower Field"] = { pattern="e_lol",        size="S",  reps=3, iLR=false, sprLoc="Right",       sprDist=3 },
    ["Spider Field"]      = { pattern="CornerXSnake", size="M",  reps=4, iLR=true,  sprLoc="Lower",       sprDist=4 },
    ["Bamboo Field"]      = { pattern="Squares",      size="M",  reps=3, iLR=true,  sprLoc="Center",      sprDist=4 },
    ["Strawberry Field"]  = { pattern="CornerXSnake", size="M",  reps=3, iLR=true,  sprLoc="Upper Right", sprDist=4 },
    ["Pineapple Patch"]   = { pattern="XSnake",       size="M",  reps=1, iLR=true,  sprLoc="Center",      sprDist=8 },
    ["Stump Field"]       = { pattern="Squares",      size="XS", reps=3, iLR=false, sprLoc="Center",      sprDist=1 },
    ["Cactus Field"]      = { pattern="Fork",         size="S",  reps=2, iLR=false, sprLoc="Right",       sprDist=2 },
    ["Pumpkin Patch"]     = { pattern="CornerXSnake", size="M",  reps=5, iLR=true,  sprLoc="Upper Left",  sprDist=8 },
    ["Pine Tree Forest"]  = { pattern="Lines",        size="M",  reps=6, iLR=false, sprLoc="Upper",       sprDist=6 },
    ["Rose Field"]        = { pattern="CornerXSnake", size="M",  reps=1, iLR=true,  sprLoc="Center",      sprDist=10 },
    ["Mountain Top Field"]= { pattern="Squares",      size="S",  reps=6, iLR=false, sprLoc="Lower Left",  sprDist=5 },
    ["Coconut Field"]     = { pattern="Lines",        size="M",  reps=3, iLR=true,  sprLoc="Right",       sprDist=6 },
    ["Pepper Patch"]      = { pattern="SuperCat",     size="S",  reps=4, iLR=false, sprLoc="Center",      sprDist=7 },
}

return P
end
