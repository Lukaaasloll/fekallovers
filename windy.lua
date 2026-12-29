-- Follow settled fields, then fight on foot. Never chase Windy's airborne position.
return function(req)
local W={}
local Field=req("fieldbounds")
local function gap(a,b) return math.sqrt((a.X-b.X)^2+(a.Z-b.Z)^2) end
local function contains(f,p,margin)
    return math.abs(p.X-f.Position.X)<=f.Size.X/2-margin
        and math.abs(p.Z-f.Position.Z)<=f.Size.Z/2-margin
end
function W.inField(f,p)
    return Field.onField(f,p)
end
function W.new(clock)
    local settled,candidate,since,previous,at
    local goal,anchor,field,lastPosition,lastProgress,chosenAt,lastHealthy
    local side=1
    local P={}
    function P.observe(boss,fields,velocity)
        local now=clock()
        local speed=velocity and math.sqrt(velocity.X^2+velocity.Z^2) or 0
        if previous and now>at then speed=math.max(speed,gap(previous,boss)/(now-at)) end
        previous,at=boss,now
        local selected,best
        for _,f in ipairs(fields) do
            local height=boss.Y-f.Position.Y
            if f.Name~="Ant Field" and height>=-6 and height<=55 and contains(f,boss,-4) then
                if not best or math.abs(height)<best then selected,best=f,math.abs(height) end
            end
        end
        if selected~=settled then
            settled=nil
            if selected~=candidate or speed>30 then candidate,since=selected,now end
            if selected and since and now-since>=.75 and speed<=30 then settled=selected end
        end
        if not selected then candidate,since=nil,nil end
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
            and Field.contains(f,goal) and safe(goal) and walkable(me,goal) then return goal end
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
            local dx,dz=p.X-me.X,p.Z-me.Z
            local length=dx*dx+dz*dz
            local t=length>0 and math.clamp(((boss.X-me.X)*dx+(boss.Z-me.Z)*dz)/length,0,1) or 0
            local closest=math.sqrt((me.X+dx*t-boss.X)^2+(me.Z+dz*t-boss.Z)^2)
            if closest<math.min(14,distance)-.5 then continue end
            if safe(p) and safe(Vector3.new(me.X+dx*.5,p.Y,me.Z+dz*.5)) and walkable(me,p) then goal=p;break end
        end
        if not goal then goal=Field.recover(f,me,safe,walkable) end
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
            if heldField and not W.inField(heldField,root.Position) then
                local nearby=Field.onField(heldField,root.Position,-20)
                local recovery=Field.recover(heldField,root.Position,ctx.safe,nearby and ctx.walkable or function(_,to) return ctx.walkable(to,to) end)
                if recovery and nearby then hum:MoveTo(recovery)
                elseif recovery and clock()>=nextTrip then
                    ctx.fly(recovery,function() return ctx.active() and ctx.alive() end)
                    ctx.release();nextTrip=clock()+2
                else hum:Move(Vector3.zero,false) end
            else hum:Move(Vector3.zero,false) end
            landed=false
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
            ctx.status("Walking around Windy in "..field.Name,field.Name)
            local goal=planner.point(field,ctx.target.root.Position,root.Position,hum.Health/math.max(1,hum.MaxHealth)>.45,ctx.safe,ctx.walkable)
            if goal then hum:MoveTo(goal) else hum:Move(Vector3.zero,false) end
            pcall(ctx.collect)
            if ctx.tooStrong() then break end
            ctx.stinger()
        end
        task.wait(.15)
    end
    if actor and ctx.current() then
        local _,root,hum=ctx.char()
        if root==actor and hum then hum:Move(Vector3.zero,false) end
    end
    ctx.status(nil)
end
return W
end
