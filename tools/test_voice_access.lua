-- Offline integration tests. Run lua5.4 tools/test_voice_access.lua Eclipse.lua
-- or pass --luau to print the same test chunk for the Luau interpreter.
local src=assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local block=assert(src:match("%-%- BEGIN ECLIPSE VOICE & ACCESS\n(.-)\nend%)%(%)\n%-%- END ECLIPSE VOICE & ACCESS"))
for _,name in ipairs({"cfgSave(","loadstring","Chat:","FireServer","writefile","VoiceChatInternal","IsReady","SubscribePause"}) do
    assert(not block:find(name,1,true),name)
end
assert(src:find('B.voice = function() UIAPI.buildVoicePanel(screenGui) end',1,true))
assert(src:find('voice = true, accessibility = true, speak = true, social = true',1,true))
local pre,post=assert(io.open("tools/test_voice_access.lua")):read("a"):match("\n%-%- MOCKS\n(.-)\n%-%- IMPL\n(.-)\n%-%- END MOCKS")
local names={}
for name in assert(src:match("K%.LIST = (%b{})")):gmatch('S%("([^"]+)"') do names[#names+1]=string.format("%q",name) end
pre=pre:gsub("VOICE_PRESETS",function()return assert(src:match("local PRESETS = (%b{})"))end)
pre=pre:gsub("VOICE_STYLES",table.concat(names,","))
local suite=pre.."\n"..block:gsub("\n;","\n").."\n    return C,A,V,s,measure\nend)()\n"..post
if arg[2]=="--luau" then print(suite) else assert(load(suite,"Eclipse voice suite"))() end
--[====[
-- MOCKS
local t,alarm,performance=0,0,0
local realClock=os.clock
local os={clock=function()return t end,date=function()return "Dec 22  12:00:00" end}
local function copy(tableIn) local out={} for k,v in pairs(tableIn) do out[k]=v end return out end
local table=copy(table)
table.clear=table.clear or function(a)for i in pairs(a) do a[i]=nil end end
table.find=table.find or function(a,target)for i,v in ipairs(a) do if v==target then return i end end end
local math=copy(math)
math.clamp=math.clamp or function(v,a,b)return math.max(a,math.min(b,v))end
local function signal()
    local sig={listeners={}}
    function sig:Connect(fn)
        local c={Connected=true}
        function c:Disconnect()self.Connected=false end
        self.listeners[c]=fn
        return c
    end
    function sig:count()
        local n=0
        for c in pairs(self.listeners)do if c.Connected then n=n+1 end end
        return n
    end
    function sig:fire(...)
        for c,f in pairs(self.listeners) do if c.Connected then f(...) end end
    end
    return sig
end
local queue,callbacks={},0
local task={}
function task.delay(d,fn)
    local j={at=t+d,fn=fn}
    table.insert(queue,j)
    return j
end
function task.defer(fn)return task.delay(0,fn) end
function task.cancel(job)job.stop=true end
local function flush()
    for _=1,100 do
        local found=false
        for i,v in ipairs(queue)do
            if v.at<=t or v.stop then
                table.remove(queue,i)
                if not v.stop then callbacks=callbacks+1;v.fn() end
                found=true
                break
            end
        end
        if not found then return end
    end
    error("timer loop")
end
local function step(dt)t=t+dt;flush()end
local Vector2={new=function(x,y)return {X=x,Y=y}end}
local UDim={new=function(x,y)return {Scale=x,Offset=y}end}
local UDim2={new=function(a,b,c,d)return {X=UDim.new(a,b),Y=UDim.new(c,d)}end}
function UDim2.fromOffset(x,y)return UDim2.new(0,x,0,y) end
local Color3={new=function(a,b,c)return {R=a,G=b,B=c}end}
local Enum=setmetatable({},{__index=function(_,k)return setmetatable({},{__index=function(_,x)return k.."."..x end})end})
local objects={}
local function latest(class)
    for i=#objects,1,-1 do local o=objects[i];if o.ClassName==class and not o.dead then return o end end
end
local Instance={}
function Instance.new(class)
    local props={ClassName=class,signals={},AbsoluteSize=Vector2.new(390,700),AbsolutePosition=Vector2.new(0,0),
        TextBounds=Vector2.new(0,26),CanvasPosition=Vector2.new(0,0),CursorPosition=-1,SelectionStart=-1,
        Text="",Visible=true,Enabled=true,Active=true,Connected=true,Muted=false,Ended=signal(),AncestryChanged=signal(),
        FocusLost=signal(),MouseButton1Click=signal(),children={}}
    local o=setmetatable({},{__index=props,__newindex=function(self,k,v)
        if props[k]==v then return end
        if k=="Parent" then
            if props.Parent then props.Parent.children[self]=nil end
            if v then v.children[self]=true end
        end
        props[k]=v
        if props.signals[k] then props.signals[k]:fire() end
        if k=="Parent" then props.AncestryChanged:fire() end
    end})
    function o:GetPropertyChangedSignal(k) self.signals[k]=self.signals[k] or signal();return self.signals[k] end
    function o:FindFirstChildOfClass(k)for v in pairs(self.children) do if v.ClassName==k then return v end end end
    function o:GetDescendants()
        local all={}
        for child in pairs(self.children) do
            table.insert(all,child)
            for _,v in ipairs(child:GetDescendants())do table.insert(all,v) end
        end
        return all
    end
    function o:IsDescendantOf(p) return self.Parent and (self.Parent==p or self.Parent:IsDescendantOf(p)) end
    function o:IsA(k)return k==self.ClassName end
    function o:ClearAllChildren()for v in pairs(copy(self.children)) do v:Destroy() end end
    function o:Destroy()
        self.dead=true
        self:ClearAllChildren()
        self.Parent=nil
        for _,sig in pairs(self.signals) do for c in pairs(sig.listeners) do c:Disconnect() end end
    end
    function o:SetAttribute(k,v)self[k]=v end
    function o:CaptureFocus()self.focused=true end
    function o:LoadAsync()return Enum.AssetFetchStatus.Success end
    function o:Play()self.played=true end
    table.insert(objects,o)
    return o
end
local function make(k,props,parent)
    local o=Instance.new(k)
    for key,v in pairs(props)do o[key]=v end
    o.Parent=parent
    return o
end
local services={SoundService=Instance.new("SoundService"),GuiService={},VoiceChatService={}}
local game={GetService=function(_,k)return assert(services[k])end}
local eligible=false
function services.VoiceChatService:IsVoiceEnabledForUserIdAsync(uid)assert(uid==1);return eligible end
local plr=make("Player",{UserId=1},nil)
local mic=make("AudioDeviceInput",{Player=plr,Muted=true},plr)
local other=make("AudioDeviceInput",{Player={UserId=9}},services.SoundService)
local workspace={}
local PAL={ACCENT=Color3.new(1,1,1),TEXT={},DIM={},GOOD={},PANEL={}}
local Cfg,H,cmds,cmdDocs,cleanups,genv={}, {}, {}, {}, {}, {EclipseActive=true}
local ALIASES,ran,LIGHT,RED={},{},1,2
local function processCommandString(l) ran[#ran+1]=l end
local people={{Name="1wos_a",DisplayName="Wosa"},{Name="FederalFlow",DisplayName="Fed"}}
local Players={GetPlayers=function() return people end}
local VCB={state="idle"}
local Hide={uiHidden=false,setUI=nil}
function Hide.setUI(v)Hide.uiHidden=v end
local UserInputService={InputBegan=signal(),GetFocusedTextBox=function()end,IsKeyDown=function()return false end}
function H.lowend(a)Cfg.lowEnd=a[1];performance=performance+1 end
local UIAPI={lowEnd=function()return Cfg.lowEnd=="on"end,panels={},syncFns={},focusWindow=function() end}
local settingsFrame={Visible=false}
local function note()alarm=alarm+1 end
local function noop()end
local parentGui,corner,stroke=noop,noop,noop
local function label(p,props)return make("TextLabel",props,p)end
local function uiButton(p,text,size,pos,fn)
    local b=make("TextButton",{Text=text,Size=size,Position=pos},p)
    b.MouseButton1Click:Connect(fn)
    return b
end
local function uiBox(p,pos,size,hint,text)
    return make("TextBox",{Text=text or ""},make("Frame",{Size=size,Position=pos},p))
end
local function uiWindow(p,key,title,size,pos)
    local f=make("Frame",{Name=key,Size=size,Position=pos,Visible=false},p)
    make("UIScale",{Scale=1},f)
    UIAPI.panels[key]=f
    return f
end
local Theme={addBackdrop=function()end,presets=VOICE_PRESETS,usePreset=function(name)UIAPI.theme=name end}
UIAPI.CmdList={split=function(name,doc) return (tostring(doc or ""):match("^(.-)%s+%-%s") or name):sub(#name+2) end}
UIAPI.OFF_OF={clip="noclip"}
UIAPI.KHStyle={STYLES={"Standard","Kingdom Hearts","Sword Art Online",VOICE_STYLES}}
local Aura={order={"reaper","rose_inferno","locked"}}
local worn,wears=nil,0
UIAPI.Library={models={{id="rose_inferno",name="Rosé Inferno"}},rarity={},
    niceName=function(id)return id end,owned=function(id)return id~="locked"end,
    wearSelf=function(id)assert(id~="locked");worn=id;Cfg.myAura=id;wears=wears+1;return true end}
local C,A,V,s,measure =
-- IMPL
local gui=make("ScreenGui",{DisplayOrder=8},nil)
local function widget(name,key,class)
    for i=#objects,1,-1 do
        local o=objects[i]
        if o[key or "Text"]==name and not o.dead and o.ClassName==(class or "TextButton") then return o end
    end
    error("Missing widget "..name)
end
local function tap(text) widget(text).MouseButton1Click:fire();flush()end
local function typeIn(key,value)widget(key,"Name","TextBox").Text=value end
local function speak(text) local o=assert(latest("AudioSpeechToText"));o.Text=text end
assert(not s.capture and not latest("Wire") and #queue==0)
UIAPI.buildVoicePanel(gui)
H.voice()
local f=UIAPI.panels.voice
local guided,total={},0
for _,g in ipairs(C.guide)do
    for _,phrase in ipairs(g)do
        local spoken=C.parse("Eclipse, "..phrase..".",true)
        assert(spoken and spoken~="unknown" and C.parse(phrase,false)==spoken or
            (type(spoken)=="function" and type(C.parse(phrase,false))=="function"),phrase)
        assert(not C.parse(phrase,true) and not guided[phrase],phrase)
        guided[phrase]=true;total=total+1
    end
end
assert(total>=200)
print(total.." distinct guided voice examples, "..#C.guide.." categories")
for _,text in ipairs({"kick all","serverban me","bring others","trade user","delete note","send hello","open settings and kick all"})do
    assert(C.parse("Eclipse "..text,true)=="unknown",text)
end
tap("Commands");tap("Category ›");tap("Category ›");tap("Controls")
UIAPI.panels.news={Visible=false}
C.input("open news",false);C.input("open news",false);assert(UIAPI.panels.news.Visible)
C.input("close news",false);assert(not UIAPI.panels.news.Visible)
C.input("theme rose",false);assert(UIAPI.theme=="Rose")
C.input("voice number thirty one",false);assert(s.voice==31)
C.input("use US female one voice",false);assert(s.voice==4)
C.input("set speech speed to one hundred and twenty-five percent",false);assert(s.speed==125)
C.input("speech speed 250",false);assert(s.speed==125)
C.input("set caption duration to eight seconds",false);assert(s.seconds==8)
C.input("standard profile",false)
for _,size in ipairs({{320,568},{390,844},{844,390},{568,274},{1366,768}}) do
    gui.AbsoluteSize=Vector2.new(size[1],size[2])
    local k=f:FindFirstChildOfClass("UIScale").Scale
    assert(f.Size.X.Offset*k<=size[1]-11 and f.Size.Y.Offset*k<=size[2]-11 and f.Size.Y.Offset>=254)
end
for i=1,10 do
    f.Visible=false
    assert(UserInputService.InputBegan:count()==0)
    H.voice();assert(UserInputService.InputBegan:count()==1)
end
UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.Tab})
assert(services.GuiService.SelectedObject.Text=="Voice")
tap("Start listening")
assert(not s.capture,"opened without consent")
tap("Start listening")
assert(s.mic=="Unavailable" and not s.capture)
typeIn("command","open settings");tap("Run command");tap("Run command")
assert(settingsFrame.Visible)
typeIn("command","ECLIPSE, enable performance mode.");tap("Run command");tap("Run command")
assert(Cfg.lowEnd=="on" and performance==1)
typeIn("command","start a timer");tap("Run command")
assert(s.deadline==t+300)
tap("Conversation mode");assert(Hide.uiHidden)
tap("Restore");assert(not Hide.uiHidden)
step(314);step(8)
assert(alarm==1 and not s.deadline)
assert(select(2,C.parse("Eclipse, set a timer for one hour.",true))==3600)
assert(select(2,C.parse("start a timer for twenty-five minutes and three seconds",false))==1503)
for _,v in ipairs({"61 minutes","zero seconds","-4 seconds","30000 seconds","1.5 minutes","xyz"})do C.input("start timer for "..v,false);assert(not s.deadline,v)end
assert(not C.parse("please Eclipse hide interface",true))
assert(C.parse("Eclipse, freecam",true)=="unknown")
-- every command by voice
for n,d in pairs({fly="fly <s> - Fly",unfly="unfly - Stop",noclip="noclip - Walls",clip="clip - Off",speed="speed <n> - Walk speed",
    ["goto"]="goto <p> - To a player",serverhop="serverhop - Hop",antiafk="antiafk [on|off] - Idle",
    kick="kick <players> [reason] - Kick (owners only)",airwalk="airwalk [speed] - Air"}) do
    H[n]=function()end;table.insert(cmds,n);cmdDocs[n]=d
end
ALIASES.nc="noclip"
for said,want in pairs({["fly"]="fly",["turn on fly"]="fly",["turn off fly"]="unfly",["stop noclip"]="clip",["noclip off"]="clip",
    ["enable anti afk"]="antiafk on",["disable anti afk"]="antiafk off",["speed one hundred and five"]="speed 105",
    ["speed two point five"]="speed 2.5",["speed 2.5"]="speed 2.5",["go to federal flow"]="goto FederalFlow",
    ["goto fed"]="goto FederalFlow",["go to wosa"]="goto 1wos_a",["air walk"]="airwalk",["airwolk"]="airwalk"}) do
    ran={};C.input("Eclipse "..said,false)
    assert(ran[1]==want,said.." -> "..tostring(ran[1]))
end
ran={};C.input("go to nobody here",false);assert(#ran==0 and s.status:find("No player here"))
C.input("server hop",false);assert(#ran==0 and s.status:find("confirm"));C.input("confirm",false);assert(ran[1]=="serverhop")
ran={};C.input("kick wosa",false);C.input("never mind",false);C.input("confirm",false);assert(#ran==0)
C.input("kick wosa",false);step(13);C.input("confirm",false);assert(#ran==0,"a confirmation runs out")
for _,w in ipairs({"hey Eclipse fly","Eclipsed fly","A clips, fly","OK Eclipse, fly."}) do assert(type(C.parse(w,true))=="function",w) end
assert(not C.parse("we should fly",true))
for _,n in ipairs({"fly","unfly","noclip","clip","speed","goto","serverhop","antiafk","kick","airwalk"}) do H[n]=nil end
eligible=true
A.start();local late=s.capture.job.fn
A.stop();late();flush();assert(not s.capture and not latest("Wire"))
A.start();A.start();flush()
assert(s.mic=="Muted" and mic.Muted and not latest("AudioSpeechToText"))
mic.Active=false;mic.Muted=false;assert(s.mic=="Inactive")
mic.Active=true
assert(s.mic=="Ready" and mic:GetPropertyChangedSignal("Muted"):count()==1)
assert(latest("Wire").SourceInstance==mic)
speak("wear aura reaper");assert(wears==0)
speak("Eclipse, wear aura Rosé Inferno.");assert(worn=="rose_inferno")
speak("Eclipse wear aura locked");assert(wears==1)
speak("Eclipse remove aura");assert(not worn and wears==2)
speak("Eclipse start timer for 10 seconds");step(3);speak("Eclipse pause timer")
step(12);assert(not s.deadline and s.paused==7 and alarm==1)
speak("Eclipse add a minute");speak("Eclipse resume timer");assert(s.deadline==t+67)
speak("Eclipse cancel timer");assert(not s.deadline and not s.paused)
speak("Eclipse open notes");assert(s.tab=="Access" and s.page.Access=="Notes")
speak("Eclipse open mic controls");assert(s.tab=="Voice")
local overlay=widget("EclipseConversation","Name","ScreenGui")
local function bounds()
    local height=f.Size.Y.Offset*f:FindFirstChildOfClass("UIScale").Scale
    local center=f.Position.Y.Offset+f.Position.Y.Scale*gui.AbsoluteSize.Y
    assert(center-height/2>=s.top and center+height/2<=gui.AbsoluteSize.Y-s.bottom)
end
gui.AbsoluteSize=Vector2.new(568,274)
overlay.AbsoluteSize=gui.AbsoluteSize
bounds()
speak("hide interface");assert(not Hide.uiHidden)
bounds()
speak("Eclipse hide interface");assert(Hide.uiHidden)
speak("Eclipse, show interface.");assert(not Hide.uiHidden)
speak("Eclipse, start dictation.")
H.accessibility()
typeIn("note","Manual edit")
speak("this is a private note")
speak("Eclipse, enable performance mode.")
assert(s.note=="Manual edit\nthis is a private note")
speak("Eclipse, captions off.");assert(s.caption=="")
speak("Eclipse, captions on.")
speak("Eclipse, start a timer for 10 seconds")
assert(s.deadline==t+10)
speak("Eclipse cancel timer")
speak("Eclipse, switch to my podcast profile.")
assert(not s.deadline and s.voice==11 and s.contrast)
speak("Eclipse reset my audio settings")
assert(s.voice==4 and s.volume==65 and s.speed==100 and s.contrast)
local backup=s.note
tap("Clear note");assert(s.note=="");tap("Recover");assert(s.note==backup)
tap("Captions");tap("Clear");assert(s.caption=="" and s.note==backup)
tap("+ Time");tap("Preview");assert(s.caption~="");step(s.seconds+1);assert(s.caption=="")
assert(#queue==0,"notes should not poll the word count")
gui.AbsoluteSize=Vector2.new(320,568)
overlay.AbsoluteSize=gui.AbsoluteSize
tap("High contrast on");tap("High contrast off");tap("Preview")
local cap=widget("PersonalCaption","Name","TextLabel")
assert(cap.Visible and cap.BackgroundTransparency==0 and cap.TextColor3.R==1 and cap.BackgroundColor3.R==0)
bounds()
C.note(string.rep("日",3999));speak("résumé");assert(utf8.len(s.note)==4000)
speak("Eclipse, stop dictation.")
step(65)
for i=1,32 do speak("two words") end
assert(#s.events==24 and measure(t)==64 and not s.dictating)
for _,v in ipairs(s.events)do assert(v.words==2 and v.kind=="Speech" and not v.text)end
H.voice();tap("Activity");tap("Clear activity");assert(#s.events==0 and measure(t)==0)
print("Commands, opt-in, muted and inactive input, layout, Tab navigation, privacy, history and timer passed")

H.speak()
tap("Previous");tap("Previous");tap("Previous");tap("Previous")
assert(s.drafts.lang=="pt")
tap("Load Standard");assert(s.drafts.lang=="en")
tap("Next");tap("Favorite");tap("Save Podcast")
local selected=s.voice;tap("Load Clear")
speak("Eclipse, switch to my podcast profile.")
assert(s.voice==selected)
tap("Words")
typeIn("word","cat");typeIn("sounds","kitten");tap("Save pronunciation")
assert(C.expand("Cat, catfish. écat caté 猫。cat")=="kitten, catfish. écat caté 猫。kitten")
assert(C.rule("猫","ねこ"))
assert(C.expand("猫。猫")=="ねこ。ねこ")
assert(not C.expand(string.rep("a",296).." cat"))
assert(C.expand(string.rep("日",300)) and not C.expand(string.rep("日",301)))
tap("Studio")
typeIn("line","cat");typeIn("category","Work");typeIn("lang","en-US");tap("Save to board")
tap("Edit");typeIn("line","cat!");tap("Save edit")
assert(#s.phrases==1 and s.phrases[1].text=="cat!" and s.phrases[1].tag=="en-US")
local prior=latest("AudioSpeechToText")
local lastFn=select(2,next(prior:GetPropertyChangedSignal("Text").listeners))
tap("cat!");assert(#s.queue==0 and not s.outputOK)
tap("Allow this session");tap("cat!")
assert(s.phrases[1].uses==1 and s.play and #s.queue==1 and s.queue[1].text=="kitten!")
assert(not latest("AudioSpeechToText") and prior.dead and latest("AudioDeviceOutput").Player==plr)
local first=latest("AudioTextToSpeech")
assert(first.played)
bounds()
local before=s.note
prior.Text="Eclipse, hide interface";lastFn();assert(not Hide.uiHidden and s.note==before)
local id1=s.play.id
s.volume=35;A.say("middle");A.say("last")
local id2,id3=s.queue[2].id,s.queue[3].id
s.volume=70
tap("Queue");tap("Cancel #"..id2)
assert(#s.queue==2 and s.queue[2].id==id3)
local timeout=s.play.timeout.fn
tap("Cancel #"..id1);assert(s.play.id==id3 and latest("AudioTextToSpeech").Volume==.35)
first.Ended:fire();timeout();assert(s.play.id==id3)
latest("AudioTextToSpeech").Ended:fire();assert(not s.play and #s.queue==0)
step(.7);assert(latest("AudioSpeechToText")~=prior and s.ready)
speak("Eclipse play phrase one");flush()
assert(s.play and s.queue[1].text=="kitten!" and s.phrases[1].uses==2)
C.input("skip phrase",false);step(1);assert(s.ready and not s.play)
A.say("slow");flush();step(121)
assert(not s.play and #s.queue==0)
A.say("cancel before generation");local lateJob=s.play.job.fn
A.clear();lateJob();step(1);assert(s.ready and not latest("AudioTextToSpeech"))
speak("Eclipse stop listening")
assert(not s.capture and not mic.dead and not other.dead and not mic.Muted and not latest("Wire"))
print("Profiles, phrase editing, Unicode, queue snapshots, cancellation, expiry, echo isolation and borrowed mic passed")

H.social();typeIn("person","Sam");typeIn("uid","223");typeIn("met","The pier");tap("Add contact")
typeIn("person","Sam");typeIn("uid","223");tap("Add contact")
assert(#s.contacts==1)
typeIn("uid","224");tap("Add contact");assert(#s.contacts==2)
typeIn("search","pier");tap("Search");tap("Favorite");tap("Edit");tap("− Level");tap("Update contact")
assert(s.contacts[1].level==95 and s.contacts[1].star)
tap("Journal");typeIn("entry","Private");tap("Add entry")
tap("Plans");typeIn("activity","Listen");typeIn("when","12 UTC");typeIn("who","Sam");tap("Save plan")
assert(s.plans[1].who=="Sam" and s.plans[1].stamp and #s.journal==1)
tap("Delete");assert(#s.plans==0)
tap("Choices");typeIn("custom","Podcast");tap("Add activity");tap("Podcast   •   Ask first");assert(s.prefs.Podcast==2)
for key in pairs(Cfg) do assert(key=="lowEnd") end
-- anti VC ban on: the input goes away and a new one comes, Active stays false; an account that may not use voice is refused
VCB.state="active";eligible=false
A.start();flush();assert(not s.ready)
A.stop();eligible=true
A.start();flush();assert(s.capture and s.ready)
mic.Parent=nil;flush();assert(s.capture and s.mic=="Reconnecting" and not latest("Wire"))
mic.Active=false;mic.Parent=plr;step(1);assert(s.ready and latest("Wire").SourceInstance==mic)
H.fly=function()end;table.insert(cmds,"fly");ran={}
speak("Eclipse, fly");assert(ran[1]=="fly","heard with the bypass on")
speak("Eclipse.");speak("fly");assert(#ran==2,"the command after a pause");speak("fly");assert(#ran==2)
H.fly=nil
A.stop();mic.Active=true;eligible=true;VCB.state="idle"
A.start();flush()
mic.Parent=nil;assert(not s.capture and not latest("Wire"))
mic.Parent=plr;A.start();flush()
assert(mic:GetPropertyChangedSignal("Muted"):count()==1)
-- Equal simulated time and clock cadence. Count work independent of host speed.
-- No network, actual speech processing, Roblox frames or rendering in this test.
A.stop();f.Visible=false;Hide.setUI(true);step(70)
local function countRoutes()
    local n=0
    for _,o in ipairs(objects)do if o.ClassName=="Wire" and not o.dead then n=n+1 end end
    return n
end
for _,mode in ipairs({"idle","capture","dictation","playback"}) do
    s.note=""
    if mode=="capture" or mode=="dictation" then A.start();flush();assert(s.ready) end
    if mode=="dictation" then C.action("dictate") end
    if mode=="playback" then A.say("A local preview");flush() end
    local built,calls,started=#objects,callbacks,realClock()
    for i=1,240 do
        if i%20==0 and s.ready then speak("one short phrase") end
        step(.25)
    end
    local elapsed=realClock()-started
    assert(#objects==built,"unexpected instance creation during "..mode)
    assert(countRoutes()==(mode=="idle" and 0 or 1))
    -- Each active mode dismisses one confirmation. Caption expiry moves with speech.
    assert(callbacks-calls==(mode=="idle" and 0 or 1),mode)
    if mode=="dictation" then
        local _,n=s.note:gsub("one short phrase","")
        assert(n==12)
    else assert(s.note=="") end
    print(string.format("60s simulated %s - %d routes, %d scheduled callbacks, %.2f ms host time",mode,countRoutes(),callbacks-calls,elapsed*1000))
    if s.play then latest("AudioTextToSpeech").Ended:fire() end
    A.stop();step(5)
    assert(#queue==0 and countRoutes()==0)
end
Hide.setUI(false);A.start();flush()
C.action("timer",2);A.say("still active")
local dangling=s.play.job.fn
genv.EclipseActive=false
for _,cb in ipairs(cleanups)do cb() end
dangling();step(300)
assert(not s.deadline and not s.queue and alarm==1 and not latest("Wire") and not latest("AudioDeviceOutput"))
assert(not mic.dead and mic:GetPropertyChangedSignal("Muted"):count()==0 and #queue==0)
print("Social privacy, stable IDs, plan deletion, input replacement, late jobs and shutdown passed")
-- END MOCKS
]====]
