return function(req)
    return {
        field       = "Pine Tree Forest",  -- které pole farmit (jméno z map.fields)
        convertAt   = 0.97,                 -- plný batoh práh
        rows        = 10,                   -- hustota zigzag patternu
        loopWait    = 0.15,
        moveSpeed   = 45,                   -- rychlost tweenu (studs/s) – sniž když moc rychlé
        noclip      = true,                 -- noclip JEN během tweenu (jako Macroware)
        hoverY      = 3,                    -- letět X studs nad cílem
        actives     = {"Sprinkler Builder","Stinger"},
        useDispensers = true,
        dispenserEvery = 300,
        redeemOnStart  = true,
    }
end
