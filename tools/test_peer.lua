-- Two independent clients. Only replicated tracks and server time are shared.
local src = assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local function slice(a,b)
    local i=assert(src:find(a,1,true))
    return src:sub(i,assert(src:find(b,i,true))-1)
end
local code = slice("    local BASE, SPAN, LIMIT","    -- peeraura:") .. [[
    return {detach=detach,observers=observers,hash=hash,snapshot=snapshot,acceptPeers=acceptPeers,read=read,send=send,receive=receive,tomes=tomes,learn=learn,mode=setReaper}
]]
local clock, server = 0, 1800020034.5
local function rig()
    local a={tracks={},reads=0}
    for _,id in ipairs({"walk","idle"}) do
        a.tracks[#a.tracks+1]={Animation={AnimationId=id},Speed=1,Length=1,IsPlaying=true}
    end
    function a:GetPlayingAnimationTracks() self.reads=self.reads+1; return self.tracks end
    function a:LoadAnimation(anim)
        local t={Animation=anim,Length=1}
        function t:Play(_,_,speed) self.Speed=speed; self.IsPlaying=true end
        function t:Stop() self.IsPlaying=false end
        function t:Destroy() self.dead=true end
        function t:AdjustSpeed(v) self.Speed=v end
        self.tracks[#self.tracks+1]=t
        return t
    end
    local hum={Health=100,FindFirstChildOfClass=function()return a end}
    return {Parent=true,FindFirstChildOfClass=function()return hum end,FindFirstChild=function()end},a
end
local body,tracks=rig()
local wearer, viewer={UserId=1,Character=body},{UserId=2}
local ids={"fire","sparkles","smoke","glow","trail","orbs","halo","pulse","ring","lightning","r_voltage","sonar_star","vfx_mike_solar","rose_inferno","reaper","gothic_tomes","pierce_the_heavens"}
local function client(player,touch,presence)
    local aura={order=ids,lookup=function(id) return true end,state={{},{}}}
    if touch then aura.peerDefs={mobile_only={}} end
    local shared,queue={},{}
    local g={settings={book=false,light=true},walking=true,replayAt=server-1.5}
    local env=setmetatable({
        Presence=presence,plr=player,UserInputService={TouchEnabled=touch},Players={GetPlayers=function()return {wearer,viewer} end},Aura=aura,AuraSync={shared=shared},
        UIAPI={Gothic=g}, workspace={GetServerTimeNow=function()return server end},
        Reanim={isClone=function()return false end},Instance={new=function()return {}end},
        Enum={AnimationPriority={Core=0}}, os={clock=function()return clock end},
        task={delay=function(_,f)queue[#queue+1]=f end},
    },{__index=_G})
    function aura.apply(p,id) aura.state[p.UserId][id]={}; return true end
    function aura.remove(p,id) aura.state[p.UserId][id]=nil end
    local peer=assert(load(code,"peer","t",env))()
    peer.learn()
    return peer,aura.state[1],shared,g,queue,aura.state[2]
end
local tx,worn,_,settings,queue=client(wearer)
local rx,shown,shared=client(viewer)
for _,id in ipairs(ids) do worn[id]={} end
tx.send();tx.send();tx.send()
local n=#tracks.tracks
tx.send()
assert(n==#tracks.tracks and n==#ids+4,"all auras sent without restarting tracks")
local reads=tracks.reads
rx.receive()
assert(tracks.reads==reads+1)
for _,id in ipairs(ids) do assert(shown[id],id) end
local gothic=shown.gothic_tomes
local state=rx.tomes(body)
assert(state and state.walking and not state.book and state.light and state.replay==server-1.5)
assert(tracks.tracks[5].Animation.AnimationId~=tracks.tracks[6].Animation.AnimationId)
tracks.tracks[5]:Stop()
clock=4; rx.receive()
assert(shown.gothic_tomes==gothic,"lost name track must not hide Tomes")
settings.settings.book=true;settings.settings.light=false;settings.walking=false
tx.send();rx.receive()
assert(state.book and not state.walking and not state.light)
tracks.tracks[6]:Stop()
clock=6;rx.receive()
assert(shown.gothic_tomes==gothic,"lost detail must not hide Tomes")
worn.fire=nil; worn.glow=nil
shared["1"]={glow=false}
tx.send();rx.receive()
clock=7.1;rx.receive()
assert(not shown.fire and shown.glow,"unequip, retain shared assignment")
wearer.Character=nil;clock=8;rx.receive()
assert(shown.gothic_tomes==gothic)
local other,anim=rig()
wearer.Character=other
tx.send();tx.send();clock=10;rx.receive()
assert(shown.gothic_tomes==gothic and tracks.tracks[3].dead,"respawn replaces old tracks")
for _,cb in ipairs(queue) do cb() end
local before=#anim.tracks; tx.send(); assert(#anim.tracks==before)
wearer.Character=nil;clock=19;rx.receive()
assert(not shown.gothic_tomes and shown.glow,"expired peer only")
local gt=assert(load("local GT={}\n"..slice("    function GT.pageAt","    -- the page-turn timing").."return GT"))()
local page,flipping,t=gt.pageAt(9,0,1,10,2.5,7)
assert(page==1 and flipping and t==1.5)
assert(gt.pageAt(80,0,1,10,2.5,7)==2)
print("Peer stack, Tomes redundancy and phase, swaps, grants, respawn, cleanup passed")

-- A viewer may only see one playing track for a given asset.
local fresh,source=rig()
wearer.Character=fresh
local sender,inventory=client(wearer)
local receiver,display=client(viewer)
inventory.fire={}
sender.send()
local snapshot={}
for _,track in ipairs(source.tracks) do
    if track.IsPlaying and track.Speed>1 then
        local key=track.Animation.AnimationId
        snapshot[key]=snapshot[key] or track
    end
end
local visible={}
for _,track in pairs(snapshot) do visible[#visible+1]=track end
function source:GetPlayingAnimationTracks() return visible end
receiver.receive()
assert(display.fire,"aura lost behind presence on a shared animation asset")
inventory.fire=nil
sender.send()
receiver.receive()
clock=clock+1.2
receiver.receive()
assert(not display.fire,"last copy removed")
print("Independent presence, single aura visibility and removal passed")

-- Run the real render lifecycle with a slow model and a viewer with no copies.
local pending,disposed={},0
local render={exclusive={},state={},defs={fire={build=function()
    coroutine.yield()
    return {destroy=function() disposed=disposed+1 end}
end}}}
function render.lookup(name) return render.defs[name] end
local env=setmetatable({
    Aura=render, plr=viewer, genv={EclipseActive=true},
    UIAPI={Trades={spent=function() return true end}},
    task={defer=function(f) pending[#pending+1]=f end}
},{__index=_G})
assert(load(slice("local function auraDestroyObjs(entry)","-- All repeating aura effects"),"render","t",env))()
function fresh:FindFirstChild() return {Parent=self} end
assert(not render.apply(viewer,"fire"),"own spent copy must stay locked")
assert(render.apply(wearer,"fire",nil,true),"viewer inventory must not gate peer display")
render.remove(wearer,"fire")
pending[1]()
assert(render.apply(wearer,"fire",nil,true))
local job=coroutine.create(pending[2])
assert(coroutine.resume(job))
assert(coroutine.status(job)=="suspended")
local ticket=render.state[1].fire.buildTicket
local pinned=render.state[1].fire.pendingRoot
function fresh:FindFirstChild()return pinned end
render.build(wearer,fresh,"fire")
assert(render.state[1].fire.buildTicket==ticket,"maintenance restarted a pending build")
render.remove(wearer,"fire")
assert(coroutine.resume(job))
assert(disposed==1 and not render.state[1].fire,"late asset survived unequip")
render.peerDefs={portable={ownColors=true,build=function()return {objs={}}end}}
assert(not render.apply(viewer,"portable"),"remote definitions must not grant personal access")
assert(render.apply(wearer,"portable",nil,true))
pending[#pending]()
assert(render.state[1].portable.h,"mobile remote model missing")
render.remove(wearer,"portable")
print("Deferred rendering, inventory isolation, late cleanup passed")

local late,lateRig=rig()
local second=table.remove(lateRig.tracks)
wearer.Character=late
local idle,copies=client(wearer)
copies.fire={}
idle.send()
local early=lateRig.tracks[2]
assert(early.IsPlaying and #lateRig.tracks==2)
local single,one=client(viewer,true)
single.receive()
assert(one.fire,"single asset hidden behind presence")
table.insert(lateRig.tracks,second)
clock=clock+3
idle.send()
assert(early.IsPlaying and lateRig.tracks[#lateRig.tracks].Animation.AnimationId=="idle")
assert(lateRig.tracks[#lateRig.tracks].Speed==999983,"separate presence did not resume")
print("Late second animation recovered")

-- Neither rig exposes an Animator. Exchange the real snapshots in both directions.
local function blank() return {FindFirstChildOfClass=function()end} end
wearer.Character,viewer.Character=blank(),blank()
local left,own,_,_,_,reverseDisplay=client(wearer)
local right,remote,_,_,_,otherOwn=client(viewer)
for _,id in ipairs(ids) do own[id]={} end
left.mode("jump")
local msg=left.snapshot()
assert(msg.pose=="jump" and msg.tomes and #msg.wear==#ids)
msg.ttl=12000
right.acceptPeers({["1"]=msg},clock)
right.receive()
for _,id in ipairs(ids) do assert(remote[id],"relay missing "..id) end
assert(right.tomes(wearer.Character).light)
otherOwn.rose_inferno={}
local back=right.snapshot()
back.ttl=12000
left.acceptPeers({["2"]=back},clock)
left.receive()
assert(reverseDisplay.rose_inferno,"reverse direction missing")
right.acceptPeers({["1"]={wear={},ttl=12000}},clock)
right.receive()
clock=clock+1.1
right.receive()
assert(next(remote)==nil,"explicit unequip")
right.acceptPeers({["1"]=msg},clock)
right.receive()
clock=clock+13
right.receive()
assert(next(remote)==nil,"stale relay state")
print("No Animator: complete stack, pose data, explicit empty and expiry passed")

-- No trade session. The phone receives a track between throttled scans.
local phone,drawn=client(viewer,true)
local avatar,animator=rig()
wearer.Character=avatar
local listener,disconnected
animator.AnimationPlayed={Connect=function(_,fn)
    listener=fn
    return {Disconnect=function()disconnected=true end}
end}
phone.receive()
assert(listener and not next(drawn))
local eventTrack={Speed=1,IsPlaying=true}
listener(eventTrack)
phone.receive()
eventTrack.Speed=1000000+phone.hash("mobile_only")
clock=clock+1
phone.receive()
assert(drawn.mobile_only,"mobile model not learned before native library")
local original=drawn.mobile_only
local broken=setmetatable({},{__index=function()error("stale track")end})
local extra={Speed=1000000+phone.hash("smoke"),IsPlaying=true}
function animator:GetPlayingAnimationTracks()return {broken,extra}end
phone.receive()
assert(drawn.smoke,"one invalid track hid all other tracks")
function animator:GetPlayingAnimationTracks()error("animator unavailable")end
clock=clock+10
phone.receive()
assert(drawn.mobile_only==original and drawn.smoke,"mobile throttling dropped playing tracks")
eventTrack.IsPlaying=false
extra.IsPlaying=false
clock=clock+9
phone.receive()
assert(not next(drawn),"stopped mobile tracks survived expiry")
local hum={FindFirstChildOfClass=function()end,GetPlayingAnimationTracks=function()
    return {{IsPlaying=true,Speed=1000000+phone.hash("fire")}}
end}
wearer.Character={Parent=true,FindFirstChildOfClass=function()return hum end}
phone.receive()
assert(disconnected and drawn.fire,"respawn or humanoid fallback failed")
phone.detach(1)
assert(not next(phone.observers))
print("Unpaired mobile events, throttling, malformed tracks, model IDs, respawn and cleanup passed")

-- Exercise the actual polling and request code with no animation transport.
wearer.Character,viewer.Character=blank(),blank()
local mobile,visible=client(viewer,true)
local sent,reply
local env=setmetatable({
    UIAPI={peerAuras=mobile},uid="2",os={clock=function()return clock end},
    game={PlaceId=123,JobId="aaaaaaaa"},
    HttpService={JSONEncode=function(_,v)return v end,JSONDecode=function(_,v)return v end},
    TagSync={request=function(r)
        sent=r.Body
        return {StatusCode=200,Body={peers=reply}}
    end}
},{__index=_G})
local poll=assert(load(slice("    local function requestTrade(op, data)", "    task.defer(function()") ..
    "return heartbeat","heartbeat","t",env))()
reply={["1"]=msg}
assert(poll())
assert(sent.action=="playerTrade" and sent.op=="auraView" and sent.room=="123:aaaaaaaa")
for k in pairs(sent) do assert(k=="action" or k=="op" or k=="room",k) end
mobile.receive()
for _,id in ipairs(ids) do assert(visible[id],"guest missing "..id) end
clock=clock+13
mobile.receive()
assert(not next(visible))
env.session="paired"
reply={}
assert(poll() and sent.op=="auraSync" and sent.uid=="2" and sent.session=="paired" and sent.wear)
print("Unpaired mobile polling, expiry and transition to paired publishing passed")

-- Exercise the real maintenance loop when the root stays but the attachment goes.
do
    local stale, builds, cleaned = false, 0, 0
    render.peerDefs.summer_lovin={build=function()
        builds=builds+1
        stale=false
        return {stale=function() return stale end,destroy=function() cleaned=cleaned+1 end}
    end}
    local root={Parent=fresh,IsDescendantOf=function() return true end}
    wearer.Character=fresh
    function fresh:FindFirstChild() return root end
    function fresh:FindFirstChildOfClass() end
    local e=setmetatable({Aura=render,Tags={gui={},defFor=function() end},
        UIAPI={visibleChar=function() end},Cfg={},plr=viewer,
        Players={GetPlayers=function() return {wearer} end},
        game={GetService=function() return {GetChildren=function()return {}end} end},
        os={clock=function() return clock end},tried={},names={}}, {__index=_G})
    local keep=assert(load(slice("    local function keep()", "    task.spawn(function()") ..
        "return keep","maintenance","t",e))()
    assert(render.apply(wearer,"summer_lovin"))
    keep()
    assert(builds==1)
    stale=true
    keep()
    assert(builds==2 and cleaned==1)
    clock=clock+3
    keep()
    assert(builds==2)
    render.remove(wearer,"summer_lovin")
    keep()
    assert(builds==2 and cleaned==2)
    print("Summer Lovin: same-root repair, stable playback and final removal passed")
end

-- Only the wearer's client still sees its own track. Remote lists retain presence.
do
    ids[#ids+1]="summer_lovin"
    local avatar,source=rig()
    wearer.Character=avatar
    local sender,own=client(wearer)
    local desktop,shown=client(viewer)
    local mobile,seen=client(viewer,true)
    own.summer_lovin={}
    sender.send()
    local signal,marker
    for _,t in ipairs(source.tracks) do
        if t.Speed==1000000+sender.hash("summer_lovin") then signal=t end
        if t.Speed==999983 then marker=t end
    end
    assert(signal and marker)
    local remote={Speed=signal.Speed,IsPlaying=true}
    local visible={marker,remote}
    function source:GetPlayingAnimationTracks() return visible end
    local plays,play=0,signal.Play
    function signal:Play(...)
        plays=plays+1
        play(self,...)
        remote={Speed=self.Speed,IsPlaying=true}
        visible={marker,remote}
    end
    desktop.receive();mobile.receive()
    local a,b=shown.summer_lovin,seen.summer_lovin
    assert(a and b)
    local count=#source.tracks
    for i=1,40 do
        if i%10==1 then visible={marker}; remote.Speed=1 end
        clock=clock+1
        sender.send();desktop.receive();mobile.receive()
        assert(shown.summer_lovin==a and seen.summer_lovin==b,"lost a still-equipped Summer Lovin at "..i)
    end
    assert(plays>=5 and plays<=11 and #source.tracks==count,"unbounded or missing signal refresh")
    own.summer_lovin=nil
    sender.send()
    remote.IsPlaying=false
    desktop.receive();mobile.receive()
    clock=clock+1.2
    desktop.receive();mobile.receive()
    assert(not shown.summer_lovin and not seen.summer_lovin)
    local row={wear={"summer_lovin"},ttl=12000}
    desktop.acceptPeers({["1"]=row},clock)
    desktop.receive()
    local old=shown.summer_lovin
    assert(old)
    desktop.acceptPeers({},clock+3)
    for i=1,10 do clock=clock+1;desktop.receive();assert(shown.summer_lovin==old) end
    desktop.acceptPeers({["1"]={wear={},ttl=12000}},clock)
    desktop.receive()
    clock=clock+1.2;desktop.receive()
    assert(not shown.summer_lovin)
    print("Summer Lovin: intermittent multi-viewer loss, bounded refresh and relay gaps passed")
end

-- A newcomer has no aura and no trade session. The original marker was sent
-- before either viewer arrived, and is still playing only on the sender.
do
    clock=math.ceil(clock)
    local avatar,source=rig()
    wearer.Character=avatar
    local sender=client(wearer)
    sender.send()
    local track=assert(source.tracks[3])
    assert(#source.tracks==3 and track.Speed==999983)
    local plays,play,remote=0,track.Play,{}
    function track:Play(...)
        plays=plays+1
        play(self,...)
        remote={{Speed=self.Speed,IsPlaying=true}}
    end
    function source:GetPlayingAnimationTracks() return remote end
    local pc,phone
    local desktop=client(viewer,false,{setPeers=function(s) pc=s[wearer.UserId] end})
    local mobile=client(viewer,true,{setPeers=function(s) phone=s[wearer.UserId] end})
    desktop.receive(); mobile.receive()
    assert(not pc and not phone)
    for _=1,8 do clock=clock+.5; sender.send() end
    desktop.receive(); mobile.receive()
    assert(plays==1 and pc and phone,"no-aura users must be announced to late viewers")
    for _=1,40 do clock=clock+.5; sender.send() end
    assert(plays==6 and #source.tracks==3,"reuse the presence track, once per four seconds")
    remote={}
    mobile.acceptPeers({["1"]={ttl=12000,wear={}}},clock)
    clock=clock+9; mobile.receive()
    assert(phone,"paired user with no aura lost presence")
    print("Aura-free first run, late desktop and mobile viewers, bounded marker replay and empty paired snapshot passed")
end
