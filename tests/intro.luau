-- Cosmetic tweens are instantaneous here; delayed callbacks remain controlled by the test.
local build=require("../intro")
local objects,delayed,loops={},{},{}
local now=0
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
    local t={cancelled=false,object=object,info=info,props=props,played=false}
    function t:Play() self.played=true; for key,value in pairs(props) do object[key]=value end end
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
        Font={BuilderSansBold=1,BuilderSansMedium=2},TextXAlignment={Left=1,Right=2,Center=3},TextTruncate={AtEnd=1}},
    os=setmetatable({clock=function() return now end},{__index=os}),
    task={delay=function(seconds,fn) local item={fn=fn,at=now+seconds}; delayed[#delayed+1]=item; return item end,
        cancel=function(item) item.cancelled=true end},
},{__index=getfenv()}))
local Intro=build(function() return V end)
local function reset() objects,delayed,loops={},{},{}; now=0; return Intro.new() end
local function advance(untilTime)
    while true do
        local nextItem
        for _,item in ipairs(delayed) do
            if not item.cancelled and not item.ran and item.at<=untilTime and (not nextItem or item.at<nextItem.at) then nextItem=item end
        end
        if not nextItem then break end
        now=nextItem.at; nextItem.ran=true; nextItem.fn()
    end
    now=untilTime
end
local function text(value)
    for _,object in ipairs(objects) do if object.Text==value then return object end end
end
local function cancelled()
    assert(#loops==3,"logo shimmer, brand pulse and progress shimmer")
    for _,loop in ipairs(loops) do assert(loop.cancelled,"release every repeating animation") end
end
local function named(name)
    for _,object in ipairs(objects) do if object.Name==name then return object end end
end
local intro=reset()
local completed=0
local backdrop,star,name=named("Backdrop"),named("Star"),text("Astra")
assert(backdrop.Size[1]==1 and backdrop.Size[2]==1 and backdrop.BackgroundTransparency==0.28)
assert(star.Position[1]==name.Position[1] and star.Position[2]<name.Position[2],"center the name below the star")
local pulse
for _,loop in ipairs(loops) do if loop.object.Name=="AstraBrand" then pulse=loop end end
assert(pulse and pulse.info[1]==1.15 and pulse.info[5]==true and pulse.props.GroupTransparency==0.24)
intro.progress(0.7,"Loading preferences")
assert(text("70%") and text("Loading preferences"))
intro.progress(0.2)
assert(text("70%"),"progress cannot move backwards")
intro.progress(1)
assert(text("99%") and not text("100%"),"only a successful finish reaches 100%")
intro.finish(true,nil,function() completed+=1; assert(intro.gui.destroyed,"readiness follows GUI removal") end)
assert(text("100%") and text("Ready"))
advance(1)
assert(intro.alive,"a cached load still shows the reveal")
assert(completed==0,"animation still loading cannot release automation")
assert(pulse.played,"the centered star and name pulse before a fast load closes")
advance(3)
assert(not intro.alive and intro.gui.destroyed)
assert(completed==1)
intro.destroy(); assert(completed==1,"successful completion is signalled only once")
cancelled()
intro=reset()
intro.skip()
assert(intro.alive and not intro.gui.destroyed,"Skip hides the picture without stopping the loader")
assert(not named("Backdrop").Visible,"Skip restores the game immediately")
cancelled()
advance(1)
for _,loop in ipairs(loops) do if loop.object.Name=="AstraBrand" then assert(not loop.played,"Skip cannot start a delayed pulse") end end
intro.finish(false,"A test module failed")
assert(completed==1,"a failed load cannot release automation")
assert(text("A test module failed") and not text("100%"))
local close=text("Close")
assert(close and close.Parent.Parent==intro.gui,"skipped errors retain a visible close button")
close.MouseButton1Click.callback()
assert(not intro.alive)
intro=reset()
advance(1)
local runningPulse
for _,loop in ipairs(loops) do if loop.object.Name=="AstraBrand" then runningPulse=loop end end
assert(runningPulse.played,"pulse begins after the star/name reveal")
intro.finish(false,"A later test failure")
cancelled()
assert(named("AstraBrand").GroupTransparency==0 and text("A later test failure"),"errors stop pulsing and remain readable")
intro.destroy()
intro=reset()
advance(4)
intro.finish(true)
advance(4.4)
assert(intro.alive,"keep the successful fade visible")
advance(5)
assert(not intro.alive,"a long load does not add another two-second delay")
cancelled()
intro=reset()
intro.gui:Destroy()
assert(not intro.alive)
cancelled()
intro.finish(true,nil,function() completed+=1 end)
assert(completed==2,"an already dismissed splash cannot stall a completed load")
print("Astra intro passed: fullscreen dim, vertical branding, gentle pulse, progress, skip, errors and cleanup")
