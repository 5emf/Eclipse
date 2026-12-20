-- lua5.4 tools/test_reaper.lua Eclipse.lua
-- Run the aura and its sender/receiver with a clone, an original rig and a remote viewer.
local src = assert(io.open(arg[1] or "Eclipse.lua","rb")):read("a")
local function block(first,last)
    local a = assert(src:find(first,1,true))
    return src:sub(a,assert(src:find(last,a,true))-1)
end
local function noop() end
local function named() return setmetatable({},{__index=function(_,k) return k end}) end
local mt = {}
local function cf(...) return setmetatable({args={...}},mt) end
mt.__mul = cf
mt.__index = {Lerp=cf,Inverse=cf}
mt.__index.Rotation = cf()
local function event()
    local e = {}
    function e:Connect(f)
        self[f]=true
        return {Disconnect=function() self[f]=nil end}
    end
    function e:fire()
        for k in pairs(self) do if type(k)=="function" then k(1/60) end end
    end
    return e
end
local pre = event()
local function rig(name)
    local m = {Name=name,Parent=true}
    local torso = {Name=name,Parent=m,CFrame=cf(),Size={Z=1}}
    local root = {Name="HumanoidRootPart",Position={X=0,Y=0,Z=0},Parent=m,AssemblyLinearVelocity={X=0,Z=0}}
    local anim = {tracks={}}
    function anim:GetPlayingAnimationTracks() return self.tracks end
    function anim:LoadAnimation(a)
        local track = {Animation=a,Length=1,Destroy=noop}
        function track:Play(_,weight,speed) self.WeightTarget=weight;self.Speed=speed; self.IsPlaying=true end
        function track:AdjustSpeed(speed) self.Speed=speed end
        function track:Stop() self.IsPlaying=false end
        table.insert(self.tracks,track)
        return track
    end
    local hum = {WalkSpeed=16,Parent=m,Health=100,MoveDirection={Magnitude=0},state="Running",GetState=function(self) return self.state end,
        FindFirstChildOfClass=function() return anim end}
    function m:FindFirstChildOfClass() return hum end
    function m:FindFirstChild(id) if id=="Torso" then return torso end end
    local motor = {Part0=torso,Part1={Name=name=="Torso" and "Left Arm" or "LeftUpperArm",Parent=m},Parent=m,C0=cf(),Enabled=true,
        IsA=function(_,class) return class=="Motor6D" end}
    local lower=name=="Torso" and torso or {Name="LowerTorso",Parent=m}
    m.rootMotor={Part0=root,Part1=lower,Name="RootJoint",Parent=m,C0=cf(),Enabled=true,Transform=cf(),IsA=motor.IsA}
    m.puppet={Part0=root,Part1={Name="Right Arm",Parent=m},Name="PuppetRoot",Parent=m,C0=cf(),Enabled=true,IsA=motor.IsA}
    function m:GetDescendants() return {motor,self.rootMotor,self.puppet} end
    return m,motor,root,hum,anim
end
local clone,j,root,hum,cloneAnimator = rig("Torso")
local real,j2,_,_,sender = rig("UpperTorso")
local remote,rj,rr,_,observer = rig("UpperTorso")
local plr, other = {UserId=1,Character=clone},{UserId=2,Character=remote}
local rs = {stateAnims={idle={name="Quiet"}},reanimCurrentName="Quiet",stateLastState="idle",stateConn=true}
local stops, starts = 0,0
function rs.stopCurrent() stops=stops+1; rs.reanimCurrentName=nil end
function rs.stopStateLoop() rs.stateConn=nil;rs.stateLastState=nil end
function rs.startStateLoop() starts=starts+1;rs.stateConn=true end
local lastImage
local function make(kind,o,parent)
    if kind=="ImageLabel" then lastImage=o end
    o.Parent=parent; return o
