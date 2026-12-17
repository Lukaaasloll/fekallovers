local profile = require("../accountprofile")()
local stats = {Honeycomb={x1={y2={Equips={{T="Cap",IDs={123}}}}}},
    Amulets={Star={Type="Supreme Star Amulet",Mods={
        {Type="PlayerAbility",Params={Ability="Pop Star"},Value=1},
        {Type="PollenBonus",Value=0.1,Params={Color="Blue"}},
    }}},IncomingAmulets={Ant={Type="Ant Amulet"}}}
local hive = {cellInfo=function(x,y)
    if x==1 and y==2 then return {name="Music Bee",level=17,gifted=true} end
end,cell=function()
    return {FindFirstChild=function(_,name)
        if name=="Faceplate" then
            return {FindFirstChildWhichIsA=function()
                return {Texture="rbxassetid://1625855788", Color3={ToHex=function() return "141417" end}}
            end}
        end
    end}
end}
local data = profile(stats,hive)
assert(#data.bees==1 and data.bees[1].gifted and data.bees[1].equip=="Cap")
assert(data.bees[1].face=="1625855788" and data.bees[1].tint=="141417")
assert(#data.amulets==1 and data.amulets[1].mods[1].ability=="Pop Star")
assert(data.amulets[1].mods[2].color=="Blue" and profile({},hive).amulets[1]==nil)
print("Profile passed: hive coordinates, equipment, passive, bonus and incoming offer exclusion")
