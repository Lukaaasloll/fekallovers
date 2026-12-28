-- tokens.lua — token decal id -> name (FrontDecal.Texture of workspace.Collectibles "C")
-- ids checked against our own scans + the game's decal table (icon names)
return function(req)
    local T = {}

    T.ids = {
        -- items
        ["2306224708"] = "Moon Charm",
        ["1471882621"] = "Royal Jelly",
        ["2319943273"] = "Star Jelly",
        ["2028574353"] = "Treat",
        ["1674871631"] = "Ticket",
        ["1838129169"] = "Gumdrops",
        ["2504978518"] = "Glue",
        ["2542899798"] = "Glitter",
        ["2584584968"] = "Enzymes",
        ["8055428094"] = "Loaded Dice",
        ["8054996680"] = "Smooth Dice",
        ["1471850677"] = "Diamond Egg",
        ["1471849394"] = "Gold Egg",
        ["2060626811"] = "Ant Pass",
        ["3036899811"] = "Robo Pass",
        ["13369738621"] = "Broken Drive",
        ["3030569073"] = "Cloud Vial",
        ["2863122826"] = "Micro-Converter",
        ["3012679515"] = "Coconut",
        ["3080740120"] = "Jelly Beans",
        ["8058047989"] = "Red Balloon",
        ["8277901755"] = "Honeysuckle",
        ["8277778300"] = "Soft Wax",
        ["8277898895"] = "Whirligig",
        ["1952682401"] = "Sunflower Seed",
        ["1952796032"] = "Pineapple",
        ["1952740625"] = "Strawberry",
        ["2028453802"] = "Blueberry",
        ["6087969886"] = "Snowflake",
        ["1472135114"] = "Honey",
        -- abilities
        ["1629547638"] = "Token Link",
        ["5877939956"] = "Smile",
        ["1629649299"] = "Focus",
        ["65867881"]   = "Haste",
        ["253828517"]  = "Melody",
        ["2000457501"] = "Inspire",
        ["1442725244"] = "Bomb",
        ["1442764904"] = "Bomb+",
        ["1874692303"] = "Blue Bomb Sync",
        ["1874704640"] = "Red Bomb Sync",
        ["1442863423"] = "Blue Boost",
        ["1442859163"] = "Red Boost",
        ["3877732821"] = "White Boost",
        ["1874564120"] = "Pulse / Mark",
        ["2499514197"] = "Honey Mark",
        ["2499540966"] = "Pollen Mark",
        ["8173559749"] = "Precise Mark",
        ["1442700745"] = "Rage",
        ["1472256444"] = "Baby Love",
        ["1104415222"] = "Scratch",
        ["1753904608"] = "Tabby Love",
        ["2319083910"] = "Impale",
        ["2319100769"] = "Fetch",
        ["177997841"]  = "Glob / Bear Morph",
        ["1472580249"] = "Panda Bear Morph",
        ["1472425802"] = "Brown Bear Morph",
        ["1472491940"] = "Black Bear Morph",
        ["1472532912"] = "Polar Bear Morph",
        ["3582519526"] = "Tornado",
        ["3582501342"] = "Rain Call",
        ["4528414666"] = "Summon Frog",
        ["4889322534"] = "Fuzz Bombs",
        ["4889470194"] = "Pollen Haze",
        ["4519523935"] = "Triangulate",
        ["1671281844"] = "Beamstorm",
        ["5877998606"] = "Mind Hack",
        ["1839454544"] = "Gummy Storm",
        ["8083436978"] = "Blue Balloon",
        ["8083943936"] = "Surprise Party",
    }

    -- worth leaving the pattern for (everything else is picked up by walking the pattern)
    T.worth = {
        ["Smile"] = 100, ["Star Jelly"] = 95, ["Diamond Egg"] = 95,
        ["Gold Egg"] = 90, ["Royal Jelly"] = 90, ["Bomb+"] = 85, ["Blue Bomb Sync"] = 85,
        ["Red Bomb Sync"] = 85, ["Precise Mark"] = 85, ["Inspire"] = 80, ["Glitter"] = 80,
        ["Glue"] = 80, ["Loaded Dice"] = 80, ["Smooth Dice"] = 75, ["Ticket"] = 75,
        ["Enzymes"] = 70, ["Focus"] = 70, ["Melody"] = 70, ["Haste"] = 65,
        ["Blue Boost"] = 65, ["Red Boost"] = 65, ["White Boost"] = 65, ["Fuzz Bombs"] = 60, ["Pollen Haze"] = 60,
        ["Triangulate"] = 60, ["Micro-Converter"] = 60, ["Cloud Vial"] = 60, ["Ant Pass"] = 55,
        ["Robo Pass"] = 55, ["Broken Drive"] = 55, ["Honeysuckle"] = 50, ["Soft Wax"] = 50,
        ["Whirligig"] = 50, ["Gumdrops"] = 45, ["Treat"] = 40, ["Jelly Beans"] = 40,
    }

    T.rare = { ["Star Jelly"]=1, ["Diamond Egg"]=1, ["Gold Egg"]=1, ["Royal Jelly"]=1, ["Glitter"]=1, ["Glue"]=1,
        ["Loaded Dice"]=1, ["Smooth Dice"]=1, ["Ticket"]=1, ["Enzymes"]=1, ["Broken Drive"]=1, ["Cloud Vial"]=1,
        ["Micro-Converter"]=1, ["Soft Wax"]=1, ["Whirligig"]=1, ["Honeysuckle"]=1, ["Ant Pass"]=1, ["Robo Pass"]=1 }
    -- Reserve scores above 100 for short in-field detours. Item Goals win ties
    -- with ordinary rares, while eggs and Star Jelly stay ahead of common fruit.
    function T.priority(name, ordered)
        if type(ordered)=="table" then
            for index,value in ipairs(ordered) do
                if name==value then return 300+#ordered-index end
            end
        end
        if name=="Diamond Egg" or name=="Star Jelly" or name=="Gold Egg" then return 130 end
        local score = T.boost and T.boost[name] or 0
        if name=="Moon Charm" then return math.max(score,115) end
        if T.rare[name] then return math.max(score,105) end
        return math.max(score,T.worth[name] or 0)
    end

    -- names (sorted)
    T.names = {}
    do
        local seen = {}
        for _, n in pairs(T.ids) do if not seen[n] then seen[n] = true; T.names[#T.names + 1] = n end end
        table.sort(T.names)
        table.insert(T.names, 1, "None")
    end

    -- item drops (what monsters leave behind); everything else in T.ids is a bee ability token
    T.items = {}
    for _, n in ipairs({"Royal Jelly", "Star Jelly", "Moon Charm", "Treat", "Ticket", "Gumdrops", "Glue", "Glitter", "Enzymes",
        "Loaded Dice", "Smooth Dice", "Diamond Egg", "Gold Egg", "Ant Pass", "Robo Pass", "Broken Drive", "Cloud Vial",
        "Micro-Converter", "Coconut", "Jelly Beans", "Red Balloon", "Honeysuckle", "Soft Wax", "Whirligig",
        "Sunflower Seed", "Pineapple", "Strawberry", "Blueberry", "Snowflake", "Honey"}) do T.items[n] = true end

    -- A picked-up collectible tips over and rises before it fades. It can
    -- stay fully opaque for another second. Small tilts during landing and
    -- missing Sparkles (Honey, Moon Charm) must not rule out a live drop.
    function T.available(part)
        return part.Parent ~= nil and part.Transparency < 0.95
            and (part.Name ~= "C" or math.abs(part.Orientation.Z) < 30)
    end

    function T.id(o)
        local d = o and o:FindFirstChild("FrontDecal")
        local tex = d and d.Texture
        return tex and tex:match("(%d+)%s*$")
    end

    function T.name(o)
        local id = T.id(o)
        return id and T.ids[id] or nil, id
    end

    -- Duplicates hover above the flowers. Walk to their XZ projection,
    -- then stop the pattern until the token disappears or the hold expires.
    function T.holdDuplicate(part, folder, state, active, dig)
        local started, nextMove, held = os.clock(), 0, nil
        while active() do
            local now = os.clock()
            if part.Parent ~= folder then return held and "gone" or "expired", held and now-held or 0 end
            local _, root, hum = state.char()
            if not root or not hum or hum.Health <= 0 then return "interrupted",0 end
            local p, target = root.Position, part.Position
            local dx, dz = p.X-target.X, p.Z-target.Z
            if dx*dx+dz*dz <= 2.25*2.25 then
                if not held then
                    hum:Move(Vector3.zero,false)
                    held = now
                end
                if now-held >= 1.8 then return "timeout",now-held end
            else
                if now-started >= 3.5 then return "unreachable",0 end
                if held or now>=nextMove then
                    hum:MoveTo(Vector3.new(target.X,p.Y,target.Z))
                    nextMove=now+0.25
                end
                held=nil
            end
            if now-started>=5.5 then return "timeout",held and now-held or 0 end
            pcall(dig)
            task.wait(0.04)
        end
        return "interrupted",0
    end

    -- list of selected names: flag may be a single name, a table, or "a, b, c"
    local function set(v)
        local s = {}
        if type(v) == "table" then for k, x in pairs(v) do s[type(k) == "string" and k or x] = true end
        elseif type(v) == "string" then for n in v:gmatch("[^,]+") do s[(n:gsub("^%s+", ""):gsub("%s+$", ""))] = true end end
        s["None"] = nil
        return s
    end
    T.set = set

    return T
end
