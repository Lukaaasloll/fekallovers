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

    -- one settings file per account: the main account (Pollenix_main.txt = its UserId; the first account
    -- to run Pollenix claims it) keeps KittySense_default.json, any other account gets its own
    -- KittySense_acct_<name>.json and starts from the defaults (an alt loaded the main's settings, 14.12.)
    local env = (getgenv and getgenv()) or _G
    local plr = game:GetService("Players").LocalPlayer
    local tag = ""
    pcall(function()
        if env.PollenixAlt then tag = "_" .. plr.Name; return end
        local main
        if isfile and isfile("Pollenix_main.txt") then main = tonumber(readfile("Pollenix_main.txt"):match("%d+")) end
        if not main then writefile("Pollenix_main.txt", tostring(plr.UserId)); main = plr.UserId end
        if main ~= plr.UserId then tag = "_" .. plr.Name end
    end)
    env.PollenixAcctTag = tag
    env.PollenixCfgFile = tag == "" and "KittySense_default.json" or ("KittySense_acct" .. tag .. ".json")
    -- auto-load this account's saved config on startup so the UI reflects it
    pcall(function()
        if readfile and isfile and isfile(env.PollenixCfgFile) then
            local saved = game:GetService("HttpService"):JSONDecode(readfile(env.PollenixCfgFile))
            if type(saved) == "table" then
                for k, v in pairs(saved) do cfg[k] = v end
            end
        end
    end)

    return cfg
end
