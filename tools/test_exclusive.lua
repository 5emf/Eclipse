local src=assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local function part(first,last)
    local i=assert(src:find(first,1,true))
    return src:sub(i,assert(src:find(last,i,true))-1)
end
local function tuple(...) return {...} end
local ctor={new=tuple,fromRGB=tuple}
local env=setmetatable({
    Aura={order={},defs={}},AuraSync={lib={owners={["5706563188"]={"rose_inferno"}}}},
    plr={UserId=5706563188},L={whitelisted=function() return true end},
    UIAPI={Trades={spent=function()return false end,stock={rose_inferno=5}}},
    Color3=ctor,Vector2=ctor,Vector3=ctor,ColorSequence=ctor,NumberSequence=ctor,
    NumberSequenceKeypoint=ctor,NumberRange=ctor,Enum={HighlightDepthMode={Occluded=1}},
    fxNew=function(kind,props,parent)
        assert(parent)
        props.Emit=function(_,n)assert(n>0)end
        return props
    end
},{__index=_G})
assert(load(part("function Aura.register(","-- a registered aura")..
    part("Aura.exclusive =","Aura.register(\"fire\"")..
    part("    function AuraSync.libHas(","    --// AURALIB-END")..
    part("    function L.niceName(","    -- the library is only as wide"),"exclusive","t",env))()
local id="rose_inferno"
assert(env.L.owned(id) and env.L.niceName(id)=="Rosé Inferno")
env.plr.UserId=111
assert(not env.L.owned(id),"whitelist and stock cannot confer exclusive access")
env.math=setmetatable({clamp=function(x,a,b)return math.max(a,math.min(x,b))end},{__index=math})
env.Vector3={new=function(x,y,z)return setmetatable({x,y,z},{__mul=function(v,s)return {v[1]*s,v[2]*s,v[3]*s} end})end}
env.Enum.AccessoryType={Hair=1,Hat=2,Unknown=0}
env.Enum.Material={Neon="Neon"}
local function accessory(kind,legacy)
    local mesh={TextureId="old",VertexColor="base",IsA=function(_,k)return k=="SpecialMesh" end}
    local handle={Color="black",TextureID="original",Material="plastic",
        IsA=function(_,k)return k=="BasePart" or k=="MeshPart" end,
        FindFirstChild=function()return legacy end,GetChildren=function()return {mesh} end}
    return {AccessoryType=kind,IsA=function(_,k)return k=="Accessory" end,
        FindFirstChild=function()return handle end},handle,mesh
end
for _,suffix in ipairs({"Hand"," Arm"}) do
    local hat,cap=accessory(2,true)
    local hair,part,mesh=accessory(1,false)
    local extra,late=accessory(0,true)
    local children={hat,hair}
    local char={GetChildren=function()return children end,FindFirstChild=function(_,key)
        if key:find(suffix,1,true) then return {Size={Y=1}} end end}
    env.UIAPI.lowEnd=function()return suffix==" Arm" end
    local h=env.Aura.defs[id].build({char=char,hrp={Size={Y=2}}})
    local initial=h.objs[1].Position[1]
    assert(part.Material=="Neon" and part.Color[1]==255 and mesh.TextureId=="" and part.TextureID=="")
    assert(cap.Material=="plastic" and cap.Color=="black")
    children[3]=extra
    h.step(.2)
    assert(initial~=h.objs[1].Position[1])
    h.step(.6)
    assert(late.Material=="Neon")
    children[3]=nil
    h.step(1.2)
    assert(late.Material=="plastic")
    part.Color="changed"
    h.destroy()
    assert(part.Material=="plastic" and part.Color=="changed" and part.TextureID=="original")
    assert(mesh.TextureId=="old" and mesh.VertexColor=="base")
end
print("R6/R15 layers, hair, hats, late accessories, restore and ownership passed")
