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

-- honey graph like the macros (Natro / Macroware): a QuickChart image in the embed. Bars = honey made in
-- each 30-min slot, line = honey made this session; from the session history (sessionstats.lua)
local function unitFor(v)
    local u = { { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
    for _, x in ipairs(u) do if v >= x[1] then return x[1], x[2] end end
    return 1, ""
end
local function graphUrl()
    local ok, St = pcall(req, "sessionstats")
    local hist = ok and St and St.history and St.history()
    if type(hist) ~= "table" or #hist < 2 then return nil end
    -- 30-min buckets, last 12 h (24 bars) so the URL stays short
    local t0 = hist[1][1]
    local first = math.max(1, #hist - 144)
    local buckets, order = {}, {}
    local base = hist[first][2]
    for i = first, #hist do
        local t, h = hist[i][1], hist[i][2]
        local b = math.floor(t / 1800) * 1800
        if not buckets[b] then buckets[b] = { lo = h, hi = h }; order[#order + 1] = b end
        buckets[b].hi = h
    end
    local maxv = 0
    for i, b in ipairs(order) do
        local prev = i > 1 and buckets[order[i - 1]].hi or buckets[b].lo
        buckets[b].made = math.max(0, buckets[b].hi - prev)
        buckets[b].total = buckets[b].hi - base
        maxv = math.max(maxv, buckets[b].total, buckets[b].made)
    end
    local div, unit = unitFor(maxv)
    local labels, bars, line = {}, {}, {}
    for _, b in ipairs(order) do
        labels[#labels + 1] = os.date("%H:%M", b)
        bars[#bars + 1] = math.floor(buckets[b].made / div * 100) / 100
        line[#line + 1] = math.floor(buckets[b].total / div * 100) / 100
    end
    local cfg = {
        type = "bar",
        data = { labels = labels, datasets = {
            { type = "line", label = "Session honey (" .. unit .. ")", data = line, borderColor = "#f5c542", fill = false, yAxisID = "y2" },
            { label = "Per 30 min (" .. unit .. ")", data = bars, backgroundColor = "#7aa2f7" },
        } },
        options = { legend = { labels = { fontColor = "#ddd" } }, scales = {
            xAxes = { { ticks = { fontColor = "#bbb" } } },
            yAxes = { { ticks = { fontColor = "#bbb", beginAtZero = true } },
                { id = "y2", position = "right", ticks = { fontColor = "#f5c542", beginAtZero = true } } },
        } },
    }
    return "https://quickchart.io/chart?bkg=%232b2d31&w=700&h=320&c=" .. HttpService:UrlEncode(HttpService:JSONEncode(cfg))
end
-- nectar as a little bar, like the macros
local function bar(p)
    local n = math.floor((tonumber(p) or 0) / 10 + 0.5)
    return string.rep("\u{25B0}", n) .. string.rep("\u{25B1}", 10 - n) .. (" %d%%"):format(tonumber(p) or 0)
end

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
            lines[#lines + 1] = "**Nectars**"
            for _, n in ipairs({ "Comforting", "Motivating", "Satisfying", "Refreshing", "Invigorating" }) do
                lines[#lines + 1] = ("`%-12s` %s"):format(n, bar(lv[n]))
            end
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
            image = (f["whs_Show Graph"] ~= false) and (function() local ok, u = pcall(graphUrl); return ok and u and { url = u } or nil end)() or nil,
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
