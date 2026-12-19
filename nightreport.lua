-- Local clock, 22:00 to 08:00. Count only observed samples, including across midnight.
return function()
local R = {}
local items = {"MoonCharm","Gumdrops","Stinger"}
function R.window(now)
    local hour = tonumber(os.date("%H",now))
    if hour >= 22 then return os.date("%Y-%m-%d",now) end
    if hour < 8 then return os.date("%Y-%m-%d",now-12*3600) end
end
function R.new(day)
    return {day=day, seconds=0, activity={}, honey=0, earned=0, spent=0,
        kills=0, rejoins=0, attempts=0, skipped=0, items={}}
end

-- Events between ten-second samples belong to the night they happened in.
-- Aggregate by field or boss, keeping file size independent of session length.
local pending = {}
function R.record(section, name, key, amount, at)
    local day = R.window(at or os.time())
    if not day then return end
    local data = pending[day] or {}
    pending[day] = data
    local group = data[section] or {}
    data[section] = group
    name = name or "Unknown"
    local metrics = group[name] or {}
    group[name] = metrics
    metrics[key] = (metrics[key] or 0) + (amount or 1)
end
function R.flush(row)
    for section,group in pairs(pending[row.day] or {}) do
        row[section] = row[section] or {}
        for name,metrics in pairs(group) do
            local dest = row[section][name] or {}
            row[section][name] = dest
            for key,n in pairs(metrics) do dest[key] = (dest[key] or 0) + n end
        end
    end
    pending[row.day] = nil
end
function R.rollover(day, night, prior)
    if night and night.day == day then return night, prior end
    return R.new(day), night
end
function R.activity(row,samples)
    for i=1,#samples do
        local state=samples:sub(i,i)
        row.activity[state]=(row.activity[state] or 0)+1
        row.seconds+=1
    end
end
function R.observe(row,samples,now,prev)
    R.flush(row)
    row.diagnostics = true
    row.updated = now.t
    R.activity(row,samples)
    if not prev then return end
    if prev.job ~= now.job then row.rejoins+=1 end
    if now.job == prev.job and now.t-prev.t <= 40 then
        row.honey+=math.max(0,now.honey-prev.honey)
        -- A proxy only: the balloon can still drain while both readings stay flat.
        if now.sid == prev.sid and now.t > prev.t and now.t-prev.t <= 12
            and samples == "CCCCCCCCCC" and now.pollen and now.pollen == prev.pollen and now.honey == prev.honey then
            row.flatConvert = (row.flatConvert or 0) + #samples
        end
        if prev.stock and now.stock then
            local tickets=now.stock.Ticket-prev.stock.Ticket
            row.earned+=math.max(0,tickets)
            row.spent+=math.max(0,-tickets)
            for _,k in ipairs(items) do row.items[k]=(row.items[k] or 0)+now.stock[k]-prev.stock[k] end
        end
    end
    for _,k in ipairs({"kills","attempts","skipped"}) do
        row[k]+=math.max(0,now[k]-(prev.sid == now.sid and prev[k] or 0))
    end
end
function R.snapshot(eggs)
    if not eggs then return end
    local stock={Ticket=tonumber(eggs.Ticket) or 0}
    for _,k in ipairs(items) do stock[k]=tonumber(eggs[k]) or 0 end
    return stock
end
function R.split(row)
    local function share(k) return 100*(row.activity[k] or 0)/math.max(1,row.seconds) end
    return ("Gather %.1f%% / Convert %.1f%% / Travel %.1f%% / Combat %.1f%% / Other %.1f%%"):format(
        share("G"),share("C"),share("T"),share("B"),share("O"))
end
function R.efficiency(row)
    local walk = row.walk and row.walk.routes or {}
    local seconds, stalls, recovered = walk.seconds or 0,0,0
    for _,field in pairs(row.fields or {}) do
        seconds += field.recoverySeconds or 0
        stalls += field.attempts or 0
        recovered += field.recovered or 0
    end
    local active=(row.activity.G or 0)+(row.activity.C or 0)
    return {share=100*active/math.max(1,row.seconds), seconds=math.floor(seconds+0.5),
        stalls=stalls, recovered=recovered, routes=walk.recovered or 0, failed=walk.failed or 0}
end
function R.lines(row,name,short)
    local lines={
        ("Vesper Overnight | %s | %s"):format(name,row.day),
        ("Observed %dh %02dm | Honey +%s (%s/h)"):format(math.floor(row.seconds/3600),
            math.floor(row.seconds/60)%60,short(row.honey),short(row.honey*3600/math.max(row.seconds,1))),
        R.split(row),
        ("Tickets +%d / -%d (sampled)"):format(row.earned,row.spent),
        ("Net items | Moon Charms %+d / Gumdrops %+d / Stingers %+d"):format(
            row.items.MoonCharm or 0,row.items.Gumdrops or 0,row.items.Stinger or 0),
        ("Boss kills %d / Rejoins %d / Recovery attempts %d / Skipped drops %d"):format(
            row.kills,row.rejoins,row.attempts,row.skipped),
    }
    if row.diagnostics then
        local e=R.efficiency(row)
        table.insert(lines,("Gather + convert %.1f%% | Movement recovery %dm %02ds | Travel %dm %02ds"):format(
            e.share,math.floor(e.seconds/60),e.seconds%60,math.floor((row.activity.T or 0)/60),(row.activity.T or 0)%60))
        table.insert(lines,("Field stalls %d / recovered %d | Walk routes recovered %d / failed %d"):format(
            e.stalls,e.recovered,e.routes,e.failed))
    end
    if row.goal then table.insert(lines,"Item Goal | "..row.goal) end
    return lines
end
return R
end
