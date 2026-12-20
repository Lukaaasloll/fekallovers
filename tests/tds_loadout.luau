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
