local plans = require("../games/tds_plans")
local loadout = require("../games/tds_loadout")(plans)

local function lobby(troops, bar, slots, golden)
    local io = {bar=bar, active=true, calls={}, waits=0}
    function io.read(key)
        if key == "Inventory" then return {Troops=troops} end
        assert(key == "Equipped")
        return {Troops=table.clone(io.bar), TroopSlots=slots, GoldenPerks=golden}
    end
    function io.change(action,name)
        table.insert(io.calls,action .. " " .. name)
        if name == io.refuse then return true end -- even a positive reply must be confirmed
        if action == "Equip" then
            assert(#io.bar < (slots or 5) and not table.find(io.bar,name))
            table.insert(io.bar,name)
        else
            assert(action == "Unequip")
            table.remove(io.bar, assert(table.find(io.bar,name)))
        end
    end
    function io.wait() io.waits+=1 end
    function io.run(goal)
        return loadout.prepare(plans.get(goal),io,function() return io.active end)
    end
    return io
end

local io = lobby({"Militant","Soldier","Scout"},{"Scout","Farm"})
assert(io.run("Coins") == "Militant" and #io.calls == 1)
assert(io.run("Coins") == "Militant" and #io.calls == 1 and #io.bar == 3)
io = lobby({Militant={Locked=true}, Soldier=true, Scout=true},{"Farm"},1,{"Scout"})
assert(io.run("Coins") == "G. Scout")
assert(table.concat(io.calls,",") == "Unequip Farm,Equip Scout")
io = lobby({Scout={GoldenPerk=true}, Soldier=true, Militant={Owned=false}},{},2,{Scout=false})
assert(io.run("Coins") == "Soldier")
io = lobby({{Name="Scout"},{Name="Pyromancer"},{Name="Engineer"}},{"Engineer","Farm","Scout"},3)
assert(io.run("Gems") == "Scout / Pyromancer / Engineer")
assert(table.concat(io.calls,",") == "Unequip Farm,Equip Pyromancer")
io = lobby({"Militant","Ace Pilot","Engineer"},{},2)
assert(io.run("Gems") == "Militant / Ace Pilot")
io = lobby({"Militant","Ace Pilot"},{})
assert(io.run("Gems") == "Militant / Ace Pilot" and #io.calls == 2)
io = lobby({"Star Cannon", "Crook Boss", "Ace Pilot", "Pyromancer", "DJ Booth"},{},5,{["Crook Boss"]=true,Pyromancer=true})
assert(io.run("Event") == "G. Crook Boss / Star Cannon / Ace Pilot / G. Pyromancer / DJ")
io = lobby({"Soldier","Minigunner","Ace Pilot","Mortar","Commander"},{})
assert(io.run("Event") == "Soldier / Minigunner / Ace Pilot / Mortar / Commander")
io = lobby(nil,{"Militant"})
assert(io.run("Coins") and not io.run("Gems") and #io.calls == 0)
io = lobby({Soldier=false, Scout={Unlocked=false}, Militant={Locked=true}},{"Farm"})
assert(not io.run("Coins") and #io.calls == 0)
io = lobby({"Militant"},{"Scout"},1)
io.refuse = "Militant"
assert(not io.run("Coins") and io.waits == 2 and io.bar[1] == "Scout" and #io.calls == 3)
io = lobby({"Militant"},{"Scout"},1)
io.refuse = "Scout"
assert(not io.run("Coins") and #io.calls == 1)
io = lobby({"Scout","Pyromancer","Engineer"},{})
function io.change() io.active=false end
assert(not io.run("Gems") and not io.active)
io = lobby({"Militant"},{"Farm"},1)
function io.change() io.bar={"Commander"} end
assert(not io.run("Coins") and io.bar[1] == "Commander" and io.waits==0)
io = lobby({"Scout"},{"Militant"},0)
assert(not io.run("Gems") and #io.calls == 0)
assert(not plans.bar({Troops={"Scout","Scout"}}))
assert(not plans.bar({Troops={["1"]="Scout",[1]="Militant"}}))
print("TDS loadout passed: presets, replacements, slots, verification, rollback, cancellation")

-- scripted strategies: all towers owned -> its loadout; a missing tower -> none (the preset runs)
local plans2 = require("../games/tds_plans")
local owned = {Assassin=true, ["DJ Booth"]=true, ["Crook Boss"]=true, Commander=true, Turret=true}
assert(plans2.pickStrat("Coins", owned).key == "FrostMelter")
owned.Turret = nil
assert(plans2.pickStrat("Coins", owned) == nil)
assert(plans2.pickStrat("Gems", {Farm=true, Boomerang=true, Freezer=true, ["Crook Boss"]=true}) == nil)
assert(plans2.pickStrat("Gems", {Farm=true, Freezer=true, ["Crook Boss"]=true}) == nil)
assert(plans2.pickStrat("Gems", {Farm=true, Boomerang=true, Freezer=true, Minigunner=true, ["Crook Boss"]=true}).key == "GemFarmWF")
local bia = plans2.stratActions(plans2.strat("GemFarmWF"))
local places, placed = 0, {}
for _, a in ipairs(bia) do
    if a.kind == "place" then places += 1 placed[a.idx] = true end
    if a.kind == "upto" then assert(placed[a.idx], "upgrade before its tower is placed") end
end
assert(places == 9 + 1 + 3 + 4)
assert(plans2.strat("GemGrindWF") == nil)
local ace = plans2.pickStrat("Gems", {Farm=true, Boomerang=true, Minigunner=true, ["Crook Boss"]=true, Pyromancer=true, ["Ace Pilot"]=true, ["Military Base"]=true})
assert(ace.key == "AceGemsOC" and ace.maps[1] == "Outskirts Commune")
local opt
for _, a in ipairs(plans2.stratActions(ace)) do if a.kind == "reverse" then opt = a end end
assert(opt and opt.on == true)
local fm = plans2.stratActions(plans2.strat("FrostMelter"))
local targets = 0
for _, a in ipairs(fm) do if a.kind == "target" then targets += 1 end end
assert(targets >= 8)
local f = {}
plans2.applyStrat(f, plans2.strat("FrostMelter"))
assert(f.joinMode == "survival" and f.difficulty == "Frost" and f.autoDifficulty and f.strat == "FrostMelter")
print("TDS strategies passed")

-- importing a "TDS:" script strategy (data only)
do
    local text = [==[
-- [ Settings ] --
getgenv().AutoDJ = true
getgenv().AutoMercenary = true
getgenv().AutoGatling = true
-- [ End Settings ] --

TDS:Loadout("DJ Booth", "Trapper", "Mercenary Base", "EvolvedMechaBase", "Gatling Gun")
TDS:Mode("Frost")
TDS:GameInfo("Summer Castle", {HiddenEnemies = true, Glass = true, ExplodingEnemies = true, Limitation = true, Committed = true, Fog = true, Quarantine = true})

TDS:Place("Trapper", 3.0174102783203125, 0.9566342830657959, 19.02128791809082)
TDS:Ready()

-- [ Wave 2 ] --
TDS:Place("Trapper", 22.960163116455078, 0.9735217094421387, 15.58079719543457)

-- [ Wave 3 ] --
TDS:Place("Trapper", 3.0668392181396484, 0.9684851169586182, 33.9366455078125)

-- [ Wave 4 ] --
TDS:Upgrade(1)

-- [ Wave 5 ] --
TDS:Upgrade(2)

-- [ Wave 6 ] --
TDS:Upgrade(1)

-- [ Wave 7 ] --
TDS:Upgrade(2)

-- [ Wave 9 ] --
TDS:VoteSkip(9, 40)

-- [ Wave 10 ] --
TDS:VoteSkip(10)

-- [ Wave 11 ] --
TDS:Place("Gatling Gun", -41.010276794433594, 0.9819684028625488, -10.250185012817383)

-- [ Wave 12 ] --
TDS:Upgrade(4)

-- [ Wave 14 ] --
TDS:Upgrade(4)

-- [ Wave 15 ] --
TDS:Place("Mercenary Base", -36.02147674560547, 0.990591287612915, -31.766042709350586)

-- [ Wave 16 ] --
TDS:Upgrade(5)
TDS:Upgrade(5)

-- [ Wave 17 ] --
TDS:Upgrade(5)

-- [ Wave 19 ] --
TDS:Upgrade(5)
TDS:SetOption(5, "Unit 1", "Riot Guard")
TDS:SetOption(5, "Unit 2", "Riot Guard")

-- [ Wave 20 ] --
TDS:SetOption(5, "Unit 3", "Riot Guard")

-- [ Wave 21 ] --
TDS:Place("Mercenary Base", -36.02147674560547, 0.9887716770172119, -27.226041793823242)
TDS:Upgrade(6)

-- [ Wave 23 ] --
TDS:Upgrade(4)
TDS:Upgrade(6)
TDS:Upgrade(6)

-- [ Wave 25 ] --
TDS:Upgrade(6)
TDS:SetOption(6, "Unit 1", "Riot Guard")
TDS:SetOption(6, "Unit 2", "Riot Guard")
TDS:SetOption(6, "Unit 3", "Riot Guard")
TDS:Place("DJ Booth", -41.010276794433594, 0.983788013458252, -14.790185928344727)
TDS:Place("Mercenary Base", -44.918113708496094, 0.9826781749725342, -12.020185470581055)

-- [ Wave 26 ] --
TDS:Upgrade(8)
TDS:Upgrade(8)
TDS:Upgrade(8)
TDS:Upgrade(8)
TDS:SetOption(8, "Unit 1", "Riot Guard")
TDS:SetOption(8, "Unit 2", "Riot Guard")
TDS:SetOption(8, "Unit 3", "Riot Guard")

-- [ Wave 27 ] --
TDS:Upgrade(7)
TDS:Upgrade(7)
TDS:Upgrade(7)
TDS:SetOption(7, "Track", "Green")
TDS:Upgrade(7)
TDS:Upgrade(7)

-- [ Wave 28 ] --
TDS:Upgrade(4)

-- [ Wave 29 ] --
TDS:Upgrade(8)

-- [ Wave 30 ] --
TDS:Upgrade(8)

-- [ Wave 32 ] --
TDS:Upgrade(4)

-- [ Wave 33 ] --
TDS:Upgrade(4)

-- [ Wave 34 ] --
TDS:Upgrade(6)
TDS:Upgrade(5)
TDS:Upgrade(5)

-- [ Wave 35 ] --
TDS:Upgrade(6)
TDS:Place("EvolvedMechaBase", -41.010276794433594, 0.986609697341919, -21.830183029174805)
TDS:Upgrade(9)
TDS:Upgrade(9)
TDS:Upgrade(9)

-- [ Wave 37 ] --
TDS:Upgrade(9, 2)
TDS:Place("EvolvedMechaBase", -48.940521240234375, 0.9848709106445312, -17.49049949645996)
TDS:Upgrade(10)
TDS:Upgrade(10)
TDS:Upgrade(10)

-- [ Wave 38 ] --
TDS:Upgrade(10, 2)
TDS:Place("EvolvedMechaBase", -34.07960891723633, 0.9842827320098877, -16.026090621948242)
TDS:Upgrade(11)
TDS:Upgrade(11)
TDS:Upgrade(11)
TDS:Upgrade(11, 2)

-- [ Wave 40 ] --
TDS:Upgrade(3)
TDS:Upgrade(3)
TDS:Upgrade(3)
TDS:Upgrade(3)
TDS:SetOption(3, "Trap", "Bear Traps")
TDS:Upgrade(1)
TDS:Upgrade(1)
TDS:SetOption(1, "Trap", "Bear Traps")
TDS:Upgrade(2)
TDS:Upgrade(2)
TDS:SetOption(2, "Trap", "Bear Traps")
TDS:Place("Trapper", 3.0668392181396484, 0.9660835266113281, 30.896644592285156)
TDS:Upgrade(12)
TDS:Upgrade(12)
TDS:Upgrade(12)
TDS:Upgrade(12)
TDS:SetOption(12, "Trap", "Bear Traps")
TDS:Place("Trapper", 3.0668392181396484, 0.963681697845459, 27.856643676757812)
TDS:Upgrade(13)
TDS:Upgrade(13)
TDS:Upgrade(13)
TDS:Upgrade(13)
TDS:SetOption(13, "Trap", "Bear Traps")
TDS:Place("Trapper", 3.0668392181396484, 0.961280107498169, 24.81664276123047)
TDS:Upgrade(14)
TDS:Upgrade(14)
TDS:Upgrade(14)
TDS:Upgrade(14)
TDS:SetOption(14, "Trap", "Bear Traps")
TDS:Place("Trapper", 3.9610347747802734, 0.9602048397064209, 21.9111270904541)
TDS:Upgrade(15)
TDS:Upgrade(15)
TDS:Upgrade(15)
TDS:Upgrade(15)
TDS:SetOption(15, "Trap", "Bear Traps")
TDS:SetOption(14, "Trap", "Bear Traps")
]==]
    local st = assert(plans2.importScript(text, "Summer Frost"))
    assert(st.goal == "Coins" and st.mode == "survival" and st.difficulty == "Frost" and st.maps[1] == "Summer Castle")
    assert(#st.towers == 5 and st.towers[4] == "EvolvedMechaBase")
    local acts = plans2.stratActions(st)
    local places, ups, opts, path2 = 0, 0, 0, 0
    for _, a in ipairs(acts) do
        if a.kind == "place" then places += 1 assert(a.x and a.z and a.fromDoc) end
        if a.kind == "upto" then ups += 1 if a.path == 2 then path2 += 1 end end
        if a.kind == "option" then opts += 1 end
    end
    assert(places == 15 and opts > 10 and path2 == 3, ("%d %d %d"):format(places, opts, path2))
    assert(acts[1].kind == "place" and math.abs(acts[1].x - 3.017) < 0.01 and acts[1].wave == 1)
    assert(#st.skipWaves == 2 and st.skipWaves[1] == 9)
    plans2.addImported(st)
    assert(plans2.strats[1].key == "Summer Frost")
    print("TDS import passed")
end

do
    local text = [==[
TDS:Loadout("Farm", "EvolvedKingpin", "EvolvedMechaBase", "Gatling Gun", "Boomerang")
TDS:Mode("Voidcore")
TDS:GameInfo("Wretched Front", {})

TDS:Place("Farm", -10.471418380737305, 1.5432744026184082, 24.996503829956055)
TDS:Place("Farm", -14.14017105102539, 1.5712422132492065, 25.052867889404297)
TDS:Place("Farm", -10.687211036682129, 1.5223548412322998, 28.6468563079834)
TDS:Ready()

-- [ Wave 1 ] --
TDS:VoteSkip(1)
TDS:Upgrade(1)
TDS:VoteSkip(1)
TDS:Upgrade(2)
TDS:Upgrade(3)

-- [ Wave 2 ] --
TDS:Place("Farm", -10.746021270751953, 1.4678034782409668, 32.15187454223633)
TDS:VoteSkip(2)
TDS:Upgrade(4)

-- [ Wave 3 ] --
TDS:Upgrade(1)
TDS:VoteSkip(3)

-- [ Wave 4 ] --
TDS:Place("Boomerang", 9.036742210388184, 1.2156603336334229, 21.68443489074707)
TDS:Upgrade(5)
TDS:VoteSkip(4)

-- [ Wave 5 ] --
TDS:Upgrade(5)
TDS:Place("Farm", -15.292465209960938, 1.5549290180206299, 28.594058990478516)
TDS:VoteSkip(5)
TDS:Upgrade(3)

-- [ Wave 6 ] --
TDS:Place("Farm", -14.295524597167969, 1.5336781740188599, 32.21153259277344)
TDS:Upgrade(6)
TDS:Upgrade(7)
TDS:VoteSkip(6)
TDS:Place("Farm", -10.72208309173584, 1.3802847862243652, 35.764015197753906)
TDS:Upgrade(8)

-- [ Wave 7 ] --
TDS:Upgrade(2)
TDS:Place("Boomerang", 5.7978925704956055, 1.2831547260284424, 21.790800094604492)
TDS:VoteSkip(7)
TDS:Upgrade(9)

-- [ Wave 8 ] --
TDS:Upgrade(9)
TDS:Upgrade(6)
TDS:VoteSkip(8)

-- [ Wave 9 ] --
TDS:VoteSkip(9)

-- [ Wave 10 ] --
TDS:Sell(2)
TDS:Sell(6)
TDS:Sell(7)
TDS:Sell(8)
TDS:Sell(4)
TDS:Place("Gatling Gun", -13.3697509765625, 4.344392776489258, 16.15530014038086)
TDS:Place("Farm", -10.647750854492188, 1.4674311876296997, 32.251060485839844)
TDS:Upgrade(11)
TDS:Place("Farm", -10.670721054077148, 1.3783849477767944, 35.87549591064453)
TDS:Upgrade(12)
TDS:Place("Farm", -14.176253318786621, 1.5777901411056519, 25.175830841064453)

-- [ Wave 11 ] --
TDS:Upgrade(11)
TDS:Place("Farm", -15.191141128540039, 1.5570926666259766, 28.752002716064453)
TDS:Upgrade(12)
TDS:Upgrade(14)

-- [ Wave 12 ] --
TDS:Upgrade(13)
TDS:Upgrade(13)
TDS:Place("Farm", -14.267337799072266, 1.5304127931594849, 32.27241897583008)
TDS:Upgrade(15)
TDS:Upgrade(14)

-- [ Wave 13 ] --
TDS:Upgrade(1)
TDS:Place("Farm", -14.389415740966797, 1.399963140487671, 35.92951965332031)
TDS:VoteSkip(13)
TDS:Upgrade(15)
TDS:Upgrade(16)

-- [ Wave 14 ] --
TDS:VoteSkip(14)
TDS:Upgrade(5)

-- [ Wave 15 ] --
TDS:Upgrade(16)
TDS:Place("Farm", -10.568466186523438, 1.283911943435669, 39.52240753173828)
TDS:Place("Farm", -14.54786491394043, 1.2071880102157593, 39.689613342285156)
TDS:VoteSkip(15)

-- [ Wave 16 ] --
TDS:Upgrade(9)
TDS:Upgrade(13)
TDS:Upgrade(18)
TDS:Upgrade(17)
TDS:Upgrade(17)
TDS:Upgrade(18)

-- [ Wave 17 ] --
TDS:Upgrade(10)
TDS:Upgrade(14)
TDS:Place("Boomerang", 3.0508718490600586, 0.5410386919975281, -16.119802474975586)
TDS:VoteSkip(17)
TDS:Upgrade(19)

-- [ Wave 18 ] --
TDS:Upgrade(19)
TDS:Upgrade(19)

-- [ Wave 19 ] --
TDS:VoteSkip(19)

-- [ Wave 20 ] --
TDS:Upgrade(10)
TDS:Upgrade(3)
TDS:Upgrade(11)
TDS:Upgrade(15)
TDS:Upgrade(16)
TDS:Upgrade(12)

-- [ Wave 21 ] --
TDS:Upgrade(17)
TDS:Upgrade(18)
TDS:Upgrade(1)
TDS:Upgrade(13)

-- [ Wave 22 ] --
TDS:Upgrade(1)
TDS:Upgrade(3)

-- [ Wave 23 ] --
TDS:Upgrade(13)
TDS:Upgrade(3)
TDS:Upgrade(14)

-- [ Wave 24 ] --
TDS:Upgrade(14)
TDS:Upgrade(15)
TDS:Upgrade(15)
TDS:Upgrade(11)

-- [ Wave 25 ] --
TDS:Upgrade(11)
TDS:Upgrade(12)
TDS:Upgrade(12)

-- [ Wave 26 ] --
TDS:Place("EvolvedMechaBase", -20.038494110107422, -0.5391898155212402, 8.09315299987793)
TDS:Upgrade(20)
TDS:Upgrade(16)
TDS:Upgrade(16)

-- [ Wave 27 ] --
TDS:Upgrade(20)
TDS:Upgrade(18)
TDS:Upgrade(18)
TDS:Upgrade(17)

-- [ Wave 28 ] --
TDS:Upgrade(20)
TDS:VoteSkip(28)
TDS:Upgrade(19)

-- [ Wave 29 ] --
TDS:Upgrade(5)
TDS:Upgrade(9)
TDS:Upgrade(17)

-- [ Wave 30 ] --
TDS:Upgrade(10)
TDS:Place("EvolvedMechaBase", -21.71400260925293, -0.6119009256362915, -0.7992901802062988)
TDS:Upgrade(21)
TDS:Upgrade(21)
TDS:Upgrade(21)

-- [ Wave 31 ] --
TDS:Ability(20, "Shock Barrier", {pathDistance = 19.75680901430043, pathName = "1"}, true)
TDS:Ability(21, "Shock Barrier", {pathDistance = 26.380384329661275, pathName = "1"}, true)
TDS:Place("EvolvedKingpin", -1.9536628723144531, 0.035966407507658005, -6.10812520980835)
TDS:Upgrade(22)
TDS:Upgrade(22)
TDS:Upgrade(22)
TDS:SetOption(22, "Unit 1", "Money Runner")
TDS:SetOption(22, "Unit 2", "Money Runner")

-- [ Wave 32 ] --
TDS:Upgrade(10)
TDS:Ability(20, "Shock Barrier", {pathDistance = 7.974876410377479, pathName = "1"}, true)
TDS:Ability(21, "Shock Barrier", {pathDistance = 15.15024340455058, pathName = "1"}, true)

-- [ Wave 34 ] --
TDS:Upgrade(10)
TDS:Place("EvolvedMechaBase", -20.22753143310547, -0.35045671463012695, -10.300830841064453)
TDS:Upgrade(23)
TDS:Upgrade(23)

-- [ Wave 35 ] --
TDS:Upgrade(23)
TDS:Ability(23, "Shock Barrier", {pathDistance = 45.629867545209635, pathName = "1"}, true)
TDS:Ability(21, "Shock Barrier", {pathDistance = 39.35597590540817, pathName = "1"}, true)
TDS:Ability(20, "Shock Barrier", {pathDistance = 52.45414093161072, pathName = "1"}, true)
TDS:Upgrade(22, 2)
TDS:SetOption(22, "Unit 3", "Money Runner")
TDS:Upgrade(22, 2)

-- [ Wave 36 ] --
TDS:Ability(20, "Shock Barrier", {pathDistance = 59.447214490146806, pathName = "1"}, true)
TDS:Ability(23, "Shock Barrier", {pathDistance = 63.91207392337809, pathName = "1"}, true)
TDS:Ability(21, "Shock Barrier", {pathDistance = 71.97850834430537, pathName = "1"}, true)

-- [ Wave 37 ] --
TDS:SetOption(22, "Unit 1", "Lackey")
TDS:SetOption(22, "Unit 2", "Lackey")
TDS:SetOption(22, "Unit 3", "Lackey")
TDS:Upgrade(22, 2)

-- [ Wave 38 ] --
TDS:Upgrade(20)
TDS:Upgrade(21, 2)

-- [ Wave 39 ] --
TDS:Upgrade(23, 2)

-- [ Wave 40 ] --
TDS:Upgrade(10)

-- [ Wave 41 ] --
TDS:Upgrade(20)
TDS:Upgrade(21, 2)

-- [ Wave 42 ] --
TDS:Upgrade(23, 2)
TDS:Place("EvolvedKingpin", 1.2836599349975586, 0.20631840825080872, -5.75119686126709)
TDS:Upgrade(24)
TDS:Upgrade(24)
TDS:Upgrade(24)
TDS:Upgrade(24, 2)
TDS:Place("EvolvedKingpin", 1.0629653930664062, 0.18894004821777344, -8.790647506713867)
TDS:Upgrade(25)
TDS:Upgrade(25)
TDS:Upgrade(25)
TDS:Upgrade(25, 2)

-- [ Wave 43 ] --
TDS:Place("EvolvedKingpin", -1.9574406147003174, 0.08496812731027603, -9.169442176818848)
TDS:Upgrade(26)
TDS:Upgrade(26)
TDS:Upgrade(26)
TDS:Upgrade(26, 2)
TDS:Upgrade(26, 2)
TDS:Upgrade(26, 2)

-- [ Wave 44 ] --
TDS:Upgrade(24, 2)
TDS:Upgrade(24, 2)

-- [ Wave 45 ] --
TDS:Upgrade(25, 2)
TDS:Upgrade(25, 2)
TDS:Upgrade(20)
TDS:Upgrade(21, 2)

-- [ Wave 46 ] --
TDS:Upgrade(23, 2)
TDS:Sell(9)
TDS:Sell(5)

-- [ Wave 47 ] --
TDS:Sell(19)
TDS:Place("Boomerang", -12.43122673034668, 0.7629357576370239, -22.62571144104004)
TDS:Place("Boomerang", -6.307507514953613, 0.7648595571517944, -22.642845153808594)
TDS:Place("Boomerang", -1.2827258110046387, 0.8530335426330566, -24.815710067749023)
TDS:Place("Boomerang", 2.185469627380371, 0.646202802658081, -20.673385620117188)
TDS:Place("Boomerang", 5.681314945220947, 0.5965437293052673, -15.860536575317383)
TDS:Place("Boomerang", 7.718812942504883, 0.6863487958908081, -22.396827697753906)
TDS:Place("Boomerang", 11.178437232971191, 0.5041360855102539, -14.042241096496582)
TDS:Place("Boomerang", 4.570550918579102, 0.9345273971557617, -26.18023681640625)
TDS:Place("Boomerang", 1.2043647766113281, 0.9979665279388428, -30.874134063720703)
TDS:Place("Boomerang", -3.9430460929870605, 0.9713042974472046, -29.32541847229004)
TDS:Place("Boomerang", -10.289619445800781, 0.9708302021026611, -27.756834030151367)
TDS:Upgrade(37)
TDS:Upgrade(37)
TDS:Upgrade(37)
TDS:Upgrade(37)
TDS:Upgrade(27)
TDS:Upgrade(27)
TDS:Upgrade(27)
TDS:Upgrade(27)
TDS:Upgrade(28)
TDS:Upgrade(28)
TDS:Upgrade(28)
TDS:Upgrade(36)
TDS:Upgrade(36)
TDS:Upgrade(36)
TDS:Upgrade(36)
TDS:Upgrade(35)
TDS:Upgrade(35)
TDS:Upgrade(35)
TDS:Upgrade(35)
TDS:Upgrade(29)
TDS:Upgrade(29)
TDS:Upgrade(29)
TDS:Upgrade(29)
TDS:Upgrade(30)
TDS:Upgrade(30)
TDS:Upgrade(30)
TDS:Upgrade(30)
TDS:Upgrade(34)
TDS:Upgrade(34)
TDS:Upgrade(34)
TDS:Upgrade(34)
TDS:Upgrade(32)
TDS:Upgrade(32)
TDS:Upgrade(32)
TDS:Upgrade(32)
TDS:Upgrade(31)
TDS:Upgrade(31)
TDS:Upgrade(31)
TDS:Upgrade(31)
TDS:Upgrade(33)
TDS:Upgrade(33)
TDS:Upgrade(33)
TDS:Upgrade(33)
TDS:Place("Boomerang", 12.459046363830566, 0.869109034538269, -23.56391143798828)
TDS:Upgrade(38)
TDS:Upgrade(38)
TDS:Upgrade(38)
TDS:Upgrade(38)

-- [ Wave 48 ] --
TDS:Ability(20, "Bliss of Finality")

-- [ Wave 49 ] --
TDS:Ability(20, "Shock Barrier", {pathDistance = 100.31201254350745, pathName = "1"}, true)
TDS:Ability(21, "Shock Barrier", {pathDistance = 92.25672133277025, pathName = "1"}, true)
TDS:Ability(23, "Shock Barrier", {pathDistance = 83.50524946405024, pathName = "1"}, true)
TDS:Ability(21, "Shock Barrier", {pathDistance = 151.10800957806808, pathName = "1"}, true)
TDS:Ability(23, "Shock Barrier", {pathDistance = 158.22292521812244, pathName = "1"}, true)
TDS:Ability(20, "Bliss of Finality")
TDS:Ability(20, "Shock Barrier", {pathDistance = 167.1331657927781, pathName = "1"}, true)
]==]
    local st = assert(plans2.importScript(text, "Solo Voidcore"))
    assert(st.goal == "Gems" and st.mode == "hardcore" and st.difficulty == "Hard" and st.maps[1] == "Wretched Front")
    local acts = plans2.stratActions(st)
    local places, sells, abil, barrier = 0, 0, 0
    for _, a in ipairs(acts) do
        if a.kind == "place" then places += 1 end
        if a.kind == "sell" then sells += 1 end
        if a.kind == "ability" then abil += 1 if a.name == "Shock Barrier" and not barrier then barrier = a end end
    end
    assert(places == 38 and sells == 8 and abil == 18, ("%d %d %d"):format(places, sells, abil))
    assert(barrier.data.pathName == "1" and math.abs(barrier.data.pathDistance - 19.7568) < 0.001)
    print("TDS import Voidcore passed")
end
