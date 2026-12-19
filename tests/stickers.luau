local build=require("../stickers")
local book,stack,names={},{IDs={143,64,69,76}},{["Simple Sun"]=true,["Blowing Leaf"]=true,["Diamond Cluster"]=true,["Red X"]=true}
local stats={Stickers={Book=book}}
local function add(id,name,kind,flags)
    local f=flags or {}
    f.id,f.name,f.kind=tostring(id),name,kind
    table.insert(book,f)
end
local File={}
File.__index=File
function File.FromData(raw) return setmetatable(raw,File) end
function File:GetIDString() return self.id end
function File:GetTypeName() return self.name end
function File:GetTypeDef() return {ID=self.kind,Limited=self.limited,Image=tostring(self.kind)} end
function File:GetValidatedFlag() return not self.unverified end
function File:GetDupeFlag() return false end
function File:GetCosmeticType() return self.voucher and "Voucher" or "Sticker" end
function File:IsSystemSticker() return self.system end
function File:IsPlaced() return self.placed or false end
function File:IsTradeRestricted() return self.restricted or false end
function File:IsInInbox() return self.inbox or false end
function File:IsOnHive() return self.hive or false end
local button={Visible=true,Active=true,Text="Yes",MouseButton1Click={}}
local prompt={Visible=false,Position="normal",Box={Visible=true,YesButton=button,TextBox={}}}
local menu,requests,clicks={},0,0
local active,mode,now,opened=nil,nil,0,0
function menu.PromptDiscard(file)
    requests+=1
    active=file
    if mode=="timeout" then return end
    prompt.Visible=true
    opened=now
    button.Active=mode~="late"
    prompt.Box.TextBox.Text=mode=="other" and "Transform Lion Bee?"
        or mode=="wrong" and "Discard Simple Sun Sticker?"
        or mode=="similar" and "Permanently discard Rare Blowing Leaf Sticker?"
        or mode=="generic" and "Discard this Sticker?"
        or ("Permanently discard <b>"..file.name.." Sticker</b>?")
end
local function click(signal)
    assert(signal==button.MouseButton1Click and prompt.Visible)
    assert(now-opened>=0.25 and button.Active,"the game ignores early input")
    assert(prompt.Position=="hidden")
    if mode=="error" then error("no input") end
    clicks+=1
    prompt.Visible=false
    if mode=="rejected" then return end
    for i,entry in ipairs(book) do
        if entry.id==active.id then
            if mode=="placed" then entry.placed=true; return end
            table.remove(book,i)
            if mode=="changed" then add(90,"Simple Sun",143) end
            return
        end
    end
    error("Unknown sticker")
end
local storage={Stickers={StickerFile=File},Gui={StickerMenus={StickerBookMenu=menu}},
    StickerStack={GetStackData=function(s) assert(s==stats); return stack end,
        GetStickerStackMap=function(s) assert(s==stats); return names end}}
local frame={}
function frame:Wait()
    if prompt.Visible then assert(prompt.Position=="hidden","visible during rendering") end
    self.advance(0.05)
end
local game={ReplicatedStorage=storage,Players={LocalPlayer={PlayerGui={ScreenGui={QuestionBox=prompt}}}},
    GetService=function(_,k) assert(k=="RunService") return {PreRender=frame} end}
setfenv(build,setmetatable({game=game,require=function(m) return m end,firesignal=click,
    os={clock=function() return now end},
    UDim2={fromScale=function(x,y) assert(x< -3 and y< -3); return "hidden" end},
    task={spawn=function(fn) if fn==nil then return end; coroutine.resume(coroutine.create(fn)) end,
        wait=function(dt)
            now+=dt
            if now-opened>=0.15 then
                if mode=="replaced" then prompt.Box.TextBox.Text="Transform Lion Bee?" end
                if mode=="closed" then prompt.Visible=false end
            end
            if mode=="late" and now-opened>=0.7 then button.Active=true end
            coroutine.yield()
        end}},{__index=getfenv()}))
local st=build(function() return {getStats=function() return stats end} end)
frame.advance=getfenv(build).task.wait
local function run()
    local co=coroutine.create(st.discardDuplicates)
    for _=1,100 do
        local ok,result=coroutine.resume(co)
        assert(ok,tostring(result))
        if coroutine.status(co)=="dead" then assert(prompt.Position=="normal"); return result end
    end
    error("Discard loop did not finish")
end

add(1,"Simple Sun",143)
add(2,"Blowing Leaf",64)
add(3,"Blowing Leaf",64)
add(4,"Diamond Cluster",69)
add(5,"Red X",76,{limited=true})
add(6,"Simple Cloud",184)
add(7,"Simple Cloud",184)
add(8,"Simple Sun",999)
for i,key in ipairs({"placed","hive","inbox","restricted","voucher","system"}) do
    add(8+i,"Simple Sun",143,{[key]=true})
