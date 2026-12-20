-- boot.lua — Pollenix start-up after a teleport (lobby <-> match)
-- Executors may keep only ONE queue_on_teleport script, so the bridge and the hub both queue this file:
-- it restarts the file bridge (if it was running) and the hub (which loads the game's script).
-- Some clients run every queued copy. Claim this TDS arrival before either
-- loader yields or queues another copy. A direct hub reload remains available.
if not game:IsLoaded() then game.Loaded:Wait() end
if game.GameId == 1176784616 then
    local env = (getgenv and getgenv()) or _G
    local players = game:GetService("Players")
    while not players.LocalPlayer do task.wait(0.1) end
    local key = "PollenixTDSBoot_" .. players.LocalPlayer.UserId
    if env[key] == players.LocalPlayer then return end
    env[key] = players.LocalPlayer
end
local RAW = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
pcall(function()
    if isfile and isfile("Pollenix_bridge/enabled.txt") then
        loadstring(game:HttpGet(RAW .. "bridge.lua"), "=bridge")()
    end
end)
loadstring(game:HttpGet(RAW .. "hub.lua"), "=hub")()
