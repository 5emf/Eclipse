-- lua5.4 tools/test_model_clips.lua Eclipse.lua
-- Exercise the production loader and frame callbacks with a scalar CFrame stub.
local src = assert(io.open(arg[1] or "Eclipse.lua","rb")):read("a")
local function block(first,last)
    local a = assert(src:find(first,1,true))
    return src:sub(a,assert(src:find(last,a,true))-1)
end
local mt = {}
local function cf(n) return setmetatable({n=n or 0},mt) end
mt.__mul = function(a,b) return cf(a.n+b.n) end
mt.__index = {Lerp=function(a,b,w) return cf(a.n+(b.n-a.n)*w) end}
local fixed = cf()
local frameCallback
local signal = {Connect=function(_,f)
    assert(not frameCallback)
    frameCallback=f
    return {Disconnect=function() frameCallback=nil end}
end}
local now, mode, busy = 0.5, "idle", false
local player, peer = {UserId=11},{UserId=12}
local hum = {Health=100,RigType="R6"}
local arm = {Parent=true,Enabled=true,Transform=fixed,Name="Left Shoulder"}
local root = {Parent=true}
local char = {Parent=true,FindFirstChildOfClass=function() return hum end, GetDescendants=function() return {arm} end}
arm.Part0,arm.Part1,arm.IsA = {Parent=char},{Parent=char},function(_,name) return name=="Motor6D" end
local bone = {Parent=true,Name="Feather",IsA=function(_,name) return name=="Bone" end}
local copy = {Parent=true,GetDescendants=function() return {bone} end}
local loads = 0
local function sequence(name,joint,start,finish,held)
    local function key(t,x)
        local pose = {Name=joint,Weight=1,CFrame=cf(x),EasingStyle=held and "constant",
            IsA=function(_,k) return k=="Pose" end}
        return {Time=t,GetDescendants=function() return {pose} end}
    end
    return {Name=name,IsA=function(_,k) return k=="KeyframeSequence" end,
        GetKeyframes=function() return {key(2,finish),key(0,start)} end,Destroy=function() end}
end
local env = setmetatable({
    CFrame={identity=fixed,Angles=cf,new=cf},Enum={PoseEasingStyle={Constant="constant"},HumanoidRigType={R15="R15"}},
    UIAPI={poseBusy=function() return busy end},Aura={state={}},plr=player,Reanim={active=false},
    workspace={GetServerTimeNow=function() return now end}, RunService={PreSimulation=signal},
    R={movement=function() return mode end}, actionPlaying=function() return false end, playing=function() end,
    jointMap=function() return {["Left Arm"]={motor=arm}} end,
    task={spawn=function(f) f() end},game={GetService=function()
        return {GetKeyframeSequenceAsync=function(_,id)
            loads=loads+1
            if id=="rbxassetid://17673753412" then error("unavailable") end
            return sequence("Published","Left Arm",20,24)
        end}
    end},
},{__index=_G})
local capture,sample,clock,fetch = assert(load(
    block("    -- MODEL CLIPS BEGIN","    -- MODEL CLIPS END")..
    block("    local function clearPose(h)","    -- Match the Gothic Tomes walk")..
    block("    function UIAPI.modelPose(","    local function suppress(h,tracks)")..
    "\nreturn capture,sample,clipTime,fetchClip","model","t",env))()
local clips = capture({GetDescendants=function() return {
    sequence("perfection","Left Arm",2,6), sequence("the honered one idk","Left Arm",8,12),
    sequence("Archangel_Wing_idle","Feather",4,8), sequence("held","Sample",1,2,true)
} end})
assert(sample(clips.held.tracks.Sample,1).n==1)
assert(clock(clips.perfection,2.5)==.5 and clock({duration=0},1)==0)
local denied = fetch("digital")
assert(not denied.clip and fetch("digital")==denied and loads==1)
local external = fetch("chromantic_remedy")
assert(external.clip and fetch("chromantic_remedy")==external and loads==2)
local function wear(who,remote)
    return env.UIAPI.modelPose({player=who,char=char,hrp=root},copy,clips,remote,sample,clock)
end
for _,who in ipairs({player,peer}) do
    now,mode,busy=.5,"idle",false
    local off=wear(who,denied)
    frameCallback(.2)
    assert(arm.Transform.n==3 and bone.Transform.n==5)
    mode="walk"; frameCallback(.2); assert(arm.Transform.n==9)
    busy=true; now=1; frameCallback(.2)
    assert(arm.Transform==fixed and bone.Transform.n==6)
    busy=false; frameCallback(.2); assert(arm.Transform.n==10)
    mode="jump"; frameCallback(.2); assert(arm.Transform==fixed)
    mode="idle"; frameCallback(.2)
    arm.Transform=cf(99); off()
    assert(not frameCallback and arm.Transform.n==99)
end
local off=wear(player,external)
frameCallback(.2); assert(arm.Transform.n==22)
off(); assert(arm.Transform==fixed and not frameCallback)
-- Peer reading pose yields for an emote and when the book is hidden.
env.char,env.root,env.wearer,env.isSelf,env.visual=char,root,peer,false,{book=true}
env.conns,env.CONFIG,env.heldBook={}, {hipSwing=5}, {turnState=function() return 0,0 end}
local clearBook=assert(load(block("        -- Render each wearer's book pose","        -- every frame (Aura.step)")..
    "\nreturn releaseBookPose","book","t",env))()
frameCallback(.2); assert(arm.Transform~=fixed)
env.visual.book=false; frameCallback(.2); assert(arm.Transform==fixed)
env.visual.book=true; frameCallback(.2)
busy=true; arm.Transform=cf(50); frameCallback(.2); clearBook()
assert(arm.Transform.n==50)
env.conns[1]:Disconnect()
print("PASS clip capture, held keys, cache, published fallback, peer playback, walk, wings, emote handoff, cleanup and Tomes")
