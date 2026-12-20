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
local decode=dofile("tools/test_json.lua")
env.HttpService={JSONDecode=function(_,s) return decode(s) end}
assert(load(part("function Aura.register(","-- a registered aura")..
    part("Aura.exclusive =","Aura.register(\"fire\"")..
    part("    function AuraSync.libHas(","    --// AURALIB-END")..
    part("    function L.niceName(","    -- the library is only as wide"),"exclusive","t",env))()
local id="rose_inferno"
local rose=env.Aura.profile(id)
assert(rose==env.Aura.profile(id) and rose.hair[1]==255 and rose.hair[2]==137 and #rose.core==3)
local strongest=env.Aura.profile("the_strongest")
assert(strongest.period==8 and strongest.arms[1].castWrist[3]==-2.26)
assert(not pcall(env.Aura.profile,"unknown"))
assert(env.Aura.defs.the_strongest and env.L.niceName("the_strongest")=="The Strongest" and not env.L.owned("the_strongest"))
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

-- Exercise self and peer paths with different accessory classifications.
local old,oldPart=accessory(2,false)
old.Name="Fluffy Hair"
local fresh,freshPart=accessory(1,false)
local hat,cap=accessory(2,false)
hat.Name="Hair Clip"
local function rig(list)
    return {GetChildren=function() return list end,FindFirstChild=function()end}
end
local original,clone=rig({old,hat}),rig({fresh})
env.plr.Character=original
local function attach(player,char)
    return env.Aura.defs[id].build({player=player,char=char,hrp={Size={Y=2}}})
end
do
    local sheet,particles=nil,{}
    local create=env.fxNew
    env.UDim2={fromScale=tuple}
    env.writefile=function()end
    env.getcustomasset=function(path)return path end
    env.fxNew=function(kind,props,parent)
        if kind=="ImageLabel" and props.ImageRectSize then sheet=props end
        if kind=="ParticleEmitter" then
            props.Enabled=true
            props.Clear=function(self)self.cleared=true end
            particles[#particles+1]=props
        end
        return create(kind,props,parent)
    end
    local active=attach(env.plr,original)
    assert(#particles>0 and particles[1].Enabled)
    sheet.IsLoaded=true
    active.step(.2)
    for _,e in ipairs(particles) do assert(not e.Enabled and e.cleared) end
    assert(oldPart.Material=="Neon")
    sheet.IsLoaded=false
    active.step(.4)
    for _,e in ipairs(particles) do assert(e.Enabled) end
    active.destroy()
    env.fxNew,env.UDim2=create,nil
    print("Rose fallback emitters cleared, hair retained and reload recovered")
end
local self=attach(env.plr,original)
assert(oldPart.Material=="Neon" and cap.Material=="plastic")
oldPart.TextureID="newTexture"
oldPart.Color="newColor"
self.step(.7)
assert(oldPart.TextureID=="" and oldPart.Color[1]==255)
self.destroy()
assert(oldPart.TextureID=="newTexture" and oldPart.Color=="newColor")
env.plr.Character=clone
env.UIAPI.roseOriginal=function()return original end
local dual=attach(env.plr,clone)
assert(oldPart.Material=="Neon" and freshPart.Material=="Neon")
dual.destroy()
assert(oldPart.Material=="plastic" and freshPart.Material=="plastic")
local peer=attach({},clone)
assert(oldPart.Material=="plastic" and freshPart.Material=="Neon")
peer.destroy()
local pbr={IsA=function(_,k)return k=="SurfaceAppearance" end}
oldPart.GetChildren=function()return {pbr} end
local oldNew=env.fxNew
local count=0
env.fxNew=function(kind,props,parent)
    if kind=="Highlight" and parent==oldPart then
        count=count+1
        props.Destroy=function()count=count-1 end
    end
    return oldNew(kind,props,parent)
end
local layered=attach(env.plr,original)
layered.step(1)
assert(count==1)
layered.destroy()
assert(count==0)
print("Self, legacy hat hair, reset, clone, peer isolation and PBR cleanup passed")

-- Fail midway through creation, then verify the library and renderer teardown together.
local live, emitted, cleared, fail = 0,0,0,true
env.fxNew=function(kind,props,parent)
    assert(props.Archivable==false)
    if fail and live==6 then error("simulated build failure") end
    live=live+1
    function props:Destroy()
        if not self.dead then live=live-1; self.dead=true end
    end
    if kind=="ParticleEmitter" then
        emitted=emitted+1
        function props:Clear() assert(self.Enabled==false); cleared=cleared+1 end
    end
    return oldNew(kind,props,parent)
end
assert(not pcall(attach,env.plr,original))
assert(live==0 and cleared==emitted and cleared>0)
fail=false
env.Cfg,env.cfgSave,env.AuraSync.shared={},function()end,{}
env.Aura.state={[env.plr.UserId]={}}
assert(load(part("local function auraDestroyObjs(","function Aura.build(")..
    part("function Aura.remove(","-- All repeating aura effects")..
    part("    function L.wearSelf(","    ------------------------------------------------------------ window"),"off","t",env))()
local st=env.Aura.state[env.plr.UserId]
env.L.owned=function()return true end
st.reaper_red={}
for _,mode in ipairs({"off","swap","stale","tap"}) do
    st[id]={h=attach(env.plr,original)}
    assert(live>0 and oldPart.Material=="Neon")
    env.Cfg.myAura=id
    if mode=="stale" then env.Cfg.myAura=nil end
    if mode=="tap" then
        env.entry,env.mark,env.status={id=id},function()end,{}
        assert(load(part('if Aura.exclusive[entry.id]','                            selected = entry.id'),"tap","t",env))()
    else
        env.L.wearSelf(mode=="swap" and "reaper_red" or nil)
    end
    assert(not st[id] and st.reaper_red and live==0 and cleared==emitted and oldPart.Material=="plastic")
end
print("Rose partial build, switch, off, stale state and second tap cleanup passed")
