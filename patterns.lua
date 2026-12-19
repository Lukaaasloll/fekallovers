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

-- camera-relative walker for patterns written with raw w/a/s/d + CameraRot (e.g. Pineshift Redux):
-- keys move relative to where the camera looks; each CameraRot step turns the camera 45 degrees
-- (Natro sends RotLeft/RotRight = one 45-degree turn per press), so every step is rotated by the
-- current camera angle before it's added. Walk(n) = n tiles = n*4 studs, two keys = a diagonal.
local KEY = { w = { 0, 1 }, s = { 0, -1 }, a = { -1, 0 }, d = { 1, 0 } }
local function camWalker(scale, iLR, iFB)
    local ang, cx, cz, pts = 0, 0, 0, {}
    local lrs, fbs = iLR and -1 or 1, iFB and -1 or 1
    local W = {}
    function W.rot(dir, n) ang = ang + (dir == "Left" and 1 or -1) * 45 * (n or 1) end
    function W.move(k1, dis, k2)
        local dx, dz = KEY[k1][1], KEY[k1][2]
        if k2 then dx, dz = dx + KEY[k2][1], dz + KEY[k2][2] end
        local mag = math.sqrt(dx * dx + dz * dz)
        if mag == 0 then return end
        dx, dz = dx / mag, dz / mag
        local r = math.rad(ang)                       -- camera turned left = counter-clockwise
        local wx = dx * math.cos(r) - dz * math.sin(r)
        local wz = dx * math.sin(r) + dz * math.cos(r)
        local len = dis * STUD * scale
        cx, cz = cx + wx * len * lrs, cz + wz * len * fbs
        pts[#pts + 1] = V(cx, 0, cz)
    end
    W.pts = pts
    return W
end

-- Pineshift Redux (Pine Tree Forest pattern by Kuruni / SP), transcribed move for move
P["Pineshift Redux"] = function(reps, s, iLR, iFB)
    local w = camWalker(s, iLR, iFB)
    local m, rot = w.move, w.rot
    for _ = 1, reps do
        m("d", 7, "s"); m("a", 1.75, "s"); m("w", 7, "a"); m("a", 1.75, "s")
        m("s", 8, "d"); m("w", 1); m("a", 1.75, "s"); m("w", 6, "a"); m("a", 1.75, "s")
        rot("Left", 1)
        m("s", 6); m("d", 1.75); m("w", 6); m("d", 1.75); m("s", 6); m("d", 1.75); m("w", 6); m("d", 2)
        rot("Left", 1)
        m("a", 7, "s"); m("a", 1.75, "w"); m("w", 6, "d"); m("a", 1.75, "w")
        m("a", 7, "s"); m("a", 1.75, "w"); m("w", 6, "d"); m("a", 2, "w")
        rot("Right", 1); rot("Right", 1)
        m("s", 7, "d"); m("w", 1.75, "d"); m("a", 6, "w"); m("w", 1.75, "d")
        m("s", 7, "d"); m("w", 1.75, "d"); m("a", 6, "w"); m("w", 2, "d")
        rot("Left", 1)
        m("s", 6); m("a", 1.75); m("w", 6); m("a", 1.75); m("s", 6); m("a", 1.75); m("w", 6); m("a", 2)
        rot("Left", 1)
        m("a", 7, "s"); m("s", 1.75, "d"); m("w", 6, "d"); m("s", 1.75, "d")
        m("a", 7, "s"); m("s", 1.75, "d"); m("w", 6, "d"); m("s", 2, "d")
        rot("Right", 1); rot("Right", 1)
    end
    return w.pts
end

-- Kettle, based on Dully176's public Pine Tree route, version 0.1.0.
-- https://www.answeroverflow.com/m/1417695908929339544
-- Four orthogonal sweeps followed by four diagonal sweeps. Absolute waypoints
-- close each circuit without the timed macro's extra wall and corner drift.
P.Kettle = function(reps, scale, iLR, iFB)
    local walker = camWalker(scale, iLR, iFB)
    local function move(direction, distance)
        walker.move(direction:sub(1,1), distance, #direction==2 and direction:sub(2) or nil)
    end
    local length = 6.25
    local function sweep(axis, cross, returning, wallAt)
        move(axis, returning and length or length/2)
        if wallAt == 1 then move(axis, 1.5); move(axis, -1.5) end
        move(cross, length/4)
        move(axis, -length)
        move(cross, length/4)
        if wallAt == 2 then move(cross, 1.5); move(cross, -1.5) end
        move(axis, returning and length/2 or length)
    end
    walker.rot("Right", 4)
    for _ = 1, reps*2 do
        sweep("a","w",false)
        sweep("s","d",true,1)
        sweep("s","d",false,2)
        sweep("a","w",true)
        sweep("aw","wd",false)
        sweep("as","sd",true)
        sweep("as","sd",false)
        sweep("aw","wd",true)
    end
    return walker.pts
end

-- build world-local offsets for a pattern config
function P.build(cfg)
    local fn = P[cfg.pattern] or P.Snake
    local s = SIZE[cfg.size] or 1
    local pts = fn(cfg.reps or 3, s, cfg.iLR, cfg.iFB)
    if cfg.rotate then
        for i,p in ipairs(pts) do pts[i] = V(-p.Z, 0, p.X) end
    end
    return pts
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

-- Keep the original Natro settings for manual overrides and sprinkler placement.
local manual = {
    ["Sunflower Field"]   = { size="M",  reps=4, iLR=true,  sprLoc="Left",        sprDist=8 },
    ["Clover Field"]      = { size="S",  reps=5, iLR=false, sprLoc="Upper Left",  sprDist=10 },
    ["Dandelion Field"]   = { size="M",  reps=6, iLR=true,  sprLoc="Center",      sprDist=10 },
    ["Mushroom Field"]    = { size="M",  reps=3, iLR=true,  sprLoc="Upper",       sprDist=6 },
    ["Blue Flower Field"] = { size="S",  reps=3, iLR=false, sprLoc="Right",       sprDist=3 },
    ["Spider Field"]      = { size="M",  reps=4, iLR=true,  sprLoc="Lower",       sprDist=4 },
    ["Bamboo Field"]      = { size="M",  reps=3, iLR=true,  sprLoc="Center",      sprDist=4 },
    ["Strawberry Field"]  = { size="M",  reps=3, iLR=true,  sprLoc="Upper Right", sprDist=4 },
    ["Pineapple Patch"]   = { size="M",  reps=1, iLR=true,  sprLoc="Center",      sprDist=8 },
    ["Stump Field"]       = { size="XS", reps=3, iLR=false, sprLoc="Center",      sprDist=1 },
    ["Cactus Field"]      = { size="S",  reps=2, iLR=false, sprLoc="Right",       sprDist=2 },
    ["Pumpkin Patch"]     = { size="M",  reps=5, iLR=true,  sprLoc="Upper Left",  sprDist=8 },
    ["Pine Tree Forest"]  = { size="M", reps=1, iLR=false, sprLoc="Upper",     sprDist=6 },
    ["Rose Field"]        = { size="M",  reps=1, iLR=true,  sprLoc="Center",      sprDist=10 },
    ["Mountain Top Field"]= { size="S",  reps=6, iLR=false, sprLoc="Lower Left",  sprDist=5 },
    ["Coconut Field"]     = { size="M",  reps=3, iLR=true,  sprLoc="Right",       sprDist=6 },
    ["Pepper Patch"]      = { size="S",  reps=4, iLR=false, sprLoc="Center",      sprDist=7 },
}

-- Active sweeps ranked offline by flower and token coverage (tests/patterncoverage.luau).
-- Pine uses the dedicated Kettle circuit with its own start and wall returns.
P.presets = {
    ["Sunflower Field"]   = { pattern="Fork",    size="M", reps=4, rotate=true },
    ["Clover Field"]      = { pattern="Squares", size="M", reps=4 },
    ["Dandelion Field"]   = { pattern="Fork",    size="M", reps=4 },
    ["Mushroom Field"]    = { pattern="Fork",    size="L", reps=3 },
    ["Blue Flower Field"] = { pattern="Fork",    size="S", reps=5 },
    ["Spider Field"]      = { pattern="Squares", size="M", reps=4, rotate=true },
    ["Bamboo Field"]      = { pattern="Fork",    size="M", reps=5 },
    ["Strawberry Field"]  = { pattern="XSnake",  size="M", reps=1 },
    ["Pineapple Patch"]   = { pattern="Fork",    size="L", reps=3 },
    ["Stump Field"]       = { pattern="Squares", size="M", reps=4 },
    ["Cactus Field"]      = { pattern="Fork",    size="M", reps=4 },
    ["Pumpkin Patch"]     = { pattern="Fork",    size="M", reps=4 },
    ["Pine Tree Forest"]  = { pattern="Kettle",  size="M", reps=1, sprLoc="Upper Left", sprDist=7 },
    ["Rose Field"]        = { pattern="Fork",    size="M", reps=3 },
    ["Mountain Top Field"]= { pattern="XSnake",  size="M", reps=1 },
    ["Coconut Field"]     = { pattern="Fork",    size="L", reps=3 },
    ["Pepper Patch"]      = { pattern="Fork",    size="M", reps=3, rotate=true },
}
for field,cfg in pairs(P.presets) do
    if cfg.pattern ~= "Kettle" then
        local base = manual[field]
        cfg.sprLoc, cfg.sprDist = base.sprLoc, base.sprDist
        cfg.iLR, cfg.centered = base.iLR, true
    end
end

local names = {"Lines","Snake","Squares","XSnake","CornerXSnake","e_lol","Fork","SuperCat","Diamond","Pineshift Redux","Kettle","Stationary"}
function P.label(field, pattern)
    local best = P.presets[field]
    return best and best.pattern == pattern and (pattern.." (Best)") or pattern
end

function P.choices(field)
    local best = P.presets[field]
    local items = {"Auto"}
    if best then table.insert(items, P.label(field, best.pattern)) end
    for _,name in ipairs(names) do
        if not best or name ~= best.pattern then table.insert(items, name) end
    end
    return items
end

-- Only the menu carries the suffix. Pinning the suggestion also applies its size.
function P.selection(field, label, size)
    local name = label:gsub(" %(Best%)$", "")
    local best = P.presets[field]
    if best and label == P.label(field, best.pattern) then size = best.size end
    return name, size
end

function P.forField(name, pattern, size)
    local best = P.presets[name]
    if best and pattern == best.pattern then
        if not size or size == best.size then return best end
        local cfg = table.clone(best)
        cfg.size = size
        return cfg
    end
    if pattern and pattern ~= "Auto" and pattern ~= "Kettle" then
        local base = manual[name]
        return {
            pattern = pattern,
            size = size or (base and base.size) or "M",
            reps = (pattern == "Pineshift Redux") and 1 or (base and base.reps) or 4,
            iLR = base and base.iLR, iFB = base and base.iFB,
            sprLoc = (base and base.sprLoc) or "Center",
            sprDist = (base and base.sprDist) or 0,
        }
    end
    return best or { pattern = "Snake", size = "M", reps = 4, sprLoc = "Center", sprDist = 0 }
end

return P
end
