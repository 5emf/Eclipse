-- Run via test_copy.mjs to inject the pinned engine sections below.
local now=31.9
local workspace={GetServerTimeNow=function()return now end,Raycast=function()end}
local RaycastParams={new=function()return {}end}
local Enum={RaycastFilterType={Exclude=1}}
local CFrame,Vector3={},{}
local mt={}
mt.__index=mt
function CFrame.new(x)
    if type(x)=='table' then x=x.X end
    x=x or 0
    return setmetatable({X=x,Y=0,Position={X=x,Magnitude=math.abs(x)}},mt)
end
CFrame.identity=CFrame.new()
function CFrame.Angles() return CFrame.identity end
function mt:GetComponents() return self.X,0,0,1,0,0,0,1,0,0,0,1 end
function mt:ToOrientation() return 0,0,0 end
function mt:Inverse() return CFrame.new(-self.X) end
function mt:ToObjectSpace(cf) return CFrame.new(cf.X-self.X) end
function mt:Lerp(cf,t) return CFrame.new(self.X+(cf.X-self.X)*t) end
function mt.__mul(a,b) return CFrame.new(a.X+b.X) end
function Vector3.new(x,y,z) return {X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)} end
Vector3.zero=Vector3.new(0,0,0)
local run={Heartbeat={}}
function run.Heartbeat:Connect(fn)
    local c={fn=fn}
    function c:Disconnect()self.fn=nil end
    table.insert(self,c)
    return c
end
local function tick(dt)
    now+=dt
    for _,c in run.Heartbeat do if type(c)=='table' and c.fn then c.fn(dt) end end
end
local players={LocalPlayer={},GetPlayers=function()return {}end}
local game={GetService=function()return players end}
local root={Parent=true,CFrame=CFrame.new(2)}
local hum={PlatformStand=false,AutoRotate=true,Parent=true,GetPlayingAnimationTracks=function()return {}end}
local animate={Parent=true,Enabled=true}
local motor={Parent=true,Part1={Name='Arm'},C0=CFrame.new(),IsA=function()return true end}
local clone={FindFirstChild=function(_,k)if k=='HumanoidRootPart' then return root elseif k=='Animate' then return animate end end,
    FindFirstChildOfClass=function()return hum end,GetDescendants=function()return {motor}end}
local function rig()
    local char={Parent=true,FindFirstChildOfClass=function()return {Health=100} end}
    local b={Parent=char,CFrame=CFrame.new(),IsDescendantOf=function()return true end}
    local a={Parent=char,CFrame=CFrame.new(),AssemblyLinearVelocity=Vector3.new(3,0,0)}
    char.rig={root={p0=a,p1=b,c0=CFrame.identity,c1=CFrame.identity,name='Torso'},stand=3,rig='R6',joints={{name='Arm',p0=a,p1=b}}}
    return char
end
local target={Name='other',DisplayName='Other',Parent=players,Character=rig()}
local K={rig=function(c)return c.rig end,rigid=function()return true end,
    upright=function(_,r)return r.root.p0 end,pose=function(j)return j.p1.CFrame end}
local API={is_reanimated=function()return true end,stop_animation=function()end,get_clone=function()return clone end}
local S={}
local _G={_reanimAPI=API}
local state={reanimActive=true,mimicTarget=target,reanimCurrentName='idle',reanimGeneration=0}
local _RS,runService,SyncK=state,run,K
local TR,R={}, {repaint=function()end}
local _pupL={lp=players.LocalPlayer,notify=function(_,reason)print(reason)end}
local function reanimStopCurrent()
    state.reanimCurrentName=nil
    state.manualOverride=false
    state.reanimGeneration+=1
