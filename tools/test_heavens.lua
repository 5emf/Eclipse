-- lua5.4 tools/test_heavens.lua Eclipse.lua
local src=assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local code=assert(src:match("(%-%- Pierce The Heavens • mesh source.-)%-%- Eclipse binding"))
local id="pierce_the_heavens"
assert(src:find('Aura.register("'..id..'"',1,true))
assert(src:match("SETTINGS%.OwnerOnlyAuras = %b{}"):find(id.." = true",1,true))
local owner=false
local L,AuraSync,UIAPI={},{isAuraOwner=function() return owner end},{Trades={stock={[id]=1},spent=function() return false end}}
local env=setmetatable({L=L,AuraSync=AuraSync,UIAPI=UIAPI},{__index=_G})
assert(load(src:match("(function L%.owned%(id%).-)\n    end").." end","owner","t",env))()
assert(not L.owned(id))
owner=true
assert(L.owned(id))
local vec={}
vec.__index=vec
local function v(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0,Magnitude=0},vec) end
function vec.__add(a,b) return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function vec.__sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function vec.__mul(a,b)
    if type(b)=="number" then return v(a.X*b,a.Y*b,a.Z*b) end
    return v(a.X*b.X,a.Y*b.Y,a.Z*b.Z)
end
function vec:Min(b) return v(math.min(self.X,b.X),math.min(self.Y,b.Y),math.min(self.Z,b.Z)) end
function vec:Max(b) return v(math.max(self.X,b.X),math.max(self.Y,b.Y),math.max(self.Z,b.Z)) end
math.clamp=function(x,a,b) return math.max(a,math.min(x,b)) end
local function frame() return v(1,1,1) end
local world={}
local count,fail,created,updates=0,false,0,0
local function part()
    return {Size=frame(),Clone=part,Destroy=function() end}
end
local service={}
function service:CreateEditableMesh()
    if fail then return nil end
    count=count+1
    created=created+1
    local index=0
    return {
        AddVertex=function(_,p) index=index+1;return index end,
        SetColor=function() end, AddColor=function(_,c) return c end,
        AddTriangle=function(_,a,b,c) assert(a and b and c and a~=b and b~=c and a~=c);return true end,
        SetFaceColors=function(_,ok,rgb) assert(ok and #rgb==3) end,
        SetPosition=function(_,i,p) assert(i<=index and math.abs(p.Y)<20);updates=updates+1 end,
        Destroy=function() count=count-1 end
    }
end
function service:CreateMeshPartAsync() return part() end
local queue={}
local function drain() for _,f in ipairs(queue) do f() end;queue={} end
env.game={GetService=function() return service end}
env.workspace=world
env.Vector3={new=v}
env.CFrame={new=frame,Angles=frame}
env.Color3={new=frame,fromRGB=frame}
env.Enum={Material={SmoothPlastic=1,Neon=2}}
env.Content={fromObject=frame}
env.task={delay=function(_,fn) queue[#queue+1]=fn end}
env.Instance={new=part}
env.Aura={getFolder=function() return world end}
local P,build,shutdown=assert(load(code.."return P,build,shutdown","Pierce","t",env))()
local cloth=P.cloth()
local ref=P.pose(0,0)
local maxMove=0
for j=0,60 do
    local pose=P.pose(j/6,j/60)
    local points=P.drape(cloth,pose)
    assert(#points==#cloth.v)
    for i,p in ipairs(points) do
        assert(math.abs(p[1])<8 and math.abs(p[2])<6 and math.abs(p[3])<7)
        if i<=49 then assert(math.abs(p[2]-ref[i][2])<1e-5) end
        if ref[i] then maxMove=math.max(maxMove,math.abs(p[3]-ref[i][3])) end
    end
end
assert(maxMove>1)
local function rig(classic)
    local char={Parent=true,DescendantAdded={}}
    function char.DescendantAdded:Connect(cb)
        char.add=cb
        return {Disconnect=function() char.add=nil end}
    end
    local bones,all={},{}
    function char:FindFirstChild(k) return bones[k] end
    function char:GetDescendants() return all end
    local function add(name)
        local bone={Parent=char,CFrame=frame(),Size=v(2,classic and 2 or 1,1),LocalTransparencyModifier=.27,AssemblyLinearVelocity=v()}
        function bone:IsA(t) return t=="BasePart" end
        function bone:IsDescendantOf(t) return t==char end
        function bone:FindFirstAncestorOfClass() return nil end
        all[#all+1]=bone;bones[name]=bone
        if char.add then char.add(bone) end
        return bone
    end
    for _,m in ipairs(P.model()) do add(classic and m.classic or m.name) end
    return {char=char,hrp=add("HumanoidRootPart"),player={UserId=1}},add
end
local six,add=rig(true)
local fifteen=rig(false)
fail=true
assert(not pcall(build,six))
fail=false
local first=build(six)
local second=build(fifteen)
assert(created==18)
assert(six.char:FindFirstChild("Head").LocalTransparencyModifier==.27)
first.step(1,.016)
second.step(2,.016)
assert(updates>#cloth.v*2)
local after=updates
first.step(2,.016)
assert(updates==after+#cloth.v)
local hair=add("Handle")
assert(hair.LocalTransparencyModifier==1)
first.destroy()
first.destroy()
assert(hair.LocalTransparencyModifier==.27 and not six.char.add)
assert(fifteen.char:FindFirstChild("Head").LocalTransparencyModifier==1)
second.destroy()
assert(fifteen.char:FindFirstChild("Head").LocalTransparencyModifier==.27)
local stale=build(six)
stale.destroy()
assert(hair.LocalTransparencyModifier==.27)
drain()
shutdown()
assert(count==0)
print("Pierce The Heavens passed: owner guard, cloth travel, R6/R15 overlap, late hair, cancelled equip, memory failure and cleanup")
