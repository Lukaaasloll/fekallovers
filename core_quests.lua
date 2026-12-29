-- core_quests.lua — quests: accept + claim per pool, read the open tasks and do them (fields, mobs, items, goo)
-- (split out of core.lua; shares the core's state and helpers through ctx, see the end of core.lua)
return function(req) return function(ctx)
local Hive, A, loop, SID, Cfg, NPCS, Core, hookEvent, Robo, S = ctx.Hive, ctx.A, ctx.loop, ctx.SID, ctx.Cfg, ctx.NPCS, ctx.Core, ctx.hookEvent, ctx.Robo, ctx.S

-- (Royal Jelly / Gifted Basic / Mutations / Feed now live in hive.lua)

-- Quests: accept + claim (captured flow: npcState Start -> GiveQuestFromPool -> CompleteQuestFromPool)
local REPEAT_NPCS = { "Polar Bear", "Bucko Bee", "Riley Bee", "Honey Bee" } -- repeatable quest givers
local isRepeat = {} for _, n in ipairs(REPEAT_NPCS) do isRepeat[n] = true end
-- quests are turned in / taken per POOL, not per NPC: "Black Bear" (story) and "Black Bear 2"
-- (repeatable after the story), "Polar Bear", "Bucko Bee", ... (captured: CompleteQuestFromPool
-- ("Black Bear 2") / GiveQuestFromPool("Black Bear 2"); works from anywhere, no dialogue needed).
-- The pool names come from stats.Quests.PoolTimers / PoolLastQuests.
local function poolsFor(npc)
    local out, seen = {}, {}
    local st = Hive.stats(60)
    local q = st and st.Quests
    for _, t in ipairs({ q and q.PoolTimers, q and q.PoolLastQuests }) do
        if type(t) == "table" then
            for name in pairs(t) do
                name = tostring(name)
                if (name == npc or name:sub(1, #npc + 1) == npc .. " ") and not seen[name] then
                    seen[name] = true; out[#out + 1] = name
                end
            end
        end
    end
    if #out == 0 then out[1] = npc end
    table.sort(out, function(a, b) return #a > #b end)   -- "Black Bear 2" before "Black Bear"
    return out
end
local function doQuest(npc)
    for _, pool in ipairs(poolsFor(npc)) do
        pcall(A.completeQuest, pool)     -- turn in if the current one is done
        task.wait(0.3)
        pcall(A.getQuest, pool)          -- take the next one
        task.wait(0.3)
    end
end
-- Story quests (Sunflower Start -> Dandelion Deed -> Pollen Fetcher ...): not in a pool, the NPC dialogue
-- gives them by name (Events.GiveQuest / CompleteQuest, verified 14.12.: the server refuses one whose
-- requirements aren't met). Taking only pool quests skipped the whole story line - a new account got
-- "Black Bear: Any Pollen" (2,000,000 pollen) instead of the next story quest.
local QMod
local storyCache = {}
local function storyFor(npc)
    if storyCache[npc] then return storyCache[npc] end
    local list = {}
    pcall(function()
        QMod = QMod or require(game:GetService("ReplicatedStorage"):WaitForChild("Quests", 5))
        for _, q in pairs(QMod:GetAllQuests()) do
            if type(q) == "table" and q.NPC == npc and not q.Repeatable and not q.Pool then
                local event = false
                for _, r in ipairs(q.Requirements or {}) do if r.Type == "Before Deadline" then event = true end end
                if not event then list[#list + 1] = q end
            end
        end
    end)
    table.sort(list, function(a, b) return (a.ID or 0) < (b.ID or 0) end)
    storyCache[npc] = list
    return list
end
local function doStory(npc)
    local st = Hive.stats(0)
    local qs = st and st.Quests
    if not (qs and QMod ~= false) then return end
    local done, active = {}, {}
    for _, n in pairs(qs.Completed or {}) do done[tostring(n)] = true end
    for _, a in ipairs(qs.Active or {}) do active[a.Name] = true end
    local busy = false
    for _, q in ipairs(storyFor(npc)) do
        if active[q.Name] then
            busy = true
            local ok, can = pcall(function() return QMod:CanComplete(q.Name, st) end)
            if ok and can then pcall(A.completeStory, q.Name); done[q.Name] = true; busy = false; task.wait(0.5) end
        end
    end
    if busy then return end
    -- the next one: the first not done whose "Completed Quests" are all done (the server checks the rest)
    for _, q in ipairs(storyFor(npc)) do
        if not done[q.Name] and not active[q.Name] then
            local ready = true
            for _, r in ipairs(q.Requirements or {}) do
                if r.Type == "Completed Quests" then
                    for _, need in ipairs(r.Quests or {}) do if not done[need] then ready = false end end
                end
            end
            if ready then pcall(A.giveStory, q.Name); return end
        end
    end
end
-- Beesmas 2026: every character's "...Xmas26" quest (a deadline in the future, unlocks its Beesmas machine) and
-- the Bee Bear 2026 chain (BeeBear26_1, _2, ...). Event quests are skipped by doStory on purpose (old seasons stay
-- in the list), so they get their own pass: hand in what is done, take what is open. The server refuses one whose
-- requirements (Have Flags, items) aren't met - each name is retried at most every 10 min.
local function isBeesmasQuest(q, now)
    if type(q) ~= "table" or q.Repeatable or q.Pool then return false end
    if tostring(q.NPC or "") == "Bee Bear 2026" then return true end
    for _, r in ipairs(q.Requirements or {}) do
        if type(r) == "table" and r.Type == "Before Deadline" and (tonumber(r.Deadline) or 0) > now
            and tostring(q.Name):find("Xmas26", 1, true) then return true end
    end
    return false
end
Core.isBeesmasQuest = isBeesmasQuest
local beesmasTried = {}
local function doBeesmas()
    local st = Hive.stats(0)
    local qs = st and st.Quests
    if not qs then return end
    QMod = QMod or require(game:GetService("ReplicatedStorage"):WaitForChild("Quests", 5))
    local now = os.time()
    local done, active = {}, {}
    for _, n in pairs(qs.Completed or {}) do done[tostring(n)] = true end
    for _, a in ipairs(qs.Active or {}) do active[a.Name] = true end
    local list = {}
    for _, q in pairs(QMod:GetAllQuests()) do
        if isBeesmasQuest(q, now) then list[#list + 1] = q end
    end
    table.sort(list, function(a, b) return (a.ID or 0) < (b.ID or 0) end)
    local nOpen, nDone = 0, 0
    for _, q in ipairs(list) do
        if active[q.Name] then nOpen += 1 elseif done[q.Name] then nDone += 1 end
    end
    Core.beesmasQuests = ("%d quests open, %d done"):format(nOpen, nDone)
    for _, q in ipairs(list) do
        if active[q.Name] then
            local ok, can = pcall(function() return QMod:CanComplete(q.Name, st) end)
            if ok and can then pcall(A.completeStory, q.Name); done[q.Name] = true; task.wait(0.5) end
        end
    end
    for _, q in ipairs(list) do
        if not done[q.Name] and not active[q.Name] and now - (beesmasTried[q.Name] or 0) >= 600 then
            local ready = true
            for _, r in ipairs(q.Requirements or {}) do
                if r.Type == "Completed Quests" then
                    for _, need in ipairs(r.Quests or {}) do if not done[need] then ready = false end end
                end
            end
            if ready then
                beesmasTried[q.Name] = now
                pcall(A.giveStory, q.Name)
                task.wait(0.5)
            end
        end
    end
end
loop(function()
    while (not getgenv or getgenv().AstraSID == SID) do
        if Cfg.flags.beesmasquests ~= false then pcall(doBeesmas) end
        task.wait(30)
    end
end)

loop(function()
    while (not getgenv or getgenv().AstraSID == SID) do
        if Cfg.flags.autoquests then
            for _, npc in ipairs(NPCS) do
                -- repeatable givers are handled ONLY by the Auto Repeatable Quests loop below
                if not isRepeat[npc] and (Cfg.flags.acceptall or Cfg.flags["quest_" .. npc]) then
                    pcall(doStory, npc)
                    doQuest(npc)
                end
            end
            -- Dapper Bear quests usually need a beequip bought — do it with the Dapper quest
            -- (throttled, so enabling the quest doesn't drain honey every cycle)
            if (Cfg.flags.acceptall or Cfg.flags["quest_Dapper Bear"])
                and os.clock() - (Core._lastDapperBuy or 0) > 600 then
                pcall(A.buy, Cfg.flags.dapperBundle or "Dapper Bundle 2", 1, "Bundle")
                Core._lastDapperBuy = os.clock()
            end
        end
        if Cfg.flags.repeatquests then
            for _, npc in ipairs(REPEAT_NPCS) do doQuest(npc) end -- keep re-accepting repeatables
        end
        task.wait(15)
    end
end)

-- ===== Quest tasks: read the open quest's current task and do what it needs =====
-- (ported from beecon: PlayerGui.ScreenGui.Menus.Children.Quests.Content.Frame; a task
-- is finished when its TaskBar has a "BarColorChange"; text is in "Description")
-- the quest list only exists while the Quests menu is open: if it's closed, open it for a moment
-- (fire the "Quests Tab" button like a click), read it, close it again; cached for 20 s
local questCache, questCacheAt = nil, -1e9
function Core.refreshQuestPlan() questCache=nil;questCacheAt=-1e9 end
local AntPlan = req("challengeplan")
local function questFrame()
    local sg = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
    local ok, frame = pcall(function() return sg.Menus.Children.Quests.Content.Frame end)
    if ok and frame then return frame, false end
    local tab = sg and sg:FindFirstChild("Menus") and sg.Menus:FindFirstChild("ChildTabs") and sg.Menus.ChildTabs:FindFirstChild("Quests Tab")
    if not (tab and getconnections) then return nil end
    for _, c in ipairs(getconnections(tab.MouseButton1Click)) do pcall(function() c:Fire() end) end
    for _ = 1, 15 do
        task.wait(0.1)
        ok, frame = pcall(function() return sg.Menus.Children.Quests.Content.Frame end)
        if ok and frame then return frame, tab end
    end
    return nil
end
local questTasksRaw
-- PRIMARY source: the game's own quest module + player stats (no GUI needed, works right
-- after joining). ReplicatedStorage.Quests:Get(name) = quest definition (Tasks with
-- Description/Zone/Color/MonsterType), :Progress(name, stats) = {{fraction, have, need}, ...}
local QuestMod
local QuestPlan = req("questplan")
local AnomalyPlan=req("anomalyplan")
Core.awaitQuestField = QuestPlan.awaitField
local function questWantedName(title)
    local f = Cfg.flags
    local beesmas = f.beesmasquests ~= false and (title:find("Xmas26", 1, true) or title:find("Bee Bear 2026", 1, true))
    -- Auto Quest off: only the Beesmas quests steer the farm (asked for 26.12: "why doesn't it farm the fields
    -- the quests need" - Beesmas Quests is on by default, Auto Quest isn't)
    if not (f.autoquests or f.repeatquests) then return beesmas and true or false end
    if f.acceptall or beesmas then return true end
    for _, npc in ipairs(NPCS) do
        if f["quest_" .. npc] and title:find(npc, 1, true) then return true end
    end
    for _, npc in ipairs({ "Polar Bear", "Bucko Bee", "Riley Bee", "Honey Bee" }) do
        if f.repeatquests and title:find(npc, 1, true) then return true end
    end
    return false
end
local function questTasksData()
    if not QuestMod then
        local ok, m = pcall(require, game:GetService("ReplicatedStorage"):WaitForChild("Quests", 5))
        if not ok or type(m) ~= "table" then return nil end
        QuestMod = m
    end
    local ok, st = pcall(A.getStats)
    if not ok or type(st) ~= "table" or type(st.Quests) ~= "table" then return nil end
    local out, prioOut, cost = {}, {}, {}
    local sources,prioSources={},{}
    local f_prio = Cfg.flags.questNPC
    -- quest turned in = it left the Active list (webhook "Send on quest complete")
    local nowActive = {}
    for _, act in ipairs(st.Quests.Active or {}) do nowActive[act.Name] = true end
    if Core._prevActive then
        for name in pairs(Core._prevActive) do
            if not nowActive[name] then hookEvent("Send on quest complete", "Quest completed: " .. tostring(name)) end
        end
    end
    Core._prevActive = nowActive
    for _, act in ipairs(st.Quests.Active or {}) do
        local name = act.Name
        local okd, def = pcall(QuestMod.Get, QuestMod, name)
        if okd and QuestPlan.available(def, os.time()) then
            local title = tostring(def.NPC or "") .. " " .. tostring(def.Pool or "") .. " " .. tostring(name)
            -- the Bee Bear 2026 chain goes first: short tasks that unlock the next Beesmas quests (asked 26.12: it
            -- farmed 4B white pollen for a big quest while "25 tokens in the Clover Field" waited)
            local prio = (f_prio and title:find(f_prio, 1, true))
                or (Cfg.flags.beesmasquests ~= false and title:find("Bee Bear 2026", 1, true))
            if questWantedName(title) then
                local tasks = QuestPlan.tasks(def, st)
                if not tasks then continue end
                local okp, prog = pcall(QuestMod.Progress, QuestMod, name, st)
                for i, t in ipairs(tasks) do
                    if type(t) ~= "table" then continue end
                    local p = okp and type(prog) == "table" and type(prog[i]) == "table" and prog[i]
                    local done = p and (tonumber(p[1]) or 0) >= 1
                    if not done then
                        local desc = QuestPlan.description(QuestMod,t,st,p)
                        if desc then
                            local into = prio and prioOut or out
                            into[#into + 1] = desc
                            local labels=prio and prioSources or sources
                            labels[#labels+1]={id=name,title=type(def.DisplayName)=="string" and def.DisplayName or name,
                                npc=def.NPC,task=desc,index=i,have=p and tonumber(p[2]),need=p and tonumber(p[3])}
                            local c = QuestPlan.cost(desc, t, p)
                            if c and (not cost[desc] or c < cost[desc]) then cost[desc] = c end
                        end
                    end
                end
            end
        end
    end
    -- Auto Quest Priority: the chosen NPC's tasks come first (the farm picks the first task it can do)
    prioOut.preferred = #prioOut
    for i, d in ipairs(out) do prioOut[#prioOut + 1] = d;prioSources[#prioSources+1]=sources[i] end
    prioOut.cost = cost
    prioOut.sources=prioSources
    return prioOut
end
local UNFARMABLE = { "hive combo", "anomal", "bamboo shoot", "sunflower beam", "bramble", "rosebud", " lob",
    "deliver", "catalog", "sticker", "mutation", "rocket launcher", "damage", "rune", "slot swapper", "challenge", " quests" }
local function questTasks()
    if os.clock() - questCacheAt < 8 and questCache then return questCache end
    local out = questTasksData()
    if not out then
        -- fallback: read the Quests menu (opened for a moment if it's closed)
        local frame, openedBy = questFrame()
        out = frame and questTasksRaw(frame) or {}
        if openedBy then
            for _, c in ipairs(getconnections(openedBy.MouseButton1Click)) do pcall(function() c:Fire() end) end
        end
    end
    questCache, questCacheAt = out, os.clock()
    return out
end
function questTasksRaw(frame)
    local out = {sources={}}
    local questWanted = questWantedName
    for _, tb in ipairs(frame:GetDescendants()) do
        if tb.Name == "TitleBar" and questWanted(tostring(tb.Text)) then
            -- QuestBox > TitleBarBG > TitleBar, and QuestBox > TaskBar > FillBar / Description
            local box = tb:FindFirstAncestor("QuestBox") or tb.Parent.Parent
            for _, bar in ipairs(box:GetDescendants()) do
                if bar.Name == "TaskBar" then
                    local done, desc = false, nil
                    for _, x in ipairs(bar:GetDescendants()) do
                        if x.Name == "BarColorChange" then done = true end
                        if x.Name == "Description" and x:IsA("TextLabel") then desc = x.Text end
                    end
                    if desc and not done then out[#out + 1] = desc;out.sources[#out.sources+1]={id=tb.Text,title=tb.Text,task=desc} end
                end
            end
        end
    end
    return out
end

local BIG_HIVE = { blue = "Pine Tree Forest", red = "Pepper Patch", white = "Coconut Field" }
-- only fields your bee count has unlocked: a new account (3 bees) walked to Pepper Patch (35-bee zone) for a
-- "Collect red pollen" story quest and got stuck at the gate (14.12.)
local Prog
local function beesNow() Prog = Prog or req("progression"); return Prog.beeCount() end
local function bestFor(colour)
    local set = Cfg.flags["best" .. colour:sub(1, 1):upper() .. colour:sub(2)]
    Prog = Prog or req("progression")
    local bees = beesNow()
    if set and (Prog.fieldNeeds(set) or 0) <= bees then return set end
    local r = Prog.rank(colour, bees)
    return (r[1] and r[1][1]) or (bees >= 35 and BIG_HIVE[colour]) or nil
end
local function fieldForTask(desc)
    local zones = workspace:FindFirstChild("FlowerZones")
    if zones then
        for _, z in ipairs(zones:GetChildren()) do
            if desc:find(z.Name, 1, true) then
                -- Hive Hub fields (Red/Blue/White/Mixed Brick, Hub Field) sit ~47,000 studs away in
                -- the Hive Hub: not reachable by flying, so that task is skipped
                if z:IsA("BasePart") and (math.abs(z.Position.X) > 5000 or math.abs(z.Position.Z) > 5000) then
                    return nil, "unreachable"
                end
                Prog = Prog or req("progression")
                local need = Prog.fieldNeeds(z.Name)
                if need and need > beesNow() then return nil, "locked" end
                return z.Name
            end
        end
    end
    local d = desc:lower()
    if d:find("%f[%a]blue%f[%A]") then return bestFor("blue"),nil,"Blue" end
    if d:find("%f[%a]red%f[%A]") then return bestFor("red"),nil,"Red" end
    if d:find("white") then return bestFor("white"),nil,"White" end
    if d:find("goo") or d:find("blueberr") or d:find("bomb") then return bestFor("blue") end
    if d:find("rage") or d:find("strawberr") then return bestFor("red") end
    return nil
end

local QUEST_MOBS = { "Ladybug", "Rhino Beetle", "Spider", "Mantis", "Scorpion", "Werewolf" }
local questOn = {}   -- flags we switched on for a quest (switched back off when not needed)
Core.questOn = questOn  -- (auto-save leaves these out)
Core.questUsed = QuestPlan.cooldowns(getgenv and getgenv().Astra)
local function questUse(fn, name)
    if getgenv and getgenv().AstraSID ~= SID then return end
    if QuestPlan.reserve(Core.questUsed,name) then pcall(fn, name) end
end
loop(function()
    while (not getgenv or getgenv().AstraSID == SID) do
        local f = Cfg.flags
        local want = {}
        local toolWant      -- "Collect 400,000 Pollen with the Pulsar": the collector that task needs
        local needsAnt = false
        local qField, gooField
        local anomalyGoals={}
        -- a Robo Bear Challenge round in progress takes priority over normal quests
        local robo = Robo.roundTasks and Robo.roundTasks()
        Core.roboRound = (robo and #robo > 0) or false
        if robo and #robo > 0 then
            Core.activeQuest=nil
            Core.questStatus = "Robo: " .. robo[1]
            for _, desc in ipairs(robo) do
                local d = desc:lower()
                if not qField and (d:find("pollen") or d:find("goo")) then qField = fieldForTask(desc) end
                for _, m in ipairs(QUEST_MOBS) do if d:find(m:lower(), 1, true) then want["mob_" .. m] = true end end
            end
            QuestPlan.publishField(Core,qField,nil,false)
        elseif f.autoquests or f.repeatquests or f.beesmasquests ~= false then
            local tasks = questTasks()
            for i,desc in ipairs(tasks) do
                local goal=AnomalyPlan.goal(desc,tasks.sources and tasks.sources[i])
                if goal then anomalyGoals[#anomalyGoals+1]=goal end
            end
            -- show a task the macro can actually work on first (pollen, mobs, feed, ...)
            local shown
            for _, desc in ipairs(tasks) do
                local d = desc:lower()
                if d:find("pollen") or d:find("defeat") or d:find("feed") or d:find("goo")
                    or d:find("wind shrine") or d:find("memory match") or d:find("use ") then shown = desc break end
            end
            Core.questStatus = shown or tasks[1] or "None"
            local goals = {}
            -- Auto Quest off: the list holds only Beesmas tasks (questWantedName), and their farmable kinds run
            -- without the Quests-page task toggles (HONZE2222 27.12: all off, so no quest field and no Auto
            -- Vicious for "Defeat 5 Vicious Bees"). Spending tasks (feed, items, shrine) still need their toggle.
            local onlyBeesmas = not (f.autoquests or f.repeatquests) and f.beesmasquests ~= false
            local function qt(name)
                return f["qtask_" .. name] or (onlyBeesmas and (name == "Collect Pollen" or name == "Defeat Monsters"
                    or name == "Farm Blooms" or name == "Collect Goo"))
            end
            for i, desc in ipairs(tasks) do
                local d = desc:lower()
                local goo = d:find("goo from",1,true) or d:find("goo in",1,true) or d:match("^collect [%d,]+ goo")
                -- tasks farming can't finish must never pick the field (with easiest-first a "Discover the Goo Unit
                -- Hive Combo" won as a 1-step goo task): Hive Combos, anomalies, lobs, deliveries, stickers...
                local cannot = false
                for _, k in ipairs(UNFARMABLE) do if d:find(k, 1, true) then cannot = true break end end
                local puff = d:find("puffshroom",1,true) and qt("Defeat Monsters")
                if not cannot and not d:find("planter",1,true) and (puff or (goo and qt("Collect Goo"))
                    or (d:find("bloom") and qt("Farm Blooms"))
                    or ((d:find("pollen") or d:find("tokens")) and qt("Collect Pollen"))) then
                    local fld,_,colour = fieldForTask(desc)
                    if fld then
                        goals[#goals+1]={field=fld,desc=desc,colour=colour,goo=goo,preferred=i<=(tasks.preferred or 0),
                            cost=tasks.cost and tasks.cost[desc],source=tasks.sources and tasks.sources[i]}
                    end
                end
            end
            local me,zones = S.position(),workspace:FindFirstChild("FlowerZones")
            local taskText,source
            qField,gooField,taskText,source=QuestPlan.choose(goals,Core.questField,f.itemGoalOn and Core.goalField,function(field)
                local z=zones and zones:FindFirstChild(field)
                if not z or not z:IsA("BasePart") or not Core.fieldOpen(field) or Core.fieldMotion.threat(field) then return end
                local colours={}
                for _,colour in ipairs({"Red","Blue","White"}) do
                    colours[colour]=(tonumber(Prog.fval(z,colour)) or 0)>0
                end
                return me and (z.Position-me).Magnitude or math.huge,colours
            end)
            Core.activeQuest=source and table.clone(source) or nil
            if Core.activeQuest then Core.activeQuest.field=qField end
            if Core.anomalyActive then Core.activeQuest=Core.anomalyQuest end
            if taskText then Core.questStatus=taskText end
            -- Buying Treats can take tens of seconds. The field is already
            -- known and the farm should not wait for any of the actions below.
            QuestPlan.publishField(Core,qField,gooField,true)
            local gathering
            if Core.running and not Core.paused and not Core.converting and not ctx.Combat.busy
                and not ctx.Move.travelGen and me and (Core.targetReason==" (quest)" or Core.targetReason==" (route)") then
                local center,size=ctx.fieldInfo(Core.targetField)
                if center and ctx.isInField(me,center,size,6) then gathering=Core.targetField end
            end
            QuestPlan.balance(Core,f,gathering,os.clock())
            for _, desc in ipairs(tasks) do
                local d = desc:lower()
                if qt("Defeat Monsters") then
                    for _, m in ipairs(QUEST_MOBS) do if d:find(m:lower(), 1, true) then want["mob_" .. m] = true end end
                    -- "Defeat 5 Vicious Bees" (Panda Bear's Snowbear): switch Auto Vicious on while the quest needs it
                    if d:find("vicious bee", 1, true) then want.vicious = true end
                    -- same for Beesmas tasks: "Collect 1,100 Tokens from Wild Windy Bee", "Chase 77 Fireflies",
                    -- "Pop 10 Puffshrooms in the Pumpkin Patch"
                    if d:find("windy bee", 1, true) then want.windy = true end
                    if d:find("firefl", 1, true) then want.fireflies = true end
                    if d:find("puffshroom", 1, true) then want.puffshrooms = true end
                end
                if qt("Collect Pollen") and not toolWant then
                    local tool = desc:match("[Pp]ollen with the (.-)%.")
                    if tool then
                        local okO, own = pcall(function() return req("route").owned(tool) end)
                        if okO and own then toolWant = tool end
                    end
                end
                -- whole word: "Defeat Mantises" contains "ant" and used to start the Ant Challenge (spends a pass)
                if AntPlan.antTask(d) then needsAnt = true end
                if f["qtask_Feed Bees"] and d:find("feed", 1, true) then
                    -- feed what the quest names ("Feed 5 Treats", "... Blueberries"), only the cheap treats and only
                    -- what you have; once per task (it fed the full amount again every minute before)
                    local item
                    for k, v in pairs({ treat = "Treat", blueberr = "Blueberry", strawberr = "Strawberry", pineapple = "Pineapple", ["sunflower seed"] = "Sunflower Seed" }) do
                        if d:find(k, 1, true) and not d:find("star treat", 1, true) then item = v end
                    end
                    if item then
                        local n = tonumber((desc:gsub(",", "")):match("(%d+)")) or 1
                        local st = Hive.stats(30)
                        local have = tonumber(st and st.Eggs and st.Eggs[Hive.key(item)]) or 0
                        local x, y = Hive.selected()
                        -- not enough Treats for the quest: buy the rest in the Treat Shop for honey, one at a time.
                        -- The game's price climbs with every Treat you ever bought (100, 200, ... 1,200 after 11 -
                        -- a pack of 10 costs the 10 steps at once), so: at most 5% of your honey per go (every
                        -- 15 min), and a Treat costing over 1,000 only when that is under 1% of your honey.
                        -- "Buy Treats For Feed Quests" in Quests turns it off
                        if item == "Treat" and have < n and f.questBuyTreats ~= false then
                            questUse(function()
                                local IP = require(game:GetService("ReplicatedStorage").ItemPackages)
                                local initial = Hive.stats(0) or {}
                                local h0 = tonumber(initial.Honey) or 0
                                local reserve = f.routeRun and req("route").honeyReserve(initial) or 0
                                local spent = 0
                                for _ = 1, math.min(n - have, 100) do
                                    if (getgenv and getgenv().AstraSID ~= SID) or Core.stopped
                                        or f.questBuyTreats == false or not f["qtask_Feed Bees"] then break end
                                    local st2 = Hive.stats(0)
                                    local c = IP.GetCost({ Type = "Treat", Category = "Eggs", Amount = 1 }, st2)
                                    if c and not c.Category then c = c[1] end
                                    local price = c and c.Category == "Honey" and tonumber(c.Amount)
                                    if not price or price > math.max(1000, h0 * 0.01) or spent + price > math.max(5500, h0 * 0.05)
                                        or (tonumber(st2.Honey) or 0) < price * 3 then break end
                                    spent = spent + price
                                    if getgenv and getgenv().AstraSID ~= SID then break end
                                    if A.buy("Treat", 1, "Eggs", reserve) == false then break end
                                    task.wait(0.3)
                                end
                                st = Hive.stats(0)
                                have = tonumber(st and st.Eggs and st.Eggs[Hive.key(item)]) or have
                            end, "buytreat:" .. desc)
                        end
                        if have > 0 then
                            questUse(function() A.feedBee(x, y, Hive.key(item), math.min(n, have, 100), false) end, "feed:" .. desc)
                        end
                    end
                end
                if f["qtask_Donate To Wind Shrine"] and d:find("wind shrine", 1, true) then want.donatewind = true end
                if f["qtask_Do Memory Match Quests"] and d:find("memory match", 1, true) then want.memorymatch = true end
                if f["qtask_Use Toys"] then
                    for _, t in ipairs(A.TOYS) do if d:find(t:lower(), 1, true) then questUse(A.useToy, t) end end
                end
                if f["qtask_Use Items"] then
                    for _, it in ipairs(A.ACTIVES) do if d:find(it:lower(), 1, true) then questUse(A.useActive, it) end end
                end
            end
        else
            Core.questStatus = "None"
            Core.activeQuest=nil
            QuestPlan.publishField(Core,nil,nil,false)
        end
        Core.anomalyGoals=anomalyGoals
        ctx.Combat.antNeeded = needsAnt and (f.antchallenge or f["qtask_Kill Ants"]) or false
        -- wear the collector a task asks for while it's open, then put the old one back
        if toolWant and Core.questTool ~= toolWant then
            if not Core.questToolPrev then
                local okC, cur = pcall(A.getCollector)
                Core.questToolPrev = okC and type(cur) == "string" and cur or nil
            end
            if pcall(A.equip, toolWant, "Collector") then Core.questTool = toolWant end
        elseif not toolWant and Core.questTool then
            if Core.questToolPrev then pcall(A.equip, Core.questToolPrev, "Collector") end
            Core.questTool, Core.questToolPrev = nil, nil
        end
        -- switch quest-driven flags on, and off again once the quest no longer needs them
        for k in pairs(want) do
            if not f[k] then f[k] = true; questOn[k] = true end
        end
        for k in pairs(questOn) do
            if not want[k] then f[k] = false; questOn[k] = nil end
        end
        task.wait(Core.roboRound and 1 or 5)   -- Robo rounds are short: react within a second
    end
end)

-- Goo quests: goo comes only from gooed flowers. "Passive" = just farm the field (Gummy Bee makes the goo);
-- "Gumdrops" = also throw Gumdrops onto the field every few seconds while standing in it.
loop(function()
    while (not getgenv or getgenv().AstraSID == SID) do
        local fld = Core.gooField
        if fld and Cfg.flags["qtask_Collect Goo"] and Cfg.flags.gooMethod == "Gumdrops" then
            local zones = workspace:FindFirstChild("FlowerZones")
            local z = zones and zones:FindFirstChild(fld)
            local _, hrp = S.char()
            if z and hrp then
                local rel = z.CFrame:PointToObjectSpace(hrp.Position)
                if math.abs(rel.X) <= z.Size.X / 2 + 4 and math.abs(rel.Z) <= z.Size.Z / 2 + 4 then
                    pcall(A.useActive, "Gumdrops")
                end
            end
        end
        task.wait(4)
    end
end)

end end
