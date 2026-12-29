return function(req)
local P,H,A,Cfg=req("hivecombo_plan"),req("hive"),req("actions"),req("config")
local RS=game:GetService("ReplicatedStorage")
local SID=getgenv().AstraSID
local C={status="Select a combo, then preview its Slot-Swapper plan",running=false}
local api,swapper,mutations
local function policy()
    local keys={};for key,value in pairs(Cfg.flags.comboLockedSlots or {}) do if value then keys[#keys+1]=key end end
    table.sort(keys);return tostring(Cfg.flags.comboProtectActive~=false)..":"..table.concat(keys,",")
end
local function setup()
    api=api or require(RS:WaitForChild("HiveCombos"))
    swapper=swapper or require(RS:WaitForChild("SlotSwapper"))
    mutations=mutations or require(RS.BeeStats.BeeMutations)
end
local function stats() return require(RS.ClientStatCache):Get() end
local function snapshot()
    local st=stats();return P.flatten(st.Honeycomb or {},st.UnlockedCells),tonumber(st.Eggs and st.Eggs["Slot-Swapper"]) or 0,st
end
local function verify(map,id,active)
    for _,combo in ipairs(api.Resolve(P.expand(map),active).Active) do if combo.Name==id then return true end end
    return false
end
function C.catalog()
    local ok,result=pcall(function()
        setup();local out={}
        for _,def in ipairs(api.GetAll()) do if not def.Hidden then out[#out+1]={id=def.Name,name=def.PlainName or def.Name} end end
        table.sort(out,function(a,b) return a.name<b.name end);return out
    end)
    if ok then return result end
    C.status="Combo definitions unavailable: "..tostring(result);return {}
end
function C.preview(id)
    if C.running then return end
    C.plan=nil
    local ok,plan,why=pcall(function()
        setup();local def=api.Get(id);if not def then return nil,"Choose a valid combo" end
        local map,count,st=snapshot();local locked=table.clone(Cfg.flags.comboLockedSlots or {})
        local active=st.HiveCombos and st.HiveCombos.Active or {}
        if Cfg.flags.comboProtectActive~=false then
            for _,combo in ipairs(active) do for _,slot in ipairs(api.GetSlots(combo.Name,combo.X,combo.Y) or {}) do locked[P.key(slot[1],slot[2])]=true end end
        end
        local result,reason=P.plan(def,map,{locked=locked,
            mutationGroup=function(key) local d=mutations.GetMutationDef(key);return d and d.Group end,
            canSwap=function(state,a,b) local x,y=P.coords(a);local u,v=P.coords(b);return swapper.Check(P.expand(state),st.UnlockedCells,x,y,u,v)==true end,
            verify=function(state) return verify(state,id,active) end})
        if result then
            result.name=def.PlainName or id;result.have=count;result.active=active
            result.policy=policy();result.version=api.GetVersion()
            local lines={result.name..": "..#result.moves.." Slot-Swappers needed (owned "..count..")"}
            for i,move in ipairs(result.moves) do lines[#lines+1]=i..". "..move.from.." <-> "..move.to end
            if #result.moves==0 then lines[#lines+1]="Already active; no items needed" end
            result.text=table.concat(lines,"\n")
        end
        return result,reason
    end)
    C.plan=ok and plan or nil;C.status=C.plan and C.plan.text or tostring(ok and why or plan)
    return C.plan
end
function C.stop() C.running=false end
function C.start()
    local plan=C.plan
    if C.running or not plan then C.status="Preview an arrangement first";return end
    local budget=tonumber(Cfg.flags.comboMaxSwaps) or 5
    if plan.policy~=policy() or plan.version~=api.GetVersion() then C.status="Protections or combo definitions changed; preview again";return end
    if #plan.moves>budget or #plan.moves>plan.have then C.status="Not enough owned Slot-Swappers or swap budget";return end
    local core=getgenv().Astra;local combat=getgenv().AstraMods and getgenv().AstraMods.combat
    if not core or core.stopped or core.paused or core.converting or core.roboRound or (combat and combat.busy) then C.status="Wait until farming, conversion or combat releases the character";return end
    for _,flag in ipairs({"rj","mutations","giftedbasic","feed"}) do if Cfg.flags[flag] then C.status="Stop other hive automation before arranging";return end end
    C.running=true
    task.spawn(function()
        local previousPause,previousWhat=core.paused,core.pauseWhat
        core.paused,core.pauseWhat=true,"Arranging hive combo"
        local operation={};A.hiveSwapBusy=operation
        local function active()
            if not C.running or getgenv().AstraSID~=SID or core.stopped or core.pauseWhat~="Arranging hive combo" then return false end
            if policy()~=plan.policy or (tonumber(Cfg.flags.comboMaxSwaps) or 5)<#plan.moves then return false end
            for _,flag in ipairs({"rj","mutations","giftedbasic","feed"}) do if Cfg.flags[flag] then return false end end
            return true
        end
        local ok,done,message=pcall(function()
            if not H.nearHive() then
                local S,Move=req("state"),req("movement");local pos=S.hivePosition()
                if not pos or not Move.tweenTo(pos) then return false,"Could not reach your hive" end
            end
            if not active() or not H.nearHive() then return false,"Stopped or not at your hive" end
            return P.execute(plan,{budget=budget,active=active,clock=os.clock,wait=task.wait,snapshot=snapshot,
                swap=function(a,b) local x,y=P.coords(a);local u,v=P.coords(b);return A.swapHiveSlots(x,y,u,v) end,
                verify=function() local map,_,st=snapshot();return verify(map,plan.combo,st.HiveCombos and st.HiveCombos.Active) end,
                progress=function(i,n) C.status=("Arranging %s: %d / %d swaps confirmed"):format(plan.name,i,n) end})
        end)
        C.status=ok and tostring(message) or tostring(done)
        C.running=false;C.plan=nil
        if A.hiveSwapBusy==operation then A.hiveSwapBusy=nil end
        if core.pauseWhat=="Arranging hive combo" then core.paused,core.pauseWhat=previousPause,previousWhat end
    end)
end
return C
end
