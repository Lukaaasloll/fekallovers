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

-- A button press owns one snapshot. Never enqueue newly acquired stickers
-- or count placed, restricted, inbox or special items as spare copies.
local function book()
    local stats=req("actions").getStats()
    local data=stats and stats.Stickers and stats.Stickers.Book
    if type(data)~="table" then return nil end
    local files=require(game.ReplicatedStorage.Stickers.StickerFile)
    local entries,ids={},{}
    for _,raw in pairs(data) do
        local file=files.FromData(table.clone(raw))
        if file:GetCosmeticType()=="Sticker" and not file:IsSystemSticker()
            and file:IsPlaced()==false and file:IsOnHive()==false
            and file:IsInInbox()==false and file:IsTradeRestricted()==false then
            local id,name=file:GetIDString(),file:GetTypeName()
            if not id or not name or name=="" or ids[id] then return nil end
            ids[id]=true
            table.insert(entries,{id=id,name=name,file=file})
        end
    end
    return entries
end
local function discard()
    local menu=require(game.ReplicatedStorage.Gui.StickerMenus.StickerBookMenu)
    local entries=assert(book())
    local keep,removed={},0
    for _,item in ipairs(entries) do
        local first=keep[item.name]
        if not first then
            keep[item.name]=item.id
        else
            if not live() then break end
            local fresh,retained
            for _,other in ipairs(assert(book())) do
                if other.name==item.name then
                    if other.id==first then retained=true end
                    if other.id==item.id then fresh=other.file end
                end
            end
            if not retained or not fresh then return "Book changed. Stopped." end
            -- Let the native book handle any required confirmation. A timeout
            -- or a declined prompt must never trigger the next discard.
            menu.PromptDiscard(fresh)
            local confirmed=false
            for _=1,60 do
                task.wait(0.25)
                if not live() then return "Stopped." end
                local remaining=assert(book())
                local found,saved=false,false
                for _,other in ipairs(remaining) do
                    if other.id==item.id then found=true end
                    if other.id==first then saved=true end
                end
                if not found and saved and #remaining==#entries-removed-1 then confirmed=true; break end
            end
            if not confirmed then return "Discard not confirmed. Stopped." end
            removed+=1
        end
    end
    return removed==0 and "No spare stickers found." or ("Discarded %d duplicate stickers."):format(removed)
end
function St.discardDuplicates()
    if St.discarding then return "Already checking stickers." end
    St.discarding=true
    local ok,result=pcall(discard)
    St.discarding=false
    return ok and result or "Sticker Book unavailable. Stopped."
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
