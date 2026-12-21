local src=assert(io.open("Eclipse.lua")):read("a")
local function block(a,b)
    local i=assert(src:find(a,1,true))
    return src:sub(i,assert(src:find(b,i,true))-1)
end
local count,mode=0,"Model"
local function make(class)
    local obj={Archivable=true}
    function obj:IsA(k)return k==class end
    function obj:GetDescendants()return self.children or {} end
    function obj:Destroy()self.dead=true end
    function obj:Clone()
        local copy=make(class)
        copy.children={make("ParticleEmitter"),make("ParticleEmitter")}
        copy.children[2].amount=42
        return copy
    end
    function obj:GetAttribute()return self.amount end
    function obj:Emit(n)self.emitted=n end
    function obj:PivotTo(v)self.pivot=v end
    return obj
end
local service={}
function service:DeserializeInstancesAsync(raw)
    assert(raw=="test")
    count=count+1
    if mode=="denied" then error("denied") end
    local root=make(mode)
    if mode=="bad" then root=make("Model");root.children={make("LuaSourceContainer")} end
    return {root}
end
function service:AddItem(obj,n)obj.ttl=n end
local e=setmetatable({game={GetService=function()return service end},buffer={fromstring=function(s)return s end},
    cleanups={},X={},Aura={getFolder=function()return "fx" end}},{__index=_G})
local code=block("    -- Trusted Studio exports","    -- End Studio template runtime")
code=code:gsub("local embedded = {",'local embedded = {a="dGVzdA==",b="dGVzdA==",c="dGVzdA==",')
assert(load(block('    local B64 = "ABC','    local profiles = {')..code,"templates","t",e))()
local a=e.X.playEmbedded("a",123)
local b=e.X.playEmbedded("a",321,6)
assert(a~=b and a.pivot==123 and b.pivot==321 and a.ttl==3 and b.ttl==6 and count==1)
assert(a.children[1].emitted==15 and a.children[2].emitted==42)
mode="denied";assert(not e.X.playEmbedded("b",5))
mode="BasePart"
local p=e.X.playEmbedded("b",5)
assert(p.CFrame==5 and p.Anchored and not p.CanCollide)
mode="bad";assert(not e.X.playEmbedded("c",1))
e.cleanups[1]()
assert(not e.X.cloneEmbedded("a"))
print("Mocked Studio template caching, clone isolation, positioning, emission, cleanup and unavailable service passed")
