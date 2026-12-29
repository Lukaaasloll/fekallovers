-- Approach the ground projection, brake, then wait for the game's pickup animation.
return function(req)
local Tok,Speed=req("tokens"),req("walkspeed")
local P={}
local function gap(a,b) return math.sqrt((a.X-b.X)^2+(a.Z-b.Z)^2) end
function P.walk(part,ctx)
    local clock=ctx.clock or os.clock
    local _,actor,hum=ctx.char()
    if not actor or not hum or hum.Health<=0 then return "interrupted" end
    local release,holding,nextMove,nearAt=nil,false,0,nil
    local began=clock()
    local result="timeout"
    local ok,err=pcall(function()
        while ctx.active() do
            local _,root,h=ctx.char()
            if root~=actor or h~=hum or hum.Health<=0 then result="interrupted";return end
            if not part.Parent or not Tok.available(part) then result="collected";return end
            local now=clock()
            if now-began>=(ctx.timeout or 3) then return end
            local position=part.Position
            local d=gap(root.Position,position)
            if math.abs(position.Y-root.Position.Y)>10 then result="unreachable";return end
            if d<=12 and not release then release=Speed.limit(hum,16) end
            if d<=1.5 then
                if not holding then hum:Move(Vector3.zero,false);holding=true end
                nearAt=nearAt or now
                if now-nearAt>=.65 then return end -- still visible: no false pickup credit
            else
                holding,nearAt=false,nil
                if now>=nextMove then
                    hum:MoveTo(Vector3.new(position.X,root.Position.Y,position.Z))
                    nextMove=now+.06
                end
            end
            if ctx.dig then pcall(ctx.dig) end
            task.wait(.02)
        end
        result="interrupted"
    end)
    if release then release() end
    local _,root,h=ctx.char()
    if root==actor and h==hum and ctx.active() then hum:Move(Vector3.zero,false) end
    if not ok then error(err,0) end
    return result
end
return P
end
