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
