-- Public display fields only. Never serialize the entire player stats table.
return function()
local function displayMods(mods)
    local out = {}
    for _,m in ipairs(mods or {}) do
        local p = m.Params or {}
        if m.Type and tonumber(m.Value) then
            out[#out+1] = {kind=m.Type, op=m.Op, value=tonumber(m.Value),
                color=p.Color, field=p.Zone, tag=p.Tag, ability=p.Ability}
        end
    end
    return out
end
return function(stats, hive)
    local bees, amulets = {}, {}
    for x=1,5 do
        local column = (stats.Honeycomb or {})["x"..x] or {}
        for y=1,10 do
            local bee = column["y"..y]
            local info = hive.cellInfo(x,y)
            if info and info.name ~= "Empty" then
                local cell = hive.cell(x,y)
                local plate = cell and cell:FindFirstChild("Backplate")
                local face = cell and cell:FindFirstChild("Faceplate")
                local decal = face and face:FindFirstChildWhichIsA("Decal")
                local equip = bee and bee.Equips and bee.Equips[1]
                bees[#bees+1] = {x=x, y=y, name=info.name, level=info.level, gifted=info.gifted,
                    face=decal and decal.Texture:match("%d+"), tint=decal and decal.Color3:ToHex(),
                    color=plate and plate.Color:ToHex(), equip=equip and equip.T}
            end
        end
    end
    for kind,a in pairs(stats.Amulets or {}) do
        if type(a)=="table" and type(a.Type)=="string" then
            amulets[#amulets+1] = {kind=kind, name=a.Type, mods=displayMods(a.Mods)}
        end
    end
    table.sort(amulets,function(a,b) return a.name < b.name end)
    return {bees=bees, amulets=amulets}
end
end
