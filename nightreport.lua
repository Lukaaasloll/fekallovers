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
function R.activity(row,samples)
    for i=1,#samples do
        local state=samples:sub(i,i)
        row.activity[state]=(row.activity[state] or 0)+1
        row.seconds+=1
    end
end
function R.observe(row,samples,now,prev)
    R.activity(row,samples)
    if not prev then return end
    if prev.job ~= now.job then row.rejoins+=1 end
    if now.job == prev.job and now.t-prev.t <= 40 then
        row.honey+=math.max(0,now.honey-prev.honey)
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
    if row.goal then table.insert(lines,"Item Goal | "..row.goal) end
    return lines
end
return R
end
