-- universal_decompile.lua — Pollenix client-code dumper (works in any Roblox game)
-- Decompiles the game's CLIENT scripts (LocalScripts + ModuleScripts) so we can read how the game
-- talks to the server, instead of reverse-engineering it by playing.
--
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/main/universal_decompile.lua"))()
--
-- Output in workspace/Pollenix_dumps/src_<PlaceId>/ :
--   <path.of.script>.lua   one file per script
--   _index.txt             list of all scripts (path, class, size)
--   _remotes.txt           every line that fires a remote / bindable, grouped by script
-- If decompile() is missing, the raw bytecode is saved as <path>.luac.b64 instead (if the executor can read it).
-- Options (before running): getgenv().UDECOMP = { maxScripts = 3000, minSize = 0 }

local env = (getgenv and getgenv()) or _G
local cfg = env.UDECOMP or {}
local MAX = cfg.maxScripts or 3000

local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local canDecompile = type(decompile) == "function"
local canBytecode = type(getscriptbytecode) == "function"

local function note(t)
    print("[UDECOMP] " .. t)
    pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Pollenix", Text = t, Duration = 6 }) end)
end

if not writefile or not makefolder then note("executor has no writefile/makefolder") return end
if not canDecompile and not canBytecode then note("executor has neither decompile nor getscriptbytecode — cannot dump code") return end

local root = ("Pollenix_dumps/src_%d"):format(game.PlaceId)
pcall(function() if not isfolder("Pollenix_dumps") then makefolder("Pollenix_dumps") end end)
pcall(function() if not isfolder(root) then makefolder(root) end end)

---------------------------------------------------------------- collect scripts
local list, seen = {}, {}
local function consider(s)
    if seen[s] or #list >= MAX then return end
    local ok, isScript = pcall(function()
        return s:IsA("LocalScript") or s:IsA("ModuleScript")
            or (s:IsA("Script") and s.RunContext == Enum.RunContext.Client)
    end)
    if ok and isScript then
        seen[s] = true
        list[#list + 1] = s
    end
end
local function scan(container)
    if not container then return end
    local ok, all = pcall(function() return container:GetDescendants() end)
    if ok then for _, d in ipairs(all) do consider(d) end end
end

for _, name in ipairs({ "ReplicatedFirst", "ReplicatedStorage", "StarterPlayer", "StarterGui", "StarterPack", "Workspace", "Lighting", "Chat" }) do
    pcall(function() scan(game:GetService(name)) end)
end
scan(plr:FindFirstChild("PlayerScripts"))
scan(plr:FindFirstChildOfClass("PlayerGui"))
scan(plr:FindFirstChildOfClass("Backpack"))
pcall(function() for _, m in ipairs(getloadedmodules()) do consider(m) end end)
pcall(function() for _, s in ipairs(getrunningscripts()) do consider(s) end end)
pcall(function() for _, s in ipairs(getnilinstances()) do consider(s) end end)

-- skip our own / executor GUIs
local filtered = {}
for _, s in ipairs(list) do
    local ok, full = pcall(function() return s:GetFullName() end)
    full = ok and full or s.Name
    if not full:find("^CoreGui") and not full:find("Pollenix") then filtered[#filtered + 1] = { inst = s, path = full } end
end
list = filtered
table.sort(list, function(a, b) return a.path < b.path end)
note(("found %d client scripts, decompiling... (%s)"):format(#list, canDecompile and "decompile" or "bytecode only"))

---------------------------------------------------------------- dump
local function safeName(path)
    local n = path:gsub("[^%w%._%-]", "_")
    if #n > 150 then n = n:sub(1, 110) .. "_" .. tostring(#path) .. "_" .. n:sub(-30) end
    return n
end

local b64chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64(data)
    return ((data:gsub(".", function(x)
        local r, byte = "", x:byte()
        for i = 8, 1, -1 do r = r .. (byte % 2 ^ i - byte % 2 ^ (i - 1) > 0 and "1" or "0") end
        return r
    end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
        if #x < 6 then return "" end
        local c = 0
        for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
        return b64chars:sub(c + 1, c + 1)
    end) .. ({ "", "==", "=" })[#data % 3 + 1])
end

local index, remotes = {}, {}
local hashes, used = {}, {}
local okCount, failCount, dupCount = 0, 0, 0
local REMOTE_PAT = { "FireServer", "InvokeServer", ":Fire%(", ":Invoke%(", "OnClientEvent", "OnClientInvoke" }

for i, item in ipairs(list) do
    local s, path = item.inst, item.path
    local fname = safeName(path)
    if used[fname] then fname = fname .. "_" .. i end
    used[fname] = true

    -- identical clones (same bytecode hash) are written once
    local hash
    pcall(function() if getscripthash then hash = getscripthash(s) end end)
    if hash and hashes[hash] then
        dupCount = dupCount + 1
        index[#index + 1] = ("%-14s %s  (same code as %s)"):format(s.ClassName, path, hashes[hash])
    else
        if hash then hashes[hash] = path end
        local src, err
        if canDecompile then
            local ok, res = pcall(decompile, s)
            if ok and type(res) == "string" and #res > 0 then src = res else err = tostring(res) end
        end
        if src then
            pcall(writefile, root .. "/" .. fname .. ".lua", "-- " .. path .. " [" .. s.ClassName .. "]\n" .. src)
            okCount = okCount + 1
            index[#index + 1] = ("%-14s %s  %d chars"):format(s.ClassName, path, #src)
            local hits = {}
            local lineNo = 0
            for line in (src .. "\n"):gmatch("(.-)\n") do
                lineNo = lineNo + 1
                for _, p in ipairs(REMOTE_PAT) do
                    if line:find(p) then
                        local l = line:gsub("^%s+", "")
                        if #l > 220 then l = l:sub(1, 220) .. "..." end
                        hits[#hits + 1] = ("  %5d: %s"):format(lineNo, l)
                        break
                    end
                end
            end
            if #hits > 0 then
                remotes[#remotes + 1] = path
                for _, h in ipairs(hits) do remotes[#remotes + 1] = h end
                remotes[#remotes + 1] = ""
            end
        else
            local bc
            if canBytecode then pcall(function() bc = getscriptbytecode(s) end) end
            if bc and #bc > 0 then
                pcall(writefile, root .. "/" .. fname .. ".luac.b64", b64(bc))
                index[#index + 1] = ("%-14s %s  bytecode %d bytes (decompile failed: %s)"):format(s.ClassName, path, #bc, tostring(err))
            else
                index[#index + 1] = ("%-14s %s  FAILED: %s"):format(s.ClassName, path, tostring(err))
            end
            failCount = failCount + 1
        end
    end
    if i % 20 == 0 then
        print(("[UDECOMP] %d / %d"):format(i, #list))
        task.wait()
    end
end

local gameName = "?"
pcall(function() gameName = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
local header = ("Pollenix decompile — %s (PlaceId %d) — %s\n%d scripts: %d decompiled, %d failed, %d duplicates\n\n")
    :format(gameName, game.PlaceId, os.date("%Y-%m-%d %H:%M:%S"), #list, okCount, failCount, dupCount)
pcall(writefile, root .. "/_index.txt", header .. table.concat(index, "\n"))
pcall(writefile, root .. "/_remotes.txt", header .. table.concat(remotes, "\n"))
note(("done: %d decompiled, %d failed, %d duplicates -> workspace/%s"):format(okCount, failCount, dupCount, root))
