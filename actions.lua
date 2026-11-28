return function(req)
    local RS = game:GetService("ReplicatedStorage")
    local Events = RS:WaitForChild("Events")
    local A, cache = {}, {}
    local function rem(n) if not cache[n] then cache[n]=Events:FindFirstChild(n) end return cache[n] end
    local function fire(n,...) local r=rem(n); if r then return r:FireServer(...) end end
    local function inv(n,...) local r=rem(n); if r then return r:InvokeServer(...) end end
    A.collect        = function() fire("ToolCollect") end
    A.collectPlanter = function(i) fire("PlanterModelCollect", i or 1) end
    A.toggleHoney    = function() fire("PlayerHiveCommand", "ToggleHoneyMaking") end
    A.claimHive      = function(s) fire("ClaimHive", s or 1) end
    A.useActive      = function(name) fire("PlayerActivesCommand", {Name=name}) end
    A.equip          = function(t,c) return inv("ItemPackageEvent","Equip",{Type=t,Category=c or "Accessory"}) end
    A.getCollector   = function() return inv("RetrievePlayerStat","EquippedCollector") end
    A.getAccessories = function() return inv("RetrievePlayerStat","EquippedAccessories") end
    A.backupStats    = function() return inv("RetrievePlayerStatsIntervalBackups") end
    A.useToy         = function(name) fire("ToyEvent", name) end
    A.redeem         = function(code) fire("PromoCodeEvent", code) end
    A.memoryMatch    = function(action,extra) local p={Action=action} if extra then for k,v in pairs(extra) do p[k]=v end end fire("MemoryMatchEvent",p) end
    A.getQuest       = function(npc) fire("GiveQuestFromPool", npc) end
    A.completeQuest  = function(npc) fire("CompleteQuestFromPool", npc) end
    A.npcState       = function(npc,i,s) fire("UpdatePlayerNPCState", npc, i, s) end
    A.PROMO = {"Wax","Roof","Nectar","Crawlers","Connoisseur","Bopmaster","38217","ClubBean","BeesBuzz123","15MMembers"}
    A.DISPENSERS = {"Blueberry Dispenser","Treat Dispenser","Blue Field Booster","Free Royal Jelly Dispenser","Glue Dispenser","Wealth Clock"}
    function A.redeemAll() for _,c in ipairs(A.PROMO) do A.redeem(c); task.wait(0.4) end end
    function A.solveMemoryMatch(gt) A.memoryMatch("Start",{GameType=gt or "Basic"}); task.wait(0.4); A.memoryMatch("RevealAll"); task.wait(0.4); A.memoryMatch("Finish") end
    return A
end
