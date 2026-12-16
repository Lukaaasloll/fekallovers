-- bridge.lua — Pollenix file bridge
-- Runs any .lua file that appears in workspace/Pollenix_bridge/ (then deletes it) and logs the result
-- to workspace/Pollenix_bridge/log.txt. Lets Pollenix tooling run scripts in the game by writing files.
-- Survives teleports (lobby -> match) through queue_on_teleport.
--
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/bridge.lua"))()
--
-- Only files inside your executor's workspace/Pollenix_bridge are run. Stop: getgenv().PollenixBridge.stop()
-- Several Roblox accounts on one PC: every account runs its own bridge. A job in Pollenix_bridge/ runs in
-- whichever account picks it up first; a job in Pollenix_bridge/<AccountName>/ runs only in that account.

local env = (getgenv and getgenv()) or _G
local DIR = "Pollenix_bridge"
local SELF_URL = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/bridge.lua"

if not (readfile and writefile and listfiles and isfolder and makefolder and delfile) then
    warn("[Pollenix bridge] executor lacks file functions")
    return
end
pcall(function() if not game:IsLoaded() then game.Loaded:Wait() end end)
local Players = game:GetService("Players")
while not Players.LocalPlayer do task.wait(0.1) end
local ME = Players.LocalPlayer.Name
local MYDIR = DIR .. "/" .. ME
-- one bridge per account (keyed by name, in case the executor shares getgenv between Roblox windows)
local KEY = "PollenixBridge_" .. ME
if env[KEY] and env[KEY].stop then pcall(env[KEY].stop) end

local B = { running = true, account = ME }
env[KEY] = B
env.PollenixBridge = B
function B.stop()
    B.running = false
    pcall(function() delfile(DIR .. "/enabled.txt") end)
end

if not isfolder(DIR) then makefolder(DIR) end
if not isfolder(MYDIR) then pcall(makefolder, MYDIR) end

local function log(line)
    local text = os.date("%H:%M:%S") .. "  [" .. ME .. "] " .. line .. "\n"
    pcall(function()
        if appendfile and isfile and isfile(DIR .. "/log.txt") then appendfile(DIR .. "/log.txt", text)
        else
            local old = ""
            pcall(function() old = readfile(DIR .. "/log.txt") end)
            writefile(DIR .. "/log.txt", old .. text)
        end
    end)
end

local gameName = tostring(game.PlaceId)
pcall(function() gameName = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
writefile(DIR .. "/status.txt", ("running | %s | PlaceId %d | JobId %s | %s"):format(gameName, game.PlaceId, game.JobId, os.date("%Y-%m-%d %H:%M:%S")))
log(("bridge started in %s (PlaceId %d)"):format(gameName, game.PlaceId))

-- after a teleport boot.lua restarts the bridge (this file marks it as enabled) and the hub
pcall(function() writefile(DIR .. "/enabled.txt", "1") end)
pcall(function()
    local q = queue_on_teleport or (syn and syn.queue_on_teleport)
    if q then q('loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/boot.lua"))()') end
end)

-- why did it stop? the disconnect message (kick, lost connection, ...) goes to last_words.txt and the log
pcall(function()
    game:GetService("GuiService").ErrorMessageChanged:Connect(function(msg)
        if msg and #tostring(msg) > 0 and env[KEY] == B then
            local who = ""
            pcall(function() who = game:GetService("Players").LocalPlayer.Name end)
            pcall(writefile, DIR .. "/last_words_" .. who .. ".txt", os.date("%Y-%m-%d %H:%M:%S") .. "  " .. tostring(msg))
            log("disconnect (" .. who .. "): " .. tostring(msg))
        end
    end)
end)

local function scanDir(dir)
        local ok, files = pcall(listfiles, dir)
        if ok then
            table.sort(files)
            for _, path in ipairs(files) do
                local name = path:match("([^/\\]+)$") or path
                if name:sub(-4) == ".lua" then
                    local src
                    pcall(function() src = readfile(dir .. "/" .. name) end)
                    pcall(delfile, dir .. "/" .. name)
                    if src then
                        local fn, err = loadstring(src, "=" .. name)
                        if not fn then
                            log(name .. "  COMPILE ERROR: " .. tostring(err))
                        else
                            log(name .. "  started")
                            task.spawn(function()
                                local okRun, e = pcall(fn)
                                log(name .. (okRun and "  finished" or ("  ERROR: " .. tostring(e))))
                            end)
                        end
                    end
                end
            end
        end
end
local function scan()
    scanDir(MYDIR)       -- this account's own jobs first
    scanDir(DIR)
end
-- one bad scan (an odd file name, a busy file...) must never kill the loop: it stopped once without a trace
task.spawn(function()
    local lastBeat = 0
    while B.running and env[KEY] == B do
        local ok, err = pcall(scan)
        if not ok then log("scan error: " .. tostring(err)) end
        if os.clock() - lastBeat > 10 then
            lastBeat = os.clock()
            local stamp = os.date("%Y-%m-%d %H:%M:%S") .. "  " .. ME
            pcall(writefile, DIR .. "/bridge_alive.txt", stamp)
            pcall(writefile, MYDIR .. "/bridge_alive.txt", stamp)
        end
        task.wait(1)
    end
    log("bridge stopped" .. ((env[KEY] ~= B) and " (a newer bridge took over)" or ""))
end)
