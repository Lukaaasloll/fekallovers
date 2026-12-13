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
    local ok, res = pcall(httpreq, {
        Url = url, Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode(body),
    })
    -- remember how the last send went (shown in the Webhook tab): Discord answers 204/200 when it took it
    local code = ok and type(res) == "table" and tonumber(res.StatusCode) or nil
    local good = ok and (code == nil or (code >= 200 and code < 300))
    W.last = os.date("%H:%M:%S ") .. (good and "OK" or "FAILED") .. (code and (" (" .. code .. ")") or "")
        .. ((not good and type(res) == "table" and res.Body) and (": " .. tostring(res.Body):sub(1, 80)) or "")
        .. ((not ok) and (": " .. tostring(res):sub(1, 80)) or "")
    return good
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
    if type(hist) ~= "table" or #hist < 3 then return nil end
    -- one simple line like the macros: how much honey you had over the last 12 h, at most 24 points
    -- (Discord drops image links longer than ~2000 characters)
    local first = math.max(1, #hist - 144)
    local pts = {}
    local step = math.max(1, math.floor((#hist - first + 1) / 24))
    for i = first, #hist, step do pts[#pts + 1] = hist[i] end
    if pts[#pts] ~= hist[#hist] then pts[#pts + 1] = hist[#hist] end
    local lo, hi = math.huge, 0
    for _, p in ipairs(pts) do lo = math.min(lo, p[2]); hi = math.max(hi, p[2]) end
    local div, unit = unitFor(hi)
    local labels, vals = {}, {}
    for _, p in ipairs(pts) do
        labels[#labels + 1] = os.date("%H:%M", p[1])
        vals[#vals + 1] = math.floor(p[2] / div * 100) / 100
    end
    local made = hist[#hist][2] - hist[first][2]
    local cfg = {
        type = "line",
        data = { labels = labels, datasets = { {
            label = "Honey (" .. unit .. ")", data = vals, borderColor = "#f5c542",
            backgroundColor = "rgba(245,197,66,0.25)", fill = true, pointRadius = 0, lineTension = 0.3,
        } } },
        options = {
            title = { display = true, text = "Honey - last " .. math.floor((hist[#hist][1] - hist[first][1]) / 360 + 0.5) / 10 .. " h  (+" .. short(made) .. ")", fontColor = "#eee" },
            legend = { display = false },
            scales = { xAxes = { { ticks = { fontColor = "#bbb", maxTicksLimit = 8 } } },
                yAxes = { { ticks = { fontColor = "#bbb" } } } },
        },
    }
    local url = "https://quickchart.io/chart?bkg=%232b2d31&w=700&h=300&c=" .. HttpService:UrlEncode(HttpService:JSONEncode(cfg))
    return #url < 2000 and url or nil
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
    local okS, St = pcall(req, "sessionstats")
    local sess = okS and St and St.session
    local base, dt = hBase, hBaseT and (os.clock() - hBaseT) or 0
    if sess and sess.startHoney and sess.start then base, dt = sess.startHoney, os.time() - sess.start end
    if honey and base then
        if f["whs_Show Daily Honey"] then lines[#lines + 1] = "**Honey this session:** " .. fmt(honey - base) .. (dt > 0 and (" (" .. math.floor(dt / 360) / 10 .. " h)") or "") end
        if f["whs_Show Honey Per Hour"] and dt > 60 then
            lines[#lines + 1] = "**Honey / hour:** " .. fmt((honey - base) / dt * 3600)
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
-- The time of the last report is kept across reloads and rejoins (file), so loading the script again does
-- NOT send a report straight away - before, every reload/rejoin posted one at once (spam while testing).
local LAST_FILE = "Pollenix_webhook_last.txt"
local function lastSent()
    local t = getgenv and getgenv().PollenixWhLast
    if not t then pcall(function() if isfile and isfile(LAST_FILE) then t = tonumber(readfile(LAST_FILE)) end end) end
    return t or 0
end
local function markSent()
    local now = os.time()
    if getgenv then getgenv().PollenixWhLast = now end
    pcall(function() writefile(LAST_FILE, tostring(now)) end)
end
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        local every = math.max(60, (tonumber(Cfg.flags.wh_freq) or 30) * 60)
        if Cfg.flags.wh_send and os.time() - lastSent() >= every then
            markSent()
            W.send()
        end
        task.wait(20)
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
