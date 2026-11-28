-- fekallovers | BSS Macro loader (Macroware-style: loader natahne moduly z GitHubu)
-- Spusteni v executoru:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/loader.lua"))()
local BASE = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
local Modules, Loaded = {}, {}
local function req(name)
    if Loaded[name] == nil then
        if not Modules[name] then
            local src = game:HttpGet(BASE .. name .. ".lua")
            Modules[name] = loadstring(src, name)()   -- modul = funkce(req) vracejici tabulku
        end
        Loaded[name] = Modules[name](req)
    end
    return Loaded[name]
end

local Core = req("core")
getgenv().BSS = Core   -- ovladani i z konzole: BSS.start() / BSS.stop() / BSS.testMove()
local okUI = pcall(function() req("ui") end)
if okUI then
    warn("=== BSS Macro: menu nacteno (Left Ctrl = skryt/zobrazit) ===")
else
    warn("=== BSS Macro nabootovan (menu se nenacetlo). Pouzij BSS.start()/stop() ===")
end
return Core
