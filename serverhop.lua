-- serverhop.lua — smart server hop: re-queue into a fresh server, optionally until a
-- condition ("Hop For") is met. Falls back to a plain re-queue if the list fetch fails.
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local Cfg = req("config")
local TPS = game:GetService("TeleportService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local Http = game:GetService("HttpService")
local plr = Players.LocalPlayer
local SH = {}

local function isNight()
    local t = Lighting.ClockTime
    return t >= 19 or t < 5
end
local function vicious()
    local par = workspace:FindFirstChild("Particles")
    return par and par:FindFirstChild("Vicious") ~= nil
end

-- true = condition satisfied (stay), false = not satisfied (keep hopping), nil = can't tell
local function conditionMet(which)
    if which == "Night" then return isNight()
    elseif which == "Vicious Bee" then return vicious()
    elseif which == "Low Player Count" then return #Players:GetPlayers() <= (tonumber(Cfg.flags.lowPlayerMax) or 3)
    else return nil end  -- field boosts / ant challenge: no reliable client-side signal yet
end

function SH.hop()
    local ok, body = pcall(function()
        return game:HttpGetAsync("https://games.roblox.com/v1/games/" .. game.PlaceId ..
            "/servers/Public?sortOrder=Asc&limit=100")
    end)
    if ok and body then
        local okj, data = pcall(function() return Http:JSONDecode(body) end)
        if okj and data and data.data then
            for _, srv in ipairs(data.data) do
                if srv.id ~= game.JobId and srv.playing and srv.maxPlayers and srv.playing < srv.maxPlayers then
                    if pcall(function() TPS:TeleportToPlaceInstance(game.PlaceId, srv.id, plr) end) then return true end
                end
            end
        end
    end
    pcall(function() TPS:Teleport(game.PlaceId, plr) end)  -- fallback
    return true
end

task.spawn(function()
    task.wait(10)
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.continuoushop then
            local which = Cfg.flags.hopFor
            local met = which and conditionMet(which)
            if which and met == nil then
                -- unknown condition (boost/ant): don't spin forever, just wait
            elseif (not which) or met == false then
                SH.hop()
                task.wait(20)  -- let the teleport go through
            end
        end
        task.wait(tonumber(Cfg.flags.hopDelay) or 15)
    end
end)

return SH
end
