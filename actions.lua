-- actions.lua — server remotes (captured protocol) + helpers
return function(req)
local RS = game:GetService("ReplicatedStorage")
local Events = RS:WaitForChild("Events")
local A, cache = {}, {}
A.materials = req("materials")
local function rem(n) if cache[n] == nil then cache[n] = Events:FindFirstChild(n) end return cache[n] end
local function fire(n, ...)
    local r = rem(n); if not r then return end
    if r:IsA("RemoteFunction") then return r:InvokeServer(...) end   -- e.g. BlenderCommand
    return r:FireServer(...)
end
local function inv(n, ...) local r = rem(n); if r then return r:InvokeServer(...) end end

-- farming / hive
A.collect, A.releaseDig = req("dig")(function() fire("ToolCollect") end)
A.collectPlanter = function(i) fire("PlanterModelCollect", i or 1) end
A.toggleHoney    = function() fire("PlayerHiveCommand", "ToggleHoneyMaking") end
A.claimHive      = function(s) fire("ClaimHive", s or 1) end

-- items / actives
-- Validate the actual price, including materials already present in the bag.
-- Tickets and Star Treats can be listed under Eggs like ordinary ingredients.
local protected = { ticket = true, tickets = true, startreat = true, startreats = true, robux = true }
function A.allowedMaterial(name)
    if type(name) ~= "string" then return false end
    local k = name:lower():gsub("[%s_%-]", "")
    return k ~= "" and not protected[k]
end
function A.useActive(name)
    if A.allowedMaterial(name) then fire("PlayerActivesCommand", { Name = name }) end
end
A.equip          = function(t, c) return inv("ItemPackageEvent", "Equip", { Type = t, Category = c or "Accessory" }) end
function A.allowedCost(part)
    if type(part) ~= "table" or not tonumber(part.Amount) or tonumber(part.Amount) < 0 then return false end
    if part.Category == "Honey" then return true end
    return part.Category == "Eggs" and A.allowedMaterial(part.Type)
end
function A.buy(t, amount, cat, honeyFloor)
    local pack = { Type = t, Amount = amount or 1, Category = cat or "Bundle" }
    local st = require(RS.ClientStatCache):Get()
    local cost = require(RS.ItemPackages).GetCost(pack, st)
    if type(cost) ~= "table" then return false end
    local parts = cost.Category and { cost } or cost
    if #parts == 0 then return false end
    local honey = 0
    for _, part in pairs(parts) do
        if not A.allowedCost(part) then return false end
        if part.Category == "Honey" then honey += tonumber(part.Amount) end
    end
    if honeyFloor and honey > 0 and (tonumber(st.Honey) or 0) < honey + honeyFloor then return false end
    if not A.materials.permits(parts, 1, st.Eggs) then return false end
    return inv("ItemPackageEvent", "Purchase", pack)
end

req("tickets")(A, function() return require(RS.ClientStatCache):Get() end,
    function(pack, st) return require(RS.ItemPackages).GetCost(pack, st) end, inv)

-- stats (note: RetrievePlayerStats = full table incl. EquippedSprinkler)
A.getStats       = function() return inv("RetrievePlayerStats") end
A.getCollector   = function() return inv("RetrievePlayerStat", "EquippedCollector") end
A.getAccessories = function() return inv("RetrievePlayerStat", "EquippedAccessories") end
A.backupStats    = function() return inv("RetrievePlayerStatsIntervalBackups") end

-- toys / dispensers
A.useToy         = function(name) fire("ToyEvent", name) end

-- stickers
A.stickerPrint   = function(egg) fire("StickerPrinterActivate", egg or "Basic Egg") end

-- promo codes
A.redeem         = function(code) fire("PromoCodeEvent", code) end

-- memory match
A.memoryMatch    = function(action, extra)
    local p = { Action = action }
    if extra then for k, v in pairs(extra) do p[k] = v end end
    fire("MemoryMatchEvent", p)
end

-- quests
A.getQuest       = function(npc) fire("GiveQuestFromPool", npc) end
A.completeQuest  = function(npc) fire("CompleteQuestFromPool", npc) end
A.npcState       = function(npc, i, s) fire("UpdatePlayerNPCState", npc, i, s) end
-- story quests (no pool): what the NPC dialogue fires, by quest name (verified)
A.giveStory      = function(name) fire("GiveQuest", name) end
A.completeStory  = function(name) fire("CompleteQuest", name) end

