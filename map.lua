return function(req)
    local V = Vector3.new
    local Map = {}
    Map.fields = {
        ["Sunflower Field"]   = {pos=V(-209,1.5,176.6),  size=V(80.7,1,131.5),  color="white"},
        ["Dandelion Field"]   = {pos=V(-30.7,1.5,220.6), size=V(143.7,1,72.5),  color="white"},
        ["Mushroom Field"]    = {pos=V(-89.7,2,111.7),   size=V(128.5,2,91.5),  color="red"},
        ["Blue Flower Field"] = {pos=V(146.9,2.1,99.3),  size=V(171.6,2,67.7),  color="blue"},
        ["Clover Field"]      = {pos=V(157.5,31.6,196.4),size=V(106.5,2,118.8), color="white"},
        ["Spider Field"]      = {pos=V(-43.5,18.1,-13.6),size=V(112.3,2,106),   color="white"},
        ["Bamboo Field"]      = {pos=V(133,18.2,-25.6),  size=V(156.5,2,74.8),  color="blue"},
        ["Strawberry Field"]  = {pos=V(-178.2,18.1,-9.9),size=V(89.6,2,106.3),  color="red"},
        ["Pineapple Patch"]   = {pos=V(256.5,66.1,-207.5),size=V(130.7,2,91.1), color="red"},
        ["Stump Field"]       = {pos=V(424.5,94.4,-174.8),size=V(110.5,3,113.3),color="white"},
        ["Cactus Field"]      = {pos=V(-188.5,65.5,-101.6),size=V(135,1,68.8),  color="red"},
        ["Pumpkin Patch"]     = {pos=V(-188.5,65.5,-183.8),size=V(135,1,68.8),  color="red"},
        ["Pine Tree Forest"]  = {pos=V(-328.7,65.5,-187.3),size=V(90.6,1,121.5),color="blue"},
        ["Rose Field"]        = {pos=V(-327.5,17.6,129.5),size=V(123.1,1,82.9), color="white"},
        ["Mountain Top Field"]= {pos=V(77.7,173.5,-165.4),size=V(97.7,1,110.8), color="blue"},
        ["Coconut Field"]     = {pos=V(-254.5,69,469.5), size=V(120.3,1,84.3),  color="blue"},
        ["Pepper Patch"]      = {pos=V(-488.8,120.7,535.7),size=V(82.4,1,110.5),color="red"},
        ["Ant Field"]         = {pos=V(95.9,29.8,594.6), size=V(120.3,1,44.3),  color="white"},
    }
    Map.converters = { V(-144,7.5,198.2), V(281.8,72.7,-56.8), V(144.5,185.3,-227) }
    Map.mobs = {
        ["Spider Cave"]=V(-52.5,27,-52.7), ["MushroomBush"]=V(-103.4,9.3,73.5),
        ["RoseBush"]=V(-371.7,25.8,152.4), ["RoseBush2"]=V(-281.1,25.8,94.9),
        ["PineappleMantis"]=V(255.6,73.4,-238.5), ["PineappleBeetle"]=V(203.4,73.4,-192.5),
        ["ForestMantis1"]=V(-361.1,73.4,-132.9), ["ForestMantis2"]=V(-360.2,73.4,-232.9),
        ["StumpSnail"]=V(513.7,122.4,-175.4), ["CoconutCrab"]=V(-169.9,81,495.5),
    }
    function Map.nearestConverter(from)
        local best, bd = Map.converters[1], math.huge
        for _, c in ipairs(Map.converters) do local d=(c-from).Magnitude; if d<bd then bd,best=d,c end end
        return best
    end
    return Map
end
