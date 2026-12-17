-- Two independent clients. Only replicated tracks and server time are shared.
local src = assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local function slice(a,b)
    local i=assert(src:find(a,1,true))
    return src:sub(i,assert(src:find(b,i,true))-1)
end
local code = slice("    local BASE, SPAN, LIMIT","    -- peeraura:") .. [[
    return {read=read,send=send,receive=receive,tomes=tomes,learn=learn,mode=setReaper}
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
local ids={"fire","sparkles","smoke","glow","trail","orbs","halo","pulse","ring","lightning","r_voltage","sonar_star","vfx_mike_solar","reaper","gothic_tomes"}
local function client(player)
    local aura={order=ids,state={{},{}}}
    local shared,queue={},{}
    local g={settings={book=false,light=true},walking=true,replayAt=server-1.5}
    local env=setmetatable({
        plr=player,Players={GetPlayers=function()return {wearer,viewer} end},Aura=aura,AuraSync={shared=shared},
        UIAPI={Gothic=g}, workspace={GetServerTimeNow=function()return server end},
        Reanim={isClone=function()return false end},Instance={new=function()return {}end},
        Enum={AnimationPriority={Core=0}}, os={clock=function()return clock end},
        task={delay=function(_,f)queue[#queue+1]=f end},
    },{__index=_G})
    function aura.apply(p,id) aura.state[p.UserId][id]={}; return true end
    function aura.remove(p,id) aura.state[p.UserId][id]=nil end
    local peer=assert(load(code,"peer","t",env))()
    peer.learn()
    return peer,aura.state[1],shared,g,queue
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
