-- Offline Roblox substitutes. These never connect to a game or run queued tasks.
do
    local originalTypeof=typeof
    Mock={now=100,files={},folders={},modules={},queued={},bindings={},instances={},drawings={},moves=0}
    function typeof(value)
        return type(value)=="table" and rawget(value,"_kind") or originalTypeof(value)
    end
    function Mock.signal()
        local signal={listeners={}}
        function signal:Connect(callback)
            local connection={_kind="RBXScriptConnection",Connected=true,callback=callback}
            function connection:Disconnect() self.Connected=false end
            table.insert(self.listeners,connection)
            return connection
        end
        function signal:Fire(...)
            for _,connection in ipairs(table.clone(self.listeners)) do
                if connection.Connected then connection.callback(...) end
            end
        end
        return signal
    end
    local vectorMethods={}
    local vectorMeta={}
    function vectorMeta.__index(value,key)
        if key=="Magnitude" then return math.sqrt(value.X^2+value.Y^2+value.Z^2) end
        if key=="Unit" then return value/value.Magnitude end
        return vectorMethods[key]
    end
    local function vector(x,y,z,kind) return setmetatable({_kind=kind or "Vector3",X=x or 0,Y=y or 0,Z=z or 0},vectorMeta) end
    function vectorMeta.__add(a,b) return vector(a.X+b.X,a.Y+b.Y,a.Z+b.Z,a._kind) end
    function vectorMeta.__sub(a,b) return vector(a.X-b.X,a.Y-b.Y,a.Z-b.Z,a._kind) end
    function vectorMeta.__unm(a) return vector(-a.X,-a.Y,-a.Z,a._kind) end
    function vectorMeta.__mul(a,b) if type(a)=="number" then a,b=b,a end; return vector(a.X*b,a.Y*b,a.Z*b,a._kind) end
    function vectorMeta.__div(a,b) return vector(a.X/b,a.Y/b,a.Z/b,a._kind) end
    function vectorMethods:Dot(b) return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
    function vectorMethods:Lerp(b,alpha) return self+(b-self)*alpha end
    Vector3={new=vector,zero=vector(),one=vector(1,1,1)}
    Vector2={new=function(x,y) return vector(x,y,0,"Vector2") end}
    Color3={new=function(r,g,b) return {_kind="Color3",R=r,G=g,B=b} end}
    function Color3.fromRGB(r,g,b) return Color3.new(r/255,g/255,b/255) end
    function Color3.fromHSV(h,s,v) return Color3.new(h,s,v) end
    UDim={new=function(scale,offset) return {Scale=scale,Offset=offset} end}
    UDim2={new=function(xs,xo,ys,yo) return {X=UDim.new(xs or 0,xo or 0),Y=UDim.new(ys or 0,yo or 0)} end}
    RaycastParams={new=function() return {} end}
    function UDim2.fromOffset(x,y) return UDim2.new(0,x,0,y) end
    function UDim2.fromScale(x,y) return UDim2.new(x,0,y,0) end
    local frameMethods={}
    local frameMeta={__index=frameMethods}
    CFrame={new=function(x,y,z)
        return setmetatable({_kind="CFrame",Position=typeof(x)=="Vector3" and x or vector(x,y,z),LookVector=vector(0,0,-1)},frameMeta)
    end}
    function CFrame.Angles() return CFrame.new() end
    function frameMeta.__mul(a,b) return CFrame.new(a.Position+b.Position) end
    function frameMethods:PointToObjectSpace(point) return point-self.Position end
    Enum=setmetatable({},{__index=function(enums,namespace)
        local items=setmetatable({},{__index=function(values,key)
            if namespace=="KeyCode" and key=="NotARealKey" then error("Invalid key") end
            local item={_kind="EnumItem",Name=key,Value=namespace=="RenderPriority" and 2000 or 0}
            rawset(values,key,item); return item
        end})
        rawset(enums,namespace,items); return items
    end})
    local events={InputBegan=true,InputEnded=true,InputChanged=true,MouseEnter=true,MouseLeave=true,
        MouseButton1Click=true,Activated=true,CharacterRemoving=true,CharacterAdded=true,PlayerAdded=true,PlayerRemoving=true,
        DescendantAdded=true,ChildAdded=true,Destroying=true,HealthChanged=true}
    local methods={}
    local instanceMeta={}
    function instanceMeta.__index(object,key)
        if methods[key] then return methods[key] end
        if events[key] then
            if not object._events[key] then object._events[key]=Mock.signal() end
            return object._events[key]
        end
        return object._props[key]
    end
    function instanceMeta.__newindex(object,key,value)
        local previous=object._props[key]
        if key=="Parent" then
            if previous then
                local index=table.find(previous._children,object)
                if index then table.remove(previous._children,index) end
            end
            if value then table.insert(value._children,object) end
        end
        object._props[key]=value
        if previous~=value and object._signals[key] then object._signals[key]:Fire() end
    end
    Instance={new=function(class,parent)
        local object=setmetatable({_kind="Instance",_children={},_events={},_signals={},_props={
            ClassName=class,Name=class,Visible=true,Position=UDim2.new(),Size=UDim2.new(),
            AbsolutePosition=Vector2.new(0,0),AbsoluteSize=Vector2.new(200,20),CanCollide=false,
            LocalTransparencyModifier=0,AssemblyLinearVelocity=Vector3.zero}},instanceMeta)
        table.insert(Mock.instances,object)
        if parent then object.Parent=parent end
        return object
    end}
    function methods:IsA(class) return self.ClassName==class or class=="BasePart" and (self.ClassName=="Part" or self.ClassName=="MeshPart") end
    function methods:GetChildren() return table.clone(self._children) end
    function methods:GetDescendants()
        local descendants={}
        for _,child in ipairs(self:GetChildren()) do
            table.insert(descendants,child)
            for _,nested in ipairs(child:GetDescendants()) do table.insert(descendants,nested) end
        end
        return descendants
    end
    function methods:FindFirstChild(name,recursive)
        for _,child in ipairs(recursive and self:GetDescendants() or self:GetChildren()) do if child.Name==name then return child end end
    end
    function methods:FindFirstChildWhichIsA(class,recursive)
        for _,child in ipairs(recursive and self:GetDescendants() or self:GetChildren()) do if child:IsA(class) then return child end end
    end
    methods.FindFirstChildOfClass=methods.FindFirstChildWhichIsA
    function methods:WaitForChild(name) return self:FindFirstChild(name) end
    function methods:IsDescendantOf(ancestor)
        local parent=self.Parent
        while parent do if parent==ancestor then return true end; parent=parent.Parent end
        return false
    end
    function methods:FindFirstAncestorWhichIsA(class)
        local parent=self.Parent
        while parent do if parent:IsA(class) then return parent end; parent=parent.Parent end
    end
    function methods:GetPropertyChangedSignal(key)
        if not self._signals[key] then self._signals[key]=Mock.signal() end
        return self._signals[key]
    end
    function methods:Destroy()
        self.Destroying:Fire()
        for _,child in ipairs(self:GetChildren()) do child:Destroy() end
        self.Parent=nil; self._props.destroyed=true
    end
    function methods:GetConnectedParts() return self._props.connected or {} end
    function methods:GetPivot() return self._props.pivot or CFrame.new() end
    function methods:PivotTo(frame) self._props.pivot=frame; Mock.moves+=1 end
    function methods:Play() end
    function methods:ReleaseFocus() if Mock.focusedTextBox==self then Mock.focusedTextBox=nil end end
    function methods:GetNetworkPing() return 0.02 end
    function methods:Raycast(origin,direction,parameters) return Mock.raycast and Mock.raycast(origin,direction,parameters) end
    function methods:WorldToViewportPoint(point)
        local relative=point-self.CFrame.Position
        local depth=-relative.Z
        local scale=self.ViewportSize.Y/(2*math.tan(math.rad(self.FieldOfView)/2))
        local x=self.ViewportSize.X/2+relative.X*scale/math.max(depth,0.001)*(self.ViewStretch or 1)
        local y=self.ViewportSize.Y/2-relative.Y*scale/math.max(depth,0.001)
        return vector(x,y,depth),depth>0 and x>=0 and x<=self.ViewportSize.X and y>=0 and y<=self.ViewportSize.Y
    end
    local services={}
    game={GetService=function(_,name) return services[name] end,HttpGet=function() error("Unexpected network request") end}
    for _,name in ipairs({"Players","Teams","Workspace","UserInputService","HttpService","CoreGui","RunService"}) do services[name]=Instance.new(name) end
    workspace=services.Workspace
    workspace.Gravity=196.2
    workspace.CurrentCamera=Instance.new("Camera",workspace)
    workspace.CurrentCamera.CFrame=CFrame.new()
    workspace.CurrentCamera.ViewportSize=Vector2.new(1920,1080)
    workspace.CurrentCamera.FieldOfViewMode=Enum.FieldOfViewMode.Vertical
    workspace.CurrentCamera.FieldOfView=80
    workspace.CurrentCamera.ViewStretch=1
    local localPlayer=Instance.new("Player",services.Players)
    localPlayer.Name="LocalPlayer"; localPlayer.TeamColor={Name="Bright blue"}
    services.Players.LocalPlayer=localPlayer
    Instance.new("PlayerGui",localPlayer).Name="PlayerGui"
    function services.Players:GetPlayers() return self:GetChildren() end
    function services.Players:GetPlayerFromCharacter(model)
        for _,player in ipairs(self:GetPlayers()) do if player.Character==model then return player end end
    end
    function services.Teams:GetTeams() return self:GetChildren() end
    function services.UserInputService:IsMouseButtonPressed() return Mock.aiming or false end
    function services.UserInputService:GetFocusedTextBox() return Mock.focusedTextBox end
    services.UserInputService.MouseBehavior=Enum.MouseBehavior.LockCenter
    services.UserInputService.MouseIconEnabled=false
    services.RunService.Heartbeat=Mock.signal(); services.RunService.RenderStepped=Mock.signal()
    function services.RunService:BindToRenderStep(name,priority,callback) Mock.bindings[name]=callback end
    function services.RunService:UnbindFromRenderStep(name) Mock.bindings[name]=nil end
    function services.HttpService:JSONEncode(data)
        local function validate(value)
            assert(typeof(value)~="Color3" and typeof(value)~="EnumItem","Unsupported JSON value")
            if type(value)=="table" then for _,child in pairs(value) do validate(child) end end
        end
        validate(data); Mock.encoded=data; return "mock-json"
    end
    function services.HttpService:JSONDecode(text) assert(text=="mock-json","Invalid JSON"); return Mock.encoded end
    local environment={}
    function getgenv() return environment end
    function getrenv() return {shared={require=function(name) return Mock.modules[name] end}} end
    function tick() return Mock.now end
    function writefile(path,contents) Mock.files[path]=contents end
    function readfile(path) return Mock.files[path] end
    function isfile(path) return Mock.files[path]~=nil end
    function isfolder(path) return Mock.folders[path] or false end
    function makefolder(path) Mock.folders[path]=true end
    task={spawn=function(callback) table.insert(Mock.queued,callback) end,defer=function(callback) table.insert(Mock.queued,callback) end,
        delay=function(_,callback) table.insert(Mock.queued,callback) end,wait=function() error("Queued loops must not run in tests") end}
    Drawing={Fonts={Plex=1},new=function(class)
        local drawing={class=class,Visible=false,removals=0}
        function drawing:Remove() assert(self.removals==0,"Drawing removed twice"); self.removals+=1; self.Visible=false end
        table.insert(Mock.drawings,drawing); return drawing
    end}
    function Mock.character(folder,name)
        local model=Instance.new("Model",folder); model.Name=name or "Player"
        local head=Instance.new("Part",model); head.Name="Head"; head.Position=vector(0,2,-100); head.Size=vector(1,1,1)
        local torso=Instance.new("Part",model); torso.Name="Torso"; torso.Position=vector(0,0,-100); torso.CFrame=CFrame.new(0,0,-100); torso.Size=vector(2,2,1)
        return model,head,torso
    end
    function Mock.team(name,color)
        local team=Instance.new("Team",services.Teams); team.Name=name; team.TeamColor={Name=color}; return team
    end
    function Mock.close(a,b,tolerance) assert(math.abs(a-b)<(tolerance or 1e-6),string.format("%.12g != %.12g",a,b)) end
end
