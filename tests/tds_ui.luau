local UI=require("../games/tds_ui")
local Plans=require("../games/tds_plans")
local function signal()
    return {Connect=function(self,fn)
        self.fn=fn
        return {Disconnect=function() self.fn=nil end}
    end}
end
local all={}
local function instance(kind)
    local obj={kind=kind,children={},Visible=true,AbsoluteSize={X=1100,Y=800},Activated=signal(),InputBegan=signal(),
        Focused=signal(),FocusLost=signal(),IsFocused=function() return false end,GetPropertyChangedSignal=signal,
        Destroy=function(o) o.destroyed=true end}
    table.insert(all,obj)
    return setmetatable(obj,{
        __newindex=function(t,k,v)
            if k=="Parent" and v and v.children then table.insert(v.children,t) end
            rawset(t,k,v)
        end,
        __index=function(t,k)
            for _,child in ipairs(t.children) do if child.Name==k then return child end end
        end
    })
end
local function point(x,y) return {X={Offset=x},Y={Offset=y}} end
local function color(hex)
    return {hex=hex,Lerp=function(self,other,t)
        local h=""
        for i=1,5,2 do
            h..=("%02x"):format(math.round(tonumber(self.hex:sub(i,i+1),16)*(1-t)+tonumber(other.hex:sub(i,i+1),16)*t))
        end
        return color(h)
    end}
end
local uis={InputChanged=signal(),InputEnded=signal(),InputBegan=signal()}
local services={UserInputService=uis,Players={LocalPlayer={Name="DemoPlayer"}},CoreGui=instance("CoreGui")}
local env=setmetatable({
    game={GetService=function(_,k) return services[k] end},
    Enum=setmetatable({},{__index=function() return setmetatable({},{__index=function(_,k) return k end}) end}),
    Instance={new=instance}, Color3={fromHex=color},UDim2={fromOffset=point,fromScale=point},
    UDim={new=function(_,n) return n end},Vector2={new=point},ColorSequence={new=function(x,y) return {x.hex,y.hex} end},
},{__index=getfenv()})
setfenv(UI.window,env)
local f={source="Off",opening=4,skipFrom=1,webhook="",strategy="",learnMode="Learn",afterGame="Nothing",joinMode="survival",difficulty="Easy"}
local function nop() end
local win=UI.window({plans=Plans,settings=f,start=function(k) Plans.apply(f,k) end,stop=function() Plans.stop(f) end,
    set=function(k,v) f[k]=v end,close=nop,record=nop,play=nop,stopPlay=nop,scan=nop,test=nop,reset=nop})
local function find(s)
    for _,obj in ipairs(all) do if obj.Text==s then return obj end end
    error("missing "..s)
end
local function click(s)
    local o=find(s)
    if o.kind=="TextLabel" then o=o.Parent end
    o.Activated.fn()
end
win:refresh({phase="Lobby",status="Custom\nSelect a goal to start a solo run.",session="0h 00m",coins="—",gems="—",results="0 / 0"})
assert(win.gui.VesperTDS.Overview.Visible)
click("Gems")
assert(f.source=="Off")
click("Start solo farm")
assert(f.goal=="Gems" and f.joinMode=="hardcore")
win:refresh({phase="Lobby",lineup="Soldier / Mortar / Engineer",status="Ready"})
find("Soldier / Mortar / Engineer")
click("Event")
find(Plans.get("Event").towers)
click("Gems")
find("Soldier / Mortar / Engineer")
click("Event")
click("Start solo farm")
assert(f.goal=="Event" and not f.autoJoin)
click("Stop farm")
assert(f.source=="Off")
find("Max speed (only when the time scale is already unlocked)")
for _,o in ipairs(all) do assert(o.Text~="     Recorder" and o.Text~="     Automation", "removed pages are gone") end
for _,name in ipairs({"Settings","Overview"}) do
    click("     "..name)
    assert(win.gui.VesperTDS[name].Visible)
end
click("−")
assert(not win.gui.VesperTDS.Visible)
for _,o in ipairs(all) do if o.Text=="Vesper" and o.kind=="TextButton" then o.Activated.fn(o) end end
assert(win.gui.VesperTDS.Visible)
win:destroy()
assert(win.gui.destroyed and not uis.InputChanged.fn)
print("TDS UI passed: navigation, preview, start, stop, minimize, restore and disconnect")
