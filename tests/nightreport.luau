local R = require("../nightreport")()
local function at(hour,day)
    return os.time({year=2026,month=12,day=day or 16,hour=hour,min=0,sec=0})
end
-- Anchor the clock in UTC so this also runs on a machine outside the account timezone.
local function localHour(h, day)
    local t=at(h,day)
    local offset=(tonumber(os.date("%H",at(12)))-12)
    return t-offset*3600
end
assert(not R.window(localHour(21)))
assert(R.window(localHour(22))==R.window(localHour(7,17)))
assert(R.window(localHour(22)) and not R.window(localHour(8,17)))
local row=R.new("2026-12-16")
local function sample(t,job,honey,tickets,attempts)
    return {t=t,job=job,sid=job,honey=honey,kills=0,attempts=attempts,skipped=0,
        stock=R.snapshot({Ticket=tickets,MoonCharm=t})}
end
local a,b,c,d=sample(1,"a",120,502,0),sample(11,"a",160,500,1),sample(21,"a",130,501,1),sample(71,"b",220,599,0)
R.observe(row,"GGGGGGGGGG",a)
R.observe(row,"CCCCCGGGGG",b,a)
R.observe(row,"BBOOOTTTTT",c,b)
R.observe(row,"GGGGGGGGGG",d,c)
assert(row.seconds==40 and row.activity.G==25 and row.activity.B==2)
assert(row.honey==40 and row.rejoins==1 and row.attempts==1)
assert(row.earned==1 and row.spent==2 and row.items.MoonCharm==20)
assert(#R.lines(row,"Test",tostring)==6)
print("Overnight report passed: midnight, activity, inventory deltas, rejoin and offline gaps")
