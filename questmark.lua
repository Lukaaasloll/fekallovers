-- Quest identity stays separate from its objective text, which can be shared by multiple quests.
return function()
local Q={}
function Q.summary(core,combat,flags,move)
    local quest=core.activeQuest
    if not quest or core.roboRound then return nil end
    local result=table.clone(quest)
    result.pinned=flags.pinnedQuestId==quest.id
    result.mode="SELECTED"
    if core.stopped or core.paused then result.mode="PAUSED"
    elseif core.converting then result.mode="CONVERTING"
    elseif combat.busy then result.mode="WAITING FOR COMBAT"
    elseif move and move.travelGen then result.mode="TRAVELLING"
    elseif core.running and core.targetField==quest.field and (core.targetReason==" (quest)" or core.targetReason==" (route)") then result.mode="FARMING" end
    return result
end
local function normal(text) return tostring(text):gsub("<.->",""):lower():gsub("[^%w]","") end
function Q.new(color)
    local marked={}
    local M={}
    function M.clear()
        for box,objects in pairs(marked) do for _,object in ipairs(objects) do pcall(function() object:Destroy() end) end;marked[box]=nil end
    end
    function M.paint(root,quest)
        local keep={}
        if root and quest then
            local title,id=normal(quest.title),normal(quest.id)
            for _,label in ipairs(root:GetDescendants()) do
                if label.Name=="TitleBar" and (label:IsA("TextLabel") or label:IsA("TextButton")) then
                    local text=normal(label.Text)
                    if (#title>3 and text:find(title,1,true)) or (#id>3 and text:find(id,1,true)) then
                        local box=label:FindFirstAncestor("QuestBox")
                        if box then
                            keep[box]=true
                            if not marked[box] then
                                local rim=Instance.new("UIStroke");rim.Name="AstraActiveQuest";rim.Color=color;rim.Thickness=2;rim.Parent=box
                                local tag=Instance.new("TextLabel");tag.Name="AstraQuestTag";tag.Size=UDim2.fromOffset(180,18);tag.Position=UDim2.new(1,-186,0,3)
                                tag.BackgroundTransparency=.15;tag.BackgroundColor3=Color3.fromRGB(28,26,38);tag.TextColor3=color;tag.TextSize=11;tag.BorderSizePixel=0;tag.Parent=box
                                marked[box]={rim,tag}
                            end
                            marked[box][2].Text=(quest.pinned and "PINNED · " or "")..quest.mode
                        end
                    end
                end
            end
        end
        for box,objects in pairs(marked) do if not keep[box] then for _,object in ipairs(objects) do object:Destroy() end;marked[box]=nil end end
    end
    return M
end
return Q
end
