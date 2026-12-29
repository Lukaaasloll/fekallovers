-- One speed owner: temporary pickup / fight limits also apply to the speed enforcer.
return function(req)
local flags=req("config").flags
local S={}
local humanoid,connection,natural,writing,applied
local limits={}
local function enabled() return flags.speedhack==true end
local function desired()
    local speed=math.clamp(tonumber(flags.walkspeed) or 16,16,70)
    for lease in pairs(limits) do
        if lease.hum==humanoid then speed=math.min(speed,lease.cap) end
    end
    return speed
end
local function write(speed)
    if not humanoid or humanoid.Health<=0 or humanoid.WalkSpeed==speed then return end
    writing=true;humanoid.WalkSpeed=speed;writing=false
end
function S.sync(h)
    if humanoid~=h then
        S.stop()
        humanoid=h
        if not h then return end
        natural=h.WalkSpeed
        connection=h:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
            if writing then return end
            natural=h.WalkSpeed
            if enabled() then applied=true;write(desired()) end
        end)
    end
    if not humanoid then return end
    if enabled() then applied=true;write(desired())
    elseif applied then applied=false;write(natural or 16) end
end
function S.limit(h,cap)
    S.sync(h)
    local lease={hum=h,cap=cap}
    limits[lease]=true;S.sync(h)
    local released=false
    return function()
        if released then return end
        released=true;limits[lease]=nil
        if humanoid==h then S.sync(h) end
    end
end
function S.stop()
    if connection then connection:Disconnect();connection=nil end
    if applied then write(natural or 16) end
    humanoid,natural,applied=nil,nil,nil
    table.clear(limits)
end
return S
end
