-- Follow settled fields, then fight on foot. Never chase Windy's airborne position.
return function(req)
local W={}
local Field=req("fieldbounds")
local Battle=req("battle_tokens")
local function gap(a,b) return math.sqrt((a.X-b.X)^2+(a.Z-b.Z)^2) end
local function contains(f,p,margin)
    return math.abs(p.X-f.Position.X)<=f.Size.X/2-margin
        and math.abs(p.Z-f.Position.Z)<=f.Size.Z/2-margin
end
function W.inField(f,p)
    return Field.onField(f,p)
end
function W.new(clock)
    local settled,candidate,since,previous,at,stableAt
    local goal,anchor,field,lastPosition,lastProgress,chosenAt,lastHealthy
    local side=1
    local P={}
    function P.observe(boss,fields,velocity)
        local now=clock()
        local speed=velocity and math.sqrt(velocity.X^2+velocity.Z^2) or 0
        local vertical=velocity and math.abs(velocity.Y) or 0
        if previous and now>at then
            speed=math.max(speed,gap(previous,boss)/(now-at))
            vertical=math.max(vertical,math.abs(previous.Y-boss.Y)/(now-at))
        end
        previous,at=boss,now
        local selected,best
        for _,f in ipairs(fields) do
            local height=boss.Y-f.Position.Y
            if f.Name~="Ant Field" and height>=-6 and height<=35 and contains(f,boss,2) then
                if not best or math.abs(height)<best then selected,best=f,math.abs(height) end
            end
        end
        -- Revoke a settled field as soon as Windy starts moving, even while her
        -- XZ projection is still over that same field. Vertical takeoff counts too.
        if not selected or speed>12 or vertical>8 then
            settled,candidate,since,stableAt=nil,nil,nil,nil
        else
            if selected~=candidate then candidate,since,stableAt=selected,now,boss end
            if gap(stableAt,boss)>6 or math.abs(stableAt.Y-boss.Y)>3 then since,stableAt=now,boss end
            if now-since>=1.25 then settled=selected else settled=nil end
        end
        return settled
    end
    function P.point(f,boss,me,healthy,safe,walkable)
        local now=clock()
        if field~=f then
            goal,anchor,lastPosition=nil,nil,nil;lastProgress=now;side=1;field=f
        end
        if not lastPosition or gap(me,lastPosition)>=.6 then lastPosition,lastProgress=me,now end
        local stalled=now-lastProgress>1.4
        if goal and lastHealthy==healthy and not stalled and gap(me,goal)>3 and gap(boss,anchor)<8 and now-chosenAt<2.5
            and Battle.pathSafe(f,me,goal,boss,safe,walkable) then return goal end
        if stalled then side=-side;lastProgress=now end
        local distance=gap(me,boss)
        local angle=math.atan2(me.Z-boss.Z,me.X-boss.X)
        local radius=healthy and 23 or 36
        -- Small arcs keep the path outside melee range instead of cutting through the boss.
        local turn=distance<16 and 0 or math.rad(25)*side
        goal=nil
        for _,offset in ipairs({0,20,-20,45,-45,75,-75,110,-110,150,-150,180}) do
            local a=angle+turn+math.rad(offset)
            local p=Vector3.new(boss.X+math.cos(a)*radius,f.Position.Y+3,boss.Z+math.sin(a)*radius)
            if not Field.contains(f,p) then continue end
            if Battle.pathSafe(f,me,p,boss,safe,walkable) then goal=p;break end
        end
        if not goal then goal=Field.recover(f,me,safe,function(from,to) return Battle.pathSafe(f,from,to,boss,safe,walkable) end) end
        anchor,chosenAt,lastHealthy=boss,now,healthy
        return goal
    end
    return P
end
function W.fight(ctx)
    local clock=ctx.clock or os.clock
    local planner=W.new(clock)
    local began,nextTrip,landed=clock(),0,false
    local actor,heldField
    ctx.release()
    while ctx.active() and ctx.alive() and clock()-began<300 do
        local _,root,hum=ctx.char()
        if not (root and hum) then break end
        actor=actor or root
        if root~=actor then break end
        local field=planner.observe(ctx.target.root.Position,ctx.fields(),ctx.target.root.AssemblyLinearVelocity)
        if not field then
            ctx.status("Waiting for Windy to settle in a field",heldField and heldField.Name)
            if heldField and root.Position.Y>heldField.Position.Y+13 then
                -- A tornado / jump can lift us above the field. Let gravity land
                -- the character; starting a tween here caused unexplained flights.
                hum:Move(Vector3.zero,false)
            elseif heldField and not W.inField(heldField,root.Position) then
                local nearby=Field.onField(heldField,root.Position,-20)
                local recovery=Field.recover(heldField,root.Position,ctx.safe,nearby and ctx.walkable or function(_,to) return ctx.walkable(to,to) end)
                if recovery and nearby then hum:MoveTo(recovery)
                else hum:Move(Vector3.zero,false) end
            else hum:Move(Vector3.zero,false) end
            landed=false
        elseif root.Position.Y>field.Position.Y+13 and (heldField==field or contains(field,root.Position,-20)) then
            ctx.status("Landing back in "..field.Name,field.Name)
            hum:Move(Vector3.zero,false)
        elseif not W.inField(field,root.Position) and Field.onField(field,root.Position,-20) then
            ctx.status("Returning inside "..field.Name,field.Name)
            local recovery=Field.recover(field,root.Position,ctx.safe,ctx.walkable)
            if recovery then hum:MoveTo(recovery) else hum:Move(Vector3.zero,false) end
        elseif not W.inField(field,root.Position) then
            ctx.status("Following Windy to "..field.Name,field.Name)
            if clock()>=nextTrip then
                local goal=planner.point(field,ctx.target.root.Position,root.Position,true,ctx.safe,function(_,to) return ctx.walkable(to,to) end)
                if goal then
                    ctx.fly(goal,function()
                        -- Finish the fixed landing if Windy leaves again; aborting
                        -- mid-transfer would drop the character between fields.
                        return ctx.active() and ctx.alive()
                    end)
                    ctx.release()
                    local _,arrived=ctx.char()
                    if arrived and W.inField(field,arrived.Position) then heldField=field end
                end
                nextTrip=clock()+2
            end
            landed=false
        else
            heldField=field
            if not landed then ctx.release();landed=true end
            local healthy=hum.Health/math.max(1,hum.MaxHealth)>.45
            local goal,name
            if ctx.tokens then goal,name=ctx.tokens(field,root.Position,ctx.target.root.Position,healthy) end
            ctx.status(goal and ("Collecting "..name.." during Windy fight") or ("Walking around Windy in "..field.Name),field.Name)
            goal=goal or planner.point(field,ctx.target.root.Position,root.Position,healthy,ctx.safe,ctx.walkable)
            if ctx.walk then ctx.walk(goal,name~=nil)
            elseif goal and (not name or gap(root.Position,goal)>.9) then hum:MoveTo(goal)
            else hum:Move(Vector3.zero,false) end
            pcall(ctx.collect)
            if ctx.tooStrong() then break end
            ctx.stinger()
        end
        task.wait(.05)
    end
    if actor and ctx.current() then
        local _,root,hum=ctx.char()
        if root==actor and hum then hum:Move(Vector3.zero,false) end
    end
    ctx.status(nil)
end
return W
end
