local now=0
local R=require("../route_retry")().new(function() return now end)
local a,b,start={X=100,Y=10,Z=50},{X=300,Y=10,Z=50},{X=0,Y=10,Z=0}
for _=1,2 do R.failure(a,start);assert(R.wait(a,start)==0);now+=1 end
R.failure(a,start,"wall");assert(R.wait(a,start)==15 and R.status().seconds==15)
assert(R.wait(b,start)==0,"other tasks remain available")
assert(not R.status(b),"another active destination must not display the old cooldown")
now+=16;assert(R.wait(a,start)==0 and not R.status())
R.failure(a,start);assert(R.wait(a,start)==30)
assert(R.wait(a,{X=30,Y=10,Z=0})==0,"moving to another approach can retry")
for _=1,3 do R.failure(a,start) end
R.success(a);assert(R.wait(a,start)==0 and not R.status())
for _=1,3 do R.failure(a,start) end
R.clear();assert(R.wait(a,start)==0)
for _=1,3 do R.failure(a,start) end
now+=121;assert(R.wait(a,start)==0,"old failures expire")
print("Route retry passed: threshold, increasing delay, other targets, new approach, success, reset and expiry")
