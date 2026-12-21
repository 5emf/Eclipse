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
    local torso={Size={X=2,Y=2,Z=1}}
    return {GetChildren=function() return list end,FindFirstChild=function(_,name) if name=="Torso" then return torso end end}
end
local original,clone=rig({old,hat}),rig({fresh})
env.plr.Character=original
local function attach(player,char)
    return env.Aura.defs[id].build({player=player,char=char,hrp={Size={Y=2}}})
end
do
    local create=env.fxNew
    for _,r15 in ipairs({false,true}) do
        local char=rig({old})
        local body,counts,particles={},{},{}
        local function limb(name,h)
            body[name]={Name=name,Size={X=1,Y=h,Z=1}}
        end
        limb("Head",1)
        if r15 then limb("UpperTorso",1);limb("LowerTorso",1) else limb("Torso",2) end
        for _,side in ipairs({"Left","Right"}) do
            for _,suffix in ipairs(r15 and {"UpperArm","LowerArm","Hand","UpperLeg","LowerLeg","Foot"} or {" Arm"," Leg"}) do
                limb(side..suffix,r15 and 1 or 2)
            end
        end
        function char:FindFirstChild(name)return body[name] end
        env.fxNew=function(kind,props,parent)
            assert(kind~="BillboardGui" and kind~="ImageLabel","full-body image must not be created")
            props.Parent=parent
            if kind=="ParticleEmitter" then
                assert(props.LockedToPart)
                local part=parent.Parent
                assert(part and body[part.Name]==part)
                counts[part]=(counts[part] or 0)+1
                props.Clear=function(self) self.cleared=true end
                particles[#particles+1]=props
            end
            return create(kind,props,parent)
        end
        local active=attach(env.plr,char)
        assert(not active.stale())
        for _,part in pairs(body) do assert(counts[part]>=5,part.Name) end
        assert(#particles==(r15 and 75 or 55))
        limb(r15 and "LeftHand" or "Right Arm",1)
        assert(active.stale())
        active.destroy()
        active.step(3)
        assert(oldPart.Material=="plastic" and #active.objs==0)
        for _,e in ipairs(particles) do assert(not e.Enabled and e.cleared) end
    end
    env.fxNew=create
    print("R6 and R15: separate locked layers, limb replacements, no billboard and no late restart passed")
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
for _,mode in ipairs({"off","swap","stale","tap","firstTap","otherTap"}) do
    st[id]={h=attach(env.plr,original)}
    assert(live>0 and oldPart.Material=="Neon")
    env.Cfg.myAura=id
    if mode=="stale" then env.Cfg.myAura=nil end
    if mode=="firstTap" then env.Cfg.myAura=nil end
    if mode=="otherTap" then env.Cfg.myAura="reaper_red" end
    local handle=st[id].h
    if mode=="tap" or mode=="firstTap" or mode=="otherTap" then
        env.entry,env.mark,env.status={id=id},function()end,{}
        assert(load(part('if Aura.exclusive[entry.id]','                            selected = entry.id'),"tap","t",env))()
    else
        env.L.wearSelf(mode=="swap" and "reaper_red" or nil)
    end
    if mode=="otherTap" then assert(env.Cfg.myAura=="reaper_red") end
    handle.step(4)
    assert(not st[id] and st.reaper_red and live==0 and cleared==emitted and oldPart.Material=="plastic")
end
print("Rose partial build, switch, off, stale state and first tap cleanup passed")
