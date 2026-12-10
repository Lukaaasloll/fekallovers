-- webhook.lua — Discord webhook: periodic stats + test, driven by the Webhook tab flags
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local S, A, Cfg = req("state"), req("actions"), req("config")
local HttpService = game:GetService("HttpService")
local plr = game:GetService("Players").LocalPlayer
local W = {}

-- resolve the executor's HTTP request function
local httpreq = (syn and syn.request) or (http and http.request) or http_request or request

local function post(url, body)
    if not (httpreq and url and url ~= "") then return false end
    local ok = pcall(httpreq, {
        Url = url, Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode(body),
    })
    return ok
end

local function short(n)
    n = tonumber(n); if not n then return nil end
    local u = { "", "K", "M", "B", "T", "Qa" }; local i = 1
    while n >= 1000 and i < #u do n = n / 1000; i = i + 1 end
    return (i == 1 and tostring(math.floor(n)) or string.format("%.2f%s", n, u[i]))
end
local function commas(n)
    n = tonumber(n); if not n then return "?" end
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
local function fmt(n)
    if Cfg.flags["whs_Shorten Numbers"] then return short(n) or "?" end
    return commas(n)
end

-- honey baseline for per-hour / session numbers
local hBase, hBaseT
task.spawn(function()
    while not hBase do hBase = S.honey(); hBaseT = os.clock(); task.wait(2) end
end)

function W.send(title, extraLines)
    local f = Cfg.flags
    local cur, cap = S.pollen()
    local honey = S.honey()
    local lines = {}
    local anyShow = f["whs_Show Total Honey"] or f["whs_Show Honey Per Hour"] or f["whs_Show Daily Honey"] or f["whs_Show Balloon"]
    if honey and (f["whs_Show Total Honey"] or not anyShow) then lines[#lines + 1] = "**Honey:** " .. fmt(honey) end
    if honey and hBase then
        local dt = os.clock() - hBaseT
        if f["whs_Show Daily Honey"] then lines[#lines + 1] = "**Honey this session:** " .. fmt(honey - hBase) end
        if f["whs_Show Honey Per Hour"] and dt > 60 then
            lines[#lines + 1] = "**Honey / hour:** " .. fmt((honey - hBase) / dt * 3600)
        end
    end
    if f["whs_Show Balloon"] then
        local bp, part, bless = S.balloon()
        lines[#lines + 1] = "**Hive Balloon:** " .. (part and (fmt(bp or 0) .. " pollen" .. (bless and (", blessing x" .. bless) or "")) or "none")
    end
    if cur and cap then lines[#lines + 1] = ("**Pollen:** %s / %s"):format(fmt(cur), fmt(cap)) end
    local core = getgenv and getgenv().Pollenix
    if f["whs_Show Nectars"] and core and core.nectarLevels then
        local ok, lv = pcall(core.nectarLevels)
        if ok and lv then
            lines[#lines + 1] = ("**Nectar:** Comforting %d%% \u{2022} Motivating %d%% \u{2022} Satisfying %d%% \u{2022} Refreshing %d%% \u{2022} Invigorating %d%%"):format(
                lv.Comforting, lv.Motivating, lv.Satisfying, lv.Refreshing, lv.Invigorating)
        end
    end
    if f["whs_Show Planters"] then
        local ok, mine = pcall(A.myPlanters)
        if ok and mine then
            local parts = {}
            for _, pl in ipairs(mine) do parts[#parts + 1] = ("%s %d%%"):format(tostring(pl.type), math.floor((pl.growth or 0) * 100)) end
            lines[#lines + 1] = "**Planters:** " .. (#parts > 0 and table.concat(parts, ", ") or "none")
        end
    end
    lines[#lines + 1] = "**Field:** " .. tostring(Cfg.field or "?")
    if extraLines then for _, l in ipairs(extraLines) do lines[#lines + 1] = l end end
    local content
    if f.wh_ping and f.wh_userid and f.wh_userid ~= "" then content = "<@" .. tostring(f.wh_userid) .. ">" end
    local hex = (tostring(f.wh_color or "")):gsub("#", "")
    local color = tonumber(hex, 16) or 16755370
    return post(f.wh_url, {
        username = "Pollenix",
        content = content,
        embeds = { {
            title = title or ("Pollenix \u{2014} " .. plr.Name),
            description = table.concat(lines, "\n"),
            color = color,
            footer = { text = "Pollenix \u{2022} " .. os.date("%X") },
        } },
    })
end

-- periodic stats sender
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.wh_send then W.send() end
        local mins = tonumber(Cfg.flags.wh_freq) or 30
        task.wait(math.max(60, mins * 60))
    end
end)

-- test button (UI sets wh_test = true)
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.wh_test then
            Cfg.flags.wh_test = false
            W.send("Pollenix — Test Webhook", { "Webhook is working." })
        end
        task.wait(0.5)
    end
end)

-- event helper for other modules (quest/blender/badge complete, etc.)
-- events (boss kill, quest done, ...) go out whenever a URL is set and that event's switch is on -
-- the periodic report ("Send Webhook") doesn't have to be on for them
function W.event(text) local u = Cfg.flags.wh_url; if u and u ~= "" then W.send(nil, { text }) end end

return W
end
