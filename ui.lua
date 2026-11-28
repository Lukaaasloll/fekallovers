return function(req)
    local Map, Cfg, Move, Core = req("map"), req("config"), req("movement"), req("core")
    -- seznam polí pro dropdown
    local fieldNames = {}
    for n in pairs(Map.fields) do fieldNames[#fieldNames+1] = n end
    table.sort(fieldNames)

    local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
    local Window = Fluent:CreateWindow({
        Title = "xvcelm | BSS Macro",
        SubTitle = "vlastni build",
        TabWidth = 150,
        Size = UDim2.fromOffset(500, 350),
        Acrylic = false,
        Theme = "Dark",
        MinimizeKey = Enum.KeyCode.LeftControl,
    })
    local Tabs = {
        Main   = Window:AddTab({ Title = "Main",     Icon = "home" }),
        Move   = Window:AddTab({ Title = "Pohyb",    Icon = "move" }),
        Combat = Window:AddTab({ Title = "Combat",   Icon = "swords" }),
        Boost  = Window:AddTab({ Title = "Boost",    Icon = "rocket" }),
    }

    -- MAIN
    Tabs.Main:AddDropdown("Field", { Title = "Pole", Values = fieldNames, Multi = false, Default = Cfg.field })
        :OnChanged(function(v) Cfg.field = v end)
    Tabs.Main:AddSlider("ConvertPct", { Title = "Convert při %", Default = math.floor(Cfg.convertAt*100), Min = 50, Max = 100, Rounding = 0 })
        :OnChanged(function(v) Cfg.convertAt = v/100 end)
    Tabs.Main:AddToggle("AutoFarm", { Title = "Auto Farm", Default = false })
        :OnChanged(function(on) if on then Core.start() else Core.stop() end end)

    -- POHYB
    Tabs.Move:AddSlider("Speed", { Title = "Rychlost (studs/s)", Default = Cfg.moveSpeed, Min = 10, Max = 120, Rounding = 0 })
        :OnChanged(function(v) Cfg.moveSpeed = v; Move.speed = v end)
    Tabs.Move:AddSlider("Hover", { Title = "Hover nad zemí", Default = Cfg.hoverY, Min = 0, Max = 15, Rounding = 0 })
        :OnChanged(function(v) Cfg.hoverY = v; Move.hoverY = v end)
    Tabs.Move:AddToggle("Noclip", { Title = "Noclip (během tweenu)", Default = Cfg.noclip })
        :OnChanged(function(on) Cfg.noclip = on; Move.noclip = on end)
    Tabs.Move:AddButton({ Title = "Test pohybu (3 pole)", Callback = function() task.spawn(Core.testMove) end })

    -- COMBAT (připraveno na L4)
    Tabs.Combat:AddParagraph({ Title = "Autokill", Content = "přidáme jako další vrstvu (dojezd na spawner + kill)" })

    -- BOOST
    Tabs.Boost:AddToggle("Dispensers", { Title = "Auto Dispensery", Default = Cfg.useDispensers })
        :OnChanged(function(on) Cfg.useDispensers = on end)
    Tabs.Boost:AddButton({ Title = "Vybrat všechny promo kódy", Callback = function() task.spawn(req("actions").redeemAll) end })

    Fluent:Notify({ Title = "BSS Macro", Content = "Menu načteno.", Duration = 4 })
    return Window
end
