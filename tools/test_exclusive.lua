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
for _,suffix in ipairs({"Hand"," Arm"}) do
    local char={FindFirstChild=function(_,key) if key:find(suffix,1,true) then return {Size={Y=1}} end end}
    local h=env.Aura.defs[id].build({char=char,hrp={}})
    assert(#h.objs==27)
    h.step(0)
    local initial=h.objs[1].Position[1]
    h.step(.2)
    assert(initial~=h.objs[1].Position[1])
end
print("Exclusive access, display name, R6 and R15 particle rigs and pulse passed")
