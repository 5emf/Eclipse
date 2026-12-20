local src=assert(io.open("Eclipse.lua")):read("a")
local function part(a,b)
    local i=assert(src:find(a,1,true))
    return src:sub(i,assert(src:find(b,i,true))-1)
end
local mt={}
local function val(...)return setmetatable({...},mt)end
mt.__mul,mt.__add,mt.__sub=val,val,val
mt.__index={Cross=val,Dot=function()return .1 end,Lerp=val,Inverse=val,Unit=val(),UpVector=val(),LookVector=val(),Rotation=val()}
local ctor={new=val,identity=val(),fromAxisAngle=val,fromRGB=val}
local now,busy,mode,callback,low=0,false,"idle",nil,false
local effects,parts,images,emitters={},{},{},{}
local function create(type,p)
    p.ClassName=type
    if type=="ParticleEmitter" then
        p.Enabled=true
        p.Clear=function(self) self.cleared=true end
        emitters[#emitters+1]=p
    elseif type=="ImageLabel" and p.ImageRectSize then images[#images+1]=p end
    if type=="Beam" then effects[#effects+1]=p end
    return p
end
local env=setmetatable({
    CFrame=ctor,Vector3=ctor,Color3=ctor,ColorSequence=ctor,NumberRange=ctor,NumberSequence=ctor,NumberSequenceKeypoint=ctor,
    math=setmetatable({clamp=function(x,a,b)return math.min(b,math.max(a,x))end,noise=function()return .2 end},{__index=math}),
    Enum={PartType={},Material={},ParticleEmitterShape={},ParticleEmitterShapeStyle={}},
    R={movement=function()return mode end},Aura={state={},hasReaper=function()return false end},
    UIAPI={poseBusy=function()return busy end,lowEnd=function()return low end},
    fxNew=create,fxPart=function(p)parts[#parts+1]=p;return p end,
    RunService={PreSimulation={Connect=function(_,fn)callback=fn;return {Disconnect=function()callback=nil end}end}},
    workspace={GetServerTimeNow=function()return now end}
},{__index=_G})
local decode=dofile("tools/test_json.lua")
env.HttpService={JSONDecode=function(_,s) return decode(s) end}
assert(load(part("Aura.exclusive =", 'Aura.register("the_strongest"')..
    part("    local function jointMap(","    -- Match the Gothic Tomes walk")..
    part("    function UIAPI.strongest(","    -- If sustained walk input"),"strongest","t",env))()
for _,r15 in ipairs({false,true}) do
    low=not r15
    parts,effects,images,emitters={},{},{},{}
    if r15 then
        env.UDim2={fromScale=val}
        env.Vector2=ctor
        env.writefile=function()end
        env.getcustomasset=function(path)return path end
    end
    local rig={}
    local joint={Name="Shoulder",Enabled=true,Parent=rig,Part0={Name="Torso",Parent=rig},Part1={Name=r15 and "RightUpperArm" or "Right Arm",Parent=rig},C0=val(),IsA=function(_,k)return k=="Motor6D"end}
    function rig:GetDescendants()return {joint}end
    function rig:FindFirstChildOfClass()return {Parent=rig}end
    function rig:FindFirstChild(id)if id==(r15 and "RightHand" or "Right Arm") then return {Name=id,Position=val()}end end
    mode,busy,now="idle",false,0
    local h=env.UIAPI.strongest({player={UserId=123},char=rig,hrp={Parent=rig,CFrame=val()}})
    assert(#parts==3 and parts[3].Transparency==1)
    for i=1,192 do
        now=i/24
        if r15 and i==2 then images[1].IsLoaded=true end
        if r15 and i==3 then images[2].IsLoaded=true end
        callback(1/24);h.step(now)
        if r15 and i==2 then
            assert(parts[1].Transparency==1 and parts[2].Transparency<1)
            assert(not emitters[1].Enabled and emitters[2].cleared and emitters[3].Enabled)
            assert(effects[1].Enabled==false and effects[33].Enabled~=false)
        end
        if r15 and i==3 then
            assert(parts[2].Transparency==1 and emitters[4].cleared and effects[33].Enabled==false)
        end
        if i==96 then
            assert(parts[3].Transparency<.5 and effects[#effects].Enabled and joint.Transform~=ctor.identity)
            busy=true;callback(.1);h.step(now)
            assert(joint.Transform==ctor.identity and parts[3].Transparency==1 and not effects[#effects].Enabled)
            busy=false
        end
    end
    mode="walk";callback(.1);assert(joint.Transform==ctor.identity)
    mode="idle";callback(.1);h.destroy();assert(not callback and joint.Transform==ctor.identity)
end
print("The Strongest: R6/R15, idle loop, casting, keybind, walking and cleanup passed")
