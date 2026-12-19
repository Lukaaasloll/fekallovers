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
function File:GetTypeDef() return {ID=self.kind,Limited=self.limited} end
function File:GetCosmeticType() return self.voucher and "Voucher" or "Sticker" end
function File:IsSystemSticker() return self.system end
function File:IsPlaced() return self.placed or false end
function File:IsTradeRestricted() return self.restricted or false end
function File:IsInInbox() return self.inbox or false end
function File:IsOnHive() return self.hive or false end
local button={Visible=true,Active=true,Text="Yes",MouseButton1Click={}}
local prompt={Visible=false,Box={Visible=true,YesButton=button,TextBox={}}}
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
    assert(now-opened>=0.4 and button.Active,"the game ignores early input")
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
local game={ReplicatedStorage=storage,Players={LocalPlayer={PlayerGui={ScreenGui={QuestionBox=prompt}}}}}
setfenv(build,setmetatable({game=game,require=function(m) return m end,firesignal=click,
    os={clock=function() return now end},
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
local function run()
    local co=coroutine.create(st.discardDuplicates)
    for _=1,100 do
        local ok,result=coroutine.resume(co)
        assert(ok,tostring(result))
        if coroutine.status(co)=="dead" then return result end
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
for _,what in ipairs({"other","wrong","similar","generic","replaced","closed","timeout","rejected"}) do
    mode=what
    prompt.Visible=false
    assert(run():find("not confirmed"),what)
end
assert(clicks==4 and st.duplicateCount()==1)
mode="late"
assert(run()=="Discarded 1 duplicate stickers.")
assert(now-opened>=1.2)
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
