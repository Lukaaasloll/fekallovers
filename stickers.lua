-- stickers.lua — free sticker pickups.
-- Hidden stickers: the server puts sticker parts around the map (workspace.HiddenStickers, each with a
-- ClickDetector, reach 50 studs). Clicking one is exactly what the game's own HiddenStickers client
-- does, so we fly next to it and click it. "Seeker" stickers are only clickable with the Sticker-Seeker
-- collector equipped (their reach is 0 otherwise) - those are left alone.
-- Nothing here spends tickets or donates stickers to the Sticker Stack (that removes them for good).
return function(req)
local SID = getgenv and getgenv().PollenixSID
local Move, S, Cfg = req("movement"), req("state"), req("config")
local Combat = req("combat")
local St = { picked = 0, last = "", skip = {} }
local function live() return not getgenv or getgenv().PollenixSID == SID end

-- Explicitly reviewed common types. Require both the ID and name so new,
-- renamed, valuable and seasonal stickers stay protected by default.
local common = {
    [13]="Traffic Light", [31]="Pyramid", [44]="Launching Rocket",
    [47]="Green Plus Sign", [48]="Green Check Mark", [60]="Colorful Buttons",
    [64]="Blowing Leaf", [66]="Baseball Swing", [70]="Yellow Hi", [76]="Red X",
    [81]="Green SELL", [86]="Atom Symbol", [89]="Alert Icon", [97]="Yellow Coffee Mug",
    [113]="Sprout", [117]="Tough Potato", [129]="Simple Skyscraper", [135]="Giraffe",
    [143]="Simple Sun", [153]="Rubber Duck", [158]="Rhubarb", [171]="Green Circle",
    [178]="Blue Square", [183]="Yellow Umbrella", [184]="Simple Cloud", [188]="Built Ship",
    [189]="Spatulate Leaf", [190]="Rhomboid Leaf", [191]="Reniform Leaf", [192]="Oblique Leaf",
    [193]="Lyrate Leaf", [194]="Lanceolate Leaf", [195]="Hastate Leaf", [196]="Elliptic Leaf",
    [197]="Cordate Leaf", [198]="Cunate Leaf",
}

-- Only the account's Stack determines eligible types. The Book supplies
-- individual copies and their placement, trade and inbox restrictions.
local function book(stats)
    stats=stats or req("actions").getStats()
    local data=stats and stats.Stickers and stats.Stickers.Book
    assert(type(data)=="table")
    local rs=game.ReplicatedStorage
    local stack=require(rs.StickerStack)
    local stackData=stack.GetStackData(stats)
    local names=stack.GetStickerStackMap(stats)
    assert(type(stackData.IDs)=="table" and type(names)=="table")
    local types={}
    for _,id in ipairs(stackData.IDs) do types[id]=true end
    local files=require(rs.Stickers.StickerFile)
    local entries,ids={},{}
    for _,raw in pairs(data) do
        local file=files.FromData(table.clone(raw))
        local id=file:GetIDString()
        assert(type(id)=="string" and id~="" and not ids[id])
        ids[id]=true
        if file:GetCosmeticType()=="Sticker" and not file:IsSystemSticker()
            and file:IsPlaced()==false and file:IsOnHive()==false
            and file:IsInInbox()==false and file:IsTradeRestricted()==false then
            local name=file:GetTypeName()
            assert(type(name)=="string" and name~="")
            local def=file:GetTypeDef()
            if def and common[def.ID]==name and names[name] and types[def.ID]
                and not (def.Limited or def.EventOnly or def.IsLimited or def.Seasonal) then
                table.insert(entries,{id=id,name=name,file=file})
            end
        end
    end
    return entries,ids
end

function St.duplicateCount(stats)
    return #book(stats)
end

local function matches(text,item,openedImmediately)
    local function normal(s)
        return s:lower():gsub("<[^>]+>",""):gsub("[^%w]+"," "):match("^%s*(.-)%s*$")
    end
    local question=normal(text)
    if not question:find("%f[%a]discard%f[%A]") then return false end
    -- A generic question is safe only when our own PromptDiscard opened
    -- it synchronously, with no scheduler turn for another dialog.
    if openedImmediately and (question=="discard this sticker"
        or question=="are you sure you want to discard this sticker"
        or question=="are you sure you want to permanently discard this sticker") then return true end
    local name=normal(item.name)
    return name~="" and (" "..question.." "):find(" "..name.." ",1,true)~=nil
end

