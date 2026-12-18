-- sessionstats.lua — session honey stats, a heartbeat for the SSB watchdog, and farm resume after a rejoin
--
--   * Stats: honey this session, honey / hour (whole session and the last hour), honey / hour per field.
--     A session survives rejoins (Pollenix_session.json): a rejoin within 20 min continues the same session.
--   * Heartbeat: Pollenix_bridge/heartbeat.json every 20 s. The SSB bot's watchdog reads it; if it stops
--     (Roblox crashed / froze) or says "disconnected", the bot rejoins your private server.
--   * Resume: the farm's on/off state is remembered; after a rejoin the farm starts again by itself.
--   * Discord: every N minutes the stats go to the SSB bot (#ssb channel) as an event.
return function(req)
local SID = getgenv and getgenv().PollenixSID
local S, Cfg, Core = req("state"), req("config"), req("core")
local Move = req("movement")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")
local RS = game:GetService("ReplicatedStorage")
local DIR = "Pollenix_bridge"
-- Alt account in the same executor: set getgenv().PollenixAlt = true before loading. Its session, heartbeat
-- and StatMonitor files then get the player's name, so they don't mix with the main account's.
-- Every account but the main one (Pollenix_main.txt, see config.lua) tags its files with its name: an alt
-- running next to the main mixed its honey into the main's StatMonitor and heartbeat, and reset its session
-- (14.12.). The SSB watchdog reads the untagged heartbeat = the main account's.
local TAG = (getgenv and getgenv().PollenixAcctTag)
    or ((getgenv and getgenv().PollenixAlt) and ("_" .. game:GetService("Players").LocalPlayer.Name)) or ""
local SESSION_FILE = "Pollenix_session" .. TAG .. ".json"
local St = {}

local function alive() return not getgenv or getgenv().PollenixSID == SID end
local function honey()
    local h
    pcall(function() h = require(RS.ClientStatCache):Get().Honey end)
    return tonumber(h) or S.honey()
end
local function short(n)
    n = tonumber(n) or 0
    local neg = n < 0; n = math.abs(n)
    local u = { "", "K", "M", "B", "T", "Qa" }; local i = 1
    while n >= 1000 and i < #u do n = n / 1000; i = i + 1 end
    return (neg and "-" or "") .. (i == 1 and tostring(math.floor(n)) or string.format("%.2f%s", n, u[i]))
end
St.short = short
local function dur(s)
    s = math.max(0, math.floor(s))
    local h, m = math.floor(s / 3600), math.floor(s / 60) % 60
    return h > 0 and ("%dh %02dm"):format(h, m) or ("%dm"):format(m)
end
local function ensureDir() pcall(function() if not isfolder(DIR) then makefolder(DIR) end end) end

-- ===== session (continued across rejoins) =====
local sess
pcall(function()
    if isfile(SESSION_FILE) then
        local s = HttpService:JSONDecode(readfile(SESSION_FILE))
        if type(s) == "table" and tonumber(s.last) and os.time() - s.last < 1200 then sess = s end
    end
end)
local h0
for _ = 1, 5 do h0 = honey(); if h0 then break end task.wait(1) end
if sess and h0 and tonumber(sess.honeyNow) then
    -- honey made while we were away (offline / rejoining) is not counted as farmed
    -- (a reload of the script in the same server is not a rejoin - the counter showed 60 "rejoins" in a day of
    -- testing - and the honey made since the last save there was farmed)
    if sess.job ~= game.JobId then
        sess.startHoney = (tonumber(sess.startHoney) or h0) + (h0 - sess.honeyNow)
        sess.rejoins = (tonumber(sess.rejoins) or 0) + 1
    end
else
    sess = { start = os.time(), startHoney = h0 or 0, fields = {}, rejoins = 0, farmSecs = 0 }
end
sess.fields = type(sess.fields) == "table" and sess.fields or {}
sess.job = game.JobId
-- honey history for the webhook graph: one point every 5 min, last 24 h (kept across rejoins)
sess.hist = type(sess.hist) == "table" and sess.hist or {}
if h0 then table.insert(sess.hist, { os.time(), h0 }) end
function St.history() return sess.hist end
St.session = sess
local Report = req("nightreport")
sess.timing = sess.timing or Report.new("session")
local account = game:GetService("Players").LocalPlayer.Name
local nightPath = DIR .. "/overnight_" .. account
local night, previous, prior
pcall(function()
    if isfile(nightPath .. ".json") then
        local state = HttpService:JSONDecode(readfile(nightPath .. ".json"))
        if state.account == account then night, previous, prior = state.night, state.previous, state.prior end
    end
end)
function St.overnight()
    return night and Report.lines(night,account,short) or {"Recording starts at 22:00."}
end
-- honey made this session: honey now minus the start, spending left out (buying gear / Royal Jelly does
-- not make the farm look slower: every drop of honey goes to sess.spent and moves the start down)
local function madeNow(hn) return (hn or 0) - (sess.startHoney or hn or 0) end
local samples = { { t = os.time(), m = madeNow(h0) } }   -- one per minute, last hour

local function currentField()
    local C = Core.Combat or {}
    if not Core.running or Core.converting or Core.paused or C.busy then return nil end
    if Move.travelGen then return nil end
    return Core.targetField
end

function St.lines()
    local now, hn = os.time(), honey() or 0
    local made = hn - (sess.startHoney or hn)
    local secs = now - sess.start
    local lines = {}
    lines[#lines + 1] = ("Session: %s, +%s honey%s"):format(dur(secs), short(made),
        (sess.rejoins or 0) > 0 and (" (" .. sess.rejoins .. " rejoin" .. (sess.rejoins > 1 and "s" or "") .. ")") or "")
    local perH = secs > 60 and made / secs * 3600 or 0
    local first = samples[1]
    local lastH = (now - first.t) > 120 and (made - first.m) / (now - first.t) * 3600 or nil
    lines[#lines + 1] = ("Honey / hour: %s session%s"):format(short(perH), lastH and (" · " .. short(lastH) .. " last hour") or "")
    local list = {}
    for name, f in pairs(sess.fields) do
        if (f.secs or 0) >= 60 then list[#list + 1] = { name = name, rate = (f.honey or 0) / f.secs * 3600, secs = f.secs } end
    end
    table.sort(list, function(a, b) return a.rate > b.rate end)
    for i = 1, math.min(3, #list) do
        local f = list[i]
        lines[#lines + 1] = ("%s %s: %s/h (%s)"):format(i == 1 and "Best field" or "Field", f.name, short(f.rate), dur(f.secs))
    end
    if (tonumber(sess.spent) or 0) > 0 then lines[#lines + 1] = "Honey spent: " .. short(sess.spent) end
    lines[#lines + 1] = "Honey now: " .. short(hn)
    lines[#lines+1] = Report.split(sess.timing)
    local d = Core.fieldMotion
    lines[#lines+1] = ("Recovery attempts %d / Skipped drops %d (this load)"):format(d.attempts,d.skipped)
    if d.last then lines[#lines+1] = d.last end
    return lines
end

function St.reset()
    sess.timing = Report.new("session")
    local hn = honey() or 0
    sess.start, sess.startHoney, sess.fields, sess.rejoins, sess.hist, sess.spent = os.time(), hn, {}, 0, { { os.time(), hn } }, 0
    samples = { { t = os.time(), m = 0 } }
end

-- ===== disconnect detection (the error dialog "Disconnected / kicked ...") =====
local disconnected = false
pcall(function()
    GuiService.ErrorMessageChanged:Connect(function(msg)
        if msg and #tostring(msg) > 0 then disconnected = tostring(msg) end
    end)
end)

local function ssbEvent(ev)
    ensureDir()
    ev.game = ev.game or "Bee Swarm Simulator"
    ev.t = os.time()
    local line = HttpService:JSONEncode(ev) .. "\n"
    pcall(function()
        local p = DIR .. "/ssb_events.txt"
        if appendfile and isfile(p) then appendfile(p, line)
        else writefile(p, ((isfile(p) and readfile(p)) or "") .. line) end
    end)
end
St.ssbEvent = ssbEvent

local function saveNight()
    ensureDir()
    writefile(nightPath .. ".json", HttpService:JSONEncode({account=account,night=night,previous=previous,prior=prior}))
    writefile(nightPath .. ".txt",table.concat(St.overnight(),"\n"))
end
local function overnightTick(now,hn,states,tick)
    local day = Report.window(now)
    if night and night.day ~= day and not night.finished then
        Report.flush(night)
        night.finished = true
        saveNight()
        if Cfg.flags.overnightDiscord and not day then
            ssbEvent({type="stats", game="Vesper | "..account, lines=St.overnight()})
        end
    end
    if not day then return end
    if not night or night.day ~= day then
        night, prior = Report.rollover(day, night, prior)
        previous = nil
    end
    local motion = Core.fieldMotion
    local sample = {t=now, job=game.JobId, sid=SID, honey=hn, pollen=S.pollen(), attempts=motion.attempts, skipped=motion.skipped,
        kills=Core.Combat.bossKills or 0, stock=Report.snapshot((req("hive").stats(5) or {}).Eggs)}
    Report.observe(night,states,sample,previous)
    previous = sample
    local f = Cfg.flags
    if f.itemGoalOn and f.itemGoal then
        local goals = req("itemgoals")
        night.goal = f.itemGoal .. " / " .. tostring(goals.status)
        if tick % 6 == 1 or night.lastGoal ~= f.itemGoal then
            night.lastGoal, night.progress = f.itemGoal, nil
            local ok, r = pcall(goals.requirements,f.itemGoal,f.itemGoalQty)
            if ok and r then
                local score, count = 0,0
                for _,it in ipairs(r.items) do
                    if it.need>0 then score+=math.min(1,it.have/it.need); count+=1 end
                end
                if count>0 then night.progress=math.floor(100*score/count) end
            end
        end
        if night.progress then night.goal ..= (" / ingredients %d%%"):format(night.progress) end
    elseif night.lastGoal then
        night.goal = night.lastGoal .. " / " .. tostring(req("itemgoals").status)
    end
    if tick == 1 or tick%2 == 0 then saveNight() end
end

-- ===== resume the farm after a rejoin =====
task.delay(12, function()
    if alive() and Cfg.flags.resumefarm ~= false and Cfg.flags._farmWasOn and Core.farmOn == nil and not Core.stopped then
        pcall(Core.toggle, true)
    end
end)

-- ===== StatMonitor log for the SSB bot's dashboard image (one line every 10 s, last 24 h) =====
-- t,honey,pollen,capacity,state,COM,MOT,SAT,REF,INV,kills,buffs,activity
-- The final column holds ten one-second samples. Keep older column positions intact.
local LOG = DIR .. "/stats_log" .. TAG .. ".csv"
local necCache, necAt, logLines = { 0, 0, 0, 0, 0 }, 0, 0
local function fieldOf(pos)
    local fz = workspace:FindFirstChild("FlowerZones")
    for _, z in ipairs(fz and fz:GetChildren() or {}) do
        if z:IsA("BasePart") and math.abs(pos.X - z.Position.X) <= z.Size.X / 2 + 4 and math.abs(pos.Z - z.Position.Z) <= z.Size.Z / 2 + 4 then return z.Name end
    end
end
-- active buffs (for the StatMonitor's BUFF UPTIME panel): the buff tiles at the top of the screen, matched by
-- icon id against the game's Buffs module; stacks = the tile's "xN" (1 without a number). Any field's
-- "<field> Boost" counts as "Field Boost". Written as name=stacks|name=stacks...
local BUFFS = { "Haste", "Focus", "Bomb Combo", "Balloon Aura", "Inspire", "Melody", "Precision", "Baby Love",
    "Blue Boost", "Red Boost", "White Boost", "Super Smoothie", "Stinger", "Pop Star Aura", "Scorching Star Aura",
    "Gummy Star Aura", "Guiding Star Aura" }
local buffIcons
local function buffString()
    if not buffIcons then
        buffIcons = {}
        pcall(function()
            local B = require(game:GetService("ReplicatedStorage").Buffs)
            local st = require(game:GetService("ReplicatedStorage").ClientStatCache):Get()
            local function add(name, as)
                local ok, t = pcall(B.Get, name, st)
                local id = ok and type(t) == "table" and tostring(t.Icon or ""):match("%d+$")
                if id then buffIcons[id] = as or name end
            end
            for _, n in ipairs(BUFFS) do add(n) end
            for _, f in ipairs(workspace.FlowerZones:GetChildren()) do add(f.Name .. " Boost", "Field Boost") end
        end)
    end
    local have = {}
    pcall(function()
        local sg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
        for _, tg in ipairs(sg and sg:GetChildren() or {}) do
            if tg.Name == "TileGrid" then
                for _, t in ipairs(tg:GetChildren()) do
                    local icon = t:FindFirstChild("Icon", true)
                    local name = icon and buffIcons[tostring(icon.Image):match("%d+$") or ""]
                    if name then
                        local n = 1
                        for _, d in ipairs(t:GetDescendants()) do
                            if d:IsA("TextLabel") then n = tonumber((d.Text or ""):match("^x(%d+)")) or n end
                        end
                        have[name] = math.max(have[name] or 0, n)
                    end
                end
            end
        end
    end)
    local parts = {}
    for name, n in pairs(have) do parts[#parts + 1] = name:gsub(" ", "") .. "=" .. n end
    table.sort(parts)
    return table.concat(parts, "|")
end

local function activity()
    -- Combat owns the whole encounter, including its own flights. Ordinary
    -- trips to the hive start after Core.converting is set, so check travel first.
    if Core.Combat and Core.Combat.busy then return "B" end
    if Move.travelGen and Move.travelGen == Move._gen and not Move.stopped then return "T" end
    if Core.converting then return "C" end
    if not Core.running or Core.paused then return "O" end
    local p = S.position and S.position()
    local fb = Core._fieldBox
    local inField = p and fb and math.abs(p.X - fb[1].X) <= fb[2].X / 2 + 6 and math.abs(p.Z - fb[1].Z) <= fb[2].Z / 2 + 6
    return inField and "G" or "O"
end

local function statLog(now, hn, samples)
    local C = Core.Combat or {}
    local state = samples and samples:sub(-1) or activity()
    if os.clock() - necAt > 60 and Core.nectarLevels then
        necAt = os.clock()
        local ok, lv = pcall(Core.nectarLevels)
        if ok and type(lv) == "table" then
            necCache = { lv.Comforting or 0, lv.Motivating or 0, lv.Satisfying or 0, lv.Refreshing or 0, lv.Invigorating or 0 }
        end
    end
    local kills = 0
    for _, k in pairs(C.kills or {}) do kills = kills + (tonumber(k) or 0) end
    local cur, cap = 0, 1
    pcall(function() cur, cap = S.pollen() end)
    local line = table.concat({ now, string.format("%.0f", hn or 0), string.format("%.0f", cur or 0), string.format("%.0f", cap or 1),
        state, math.floor(necCache[1]), math.floor(necCache[2]), math.floor(necCache[3]), math.floor(necCache[4]),
        math.floor(necCache[5]), kills, buffString(), samples or "" }, ",") .. "\n"
    ensureDir()
    pcall(function()
        if appendfile and isfile(LOG) then appendfile(LOG, line) else writefile(LOG, ((isfile(LOG) and readfile(LOG)) or "") .. line) end
    end)
    logLines = logLines + 1
    if logLines % 360 == 0 then           -- hourly: keep the last 24 h
        pcall(function()
            local all = {}
            for l in readfile(LOG):gmatch("[^\n]+") do all[#all + 1] = l end
            if #all > 8640 then writefile(LOG, table.concat(all, "\n", #all - 8639, #all) .. "\n") end
        end)
    end
    if logLines % 6 == 1 then              -- once a minute: session info + planters for the dashboard
        pcall(function()
            local pls = {}
            local okP, mine = pcall(function() return req("actions").myPlanters() end)
            for _, pl in ipairs(okP and mine or {}) do
                pls[#pls + 1] = { type = tostring(pl.type), growth = pl.growth, field = pl.pos and fieldOf(pl.pos) or "" }
            end
            local okProfile, profile = pcall(function()
                local hive = req("hive")
                return req("accountprofile")(hive.stats(10) or {}, hive)
            end)
            if not okProfile then St.profileError = tostring(profile) else St.profileError = nil end
            writefile(DIR .. "/stats_extra" .. TAG .. ".json", HttpService:JSONEncode({
                start = sess.start, updated = now, rejoins = sess.rejoins or 0, player = account,
                profile = okProfile and profile or nil, planters = pls, ant = C.antHistory }))
        end)
    end
end
St.statLog = statLog

-- ===== main loop: field attribution (10 s), heartbeat (20 s), samples (60 s), Discord report =====
task.spawn(function()
    local lastH, lastField = honey() or 0, nil
    local tick, lastReport = 0, os.time()
    task.wait(15)   -- the resume above must happen before we start writing _farmWasOn
    while alive() do
        -- Short trips can start and finish between two CSV writes. Sample
        -- without extra disk writes, and never let a failed sample stop heartbeats.
        local started, states = os.clock(), {}
        for i = 1, 10 do
            task.wait(math.max(0, started + i - os.clock()))
            if not alive() then return end
            local ok, state = pcall(activity)
            states[i] = ok and state or "O"
        end
        tick = tick + 1
        local now, hn = os.time(), honey()
        if hn then
            local f = currentField()
            if f then
                lastField = f
                local rec = sess.fields[f] or { honey = 0, secs = 0 }
                rec.secs = rec.secs + 10
                sess.fields[f] = rec
            end
            -- honey arrives while converting: give it to the field the pollen came from
            local d = hn - lastH
            if d > 0 and lastField and sess.fields[lastField] then
                sess.fields[lastField].honey = (sess.fields[lastField].honey or 0) + d
            elseif d < 0 then
                -- honey only goes down by spending it
                sess.spent = (tonumber(sess.spent) or 0) - d
                sess.startHoney = (sess.startHoney or hn) + d
            end
            lastH = hn
        end
        local sequence = table.concat(states)
        Report.activity(sess.timing,sequence)
        if hn then
            pcall(statLog, now, hn, sequence)
            local ok,err = pcall(overnightTick,now,hn,sequence,tick)
            St.reportError = not ok and tostring(err) or nil
        end
        if tick % 6 == 0 and hn then
            samples[#samples + 1] = { t = now, m = madeNow(hn) }
            while #samples > 61 do table.remove(samples, 1) end
        end
        if tick % 30 == 0 and hn then
            table.insert(sess.hist, { now, hn })
            while #sess.hist > 288 do table.remove(sess.hist, 1) end
        end
        if tick % 2 == 0 then
            Cfg.flags._farmWasOn = Core.farmOn == true
            sess.last, sess.honeyNow = now, hn or sess.honeyNow
            pcall(function() writefile(SESSION_FILE, HttpService:JSONEncode(sess)) end)
            ensureDir()
            pcall(function()
                writefile(DIR .. "/heartbeat" .. TAG .. ".json", HttpService:JSONEncode({
                    t = now, game = "Bee Swarm Simulator", place = game.PlaceId, job = game.JobId,
                    farm = Core.farmOn == true, name = game:GetService("Players").LocalPlayer.Name,
                    user = game:GetService("Players").LocalPlayer.UserId,
                    honey = hn, disconnected = disconnected or false,
                }))
            end)
        end
        local every = math.max(5, tonumber(Cfg.flags.statsEvery) or 60) * 60
        if Cfg.flags.statsDiscord and now - lastReport >= every then
            lastReport = now
            ssbEvent({ type = "stats", lines = St.lines() })
        end
    end
end)

return St
end