end
local service = {}
function service:CreateEditableMesh()
    local vertices={}
    self.vertices=vertices
    return {AddVertex=function(_,v) vertices[#vertices+1]=v;return #vertices end,
        AddTriangle=function(_,a,b,c) assert(a and b and c and a~=b and b~=c and c~=a);return 1 end,
        AddColor=cf,SetFaceColors=noop,Destroy=noop}
end
function service:CreateMeshPartAsync()
    local vertices=self.vertices
    return {Clone=function() return {Size=cf(),vertices=vertices} end,Destroy=noop}
end
local env = setmetatable({
    plr=plr,Players={GetPlayers=function()return {} end}, _G={_pup_reanimState=rs},
    Reanim={active=true,real=real},pupApi=function() return {get_anim_body=function()return real end} end,
    workspace={GetServerTimeNow=function() return 42 end},RunService={PreSimulation=pre},
    Color3={fromRGB=cf,new=cf},NumberRange={new=cf},NumberSequence={new=cf},NumberSequenceKeypoint={new=cf},
    Vector2={new=cf},Vector3={new=cf},CFrame={new=cf,Angles=function(...) local o=cf(...);o.rotation=true;return o end,identity=cf()},ColorSequence={new=cf},
    game={GetService=function()return service end},Content={fromObject=cf},Instance={new=function()return {}end},
    Enum={Material=named(),AnimationPriority=named(),HumanoidStateType=named(),NormalId=named(),SurfaceGuiSizingMode=named()},
    UIAPI={},AuraSync={shared={}},Aura={exclusive={},order={"reaper"},state={{reaper={}}},getFolder=cf},
    cleanups={},make=make,task={spawn=function(fn)fn()end,delay=noop},UDim2={fromScale=cf},
    urlImageAsset=function()return "atlas" end,SETTINGS={Auras={assetBase=""}},note=error,
},{__index=_G})
local function run(code) return assert(load(code,"reaper","t",env))() end
-- General library access or an RNG record must not unlock Reaper.
env.L = {whitelisted=function() return true end,rolled=function() return true end}
local owner,granted=false,false
env.AuraSync.isAuraOwner=function() return owner end
env.AuraSync.owns=function() return granted end
run(block("    function L.owned(id)","    -- the library is only as wide"))
assert(not env.L.owned("reaper"))
owner=true
assert(env.L.owned("reaper"))
owner,granted=false,true
assert(env.L.owned("reaper"))
local build,builders=nil,{}
function env.Aura.register(id,_,fn) builders[id]=fn; if id=="reaper" then build=fn end end
local code=block("-- Reaper. Each wearer","-- Peer auras:")
run(code)
env.UIAPI.peerAuras=run(block("    local BASE, SPAN, LIMIT","    local function marked(char)")..
    "return {setReaper=setReaper,reaperMode=reaperMode,send=send,read=read,learn=learn}")
local peer=env.UIAPI.peerAuras
sender.tracks[1]={Speed=1,Length=1,Animation={AnimationId="loaded"}}
sender.tracks[2]={Speed=1,Length=1,Animation={AnimationId="walk"}}
peer.learn()
peer.send()
assert(#sender.tracks==4 and sender.tracks[3].Animation.AnimationId~=sender.tracks[4].Animation.AnimationId,"mark and aura should both use the original rig")
observer.tracks={sender.tracks[4]}
assert(peer.read(remote).reaper)
local priority = env.Enum.AnimationPriority
priority.Idle,priority.Movement,priority.Action = {Value=0},{Value=1},{Value=2}
local function native(p,name,weight)
    local track={Priority=p,Animation={Name=name},WeightTarget=weight,IsPlaying=true}
    function track:AdjustWeight(w) self.WeightTarget=w end
    return track
end
local idle = native(priority.Core,"IdleAnim",.8)
local walk = native(priority.Movement,"RunAnim",1)
local original = native(priority.Idle,"Idle",.7)
local remoteWalk = native(priority.Movement,"Walk",.6)
cloneAnimator.tracks={idle,walk}
table.insert(sender.tracks,original)
table.insert(observer.tracks,remoteWalk)
local mine = build({player=plr,char=clone,hrp=root})
local theirs = build({player=other,char=remote,hrp=rr})
pre:fire()
assert(hum.WalkSpeed==6 and theirs.hum.WalkSpeed==16,"only change local speed")
assert(idle.WeightTarget==.001 and walk.WeightTarget==.001 and original.WeightTarget==.001 and remoteWalk.WeightTarget==.001)
assert(stops==1 and not rs.stateConn and rs.stateAnims.idle.name=="Quiet")
assert(j.Transform and j2.Transform and rj.Transform,"pose both local rigs and the remote rig")
mine.step()
assert(mine.rig.seal.part.CFrame and mine.rig[-1][3].part.CFrame and mine.rig[1][3].part.CFrame)
-- Evaluate the actual draw transforms at both ends of every shared edge.
-- Using the vertices sent to EditableMesh catches accidental double translations.
local function point(frame,x,y,z)
    local a,b,c=table.unpack(frame.args)
    if type(a)=="table" then return point(a,point(b,x,y,z)) end
    if not frame.rotation then return x+(a or 0),y+(b or 0),z+(c or 0) end
    local sin,cos=math.sin,math.cos
    x,y=x*cos(c)-y*sin(c),x*sin(c)+y*cos(c)
    x,z=x*cos(b)+z*sin(b),-x*sin(b)+z*cos(b)
    return x,y*cos(a)-z*sin(a),y*sin(a)+z*cos(a)
end
local function bounds(panel,right,flat)
    if flat then
        local w,h=table.unpack(panel.size.args)
        return right and w/2 or -w/2,-h/2,h/2
    end
    local edge,lo,hi
    for _,v in ipairs(panel.part.vertices) do
        local x,y=table.unpack(v.args)
        if not edge or (right and x>edge) or (not right and x<edge) then
            edge,lo,hi=x,y,y
        elseif x==edge then lo,hi=math.min(lo,y),math.max(hi,y) end
    end
    return edge,lo,hi
end
local function checkJoins(h,flat)
    local worst=0
    local mode,age=h.mode,h.age
    for _,motion in ipairs({"idle","walk","jump"}) do
        for frame=0,120 do
            h.mode,h.age=motion,frame/60
            env.workspace.GetServerTimeNow=function() return frame/60 end
            h.step()
            for _,s in ipairs({-1,1}) do
                local wing=h.rig[s]
                for i=1,2 do
                    local a,b=wing[i],wing[i+1]
                    local x,lo,hi=bounds(a,true,flat)
                    local u,bottom,top=bounds(b,false,flat)
                    assert(hi>lo and top>bottom)
                    for _,upper in ipairs({false,true}) do
                        local ax,ay,az=point(a.part.CFrame,x,upper and hi or lo,0)
                        local bx,by,bz=point(b.part.CFrame,u,upper and top or bottom,0)
                        worst=math.max(worst,math.sqrt((ax-bx)^2+(ay-by)^2+(az-bz)^2))
                    end
                end
            end
        end
    end
    h.mode,h.age=mode,age
    print((flat and "Fallback" or "Mesh").." maximum seam gap (studs): "..worst)
    assert(worst<1e-5,"wing panels pulled apart")
end
checkJoins(mine,false)
for _,mode in ipairs({"walk","jump","idle","manual","walk"}) do
    hum.state=mode=="jump" and "Freefall" or "Running"
    hum.MoveDirection.Magnitude=mode=="walk" and 1 or 0
    rs.manualOverride=mode=="manual"
    rs.reanimCurrentName=rs.manualOverride and "Keybind" or nil
    local custom=cf()
    if rs.manualOverride then j.Transform=custom end
    pre:fire();pre:fire()
    assert(mine.mode==mode and theirs.mode==mode and peer.reaperMode(remote)==mode,mode)
    if rs.manualOverride then
        assert(hum.WalkSpeed==16 and idle.WeightTarget==.8 and walk.WeightTarget==1 and original.WeightTarget==.7)
        assert(j.Transform==custom and rj.Transform==env.CFrame.identity,"manual control")
    end
    assert(stops==1 and #sender.tracks==5,"no interrupted playback or duplicate carrier")
end
for _,field in ipairs({"syncOn","liveActive"}) do
    rs[field]=true
    pre:fire()
    assert(mine.mode=="manual")
    rs[field]=false
end
local replacement = native(priority.Movement,"WalkAnim",.9)
walk.IsPlaying=false
cloneAnimator.tracks={replacement}
pre:fire()
assert(not mine.weights[walk] and replacement.WeightTarget==.001,"handle a replaced walk track")
replacement.WeightTarget=.4
cloneAnimator.tracks={replacement,{Priority=priority.Action,WeightTarget=1,IsPlaying=true}}
pre:fire()
assert(mine.mode=="manual" and hum.WalkSpeed==16,"other action tracks have priority")
assert(replacement.WeightTarget==.4,"do not undo an outside weight change")
cloneAnimator.tracks={}
pre:fire()
assert(mine.mode=="walk","resume the movement that was active before the action")
mine.destroy();theirs.destroy()
assert(hum.WalkSpeed==16 and remoteWalk.WeightTarget==.6 and original.WeightTarget==.7)
assert(starts==1 and rs.stateConn and j.Transform==env.CFrame.identity)
for k in pairs(pre) do assert(type(k)~="function") end
local function testColors(fallback)
    assert(#env.Aura.reaperVariants==8)
    for _,variant in ipairs(env.Aura.reaperVariants) do
        local id=variant.id
        owner,granted=false,false
        assert(not env.L.owned(id))
        owner=true
        assert(env.L.owned(id))
        local h=builders[id]({player=plr,char=clone,hrp=root})
        h.step()
        assert(h.light.Color==variant.color and h.flames.Color.args[2]==variant.color)
        if fallback then assert(lastImage.ImageColor3==variant.color)
        else
            assert(h.rig.seal.part.Color==variant.color)
            for _,side in ipairs({-1,1}) do
                for _,panel in ipairs(h.rig[side]) do assert(panel.part.Color==variant.color) end
            end
        end
        h.destroy()
        env.Aura.state[1]={[id]={}}
        peer.send()
        observer.tracks={sender.tracks[#sender.tracks]}
        for _,mode in ipairs({"idle","walk","jump","manual"}) do
            peer.setReaper(mode)
            local received=peer.read(remote)
            assert(received[id] and not received.reaper and peer.reaperMode(remote)==mode,id)
        end
    end
    print("Eight palettes, permissions and poses passed",fallback and "atlas" or "mesh")
end
testColors(false)
-- A wearer already playing a manual clip on equip must keep it even if its name matches a state.
rs.stateLastState="idle";rs.reanimCurrentName="Quiet";rs.manualOverride=true
service.CreateEditableMesh=error
run(code)
local flat=build({player=plr,char=clone,hrp=root})
pre:fire();flat.step()
assert(flat.mode=="manual" and stops==1 and rs.stateConn and flat.rig[1][1].part.Transparency==1)
checkJoins(flat,true)
flat.destroy()
testColors(true)
-- Simulate a controller that needs exclusive ownership of the root motor.
-- Motor translations, puppet links, anchored FX and disabled inputs must not drive the avatar.
for _,active in ipairs({true,false}) do
    env.Reanim.active=active
    rs.manualOverride=false
    rs.stateLastState=nil
    rs.reanimCurrentName=nil
    rs.stateConn=active
    local char,limb,hrp,controller=rig(active and "Torso" or "UpperTorso")
    local run=build({player=plr,char=char,hrp=hrp})
    local saved=char.rootMotor.Transform
    controller.MoveDirection.Magnitude=1
    for frame=1,90 do
        local previous=run.phase
        local speed=frame<=45 and 3 or 6
        hrp.AssemblyLinearVelocity.X=active and speed or 0
        hrp.Position={X=hrp.Position.X+speed/60,Y=0,Z=0}
        pre:fire()
        if previous then
            local advance=(run.phase-previous)%(2*math.pi)
            assert(math.abs(advance-speed*.58/60)<1e-6,"stride must follow travel speed")
        end
        assert(run.mode=="walk" and not run.yielding and limb.Transform)
        assert(char.rootMotor.Transform==saved and not char.puppet.Transform)
        assert(not hrp.Anchored and controller.WalkSpeed==6 and not controller.PlatformStand)
    end
    -- Persistent walk input without travel must return movement to the normal controller.
    hrp.AssemblyLinearVelocity.X=0
    for frame=1,35 do pre:fire() end
    assert(controller.WalkSpeed==16,"stall releases slow walk")
    assert(run.yielding and run.mode=="manual" and limb.Transform==env.CFrame.identity)
    if active then assert(rs.stateConn,"restore Reanim on a stall") end
    run.step()
    assert(run.rig[1][2].part.CanCollide==false and run.anchor.CanCollide==false)
    hrp.Position={X=8,Y=0,Z=0}
    pre:fire()
    assert(run.mode=="walk" and not run.yielding)
    controller.state="Jumping"
    pre:fire()
    assert(run.mode=="jump" and char.rootMotor.Transform==saved)
    controller.state="Running"
    for frame=1,35 do pre:fire() end
    assert(run.yielding)
    controller.MoveDirection.Magnitude=0
    for frame=1,15 do pre:fire() end
    assert(run.mode=="idle" and not run.yielding,"release after walking into a wall")
    controller.WalkSpeed=0
    pre:fire()
    assert(controller.WalkSpeed==0,"leave game movement locks intact")
    controller.WalkSpeed=22
    pre:fire()
    assert(controller.WalkSpeed==6)
    run.destroy()
    assert(controller.WalkSpeed==22,"return to latest outside speed")
    assert(char.rootMotor.Transform==saved and not char.puppet.Transform)
end
print("Reaper mesh, fallback, manual priority, state restoration, peer sync and cleanup passed")
