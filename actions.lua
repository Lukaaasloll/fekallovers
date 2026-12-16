-- actions.lua — server remotes (captured protocol) + helpers
return function(req)
local RS = game:GetService("ReplicatedStorage")
local Events = RS:WaitForChild("Events")
local A, cache = {}, {}
local function rem(n) if cache[n] == nil then cache[n] = Events:FindFirstChild(n) end return cache[n] end
local function fire(n, ...)
    local r = rem(n); if not r then return end
    if r:IsA("RemoteFunction") then return r:InvokeServer(...) end   -- e.g. BlenderCommand
    return r:FireServer(...)
end
local function inv(n, ...) local r = rem(n); if r then return r:InvokeServer(...) end end

-- farming / hive
-- dig: collectors are Accessories now (no Tool), the game's own click fires ToolCollect() with
-- no args about every 0.55 s (captured from ClickManager -> Collectors.LocalCollect). Same here,
-- throttled to the game's own rhythm so it never spams the server.
local lastDig = 0
-- "Dig Animation": click like a player instead (VirtualInputManager mouse click on the world, right side
-- of the screen, away from the menu): the game's own click handler swings the collector with its
-- animation and fires ToolCollect itself (verified: 6 clicks -> 10 ToolCollect fired by the game)
A.digAnim = false
local VIM
-- while YOU use the mouse/keyboard (last 6 s) the animated dig doesn't click: it would click for you
-- (close menus, shops, chat, interrupt what you do). Our own clicks are ignored for that.
A._userAt, A._synthAt = -1e9, -1e9
pcall(function()
    local UIS = game:GetService("UserInputService")
    local T = Enum.UserInputType
    local watch = { [T.MouseMovement] = true, [T.MouseButton1] = true, [T.MouseButton2] = true, [T.MouseButton3] = true,
        [T.MouseWheel] = true, [T.Keyboard] = true, [T.Touch] = true, [T.Gamepad1] = true }
    local function seen(i)
        if watch[i.UserInputType] and os.clock() - A._synthAt > 0.4 then A._userAt = os.clock() end
    end
    UIS.InputBegan:Connect(seen)
    UIS.InputChanged:Connect(seen)
end)
A.collect = function()
    if os.clock() - lastDig < 0.5 then return end
    lastDig = os.clock()
    if A.digAnim then
        VIM = VIM or game:GetService("VirtualInputManager")
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
        local x, y = vp and math.floor(vp.X * 0.82), vp and math.floor(vp.Y * 0.45)
        -- never click into a menu: our own (A.overMenu, set by the UI) or a button of the game's GUI
        local blocked = not vp or (A.overMenu and A.overMenu(x, y))
        -- no clicking while the Roblox menu (Esc) is open or you type in chat: a click closed the menu / chat
        if os.clock() - A._userAt < 6 then blocked = true end
        pcall(function()
            if game:GetService("GuiService").MenuIsOpen then blocked = true end
            if game:GetService("UserInputService"):GetFocusedTextBox() then blocked = true end
        end)
        if not blocked then
            pcall(function()
                local gs = game:GetService("GuiService"):GetGuiInset()
                for _, o in ipairs(game:GetService("Players").LocalPlayer.PlayerGui:GetGuiObjectsAtPosition(x, y - gs.Y)) do
                    if o.Visible and (o:IsA("GuiButton") or o:IsA("TextBox")) then blocked = true; break end
                end
            end)
        end
        if not blocked then
            A._synthAt = os.clock()
            local ok = pcall(function()
                VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
                task.wait(0.03)
                VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
            end)
            if ok then return end
        end
    end
    fire("ToolCollect")
end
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
function A.buy(t, amount, cat)
    local pack = { Type = t, Amount = amount or 1, Category = cat or "Bundle" }
    local cost = require(RS.ItemPackages).GetCost(pack, require(RS.ClientStatCache):Get())
    if type(cost) ~= "table" then return false end
    local parts = cost.Category and { cost } or cost
    if #parts == 0 then return false end
    for _, part in pairs(parts) do if not A.allowedCost(part) then return false end end
    return inv("ItemPackageEvent", "Purchase", pack)
end

