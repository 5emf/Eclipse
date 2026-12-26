-- Run with lua5.4 tools/test_blood.lua Eclipse.lua
local src=assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local code=assert(src:match("(%-%- The Girl Dressed In Blood | a thread for two.-)function Aura.bloodOwner"))
local id="the_girl_dressed_in_blood"
assert(src:match("SETTINGS%.OwnerOnlyAuras = %b{}"):find(id.." = true",1,true))
local env=setmetatable({L={},Aura={},plr={UserId=43},Tags={byUser={}},SETTINGS={AuraOwner=42},UIAPI={Trades={stock={[id]=2},spent=function()return false end}}},{__index=_G})
local owner=false
env.AuraSync={isAuraOwner=function()return owner end}
assert(load(src:match("(function L%.owned%(id%).-)\n    end").." end","library","t",env))()
assert(load(src:match("(function Aura%.bloodOwner.-)Aura%.register"),"guard","t",env))()
assert(not env.L.owned(id) and not env.Aura.bloodOwner(env.plr))
assert(env.Aura.bloodOwner({UserId=42}) and not env.Aura.bloodOwner({UserId=62}))
env.Tags.byUser["62"]={name="Owner Tag"}
assert(env.Aura.bloodOwner({UserId=62}))
owner=true
assert(env.L.owned(id) and env.Aura.bloodOwner(env.plr))
dofile("tools/blood_math.lua")
local B=assert(load(code.."return B","blood","t",env))()
local V,F=Vector3.new,CFrame.new
local m=B.garment()
local triangles=0
for _,f in ipairs(m.faces) do
 local key=m.vertices[f[1]][1]
 triangles=triangles+((key==false or (type(key)=="number" and key>=220)) and 2 or 1)
end
assert(triangles<20000)
print("owner checks, "..#m.vertices.." vertices, "..triangles.." triangles")
local function valid(v) assert(v.Magnitude<100,"non-finite or detached vertex") end
local p={}
local function check(cf,size)
 valid(cf.Position);valid(cf.UpVector);valid(cf.RightVector)
 assert(math.min(size.X,size.Y,size.Z)>0)
end
for j=0,15 do
 local f=B.pose(j*.62,j%2,j%3==0 and 1 or 0,j*4-27,j*1.4,j%4==1 and .9 or 0)
 B.deform(m,f,p)
 for _,x in ipairs(p) do assert(x.Magnitude<8) end
 B.effects(f,j,check);B.fallback(m,f,check)
end
local n,rain,splash=0,{marks={},falls={}},false
local function floor(p,q) if p.Y+q.Y<=0 then n=n+1;return {Position=p-q*(p.Y/q.Y),Normal=V(0,1,0)} end end
for j=1,680 do
 if j==480 then rain.next=100 end
 B.rain(rain,j/40,.025,V(1,2,0),V(2,0,0),1,60,floor,function(cf,size,col,lit,shape,alpha)
    check(cf,size);if col==0xcb1022 then splash=true end
    assert(cf.Position.Y>=-.001)
 end)
 assert(#rain.marks<=8 and #rain.falls<=8)
end
assert(n>18 and splash and #rain.marks==0 and #rain.falls==0)
print("rig and native fallback, swept impacts, bounded pools, splashes and expiry passed")
local world={Gravity=196.2,Raycast=function(_,...)return floor(...) end}
local liveMeshes,updates,allocated,warnings=0,0,0,0
local fail=false
local function part()
 allocated=allocated+1
 return {Size=V(2,2,2),SetAttribute=function()end,Destroy=function(self)self.Parent=nil end}
end
local service={}
function service:CreateEditableMesh()
 if fail==1 then return nil end
 liveMeshes=liveMeshes+1
 local nv,nf=0,0
 return {AddVertex=function(_,p)valid(p);nv=nv+1;return nv end,
 AddColor=function(_,c)return c end,
 AddTriangle=function(_,a,b,c)assert(a<=nv and b<=nv and c<=nv);nf=nf+1;return nf end,
 SetFaceColors=function(_,i,colors)assert(i==nf and #colors==3)end,
 SetPosition=function(_,i,p)assert(i<=nv);valid(p);updates=updates+1 end,
 Destroy=function()liveMeshes=liveMeshes-1 end}
end
function service:CreateMeshPartAsync()if fail==2 then error("denied")end;return part()end
env.game={GetService=function()return service end}
env.Instance={new=part}
env.Color3={fromRGB=function(r,g,b)assert(r<=255 and g<=255 and b<=255);return r end,new=V}
env.Content={fromObject=function(m)return m end}
env.Enum={Material={SmoothPlastic=1,Neon=2},PartType={Ball=1,Block=2},RaycastFilterType={Exclude=1},HumanoidStateType={Jumping=1,Freefall=2}}
env.RaycastParams={new=function()return {}end}
env.workspace=world
env.task={wait=function()end}
env.warn=function(msg)warnings=warnings+1;print(msg)end
for _,classic in ipairs({true,false}) do
 local prev
 for case=0,2 do
    fail=case
    local char={Parent=world,DescendantAdded={}}
    function char.DescendantAdded:Connect(fn)char.hook=fn;return {Disconnect=function()char.hook=nil end}end
    local bones,all={},{}
    local function add(name)
        local p={Size=V(1,2,1),Position=V(0,3,0),CFrame=F(0,3,0),Parent=char,LocalTransparencyModifier=.21,AssemblyLinearVelocity=V()}
        function p:IsA(k)return k=="BasePart" end
        function p:IsDescendantOf(obj)return self.Parent==obj end
        function p:FindFirstAncestorOfClass()return nil end
        bones[name]=p;all[#all+1]=p;if char.hook then char.hook(p) end
        return p
    end
    local head,root=add("Head"),add("HumanoidRootPart")
    local hum={Parent=char,HipHeight=classic and 0 or 2,Health=100,GetState=function()return 0 end}
    add(classic and "Torso" or "UpperTorso");add("Left Leg")
    for _,k in ipairs({"Left","Right"})do for _,l in ipairs({" Arm","UpperArm","LowerArm","Hand"})do add(k..l)end end
    function char:FindFirstChildOfClass()return hum end
    function char:FindFirstChild(n)return bones[n]end
    function char:GetDescendants()return all end
    local c={char=char,player={UserId=1,Character=char},hrp=root,parent=function()return world end,busy=function()return true end}
    local stale=B.build(c);stale.destroy();assert(liveMeshes==0 and head.LocalTransparencyModifier==.21)
    local h=B.build(c);assert(head.LocalTransparencyModifier==.21)
    h.step(1,.016)
    local late=add("LateHair")
    assert(late.LocalTransparencyModifier==1 and head.LocalTransparencyModifier==1 and root.LocalTransparencyModifier==.21)
    h.step(1.08,.08)
    local before=allocated
    h.step(1.10,.02)
    assert(allocated==before and root.CFrame.Position.Y==3 and not root.Anchored)
    h.destroy();h.destroy()
    assert(not char.hook and head.LocalTransparencyModifier==.21 and late.LocalTransparencyModifier==.21 and liveMeshes==0)
 end
end
assert(warnings==0 and updates>0)
print("R6 and R15 acceptance, action handoff, cancellation, late accessories, memory failure, permission fallback and double teardown passed")
