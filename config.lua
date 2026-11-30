-- config.lua — settings & strategy (edit these)
return function(req)
    local cfg = {
        field        = "Pine Tree Forest", -- field name from map.fields
        hiveColor    = "Blue",             -- Blue / Red / White (drives smart planters & field picks)
        autoConvert  = true,
        convertAt    = 0.97,               -- bag-full threshold (0..1)
        convertMode  = "Hive",             -- "Hive" or "Converter"
        rows         = 10,                 -- farm pattern density
        loopWait     = 0.12,
        useSprinkler = true,
        pattern      = "Auto",             -- "Auto" = per-field Natro preset; else a named Natro pattern
        patternSize  = "M",                -- pattern size when overriding (XS/S/M/L/XL)

        moveSpeed    = 70,                  -- studs/s (measured Macroware avg)
        noclip       = true,               -- noclip only during tween
        hoverY       = 3,

        actives      = { "Sprinkler Builder" },
        useDispensers = true,
        dispenserEvery = 300,
        redeemOnStart  = false,            -- codes only via the Redeem button (not on every farm start)
        respawnWait    = 6,                -- seconds to wait after respawn (let player + bees come back)
        autoClaimHive  = true,             -- on load, claim an empty hive if we don't have one

        flags = {},                        -- toggles for not-yet-wired features
    }

    -- auto-load the saved "default" config on startup so the UI reflects it
    pcall(function()
        if readfile and isfile and isfile("KittySense_default.json") then
            local saved = game:GetService("HttpService"):JSONDecode(readfile("KittySense_default.json"))
            if type(saved) == "table" then
                for k, v in pairs(saved) do cfg[k] = v end
            end
        end
    end)

    return cfg
end
