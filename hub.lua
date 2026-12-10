-- hub.lua — Pollenix Hub: ONE loadstring for every game.
-- Detects the game you're in and loads its script; unknown games get the universal menu.
--
-- Run in your executor:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/hub.lua"))()
--
-- Options (set before running):
--   getgenv().PollenixBase = ".../fekallovers/<commit>/"  -- load an exact commit (skips GitHub's 5-min cache)
--   getgenv().PollenixGame = "universal"                   -- force a script by its id (see GAMES below)
--
-- Adding a game: put its script in games/<id>.lua and add an entry to GAMES.
--   universes = GameId list (same for every place of the game — preferred)
--   places    = PlaceId list (use when a single place needs its own script)

local env = (getgenv and getgenv()) or _G
-- a queue_on_teleport loader can start before the place is loaded / before LocalPlayer exists
pcall(function() if not game:IsLoaded() then game.Loaded:Wait() end end)
while not game:GetService("Players").LocalPlayer do task.wait(0.1) end
local BASE = env.PollenixBase
if not BASE then
    -- load every file from the same commit (raw "main" is cached for minutes and files could mix versions).
    -- The GitHub API allows only 60 calls an hour, and every teleport reloads the hub, so: reuse the last commit for
    -- 3 minutes, fall back to git's own ref list (not rate limited), and only as a last resort to the cached commit.
    local SHA_FILE = "Pollenix_lastsha.txt"
    local cached, cachedAt
    pcall(function()
        if isfile and isfile(SHA_FILE) then cached, cachedAt = readfile(SHA_FILE):match("^(%x+)%s+(%d+)") end
    end)
    local sha
    if cached and tonumber(cachedAt) and os.time() - tonumber(cachedAt) < 180 then sha = cached end
    if not sha then
        pcall(function()
            local body = game:HttpGet("https://api.github.com/repos/Lukaaasloll/fekallovers/commits/main")
            sha = body:match('"sha"%s*:%s*"(%x+)"')
        end)
    end
    if not sha then
        pcall(function()
            local refs = game:HttpGet("https://github.com/Lukaaasloll/fekallovers.git/info/refs?service=git-upload-pack")
            local line = refs:match("(%x+) refs/heads/main")  -- pkt-line: 4 hex length digits + 40 hex sha
            sha = line and line:sub(-40)
        end)
    end
    sha = sha or cached
    if sha and #sha == 40 then
        BASE = "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/" .. sha .. "/"
        if sha ~= cached or not cachedAt or os.time() - tonumber(cachedAt) >= 180 then
            pcall(writefile, SHA_FILE, sha .. " " .. os.time())
        end
    end
    BASE = BASE or "https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/"
end

local GAMES = {
    {
        id = "bss",
        name = "Bee Swarm Simulator",
        universes = { 601130232 },
        places = { 1537690962 },
        script = "loader.lua",          -- the full Pollenix macro
    },
    {
        id = "spts",
        name = "Super Power Training Simulator",
        universes = { 767752328 },
        places = { 2202352383 },
        script = "games/spts.lua",
    },
    {
        id = "tds",
        name = "Tower Defense Simulator",
        universes = { 1176784616 },
        places = { 3260590327, 5591597781 },
        script = "games/tds.lua",
    },
    {
        id = "aotr",
        name = "Attack on Titan Revolution",
        universes = { 4658598196 },
        places = { 13379208636, 14916516914, 13379349730 },
        script = "games/aotr.lua",
    },
    -- { id = "mygame", name = "My Game", universes = { 123 }, places = { 456 }, script = "games/mygame.lua" },
}
local UNIVERSAL = { id = "universal", name = "Universal", script = "games/universal.lua" }

local function has(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

local function pick()
    local forced = env.PollenixGame
    if forced then
        if forced == UNIVERSAL.id then return UNIVERSAL end
        for _, g in ipairs(GAMES) do if g.id == forced then return g end end
        warn("[Pollenix] PollenixGame = '" .. tostring(forced) .. "' not found, auto-detecting")
    end
    for _, g in ipairs(GAMES) do   -- exact place first
        if has(g.places, game.PlaceId) then return g end
    end
    for _, g in ipairs(GAMES) do
        if has(g.universes, game.GameId) then return g end
    end
    return UNIVERSAL
end

local entry = pick()
env.PollenixHub = { base = BASE, games = GAMES, current = entry, universal = UNIVERSAL }
print(("[Pollenix] %s detected (PlaceId %d, GameId %d) -> %s"):format(entry.name, game.PlaceId, game.GameId, entry.script))

local ok, err = pcall(function()
    local src = game:HttpGet(BASE .. entry.script)
    local fn, perr = loadstring(src, "=" .. entry.script)
    if not fn then error(perr) end
    fn()
end)
if not ok then
    warn("[Pollenix] failed to load " .. entry.script .. ": " .. tostring(err))
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Pollenix", Text = "Could not load " .. entry.name .. " script (see F9 console)", Duration = 8,
        })
    end)
end
