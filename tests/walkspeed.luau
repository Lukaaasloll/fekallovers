local build=require("../walkspeed")
local flags={speedhack=true,walkspeed=60}
local function humanoid(speed)
    local data={WalkSpeed=speed,Health=100}
    local callbacks={}
    local h=setmetatable({}, {__index=data,__newindex=function(_,k,v)
        local changed=data[k]~=v;data[k]=v
        if changed and k=="WalkSpeed" then for _,cb in pairs(callbacks) do cb() end end
    end})
    data.GetPropertyChangedSignal=function() return {Connect=function(_,cb)
        local key={};callbacks[key]=cb
        return {Disconnect=function() callbacks[key]=nil end}
    end} end
    return h
end
local S=build(function() return {flags=flags} end)
local h=humanoid(30)
S.sync(h);assert(h.WalkSpeed==60)
local release=S.limit(h,16);assert(h.WalkSpeed==16)
S.sync(h);assert(h.WalkSpeed==16,"the periodic enforcer must honor pickup speed")
h.WalkSpeed=38;assert(h.WalkSpeed==16,"a native haste update must still honor pickup speed")
local other=S.limit(h,24);release();assert(h.WalkSpeed==24)
other();assert(h.WalkSpeed==60)
flags.speedhack=false;S.sync(h);assert(h.WalkSpeed==38,"restore the latest native gear / haste speed")
local disabled=S.limit(h,16);assert(h.WalkSpeed==38,"limits do not alter native speed with Speed Hack off")
h.WalkSpeed=26;disabled();assert(h.WalkSpeed==26)
flags.speedhack=true;S.sync(h);local stale=S.limit(h,16)
local replacement=humanoid(32);S.sync(replacement)
assert(h.WalkSpeed==26 and replacement.WalkSpeed==60,"disconnect and restore a replaced character")
stale();assert(replacement.WalkSpeed==60,"an old pickup cannot change a new character")
S.stop();assert(replacement.WalkSpeed==32)
replacement.WalkSpeed=34;assert(replacement.WalkSpeed==34,"unload disconnects enforcement")
print("Walkspeed passed: pickup caps, stacked owners, native buffs, toggle off, respawn and unload")