end
state.stopCurrent=reanimStopCurrent
state.startStateLoop=function()state.loop=true end
state.stopStateLoop=function()state.loop=false end
state.trickApi=function(k,...)return API[k](...)end
local warn=print
do
-- EXTRACT local P={MARK= TO API.pair_clock
API.pair_clock=clock
end
do
-- EXTRACT local M={on=false}local function flat TO API.mimic_on_stop
API.mimic_on_stop=function(fn)M.onStop=fn end
end
-- EXTRACT function TR.mimicApi() TO function TR.pickMimic
-- EXTRACT _RS.syncOn,_RS. TO _RS.poleLimbs=
assert(state.setPairHost(true))
-- Run real Pair encoder, timestamp wrap, decoding and shared-assembly protection.
local function part()
    local p={IsA=function()return true end,AssemblyAngularVelocity=Vector3.zero,AssemblyLinearVelocity=Vector3.zero}
    p.AssemblyRootPart=p
    return p
end
local hostRoot,arm=part(),part()
local real={GetChildren=function()return {hostRoot,arm}end,FindFirstChild=function()return hostRoot end}
arm.Parent=real
arm.Name='Arm'
local joint={name='Arm',p1=arm}
local subject={FindFirstChild=function(_,k)if k=='HumanoidRootPart' then return root end end,
    FindFirstChildOfClass=function()return nil end}
local function send()S.pairStep(real,subject,function()return false end)end
send()
assert(hostRoot.AssemblyLinearVelocity.Magnitude<1)
arm.AssemblyLinearVelocity=Vector3.new(10,0,0)
assert(not API.pair_read(real,{joint}))
local vectorMeta={__div=function(a,b)return Vector3.new(a.X/b,a.Y/b,a.Z/b)end}
arm.AssemblyAngularVelocity=setmetatable(Vector3.new(0,0,0),vectorMeta)
arm.AssemblyLinearVelocity=setmetatable(Vector3.new(.125,0,0),vectorMeta)
now=32.01
local ts,lead,poses=API.pair_read(real,{joint})
assert(math.abs(ts-31.9)<1e-6 and poses.Arm.X==1)
arm.AssemblyRootPart=hostRoot
hostRoot.AssemblyLinearVelocity=Vector3.zero
send()
assert(hostRoot.AssemblyLinearVelocity.Magnitude==0)
print('PASS Pair wrap, host velocity bound, invalid samples and connected limbs')

assert(state.startMimic())
R.guard()
assert(API.mimic_active() and state.manualOverride and not state.pairHost and not state.loop)
assert(not state.setPairHost(true))
local function move(x)
    local r=target.Character.rig.root
    r.p0.CFrame=CFrame.new(x)
    r.p1.CFrame=CFrame.new(x)
    tick(1/60)
end
move(8)
assert(root.CFrame.X==10 and motor.C0.X==8 and hum.PlatformStand and not hum.AutoRotate)
target.Character=nil
tick(.1)
target.Character=rig()
move(21)
assert(root.CFrame.X==23)
state.setSyncTarget(target)
assert(state.startSync() and not API.mimic_active() and not hum.PlatformStand and hum.AutoRotate)
local generation=state.reanimGeneration
state.setSyncTarget(target)
assert(state.reanimGeneration==generation)
local prev=0
local sample=CFrame.new()
API.pair_read=function()
    return now,.05,{Arm=sample}
end
for i=1,240 do
    if i==60 then state.setSyncDelay(.45) elseif i==150 then state.setSyncDelay(0) end
    sample=CFrame.new(i<120 and i*.02 or 2.4+(i-120)*.006)
    move(sample.X)
    assert(state.isSyncing())
    local x=motor.C0.X
    assert(x>=prev-.0001 and x-prev<.09,'sync discontinuity '..i..' '..x..' after '..prev)
    prev=x
    if i==130 then assert(state.syncPaired and state.syncDelay==.45) end
end
assert(prev>3 and state.syncPaired)
target.Character=nil
tick(.1)
target.Character=rig()
move(1)
assert(state.isSyncing())
assert(state.startMimic() and not state.isSyncing())
target.Parent=nil
tick(.1)
assert(not API.mimic_active() and not state.manualOverride and state.loop and not hum.PlatformStand)
print("PASS Mimic, movement, target respawn, Pair exclusion, delay, tempo changes, cleanup")
