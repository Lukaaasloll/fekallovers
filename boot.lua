-- boot.lua — Astra start-up after a teleport (lobby <-> match)
-- Executors may keep only ONE queue_on_teleport script, so the bridge and the hub both queue this file:
-- The hub starts its account's bridge after the game script finishes loading.
if not game:IsLoaded() then game.Loaded:Wait() end
local RAW = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
loadstring(game:HttpGet(RAW .. "hub.lua"), "=hub")()
