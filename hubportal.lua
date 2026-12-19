-- Both TradeHubPortalPart triggers at the campsite share this orientation.
-- Work in portal coordinates, with clearance for the character and stopping.
return function()
local P = {}
local c,s = 0.8011285,0.5984923
local function coords(p)
    local x,z = p.X-216.2,p.Z-513.5
    return c*x+s*z,c*z-s*x
end
local function point(u,v,y)
    return Vector3.new(216.2+c*u-s*v,y,513.5+s*u+c*v)
end
function P.inside(p)
    local u,v=coords(p)
    return math.abs(u)<=12 and math.abs(v)<=24 and p.Y>=29 and p.Y<=80
end
-- Clip the entire segment, including short corner crossings between frames.
function P.crosses(a,b)
    if math.min(a.Z,b.Z)>550 or math.max(a.Z,b.Z)<477 then return false end
    local u,v=coords(a)
    local x,z=coords(b)
    local first,last=0,1
    local function clip(p,q,lo,hi)
        local d=q-p
        if math.abs(d)<1e-6 then return p>=lo and p<=hi end
        local t,w=(lo-p)/d,(hi-p)/d
        first,last=math.max(first,math.min(t,w)),math.min(last,math.max(t,w))
        return first<=last
    end
    return clip(u,x,-12,12) and clip(v,z,-24,24) and clip(a.Y,b.Y,29,80)
end
function P.route(a,b,walk)
    if P.inside(b) then return nil end
    if not P.crosses(a,b) then return {b} end
    if P.inside(a) then
        -- Exit the buffer on our own side, never across the portal plane.
        local u,v=coords(a)
        local exit
        if 24-math.abs(v)<12-math.abs(u) then
            exit=point(u,math.sign(v)*31,a.Y)
        else
            exit=point(u>=0 and 19 or -19,v,a.Y)
        end
        local path=P.route(exit,b,walk)
        if path then table.insert(path,1,exit) end
        return path
    end
    local corners={}
    for _,u in ipairs({-19,19}) do
        for _,v in ipairs({-31,31}) do
            table.insert(corners,point(u,v,54))
        end
    end
    if not walk then
        for _,y in ipairs({22,87}) do
            for i=1,4 do
                local p=corners[i]
                table.insert(corners,Vector3.new(p.X,y,p.Z))
            end
        end
        for _,p in ipairs({a,b}) do table.insert(corners,Vector3.new(p.X,87,p.Z)) end
    end
    local best,cost=nil,math.huge
    for _,p in ipairs(corners) do
        if not P.crosses(a,p) then
            for _,q in ipairs(corners) do
                local d=(a-p).Magnitude+(p-q).Magnitude+(q-b).Magnitude
                if d<cost and not P.crosses(p,q) and not P.crosses(q,b) then
                    cost,best=d,p==q and {p,b} or {p,q,b}
                end
            end
        end
    end
    return best
end
return P
end