end
assert(st.duplicateCount()==3 and requests==0)
assert(run()=="Discarded 3 duplicate stickers.")
assert(#book==11 and book[1].id=="4" and st.duplicateCount()==0 and clicks==3)
add(30,"Blowing Leaf",64)
prompt.Visible=true
assert(run():find("not confirmed") and requests==3)
for _,what in ipairs({"other","wrong","similar","generic","replaced","closed","timeout","error","rejected"}) do
    mode=what
    prompt.Visible=false
    assert(run():find("not confirmed"),what)
end
assert(clicks==4 and st.duplicateCount()==1)
mode="late"
assert(run()=="Discarded 1 duplicate stickers.")
assert(now-opened>=0.7)
add(36,"Simple Sun",143)
mode="placed"
assert(run():find("changed") and st.duplicateCount()==0)
add(31,"Blowing Leaf",64)
add(32,"Simple Sun",143)
mode="changed"
assert(run():find("changed") and st.duplicateCount()==2)
add(32,"Simple Sun",143)
assert(run():find("unavailable") and clicks==7)
stack=nil
assert(run():find("unavailable") and clicks==7)
print("Stack cleanup passed: delayed Yes, replaced and closed prompts, protected types, inventory changes and timeout")

-- Only the native inventory tile is selectable. No Ticket button participates.
table.clear(book)
stack={IDs={143}}
names={["Simple Sun"]=true}
prompt.Visible=false
local ready=true
storage.StickerStack.IsOffCooldown=function() return ready end
local flags={autoStickerStack=true}
local core={}
local ui=game.Players.LocalPlayer.PlayerGui.ScreenGui
local env=getfenv(build)
local pad=setmetatable({},{__sub=function() return {Magnitude=3} end})
env.workspace={Toys={["Sticker Stack"]={Platform={Position=pad}}}}
local dependencies={
    config={flags=flags}, combat={}, movement={method="Walk"},
    state={alive=function() return true end,position=function() return pad end},
    actions={getStats=function() return stats end}, route={bees=function() return 20 end},
}
local auto=build(function(k) return dependencies[k] end)
local tile={Name="ObjButton",Visible=true,Active=true,MouseButton1Click="tile",
    IsA=function(_,kind) return kind=="GuiButton" end,
    Parent={FindFirstChild=function() return {Image="196"} end}}
local gui={Visible=true,Parent=true,FindFirstChild=function(self,name) return self[name] end,
    InventoryFrame={GetDescendants=function() return {tile} end},
    CloseButton={Visible=true,Active=true,MouseButton1Click="close"}}
local openedGui,stage,donations=nil,0,0
ui.MiscPopUpFrame={FindFirstChild=function() return openedGui end}
ui.ActivateButton={Visible=true,Active=true,MouseButton1Click="open",
    TextBox={Text="Add a Sticker to the Sticker Stack"}}
env.firesignal=function(signal)
    if signal=="open" then
        openedGui=gui
        if mode=="lost" then table.remove(book) end
    elseif signal=="close" then
        openedGui=nil
    elseif signal=="tile" then
        prompt.Visible=true
        stage=1
        prompt.Box.TextBox.Text=mode=="tickets" and "Spend 25 Tickets?" or
            'Add "Elliptic Leaf Sticker" to the Stack?\nRewards: 5 Tickets'
    else
        assert(signal==button.MouseButton1Click and prompt.Position=="hidden" and mode~="tickets")
        if stage==1 then
            stage=2
            prompt.Box.TextBox.Text="The Elliptic Leaf Sticker will be permanently removed from your inventory. Continue?"
        else
            assert(stage==2)
            donations+=1
            prompt.Visible=false
            names["Elliptic Leaf"]=true
            table.insert(stack.IDs,196)
            table.remove(book)
            ready=false
        end
    end
end
local function donate()
    local co=coroutine.create(function() return auto.stackOnce(core) end)
    for _=1,100 do
        local ok,result=coroutine.resume(co)
        assert(ok,tostring(result))
        if coroutine.status(co)=="dead" then
            assert(not auto.stacking and not core.paused and not core.pauseWhat and prompt.Position=="normal")
            assert(not auto.stackError,tostring(auto.stackError))
            return result
        end
    end
    error("Stack loop did not finish")
end
for i=1,3 do
    add(i,"Diamond Cluster",69)
    add(i+3,"Simple Sun",143)
    add(i+6,"Red X",76,{limited=true})
end
add(20,"Elliptic Leaf",196)
add(21,"Elliptic Leaf",196,{placed=true})
add(22,"Elliptic Leaf",196,{unverified=true})
assert(not auto.stackCandidate(stats))
add(23,"Elliptic Leaf",196)
assert(auto.stackCandidate(stats).count==2)
flags.autoStickerStack=false
assert(not donate())
flags.autoStickerStack=true
mode="lost"
assert(donate()=="Inventory changed" and donations==0)
add(24,"Elliptic Leaf",196)
mode="tickets"
assert(donate()=="Donation not confirmed" and donations==0)
prompt.Visible,openedGui=false,nil
mode="donate"
assert(donate()=="Added Elliptic Leaf" and donations==1)
assert(donate()=="On cooldown" and donations==1)
ready=true
assert(not auto.stackCandidate(stats))
print("Sticker Stack passed: exclusions, two free copies, recheck, ticket refusal, two confirmations and cooldown")
