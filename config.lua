-- config.lua — settings & strategy (edit these)
return function(req)
    return {
        field        = "Pine Tree Forest", -- field name from map.fields
        hiveColor    = "Blue",             -- Blue / Red / White (drives smart planters & field picks)
        autoConvert  = true,
        convertAt    = 0.97,               -- bag-full threshold (0..1)
        convertMode  = "Hive",             -- "Hive" or "Converter"
        rows         = 10,                 -- farm pattern density
        loopWait     = 0.12,
        useSprinkler = true,
        pattern      = "Snake",            -- farm path: Snake / Diamond / Squares / Spiral / Stationary
        patternSize  = 30,                 -- size of the farmed section (studs)

        moveSpeed    = 70,                  -- studs/s (measured Macroware avg)
        noclip       = true,               -- noclip only during tween
        hoverY       = 3,

        actives      = { "Sprinkler Builder" },
        useDispensers = true,
        dispenserEvery = 300,
        redeemOnStart  = false,            -- codes only via the Redeem button (not on every farm start)
        autoClaimHive  = true,             -- on load, claim an empty hive if we don't have one

        flags = {},                        -- toggles for not-yet-wired features
    }
end
