-- webhook.lua — Discord webhook: periodic stats + test, driven by the Webhook tab flags
return function(req)
local SID = getgenv and getgenv().PollenixSID  -- a newer inject stops this copy's loops
local S, A, Cfg = req("state"), req("actions"), req("config")
local Hive = req("hive")
local HttpService = game:GetService("HttpService")
local plr = game:GetService("Players").LocalPlayer
local W = {}

-- resolve the executor's HTTP request function
local httpreq = (syn and syn.request) or (http and http.request) or http_request or request

local function post(url, body, method)
    if not (httpreq and url and url ~= "") then return false end
    local ok, res = pcall(httpreq, {
        Url = url, Method = method or "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode(body),
    })
    W.lastRes = ok and type(res) == "table" and res or nil
    -- remember how the last send went (shown in the Webhook tab): Discord answers 204/200 when it took it
    local code = ok and type(res) == "table" and tonumber(res.StatusCode) or nil
    local good = ok and (code == nil or (code >= 200 and code < 300))
    W.last = os.date("%H:%M:%S ") .. (good and "OK" or "FAILED") .. (code and (" (" .. code .. ")") or "")
        .. ((not good and type(res) == "table" and res.Body) and (": " .. tostring(res.Body):sub(1, 80)) or "")
        .. ((not ok) and (": " .. tostring(res):sub(1, 80)) or "")
    return good, code
end

-- ONE live message instead of a new one every time (no spam): the first report is posted with ?wait=true
-- so Discord returns its id, later reports and events EDIT that message. Deleted? -> a new one is posted.
-- The id is kept per webhook URL in a file, so reloads / rejoins keep editing the same message.
local MSG_FILE = "Pollenix_webhook_msg.json"
local function baseUrl(url) return (tostring(url):gsub("%?.*$", "")) end
local function urlQuery(url) return tostring(url):match("%?(.*)$") end
local function loadMsg(url)
    local ok, t = pcall(function() return HttpService:JSONDecode(readfile(MSG_FILE)) end)
    if ok and type(t) == "table" and t.url == baseUrl(url) then return t.id end
end
local function saveMsg(url, id)
    pcall(writefile, MSG_FILE, HttpService:JSONEncode({ url = baseUrl(url), id = id }))
end
W.messageId = function() return loadMsg(Cfg.flags.wh_url or "") end
local function deliver(url, body)
    if Cfg.flags.wh_edit == false then return post(url, body) end
    local q = urlQuery(url)
    local id = loadMsg(url)
    if id then
        local edit = baseUrl(url) .. "/messages/" .. id .. (q and ("?" .. q) or "")
        local good, code = post(edit, { content = body.content, embeds = body.embeds }, "PATCH")
        if good then return true end
        if code ~= 404 then return false end         -- message deleted: post a new one below
    end
    local good = post(baseUrl(url) .. "?wait=true" .. (q and ("&" .. q) or ""), body)
    if good and W.lastRes and W.lastRes.Body then
        local ok, m = pcall(HttpService.JSONDecode, HttpService, W.lastRes.Body)
        if ok and type(m) == "table" and m.id then saveMsg(url, tostring(m.id)) end
    end
    return good
end

-- events (boss kill, blender done, quest done...) are written INTO the live message: newest first, last 8
local function evList()
    local g = getgenv and getgenv() or {}
    g.PollenixWhEvents = g.PollenixWhEvents or {}
    return g.PollenixWhEvents
end