-- Tickets: ONLY through these, and only when the player switched it on (Item Goals page, "Spend Tickets").
-- The materials the shops sell for Tickets (read from ItemPackages.GetCost 16.12: Magic Bean 20, Stinger 10,
-- Gumdrops 1). Eggs, bees, Star Treats, storage slots: never.
A.TICKET_MATERIALS = { MagicBean = true, Stinger = true, Gumdrops = true }
local function statsNow() return require(RS.ClientStatCache):Get() end
function A.tickets(st) st = st or statsNow(); return tonumber(st and st.Eggs and st.Eggs.Ticket) or 0 end
-- price in Tickets of n of a material, nil unless the price is Tickets and nothing else
function A.ticketPrice(t, n)
    if not A.TICKET_MATERIALS[t] then return nil end
    local ok, cost = pcall(function() return require(RS.ItemPackages).GetCost({ Type = t, Amount = n or 1, Category = "Eggs" }, statsNow()) end)
    if not ok or type(cost) ~= "table" then return nil end
    local parts = cost.Category and { cost } or cost
    local total = 0
    for _, part in pairs(parts) do
        if part.Category ~= "Eggs" or part.Type ~= "Ticket" or not tonumber(part.Amount) then return nil end
        total = total + tonumber(part.Amount)
    end
    return total > 0 and total or nil
end
-- buy n with Tickets, never going below keep; returns the Tickets spent (0 = nothing bought)
function A.buyWithTickets(t, n, keep)
    n = math.floor(tonumber(n) or 0)
    if n < 1 then return 0 end
    local price = A.ticketPrice(t, n)
    if not price or A.tickets() - price < (tonumber(keep) or 0) then return 0 end
    local ok = pcall(inv, "ItemPackageEvent", "Purchase", { Type = t, Amount = n, Category = "Eggs" })
    return ok and price or 0
end
-- the blender order: seconds left and what "Speed Up" costs now (the game's own formula, BlenderGui)
function A.blenderSpeedCost(st)
    st = st or statsNow()
    local b = st and st.BlenderState
    if not (b and b.Recipe) then return nil end
    local r = A.recipe(b.Recipe)
    if not (r and tonumber(r.Time) and tonumber(r.AutoCompletePerTicket)) then return nil end
    local count = tonumber(b.Count) or 1
    local total = r.Time * count
    local now = (tonumber(st.PlaytimeAtLoad) or 0) + (os.time() - (tonumber(st.LoadTime) or os.time()))
    local elapsed = now - (tonumber(b.StartTime) or now)
    local left = total - elapsed
    if left <= 0 then return 0, 0 end
    local p = math.clamp(elapsed / total, 0, 1)
    local apt = r.AutoCompletePerTicket
    local cost = math.ceil((count - math.floor(math.floor(p * count) / apt) * apt) / apt)
    return cost, left
end
function A.blendSpeedUp() fire("BlenderCommand", "SpeedUpOrder") end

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
A.PROMO = { "Wax","Roof","Nectar","Crawlers","Connoisseur","Bopmaster","38217","ClubBean","BeesBuzz123","15MMembers" }
A.DISPENSERS = { "Blueberry Dispenser","Strawberry Dispenser","Treat Dispenser","Coconut Dispenser","Honey Dispenser","Blue Field Booster","Red Field Booster","Field Booster","Free Royal Jelly Dispenser","Glue Dispenser","Wealth Clock" }

function A.redeemAll() for _, c in ipairs(A.PROMO) do A.redeem(c); task.wait(0.4) end end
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
    if not A.allowedMaterial(item or "Treat") then return false end
    fire("ConstructHiveCellFromEgg", x, y, ((item or "Treat"):gsub("%s", "")), count or 1, false)
end
A.bondToLevel = function(x, y) return inv("GetBondToLevel", x, y) end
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
A.antPassDispenser  = function() A.useToy("Ant Pass Dispenser") end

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
    fire("BlenderCommand", "PlaceOrder", { Recipe = recipe, Count = count or 1 })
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
    "Strawberry Dispenser","Treat Dispenser","Ant Pass Dispenser","Glue Dispenser",
    "Wealth Clock","Blue Field Booster","Red Field Booster","Field Booster",
    "Sticker Stack","Beequip Storage",
}
A.ACTIVES = { "Sprinkler Builder","Gumdrops","Glue","Oil","Enzymes","Blue Extract","Red Extract","Super Smoothie","Tropical Drink","Stinger","Magic Bean","Micro-Converter","Instant Converter","Glitter","Purple Potion","Marshmallow Bee" }
A.PLANTERS = { "Paper Planter","Ticket Planter","Red Clay Planter","Blue Clay Planter","Candy Planter","Festive Planter","Plastic Planter","Tacky Planter","Pesticide Planter","Petal Planter","Planter Of Plenty","Heat-Treated Planter","Hydroponic Planter","Sticker Planter" }

return A
end
