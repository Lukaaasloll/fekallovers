-- stickers.lua — free sticker pickups.
-- Hidden stickers: the server puts sticker parts around the map (workspace.HiddenStickers, each with a
-- ClickDetector, reach 50 studs). Clicking one is exactly what the game's own HiddenStickers client
-- does, so we fly next to it and click it. "Seeker" stickers are only clickable with the Sticker-Seeker
-- collector equipped (their reach is 0 otherwise) - those are left alone.
-- Stack donations are opt-in, common duplicates only. Never buy a boost.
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
local function book(stats,missing)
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
            if def and common[def.ID]==name
                and not (def.Limited or def.EventOnly or def.IsLimited or def.Seasonal) then
                local stacked=names[name] and types[def.ID]
                local spare=missing and not names[name] and not types[def.ID]
                    and file:GetValidatedFlag()==true and not file:GetDupeFlag()
                if spare or (not missing and stacked) then
                    table.insert(entries,{id=id,name=name,file=file,image=def.Image,typeID=def.ID})
                end
            end
        end
    end
    return entries,ids
end

function St.duplicateCount(stats)
    return #book(stats)
end

-- Match the whole question: a common sticker can be part of a rarer name.
local function matches(text,item)
    local function normal(s)
        return s:lower():gsub("<[^>]+>",""):gsub("%s+"," "):match("^%s*(.-)%s*$")
    end
    local question=normal(text)
    local sticker=normal(item.name).." sticker?"
    return question=="permanently discard "..sticker or question=="discard "..sticker
end

local function press(button)
    if not button or not button.Visible or not button.Active then return false end
    if firesignal then
        firesignal(button.MouseButton1Click)
    else
        local handlers=getconnections(button.MouseButton1Click)
        if #handlers~=1 then return false end
        handlers[1]:Fire()
    end
    return true
end

-- Keep only this named prompt off screen during the native input lock.
-- Restore its position on cancellation, replacement, reload and errors.
local function confirm(open,question,active,followup)
    local prompt=game.Players.LocalPlayer.PlayerGui.ScreenGui.QuestionBox
    local box=prompt.Box
    local button=box.YesButton
    if prompt.Visible or not active() or not (firesignal or getconnections) then return false end
    local original,hidden=prompt.Position,UDim2.fromScale(-5,-5)
    local frame=game:GetService("RunService").PreRender
    local failed,openedAt,sent,stage,closedAt=false,nil,false,0,nil
    local deadline=os.clock()+3
    task.spawn(function()
        local success,value=pcall(open)
        failed=not success or value==false
    end)
    local ok,result=pcall(function()
        repeat
            if not active() or failed then return false end
            if prompt.Visible then
                local nextStage=question(box.TextBox.Text)
                if not nextStage or (nextStage~=stage and nextStage~=stage+1) then return false end
                if nextStage~=stage then
                    if stage>0 and not sent then return false end
                    stage,openedAt,sent,closedAt=nextStage,os.clock(),false,nil
                    prompt.Position=hidden
                elseif closedAt then
                    return false
                end
                if not sent and os.clock()-openedAt>=0.25 and box.Visible and button.Text:lower()=="yes" then
                    sent=press(button)
                end
            elseif openedAt then
                if not sent then return false end
                if stage==2 or not followup then return true end
                closedAt=closedAt or os.clock()
                if os.clock()-closedAt>=0.4 then return true end
            end
            frame:Wait()
        until os.clock()>=deadline
        return false
    end)
    if openedAt and prompt.Position==hidden then prompt.Position=original end
    return ok and result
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
        local function open() menu.PromptDiscard(fresh.file) end
        local function question(text) return matches(text,fresh) and 1 end
        if not confirm(open,question,live) then return "Discard prompt not confirmed. Stopped." end
        local confirmed=false
        for attempt=1,12 do
            if attempt>1 then task.wait(0.5) end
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
    if St.discarding or St.stacking then return "Already checking stickers." end
    St.discarding=true
    local ok,result=pcall(discard)
    St.discarding=false
    return ok and result or "Sticker Book or Stack unavailable. Stopped."
end

-- Pick the largest surplus, with a stable tie break. Only unstacked,
-- validated, freely available copies count toward the two-copy minimum.
function St.stackCandidate(stats)
    local stack=require(game.ReplicatedStorage.StickerStack)
    if not stack.IsOffCooldown(stats) then return nil,"On cooldown" end
    local counts,best={},nil
    for _,item in ipairs(book(stats,true)) do
        local n=(counts[item.name] or 0)+1
        counts[item.name]=n
        if n>=2 and type(item.image)=="string" and item.image~="" and
            (not best or n>best.count or (n==best.count and item.name<best.name)) then
            best={name=item.name,count=n,image=item.image,typeID=item.typeID}
        end
    end
    if not best then return nil,"Waiting for a common duplicate" end
    return best
end

