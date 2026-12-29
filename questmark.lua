-- Quest identity stays separate from its objective text, which can be shared by multiple quests.
return function()
local Q={}
function Q.summary(core,combat,flags,move)
    local quest=core.activeQuest
    if not quest or core.roboRound then return nil end
    local result=table.clone(quest)
    result.mode="SELECTED"
    if core.anomalyActive then result.mode="ANOMALY"
    elseif core.stopped or core.paused then result.mode="PAUSED"
    elseif core.converting then result.mode="CONVERTING"
    elseif combat.busy then result.mode="WAITING FOR COMBAT"
    elseif move and move.travelGen then result.mode="TRAVELLING"
    elseif core.running and core.targetField==quest.field and (core.targetReason==" (quest)" or core.targetReason==" (route)") then result.mode="FARMING" end
    return result
end
-- The planned destination is not proof that the player is already in its field.
function Q.forField(quest,position,field)
    if not quest or not position or not field or field.Name~=quest.field then return nil end
    if math.abs(position.X-field.Position.X)>field.Size.X/2
        or math.abs(position.Z-field.Position.Z)>field.Size.Z/2
        or math.abs(position.Y-field.Position.Y-3)>=10 then return nil end
    return quest
end
local function normal(text) return tostring(text):gsub("<.->",""):lower():gsub("[^%w]","") end
local function matches(label,quest)
    if label.Name~="TitleBar" or not (label:IsA("TextLabel") or label:IsA("TextButton")) then return false end
    local text,title,id=normal(label.Text),normal(quest.title),normal(quest.id)
    return (#title>3 and (text==title or text==normal(quest.npc or "")..title)) or (#id>3 and text==id)
end
function Q.checkbox(root,quest,checked)
    if not root or not quest then return end
    for _,label in ipairs(root:GetDescendants()) do
        if matches(label,quest) then
            local button=label.Parent and label.Parent:FindFirstChild("TrackButton")
            local box=button and button:FindFirstChild("Box")
            local symbol=box and box:FindFirstChild("Symbol")
            if symbol then symbol.Visible=checked end
        end
    end
end
function Q.new(color)
    local marked={}
    local M={}
    local function restore(entry)
        for object,properties in pairs(entry.properties) do
            for name,state in pairs(properties) do
                pcall(function() if object[name]==state.applied then object[name]=state.original end end)
            end
        end
        entry.rim:Destroy()
    end
    local function tint(entry,object,name,value)
        local properties=entry.properties[object]
        if not properties then properties={};entry.properties[object]=properties end
        local state=properties[name]
        if not state then state={original=object[name]};properties[name]=state
        elseif object[name]~=state.applied then state.original=object[name] end
        state.applied=value;object[name]=value
    end
    local function untint(entry,object,name)
        local properties=entry.properties[object]
        local state=properties and properties[name]
        if not state then return end
        if object[name]==state.applied then object[name]=state.original end
        properties[name]=nil
    end
    function M.clear()
        for box,entry in pairs(marked) do restore(entry);marked[box]=nil end
    end
    function M.paint(root,quest)
        local keep={}
        if root and quest then
            for _,label in ipairs(root:GetDescendants()) do
                if label.Name=="TitleBar" and (label:IsA("TextLabel") or label:IsA("TextButton")) then
                    if matches(label,quest) then
                        local box=label:FindFirstAncestor("QuestBox")
                        if box then
                            keep[box]=true
                            if not marked[box] then
                                local rim=Instance.new("UIStroke");rim.Name="AstraActiveQuest";rim.Color=color;rim.Thickness=2;rim.Parent=box
                                marked[box]={rim=rim,properties={}}
                            end
                            local entry=marked[box]
                            tint(entry,box,"BackgroundColor3",Color3.fromRGB(110,84,150))
                            for _,object in ipairs(box:GetDescendants()) do
                                if object.Name=="TitleBarBG" and object:IsA("Frame") then
                                    tint(entry,object,"BackgroundColor3",Color3.fromRGB(79,57,115))
                                    tint(entry,object,"BackgroundTransparency",0)
                                elseif object.Name=="TaskBar" and object:IsA("Frame") then
                                    tint(entry,object,"BackgroundColor3",Color3.fromRGB(207,184,234))
                                elseif object.Name=="FillBar" and object:IsA("Frame") then
                                    -- Completed rows have a native BarColorChange script.
                                    -- Release colour ownership once; never race its animation.
                                    if object:FindFirstChild("BarColorChange") or object.Size.X.Scale>=1 then
                                        untint(entry,object,"BackgroundColor3")
                                    else tint(entry,object,"BackgroundColor3",Color3.fromRGB(165,135,212)) end
                                elseif object.Name=="Description" and object:IsA("TextLabel") then
                                    tint(entry,object,"TextColor3",Color3.fromRGB(25,18,37))
                                end
                            end
                            tint(entry,label,"TextColor3",Color3.fromRGB(250,244,255))
                        end
                    end
                end
            end
        end
        for box,entry in pairs(marked) do if not keep[box] then restore(entry);marked[box]=nil end end
    end
    return M
end
return Q
end
