-- Stub out the game so testing the code list never consumes a reward.
local build = require("../actions")
local sent, waits = {}, 0
local remote = {
    IsA = function() return false end,
    FireServer = function(_, code)
        assert(type(code)=="string" and code~="" and not sent[code:lower()])
        sent[code:lower()]=true
    end,
}
local events = {FindFirstChild=function(_,name) assert(name=="PromoCodeEvent"); return remote end}
setfenv(build,setmetatable({
    game={GetService=function() return {WaitForChild=function() return events end} end},
    task={wait=function(dt) assert(dt>=0.4); waits+=1 end},
},{__index=getfenv()}))
local A=build(function() return function() end end)
assert(next(sent)==nil)
A.redeemAll()
assert(sent.fourtunate and sent.clubbean and sent["15mmembers"] and waits==#A.PROMO)
assert(not sent.threebeevee and not sent.gumdropsforscience)
sent,waits={},0
A.redeemAll(true)
assert(sent.fourtunate and sent.threebeevee and sent.gumdropsforscience)
assert(waits==#A.PROMO+#A.PROMO_EXTRA)
print("Promo codes passed: unique requests, manual extras, pacing and no redemption on load")