-- Walk around the back of the ledge. A direct approach from Pine Tree
-- reaches two 21-stud walls, both taller than an ordinary jump.
local stairs={
    {-411,65,-89},{-411,76,-105},{-411,86,-123},{-390,86,-124},
    {-390,86,-239},{-425,93,-239},{-442,100,-228},{-442,107,-195},
}
local function approach(goal,active)
    if (S.position()-goal).Magnitude<=9 then return true end
    if Move.method=="Walk" then
        for _,point in ipairs(stairs) do
            if not active() then return false end
            local dest=Vector3.new(unpack(point))
            Move.tweenTo(dest)
            task.wait(0.18)
            if not active() or (S.position()-dest).Magnitude>14 then return false end
        end
    end
    if not active() then return false end
    Move.tweenTo(goal)
    task.wait(0.4)
    return active() and (S.position()-goal).Magnitude<=9
end

local function stackTile(gui,image)
    local inventory=gui:FindFirstChild("InventoryFrame")
    local found
    for _,v in ipairs(inventory and inventory:GetDescendants() or {}) do
        if v.Name=="ObjButton" and v:IsA("GuiButton") then
            local icon=v.Parent:FindFirstChild("ObjImage")
            if icon and icon.Image==image then
                if found then return nil end
                found=v
            end
        end
    end
    return found
end

local function stackQuestion(text,name)
    local sticker=name.." Sticker"
    if text:match("^[^\r\n]+")=='Add "'..sticker..'" to the Stack?' then return 1 end
    if text=="The "..sticker.." will be permanently removed from your inventory. Continue?" then return 2 end
end

local function stackVisit(core,stats)
    local function active()
        return live() and Cfg.flags.autoStickerStack and not core.stopped and not core.converting
            and not Combat.busy and not core.roboRound and S.alive()
    end
    if not active() or core.paused or Move.travelGen then return "Waiting for farm" end
    if req("route").bees(stats)<15 then return "Requires 15 bees" end
    local item,why=St.stackCandidate(stats)
    if not item then return why end
    local ui=game.Players.LocalPlayer.PlayerGui.ScreenGui
    local popups=ui.MiscPopUpFrame
    local function occupied()
        return ui.QuestionBox.Visible or popups:FindFirstChild("StickerStackGui")
    end
    if occupied() then return "Waiting for menu" end
    local goal=workspace.Toys["Sticker Stack"].Platform.Position
    local gui
    local function donate()
        if not approach(goal,active) then return "Could not reach Sticker Stack" end
        local btn=ui.ActivateButton
        if occupied() or btn.TextBox.Text~="Add a Sticker to the Sticker Stack" or not press(btn) then
            return "Stack unavailable"
        end
        local tile
        for _=1,30 do
            task.wait(0.1)
            gui=popups:FindFirstChild("StickerStackGui")
            if not active() then return "Stopped" end
            if gui and gui.Visible then tile=stackTile(gui,item.image) end
            if tile then break end
        end
        if not tile then return "Sticker not offered" end
        -- Recheck after the walk and the menu load, before any permanent action.
        local fresh=St.stackCandidate(req("actions").getStats())
        if not fresh or fresh.name~=item.name or fresh.image~=item.image then return "Inventory changed" end
        local function open() return press(tile) end
        local function question(text) return stackQuestion(text,item.name) end
        if not confirm(open,question,active,true) then return "Donation not confirmed" end
        for _=1,8 do
            task.wait(0.5)
            if not live() then return "Stopped" end
            local after=req("actions").getStats()
            local stack=require(game.ReplicatedStorage.StickerStack)
            if stack.GetStickerStackMap(after)[item.name] and table.find(stack.GetStackData(after).IDs,item.typeID) then
                return "Added "..item.name
            end
        end
        return "Waiting for Stack update"
    end
    local status="Adding "..item.name.." to Sticker Stack"
    core.paused,core.pauseWhat,St.stackStatus=true,status,status
    local ok,result=pcall(donate)
    if not ok then St.stackError=tostring(result) end
    if gui and gui.Parent and gui.Visible and not ui.QuestionBox.Visible then
        pcall(function() press(gui.CloseButton) end)
    end
    if core.pauseWhat==status then core.paused,core.pauseWhat=false,nil end
    return ok and result or "Stack unavailable"
end

function St.stackOnce(core)
    if St.stacking or St.discarding or not Cfg.flags.autoStickerStack then return end
    St.stacking,St.stackError=true,nil
    local ok,result=pcall(function() return stackVisit(core,req("actions").getStats()) end)
    if not ok then St.stackError=tostring(result) end
    St.stackStatus=ok and result or "Stack unavailable"
    St.stacking=false
    return St.stackStatus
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
    local lastPass, nextStack = 0,0
    while live() do
        task.wait(5)
        local core = getgenv and getgenv().Pollenix
        local busy = Combat.busy or (core and (core.paused or core.converting or core.roboRound))
        if not live() then break end
        if Cfg.flags.autoStickerStack and core and not busy and not core.stopped and not Move.travelGen
            and os.clock()>=nextStack and S.alive() then
            St.stackOnce(core)
            nextStack=os.clock()+60
        elseif Cfg.flags.hiddenstickers and S.alive() and not busy and os.clock() - lastPass > 120 then
            lastPass = os.clock()
            pcall(St.collectAll)
        end
    end
end)

return St
end
