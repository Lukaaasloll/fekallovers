-- boot.lua — Pollenix start-up after a teleport (lobby <-> match)
-- Executors may keep only ONE queue_on_teleport script, so the bridge and the hub both queue this file:
-- it restarts the file bridge (if it was running) and the hub (which loads the game's script).
if not game:IsLoaded() then game.Loaded:Wait() end
local RAW = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
pcall(function()
    if isfile and isfile("Pollenix_bridge/enabled.txt") then
        loadstring(game:HttpGet(RAW .. "bridge.lua"), "=bridge")()
    end
end)
loadstring(game:HttpGet(RAW .. "hub.lua"), "=hub")()