-- lists
A.PROMO = {
    "FOURtunate", "Wax", "Roof", "Nectar", "Crawlers", "Connoisseur",
    "BopMaster", "38217", "ClubBean", "BeesBuzz123", "15MMembers",
}
-- Sources disagree about these older codes. Only try them on a manual request.
A.PROMO_EXTRA = { "ThreeBeeVee", "GumdropsForScience" }
A.DISPENSERS = { "Blueberry Dispenser","Strawberry Dispenser","Treat Dispenser","Coconut Dispenser","Honey Dispenser","Blue Field Booster","Red Field Booster","Field Booster","Free Royal Jelly Dispenser","Glue Dispenser","Wealth Clock" }

function A.redeemAll(manual)
    local function send(codes)
        for _,code in ipairs(codes) do A.redeem(code); task.wait(0.4) end
    end
    send(A.PROMO)
    if manual then send(A.PROMO_EXTRA) end
end
function A.solveMemoryMatch(gt)
    A.memoryMatch("Start", { GameType = gt or "Basic" }); task.wait(0.4)
    A.memoryMatch("RevealAll"); task.wait(0.4)
    A.memoryMatch("Finish")
end

-- place sprinkler at current position (fires the builder active)
function A.placeSprinkler() A.useActive("Sprinkler Builder") end

-- planters are placed via PlayerActivesCommand with the planter's name (captured)
A.placePlanter = function(name) A.useActive(name) end

