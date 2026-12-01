-- KittySense | Bee Swarm Simulator macro loader (fetches modules from GitHub)
-- Run in your executor:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/loader.lua"))()
local BASE = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
local Modules, Loaded = {}, {}
local function req(name)
    if Loaded[name] == nil then
        if not Modules[name] then
            local src = game:HttpGet(BASE .. name .. ".lua")
            Modules[name] = loadstring(src, name)()   -- each module = function(req) -> table
        end
        Loaded[name] = Modules[name](req)
    end
    return Loaded[name]
end

local Core = req("core")
getgenv().Meadow = Core       -- console control: Meadow.start() / Meadow.stop()
getgenv().KittySense = Core   -- old name still works

pcall(function() req("webhook") end)   -- start webhook workers
pcall(function() req("serverhop") end) -- start server-hop worker

local okUI = pcall(function() req("ui") end)
if okUI then
    warn("=== Meadow loaded  (press the key right of L to hide/show menu) ===")
else
    warn("=== Meadow booted (menu failed to load). Use Meadow.start() / Meadow.stop() ===")
end
return Core
