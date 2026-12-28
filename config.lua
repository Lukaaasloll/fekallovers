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
        pattern      = "Auto",             -- per-field recommendation or a pinned pattern name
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

    -- one settings file per account, Astra_acct_<name>.json, for every account; the shared
    -- Astra_default.json is no longer written (an alt loaded the main's settings from it, 14.12.).
    -- The main account (Pollenix_main.txt) takes its settings over from it once, the first time.
    local env = (getgenv and getgenv()) or _G
    local plr = game:GetService("Players").LocalPlayer
    local tag = "_" .. plr.Name
    local isMain = false
    pcall(function()
        local main
        if isfile and isfile("Pollenix_main.txt") then main = tonumber(readfile("Pollenix_main.txt"):match("%d+")) end
        if not main then writefile("Pollenix_main.txt", tostring(plr.UserId)); main = plr.UserId end
        isMain = (main == plr.UserId) and not (env.AstraAlt or env.PollenixAlt)
    end)
    -- session / webhook files: the main account keeps its old names, others get the name tag
    env.AstraAcctTag = isMain and "" or tag
    env.AstraCfgFile = "Astra_acct" .. tag .. ".json"
    pcall(function()
        if not (isfile and readfile and writefile) or isfile(env.AstraCfgFile) then return end
        local legacy = "KittySense_acct" .. tag .. ".json"
        if isfile(legacy) then
            writefile(env.AstraCfgFile, readfile(legacy))
        elseif isMain then
            local fallback = isfile("Astra_default.json") and "Astra_default.json" or "KittySense_default.json"
            if isfile(fallback) then writefile(env.AstraCfgFile, readfile(fallback)) end
        end
    end)
    env.PollenixAcctTag, env.PollenixCfgFile = env.AstraAcctTag, env.AstraCfgFile
    -- auto-load this account's saved config on startup so the UI reflects it
    pcall(function()
        if readfile and isfile and isfile(env.AstraCfgFile) then
            local saved = game:GetService("HttpService"):JSONDecode(readfile(env.AstraCfgFile))
            if type(saved) == "table" then
                for k, v in pairs(saved) do cfg[k] = v end
            end
        end
    end)

    return cfg
end