-- my active planters, read from the game's own planter list (ReplicatedStorage.LocalPlanters
-- keeps {Type, ActorID, GrowthPercent, Pos, IsMine, Active, PotModel} per planter; the
-- PlanterModelCollect remote takes the ActorID and works from anywhere)
local planterListFn
A.myPlanters = function()
    if not planterListFn and getgc then
        for _, f in ipairs(getgc()) do
            if type(f) == "function" and islclosure and islclosure(f) then
                local ok, c = pcall(debug.getconstants, f)
                if ok and table.find(c, "PlanterModelCollect") and tostring(debug.info(f, "s")):find("LocalPlanters") then
                    planterListFn = f; break
                end
            end
        end
    end
    local out = {}
    if not planterListFn then return out end
    local ok, list = pcall(function() return debug.getupvalues(planterListFn)[1] end)
    if not ok or type(list) ~= "table" then return out end
    for _, e in pairs(list) do   -- pairs: harvested planters leave holes in the list
        if type(e) == "table" and e.IsMine and e.Active ~= false and e.PotModel and e.PotModel.Parent then
            out[#out + 1] = { type = e.Type, id = e.ActorID, growth = tonumber(e.GrowthPercent) or 0, pos = e.Pos }
        end
    end
    return out
end
-- how many of a planter you own: stats.Eggs["Blue ClayPlanter"] for "Blue Clay Planter"
A.planterKey = function(name) return (tostring(name):gsub(" Planter$", "")) .. "Planter" end
-- one-use planters (used up when harvested): never picked unless you tick them yourself
A.CONSUMABLE_PLANTERS = { ["Paper Planter"] = true, ["Ticket Planter"] = true, ["Sticker Planter"] = true, ["Festive Planter"] = true }

-- hive bees (captured): feed a treat/jelly/bitterberry to a hive cell; read bond needed
function A.feedBee(x, y, item, count)
    if A.hiveSwapBusy then return false end
    if not A.allowedMaterial(item or "Treat") then return false end
    fire("ConstructHiveCellFromEgg", x, y, ((item or "Treat"):gsub("%s", "")), count or 1, false)
end
A.bondToLevel = function(x, y) return inv("GetBondToLevel", x, y) end
function A.swapHiveSlots(x,y,u,v)
    local stCache=require(RS.ClientStatCache)
    local st=stCache:Get()
    local swapper=require(RS.SlotSwapper)
    if not swapper.Enabled or require(RS.StatTools).CheckIfRoboBearChallengeIsActive(st) then return false,"Swapping is unavailable during this challenge" end
    local valid,why=swapper.Check(st.Honeycomb,st.UnlockedCells,x,y,u,v)
    if not valid then return false,why end
    if not require(RS.HiveReach).ClientCheck("use Slot-Swapper") then return false,"Not at your hive" end
    local ok,count,hive,uses=require(RS.Events).ClientCall(swapper.EventName,x,y,u,v)
    if ok==true then
        if type(count)=="number" then stCache:Set({"Eggs",swapper.ItemName},count) end
        if type(hive)=="table" then stCache:Set("Honeycomb",hive) end
        if type(uses)=="table" then stCache:Set({"Totals","EggUses"},uses) end
    end
    return ok==true,count
end
A.HIVE_COLS, A.HIVE_ROWS = 5, 10   -- standard hive grid (50 cells)
A.TREATS = { "Treat", "Blueberry", "Strawberry", "Pineapple", "Sunflower Seed", "Royal Jelly", "Gumdrops", "Bitterberry" }

-- field dice (used as an active item on the current field)
A.fieldDice = function() A.useActive("Field Dice") end

-- captured via computer use:
A.windShrineTrigger = function() fire("WindShrineTrigger") end
function A.windShrineDonate(item, count)
    if A.allowedMaterial(item) then fire("WindShrineDonation", item, count or 1) end
end
A.rejectAmulet      = function(kind, name) fire("ClientRejectAmulet", kind, name) end
A.acceptAmulet      = function(kind, name, ...) fire("ClientAcceptAmulet", kind, name, ...) end  -- (kind, name, passive1..4)
A.antChallenge      = function() A.useToy("Ant Challenge") end
A.antPassDispenser  = function()
    local toys = workspace:FindFirstChild("Toys")
    if toys and toys:FindFirstChild("Free Ant Pass Dispenser") then A.useToy("Free Ant Pass Dispenser") end
end

-- royal jelly dispenser (free jelly toy); applying jelly to a bee needs the hive GUI remote
A.royalJellyDispenser = function() A.useToy("Free Royal Jelly Dispenser") end

-- amulet (captured): reject an offered amulet -> ClientRejectAmulet(category, name)
A.rejectAmulet = function(category, name) fire("ClientRejectAmulet", category, name) end

-- parachute / glide (captured: "Open" / "Close")
A.parachute = function(state) fire("ParachuteCommand", state or "Open") end

-- Blender orders finish on their own. Speeding them up costs Tickets.
function A.blend(recipe, count)
    local r = A.recipe(recipe)
    if not r or type(r.Ingredients) ~= "table" or #r.Ingredients == 0 then return false end
    for _, part in ipairs(r.Ingredients) do if not A.allowedCost(part) then return false end end
    if not A.materials.permits(r.Ingredients, count or 1, require(RS.ClientStatCache):Get().Eggs) then return false end
    return fire("BlenderCommand", "PlaceOrder", { Recipe = recipe, Count = count or 1 })
end
A.blendStop    = function() fire("BlenderCommand", "StopOrder") end   -- collects a finished order
A.recipe = function(name)
    local ok, r = pcall(function() return require(game:GetService("ReplicatedStorage").BlenderRecipes).Get(name) end)
    return ok and type(r) == "table" and r or nil
end
A.RECIPES = { "RedExtract", "BlueExtract", "Oil", "Enzymes", "Glue", "Gumdrops", "TropicalDrink", "Glitter", "SuperSmoothie", "SoftWax", "HardWax" }

-- NPC dialogue option by string (captured, e.g. "StartRoboBearChallengeRound")
A.selectNPCOption = function(opt) fire("SelectNPCOption", opt) end

-- Robo Bear Challenge flow (all captured)
A.robo = {
    begin   = function() fire("SelectNPCOption", "StartRoboBearChallenge") end,       -- new challenge (1 Robo Pass)
    start   = function() fire("SelectNPCOption", "StartRoboBearChallengeRound") end,  -- next round
    quest   = function(i) fire("RoboBearQuestSelect", i) end,
    bee     = function(i) fire("RoboBearBeeSelect", i) end,
    upgrade = function(i) fire("RoboBearUpgradeSelect", i) end,
    round   = function() fire("RoboBearRoundStart") end,
    claim   = function() fire("RoboBearClaimRewards") end,
}

-- known names (extend freely — remote format is just the string)
A.TOYS = {
    "Red Cannon","Yellow Cannon","Blue Cannon","Slingshot","Sprout Summoner",
    "Coconut Dispenser","Honey Dispenser","Royal Jelly Dispenser","Blueberry Dispenser",
    "Strawberry Dispenser","Treat Dispenser","Free Ant Pass Dispenser","Glue Dispenser",
    "Wealth Clock","Blue Field Booster","Red Field Booster","Field Booster",
    "Sticker Stack","Beequip Storage",
}
A.ACTIVES = { "Sprinkler Builder","Gumdrops","Glue","Oil","Enzymes","Blue Extract","Red Extract","Super Smoothie","Tropical Drink","Stinger","Magic Bean","Micro-Converter","Instant Converter","Glitter","Purple Potion","Marshmallow Bee" }
A.PLANTERS = { "Paper Planter","Ticket Planter","Red Clay Planter","Blue Clay Planter","Candy Planter","Festive Planter","Plastic Planter","Tacky Planter","Pesticide Planter","Petal Planter","Planter Of Plenty","Heat-Treated Planter","Hydroponic Planter","Sticker Planter" }

return A
end