local function short(n)
    n = tonumber(n); if not n then return nil end
    if n < 0 then return "-" .. short(-n) end   -- the graph title showed "+-871712838183" (spent honey)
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
            title = { display = true, text = "Honey - last " .. math.floor((hist[#hist][1] - hist[first][1]) / 360 + 0.5) / 10 .. " h  (" .. (made >= 0 and "+" or "") .. short(made) .. ")", fontColor = "#eee" },
            legend = { display = false },
            scales = { xAxes = { { ticks = { fontColor = "#bbb", maxTicksLimit = 8 } } },
                yAxes = { { ticks = { fontColor = "#bbb" }, scaleLabel = { display = unit ~= "", labelString = unit, fontColor = "#bbb" } } } },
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

-- inventory snapshot for "Item Changes" (what you got / used since the last report, like Macroware)
local lastItems
local function itemSnapshot()
    local st = Hive.stats(5)
    local eggs = st and st.Eggs
    if type(eggs) ~= "table" then return nil end
    local t = {}
    for k, v in pairs(eggs) do if tonumber(v) then t[tostring(k)] = tonumber(v) end end
    return t
end
local function hms(sec)
    sec = math.max(0, math.floor(sec or 0))
    return ("%02d:%02d:%02d"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60)
end
local function code(v) return "`" .. tostring(v) .. "`" end

-- the report: embed fields laid out like Macroware's "Honey Update" (session / current / rates side by side,
-- planters, nectars, item changes in a code block) + the honey graph
function W.send(title, extraLines, keepItems)
    local f = Cfg.flags
    local cur, cap = S.pollen()
    local honey = S.honey()
    local okS, St = pcall(req, "sessionstats")
    local sess = okS and St and St.session
    local base, dt = hBase, hBaseT and (os.clock() - hBaseT) or 0
    if sess and sess.startHoney and sess.start then base, dt = sess.startHoney, os.time() - sess.start end
    local st = Hive.stats(30) or {}
    local daily
    for k, v in pairs(st) do local lk = tostring(k):lower(); if lk:find("daily") and lk:find("honey") and tonumber(v) then daily = tonumber(v) end end
    local total
    pcall(function() total = st.Totals and tonumber(st.Totals.Honey) end)
    local fields = {}
    local function add(name, lines, inline) if #lines > 0 then fields[#fields + 1] = { name = name, value = table.concat(lines, "\n"), inline = inline } end end
    -- session / current side by side
    local sessL = {}
    if honey and base then sessL[#sessL + 1] = "**Honey Gained:** " .. code(fmt(honey - base)) end
    sessL[#sessL + 1] = "**Uptime:** " .. code(hms(dt))
    add("\u{1F4CA} Session Stats", sessL, true)
    local curL = {}
    if total and f["whs_Show Total Honey"] ~= false then curL[#curL + 1] = "**Total Honey:** " .. code(fmt(total)) end
    if honey then curL[#curL + 1] = "**Current Honey:** " .. code(fmt(honey)) end
    if cur and cap then curL[#curL + 1] = "**Pollen:** " .. code(fmt(cur) .. " / " .. fmt(cap)) end
    add("\u{1F3E6} Current Stats", curL, true)
    local rateL = {}
    if honey and base and dt > 60 and f["whs_Show Honey Per Hour"] ~= false then rateL[#rateL + 1] = "**Hourly Avg:** " .. code(fmt((honey - base) / dt * 3600)) end
    if daily and f["whs_Show Daily Honey"] ~= false then rateL[#rateL + 1] = "**Daily Exact:** " .. code(fmt(daily)) end
    if f["whs_Show Balloon"] then
        local bp, part, bless = S.balloon()
        rateL[#rateL + 1] = "**Hive Balloon:** " .. code(part and (fmt(bp or 0) .. (bless and (" \u{2022} x" .. bless) or "")) or "none")
    end
    rateL[#rateL + 1] = "**Field:** " .. code(tostring(Cfg.field or "?"))
    add("\u{1F4C8} Honey Rates", rateL, false)
    if f["whs_Show Planters"] then
        local ok, mine = pcall(A.myPlanters)
        local pl = {}
        if ok and mine then for _, p in ipairs(mine) do pl[#pl + 1] = ("%s %s"):format(tostring(p.type), code(math.floor((p.growth or 0) * 1000 + 0.5) / 10 .. "%")) end end
        add("\u{1FAB4} Planters", #pl > 0 and pl or { "none" }, true)
    end
    local core = getgenv and getgenv().Pollenix
    if f["whs_Show Nectars"] and core and core.nectarLevels then
        local ok, lv = pcall(core.nectarLevels)
        local nl = {}
        if ok and lv then
            for _, n in ipairs({ "Comforting", "Motivating", "Satisfying", "Refreshing", "Invigorating" }) do
                if (lv[n] or 0) > 0 then nl[#nl + 1] = ("%s %s"):format(n:sub(1, 4), code(math.floor(lv[n]) .. "%")) end
            end
        end
        add("\u{1F33A} Nectars", #nl > 0 and nl or { "none" }, true)
    end
    if f["whs_Send Item Changes"] then
        local now = itemSnapshot()
        if now and lastItems then
            local ch = {}
            for k, v in pairs(now) do local d = v - (lastItems[k] or 0); if d ~= 0 then ch[#ch + 1] = { k, d } end end
            for k, v in pairs(lastItems) do if now[k] == nil and v ~= 0 then ch[#ch + 1] = { k, -v } end end
            table.sort(ch, function(x, y) return math.abs(x[2]) > math.abs(y[2]) end)
            local ls = {}
            for i = 1, math.min(25, #ch) do ls[#ls + 1] = ("%s: %s%d"):format(ch[i][1], ch[i][2] > 0 and "" or "", ch[i][2]) end
            add("\u{26CF}\u{FE0F} Item Changes", { #ls > 0 and ("```\n" .. table.concat(ls, "\n") .. "\n```") or "no changes" }, false)
        end
        if now and not keepItems then lastItems = now end
    end
    local evs = evList()
    if #evs > 0 and f.wh_edit ~= false then
        local ls = {}
        for i = #evs, math.max(1, #evs - 7), -1 do ls[#ls + 1] = "`" .. evs[i][1] .. "` " .. evs[i][2] end
        add("\u{1F514} Events", ls, false)
    end
    if extraLines then add("\u{2139}\u{FE0F} Info", extraLines, false) end
    local content
    if f.wh_ping and f.wh_userid and f.wh_userid ~= "" then content = "<@" .. tostring(f.wh_userid) .. ">" end
    local hex = (tostring(f.wh_color or "")):gsub("#", "")
    local color = tonumber(hex, 16) or 16755370
    return deliver(f.wh_url, {
        username = "Pollenix",
        content = content,
        embeds = { {
            title = (f.wh_edit ~= false and "\u{1F36F} Honey Update") or title or "\u{1F36F} Honey Update",
            description = (title == nil or f.wh_edit ~= false) and ("**" .. plr.Name .. "**") or nil,
            fields = fields,
            color = color,
            footer = { text = "Pollenix \u{2022} " .. os.date("%d.%m.%Y %H:%M") },
            image = (f["whs_Show Graph"] ~= false and (title == nil or f.wh_edit ~= false)) and (function() local ok, u = pcall(graphUrl); return ok and u and { url = u } or nil end)() or nil,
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
            -- right behind the Honey Update: ask the SSB bot for the StatMonitor image of the same period
            -- (it renders it on the PC and posts it through this webhook), so both arrive together
            pcall(function()
                local St = req("sessionstats")
                if St and St.ssbEvent then St.ssbEvent({ type = "statmonitor", hours = math.max(0.5, every / 3600), message_id = (Cfg.flags.wh_edit ~= false) and W.messageId() or nil }) end
            end)
        end
        task.wait(20)
    end
end)

-- test button (UI sets wh_test = true)
task.spawn(function()
    while (not getgenv or getgenv().PollenixSID == SID) do
        if Cfg.flags.wh_test then
            Cfg.flags.wh_test = false
            W.send("Pollenix — Test Webhook", { "Webhook is working (" .. os.date("%H:%M:%S") .. ").", "StatMonitor image from the SSB bot follows (if the bot runs)." })
            pcall(function()
                local St = req("sessionstats")
                if St and St.ssbEvent then St.ssbEvent({ type = "statmonitor", hours = 1, message_id = (Cfg.flags.wh_edit ~= false) and W.messageId() or nil }) end
            end)
        end
        task.wait(0.5)
    end
end)

-- event helper for other modules (quest/blender/badge complete, etc.)
-- events (boss kill, quest done, ...) go out whenever a URL is set and that event's switch is on -
-- the periodic report ("Send Webhook") doesn't have to be on for them
function W.event(text)
    local u = Cfg.flags.wh_url
    if not (u and u ~= "") then return end
    if Cfg.flags.wh_edit == false then return W.send(nil, { text }) end
    local evs = evList()
    evs[#evs + 1] = { os.date("%H:%M"), tostring(text) }
    while #evs > 20 do table.remove(evs, 1) end
    W.send(nil, nil, true)       -- rewrite the live message with the new event on top (item changes untouched)
end

return W
end