-- PromptDiscard may yield until the question closes. Only confirm a new,
-- matching QuestionBox once, without simulating any mouse or keyboard input.
local function confirm(menu,item)
    local prompt=game.Players.LocalPlayer.PlayerGui.ScreenGui.QuestionBox
    local box=prompt.Box
    local button=box.YesButton
    if prompt.Visible or not live() or not (firesignal or getconnections) then return false end
    local failed=false
    task.spawn(function()
        local ok=pcall(menu.PromptDiscard,item.file)
        failed=not ok
    end)
    for attempt=1,40 do
        if not live() or failed then return false end
        if prompt.Visible then
            if not matches(box.TextBox.Text,item,attempt==1) or not button.Visible or not button.Active then return false end
            if firesignal then
                firesignal(button.MouseButton1Click)
            else
                local handlers=getconnections(button.MouseButton1Click)
                if #handlers~=1 then return false end
                handlers[1]:Fire()
            end
            return true
        end
        task.wait(0.05)
    end
    return false
end

local function discard()
    local menu=require(game.ReplicatedStorage.Gui.StickerMenus.StickerBookMenu)
    local queue=book()
    local entries=queue
    local removed=0
    for _,target in ipairs(queue) do
        local fresh
        for _,item in ipairs(entries) do
            if item.id==target.id and item.name==target.name then fresh=item break end
        end
        if not fresh then return "Book or Stack changed. Stopped." end
        if not confirm(menu,fresh) then return "Discard prompt not confirmed. Stopped." end
        local confirmed=false
        for _=1,12 do
            task.wait(0.5)
            if not live() then return "Stopped." end
            local remaining,ids=book()
            local found=false
            for _,item in ipairs(remaining) do
                if item.id==target.id then found=true end
            end
            if not found then
                -- Placing, trading restrictions or a Stack change can also
                -- remove a file from the eligible list without discarding it.
                if ids[target.id] or #remaining~=#entries-1 then return "Book or Stack changed. Stopped." end
                entries=remaining
                confirmed=true
                break
            end
        end
        if not confirmed then return "Discard not confirmed. Stopped." end
        removed+=1
    end
    return removed==0 and "No spare stacked stickers found." or ("Discarded %d duplicate stickers."):format(removed)
end
function St.discardDuplicates()
    if St.discarding then return "Already checking stickers." end
    St.discarding=true
    local ok,result=pcall(discard)
    St.discarding=false
    return ok and result or "Sticker Book or Stack unavailable. Stopped."
end

local function clickable(p)
    local cd = p:FindFirstChildOfClass("ClickDetector")
    return cd and cd.MaxActivationDistance > 0 and cd or nil
end

-- clickable hidden stickers, nearest first
function St.list()
    local out = {}
    local hs = workspace:FindFirstChild("HiddenStickers")
    local here = S.position and S.position()
    for _, p in ipairs(hs and hs:GetChildren() or {}) do
        if p:IsA("BasePart") and clickable(p) and os.clock() >= (St.skip[p] or 0) then
            out[#out + 1] = p
        end
    end
    if here then table.sort(out, function(a, b) return (a.Position - here).Magnitude < (b.Position - here).Magnitude end) end
    return out
end

local function click(cd)
    if fireclickdetector then
        local ok = pcall(fireclickdetector, cd)
        if ok then return true end
    end
    if getconnections then
        for _, c in ipairs(getconnections(cd.MouseClick)) do
            pcall(function() c:Fire(game.Players.LocalPlayer) end)
        end
        return true
    end
    return false
end

-- fly to one sticker, click it, wait until the server removes it
function St.grab(p)
    local cd = clickable(p)
    if not cd then return false end
    Move.tweenTo(p.Position + Vector3.new(0, 2, 0))
    task.wait(0.3)
    local t0 = os.clock()
    while p.Parent and os.clock() - t0 < 4 do
        click(cd)
        task.wait(0.8)
    end
    if p.Parent then
        St.skip[p] = os.clock() + 900       -- didn't take: leave it for 15 min
        St.last = "couldn't pick a sticker at " .. tostring(p.Position)
        return false
    end
    St.picked = St.picked + 1
    St.last = "picked a hidden sticker"
    return true
end

-- one pass over every clickable sticker (pauses the farm meanwhile)
function St.collectAll()
    local list = St.list()
    if #list == 0 then return 0 end
    local core = getgenv and getgenv().Pollenix
    local back = S.position and S.position()
    if core then core.paused = true end
    local n = 0
    pcall(function()
        for _, p in ipairs(list) do
            if not (live() and S.alive()) then break end
            if p.Parent and St.grab(p) then n = n + 1 end
        end
        if back then Move.tweenTo(back) end
    end)
    if core then core.paused = false end
    return n
end

-- self-starting loop: every 2 minutes when the farm isn't busy with something else
task.spawn(function()
    local lastPass = 0
    while live() do
        task.wait(5)
        local core = getgenv and getgenv().Pollenix
        local busy = Combat.busy or (core and (core.paused or core.converting or core.roboRound))
        if Cfg.flags.hiddenstickers and S.alive() and not busy and os.clock() - lastPass > 120 then
            lastPass = os.clock()
            pcall(St.collectAll)
        end
    end
end)

return St
end
