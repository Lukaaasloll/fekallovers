-- Cosmetic tweens are instantaneous here; delayed callbacks remain controlled by the test.
local build=require("../intro")
local objects,delayed,loops={},{},{}
local function make(class,props,parent)
    local object={ClassName=class,Parent=parent,Visible=true,Enabled=true}
    object.Destroying={Connect=function(self,fn) self.callback=fn end}
    object.MouseButton1Click={Connect=function(self,fn) self.callback=fn end}
    function object:IsA(kind) return self.ClassName==kind end
    function object:GetDescendants()
        local list={}
        for _,child in ipairs(objects) do
            local p=child.Parent
            while p do
                if p==self then list[#list+1]=child; break end
                p=p.Parent
            end
        end
        return list
    end
    function object:Destroy()
        if self.destroyed then return end
        self.destroyed=true
        if self.Destroying.callback then self.Destroying.callback() end
        for _,child in ipairs(objects) do if child.Parent==self then child:Destroy() end end
        self.Parent=nil
    end
    for key,value in pairs(props or {}) do object[key]=value end
    objects[#objects+1]=object
    return object
end
local function args(...) return {...} end
local function vector(x,y) return {X=x,Y=y} end
local V={C={void={},nav={},sub={},text={},line={},lav={},gold={},accent={}},window=vector(896,570),rail=183,
    hex=function() return {} end,make=make,veil=function() end}
function V.glow(parent,_,_,props) return make("ImageLabel",props,parent) end
function V.mark(parent,_,props)
    local mark={frame=make("Frame",props,parent),image=true}
    for _,key in ipairs({"ml","mr","v","spark"}) do mark[key]=make("ImageLabel",{},mark.frame) end
    return mark
end
local root={}
local tween={Create=function(_,object,info,props)
    local t={cancelled=false}
    function t:Play() for key,value in pairs(props) do object[key]=value end end
    function t:Cancel() self.cancelled=true end
    if info[4]==-1 then loops[#loops+1]=t end
    return t
end}
setfenv(build,setmetatable({
    game={GetService=function(_,name)
        if name=="Players" then return {LocalPlayer={}} end
        return tween
    end},
    gethui=function() return root end,
    workspace={CurrentCamera={ViewportSize=vector(1280,720)}},
    Vector2={new=vector},UDim={new=args},UDim2={new=args,fromScale=args,fromOffset=args},
    Color3={new=args},ColorSequence={new=args},ColorSequenceKeypoint={new=args},TweenInfo={new=args},
    Enum={ZIndexBehavior={Sibling=1},EasingStyle={Quint=1,Sine=2,Linear=3},EasingDirection={Out=1,In=2,InOut=3},
        Font={BuilderSansBold=1,BuilderSansMedium=2},TextXAlignment={Left=1,Right=2},TextTruncate={AtEnd=1}},
    task={delay=function(_,fn) local item={fn=fn}; delayed[#delayed+1]=item; return item end,
        cancel=function(item) item.cancelled=true end},
},{__index=getfenv()}))
local Intro=build(function() return V end)
local function reset() objects,delayed,loops={},{},{}; return Intro.new() end
local function text(value)
    for _,object in ipairs(objects) do if object.Text==value then return object end end
end
local function cancelled()
    assert(#loops==2 and loops[1].cancelled and loops[2].cancelled,"release logo light and progress shimmer")
end
local intro=reset()
intro.progress(0.7,"Loading preferences")
assert(text("70%") and text("Loading preferences"))
intro.progress(0.2)
assert(text("70%"),"progress cannot move backwards")
intro.progress(1)
assert(text("99%") and not text("100%"),"only a successful finish reaches 100%")
intro.finish(true)
assert(text("100%") and text("Ready"))
local index=1
while delayed[index] do local item=delayed[index]; index+=1; if not item.cancelled then item.fn() end end
assert(not intro.alive and intro.gui.destroyed)
cancelled()
intro=reset()
intro.skip()
assert(intro.alive and not intro.gui.destroyed,"Skip hides the picture without stopping the loader")
cancelled()
intro.finish(false,"A test module failed")
assert(text("A test module failed") and not text("100%"))
local close=text("Close")
assert(close and close.Parent.Parent==intro.gui,"skipped errors retain a visible close button")
close.MouseButton1Click.callback()
assert(not intro.alive)
intro=reset()
intro.gui:Destroy()
assert(not intro.alive)
cancelled()
print("Astra intro passed: monotonic progress, success, skip, readable errors, close and reload cleanup")
