-- Estimate from observed HP loss only; resets on healing, a new boss or a new maximum HP.
return function()
local Status={}
function Status.new(clock)
    local identity,maximum,samples=nil,nil,{}
    local S={}
    function S.clear() identity,maximum=nil,nil;table.clear(samples) end
    function S.sample(key,hp,maxHp)
        if type(hp)~="number" or hp~=hp or type(maxHp)~="number" or maxHp~=maxHp or maxHp<=0 then
            S.clear();return {hp=nil,maxHp=nil,ratio=nil,eta=nil}
        end
        hp=math.clamp(hp,0,maxHp)
        local now=clock()
        if key~=identity or maximum~=maxHp or (#samples>0 and hp>samples[#samples].hp+.01) then
            table.clear(samples);identity,maximum=key,maxHp
        end
        if #samples==0 or now>samples[#samples].at then samples[#samples+1]={at=now,hp=hp} end
        while #samples>2 and samples[2].at<=now-15 do table.remove(samples,1) end
        local span=now-samples[1].at
        local loss=samples[1].hp-hp
        local rate=span>=3 and loss>0 and loss/span or nil
        return {hp=hp,maxHp=maxHp,ratio=hp/maxHp,damagePerSecond=rate,eta=hp==0 and 0 or rate and hp/rate or nil}
    end
    return S
end
return Status
end
