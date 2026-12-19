local build=require("../stickers")
local stats={Stickers={Book={}}}
local book=stats.Stickers.Book
local function add(id,name,kind,placed)
    table.insert(book,{id=id,name=name,kind=kind or "Sticker",placed=placed or false})
end
local File={}
File.__index=File
function File.FromData(raw) return setmetatable(raw,File) end
function File:GetIDString() return self.id end
function File:GetTypeName() return self.name end
function File:GetCosmeticType() return self.kind end
function File:IsSystemSticker() return false end
function File:IsPlaced() return self.placed end
function File:IsTradeRestricted() return false end
function File:IsInInbox() return false end
function File:IsOnHive() return false end
local menu,requests,accept={},0,true
function menu.PromptDiscard(file)
    requests+=1
    if not accept then return end
    for i,entry in ipairs(book) do
        if entry.id==file.id then table.remove(book,i); return end
    end
    error("Unknown sticker")
end
local storage={Stickers={StickerFile=File},Gui={StickerMenus={StickerBookMenu=menu}}}
setfenv(build,setmetatable({game={ReplicatedStorage=storage},require=function(m) return m end,
    task={spawn=function() end,wait=function() end}},{__index=getfenv()}))
local st=build(function() return {getStats=function() return stats end} end)
add(1,"Leaf")
add(2,"Leaf")
add(3,"Rare")
add(4,"Leaf")
add(5,"Leaf","Sticker",true)
add(6,"Leaf","Voucher")
assert(st.discardDuplicates()=="Discarded 2 duplicate stickers.")
assert(#book==4 and book[1].id==1 and book[2].id==3 and book[3].id==5 and book[4].id==6)
st.discardDuplicates()
assert(requests==2)
add(7,"Leaf")
add(8,"Leaf")
accept=false
assert(st.discardDuplicates():find("not confirmed") and requests==3)
add(8,"Leaf")
assert(st.discardDuplicates():find("unavailable") and requests==3)
print("Stickers passed: one pass, retain one, special and placed exclusions, cancelled prompt and ambiguous IDs")
