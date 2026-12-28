local build=require("../memory")
local hints=require("../memory_hints")()
local objects={}
local mt={}
local function vec(x,y) return setmetatable({X=x,Y=y},mt) end
function mt.__add(a,b) return vec(a.X+b.X,a.Y+b.Y) end
function mt.__sub(a,b) return vec(a.X-b.X,a.Y-b.Y) end
function mt.__div(a,b) return vec(a.X/b,a.Y/b) end
function mt.__index(a,key) if key=="Magnitude" then return math.sqrt(a.X^2+a.Y^2) end end
local function object(class,name,parent)
    local node={ClassName=class,Name=name,Parent=parent,Visible=true,Enabled=true,ZIndex=1}
    function node:IsA(kind)
        return kind==class or kind=="GuiObject" and (class=="Frame" or class=="ImageLabel" or class=="TextLabel")
    end
    function node:GetDescendants()
        local out={}
        for _,child in ipairs(objects) do
            local p=child.Parent
            while p do if p==self then out[#out+1]=child; break end; p=p.Parent end
        end
        return out
    end
    function node:FindFirstChild(wanted,recurse)
        for _,child in ipairs(objects) do if child.Name==wanted and child.Parent==self then return child end end
        if recurse then for _,child in ipairs(self:GetDescendants()) do if child.Name==wanted then return child end end end
    end
    function node:Destroy()
        for _,child in ipairs(self:GetDescendants()) do child.Parent=nil end
        self.Parent=nil
    end
    objects[#objects+1]=node
    return node
end
local pg=object("PlayerGui","PlayerGui",{})
local screen=object("ScreenGui","Game",pg)
local board=object("Frame","MemoryMatchFrame",screen)
board.AbsolutePosition=vec(400,200); board.AbsoluteSize=vec(480,280)
local count=object("TextLabel","CountLabel",board); count.Text="10"
local slot=object("Frame","MemoryMatchGuiSlot",board)
local tile=object("Frame","GuiTile",slot)
local content=object("Frame","ObjContent",tile); content.Visible=false
local face=object("ImageLabel","ObjImage",content); face.Image="rbxassetid://apple"
face.ImageRectOffset=vec(2,3); face.ImageRectSize=vec(20,30)
local cfg={flags={}}
local queued=0
setfenv(build,setmetatable({
    game={GetService=function(_,name)
        if name=="Players" then return {LocalPlayer={PlayerGui=pg}} end
        assert(name=="GuiService","the passive helper must never request input services")
        return {}
    end},
    workspace={CurrentCamera={ViewportSize=vec(1280,720)}},Vector2={new=vec},
    Instance={new=function(class) return object(class,class,nil) end},
    UDim2={fromScale=function(...) return {...} end},UDim={new=function(...) return {...} end},
    Color3={fromRGB=function(...) return {...} end},Enum={ScaleType={Fit=1},Font={BuilderSansBold=1}},
    task={spawn=function() queued+=1 end},
},{__index=getfenv()}))
local M=build(function(name) if name=="config" then return cfg end; assert(name=="memory_hints"); return hints end)
assert(queued==1 and cfg.flags.mmHints)
assert(M.updateHints() and not slot:FindFirstChild("AstraRememberedCard"))
content.Visible=true; face.ImageTransparency=1; M.updateHints()
content.Visible=false; face.ImageTransparency=0; M.updateHints()
assert(not slot:FindFirstChild("AstraRememberedCard"),"fully transparent faces are not observed")
content.Visible=true; M.updateHints()
content.Visible=false; face.Image="back"; M.updateHints()
local overlay=assert(slot:FindFirstChild("AstraRememberedCard"))
local image=overlay:FindFirstChild("AstraFace")
assert(image.Image=="rbxassetid://apple" and image.ImageRectOffset.X==2)
assert(not overlay.Active and not image.Active and not overlay.Selectable,"hints must not capture clicks")
assert(not content.Visible and face.Image=="back","the game card itself is unchanged")
cfg.flags.mmHints=false; M.updateHints()
assert(not overlay.Parent)
cfg.flags.mmHints=true; M.updateHints()
assert(not slot:FindFirstChild("AstraRememberedCard"),"turning hints back on cannot reveal unseen faces")
content.Visible=true; face.Image="rbxassetid://ticket"; M.updateHints()
content.Visible=false; M.updateHints()
assert(slot:FindFirstChild("AstraRememberedCard"))
board.Visible=false; M.updateHints()
assert(not slot:FindFirstChild("AstraRememberedCard"),"closing the board removes remembered labels")
board.Visible=true; content.Visible=true; M.updateHints()
content.Visible=false; M.updateHints()
M.stopHints()
assert(not slot:FindFirstChild("AstraRememberedCard") and not M.updateHints())
print("Memory overlay passed: manual/solver-visible faces, atlas icons, click-through hints, toggle and board cleanup")
