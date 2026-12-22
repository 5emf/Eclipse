local Players=game:GetService("Players")
local Core=require(script.Core)
local Audio=require(script.Audio)
local View=require(script.View)
local Eclipse={}
local current

function Eclipse.start()
    if current then current.destroy() end
    local player=Players.LocalPlayer
    local playerGui=player:WaitForChild("PlayerGui")
    local gui=Instance.new("ScreenGui")
    gui.Name="EclipseAccessibility"
    gui.ResetOnSpawn=false
    gui.DisplayOrder=30
    gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    gui.Parent=playerGui

    local s=Core.new()
    local alive=true
    local a,view,ticker,render
    local UIAPI={}
    function UIAPI.lowEnd() return s.lowEnd=="on" end
    local function refresh(rebuild)
        if not alive then return end
        if rebuild then render() end
        local now=os.clock()
        view.update(now,Core.words(s,now),a.cancel)
    end
    function UIAPI.togglePanel(page)
        if page then s.page=page; s.visible=true else s.visible=not s.visible end
        refresh(true)
    end
    local function command(text,spoken)
        local action=Core.input(s,text,spoken,os.clock())
        if action=="off" then a.stop(); return end
        if action=="quiet" then a.clear(); return end
        refresh(action~=nil and action~="unknown")
    end
    local function requestMic()
        if s.listening then a.stop(); return end
        s.micPrompt=true
        UIAPI.togglePanel("Voice")
    end
    a=Audio.new(s,function(text) command(text,true) end,refresh)
    view=View.new(gui,s,UIAPI.togglePanel,requestMic)
    local heading,info,buttons,field=view.heading,view.info,view.buttons,view.field
    local function done(message)
        s.status=message
        refresh(true)
    end
    local function toggle(name,key)
        return {name..(s[key] and " on" or " off"),function()
            s[key]=not s[key]
            if key=="captions" and not s.captions then s.caption="" end
            refresh(true)
        end,s[key]}
    end
    local function step(title, get, set, delta, low, high)
        local function change(sign)
            set(math.clamp(get()+sign*delta,low,high))
            refresh(true)
        end
        buttons({{"−  "..title,function() change(-1) end},{"+  "..title,function() change(1) end}})
    end
    local function profiles()
        local list={}
        for i,p in ipairs(Core.profiles) do
            table.insert(list,{p[1],function() Core.profile(s,i); done(p[1].." applied") end,s.profile==i})
        end
        buttons(list)
    end
    local function voice()
        heading("Voice Commands")
        view.monitor()
        if s.micPrompt then
            info("Start speech recognition on your own mic? Roblox processes speech. Other players may hear you if game voice chat is on. Stop here only disconnects Eclipse.")
            buttons({{"Start listening",function() s.micPrompt=false; a.start() end,true},
                {"Cancel",function() s.micPrompt=false; refresh(true) end}})
        else
            info("Say “Eclipse” before a command. Typed commands work without microphone access.")
        end
        buttons({toggle("Commands","commands"),toggle("Captions","captions")})
        local input=field("command","Try  ·  start a timer for 2 minutes",90)
        local function run()
            local value=input.Text
            s.drafts.command=""
            input.Text=""
            command(value,false)
        end
        input.FocusLost:Connect(function(enter) if enter then run() end end)
        buttons({{"Run command",run,true},{"Conversation",function() command("conversation mode") end}})
        heading("Quick actions")
        buttons({{"5 min timer",function() command("start a timer") end},
            {"Cancel timer",function() command("cancel timer") end},
            {"Podcast",function() command("podcast profile") end}})
        info("Open settings  ·  Enable performance mode  ·  Disable performance mode  ·  Switch to my podcast profile  ·  Reset my audio settings")
        info("Hide interface  ·  Show interface  ·  Open accessibility  ·  Start dictation  ·  Stop dictation  ·  Captions on/off  ·  Stop listening")
        info("If the mic reads Muted or Inactive, check Roblox voice controls and device permissions. Eclipse never changes your existing microphone mute setting.")
    end
    local function access()
        heading("Accessibility")
        view.monitor()
        buttons({toggle("Captions","captions"),toggle("Contrast","contrast")})
        step("Size "..s.size,function() return s.size end,function(n) s.size=n end,2,16,32)
        buttons({{"Preview captions",function()
            s.captions=true; s.caption="Eclipse • Personal captions"; s.captionUntil=os.clock()+5; refresh(true)
        end},{"Clear caption",function() s.caption=""; refresh(false) end}})
        heading("Personal notepad")
        info("Dictation appends your words here. Commands with the wake word stay out of your notes. Session only • 4,000 characters.")
        field("scratch","Start a note…",4000,true)
        buttons({{s.dictating and "Stop dictation" or "Start dictation",function()
            command(s.dictating and "stop dictation" or "start dictation")
        end,s.dictating},{"Clear note",function() s.scratch=""; refresh(false) end}})
        heading("Mic activity")
        info("Last 24 events. WPM counts whitespace-separated words in the last 60 seconds, including pauses.")
        buttons({{"Refresh",function() refresh(true) end},{"Clear activity",function()
            table.clear(s.events); table.clear(s.samples); done("Activity cleared")
        end}})
        for _,e in ipairs(s.events) do info(string.format("%ds ago   ·   %s",math.floor(os.clock()-e.at),e.label)) end
    end
    local function speak()
        local idx=s.voice
        local function pick(i) s.voice=(i-1)%#Core.voices+1; refresh(true) end
        heading("Speak   /   "..Core.voices[idx][2])
        info("Local playback only. Roblox processes the text. Only stop commands work during previews.")
        buttons({{"Previous",function() pick(idx-1) end},
            {s.stars[idx] and "Unstar" or "Favorite",function() s.stars[idx]=not s.stars[idx]; refresh(true) end,s.stars[idx]},
            {"Next",function() pick(idx+1) end}})
        local stars={}
        for i,v in ipairs(Core.voices) do
            if s.stars[i] then
                table.insert(stars,{v[2],function() pick(i) end,i==idx})
                if #stars==3 then buttons(stars); stars={} end
            end
        end
        if #stars>0 then buttons(stars) end
        field("speech","Type a phrase • 300 characters",300,true)
        field("language","Collection, e.g. French or Travel",12)
        buttons({{"Play / queue",function() a.say(s.drafts.speech or "") end,true},
            {"Save phrase",function()
                if Core.phrase(s,s.drafts.speech or "",s.drafts.language or "") then
                    s.drafts.speech=""; s.filter=nil; done("Saved to board")
                else done("Check phrase or limit") end
            end}})
        heading("Playback queue")
        view.queue()
        buttons({{"Stop and clear",a.clear},{"Voice settings",function() UIAPI.togglePanel("Settings") end}})
        heading("Soundboard")
        info("Tap a phrase to play its saved voice. Frequent phrases appear first. Up to 40 per session.")
        local folders,sorted={},{}
        for _,p in ipairs(s.phrases) do
            if not table.find(folders,p.tag) then table.insert(folders,p.tag) end
            if not s.filter or s.filter==p.tag then table.insert(sorted,p) end
        end
        if #folders>0 then
            buttons({{"Collection  ·  "..(s.filter or "All").."   ›",function()
                local i=table.find(folders,s.filter or "") or 0
                s.filter=folders[i+1]
                refresh(true)
            end}})
        end
        table.sort(sorted,function(x,y) return x.uses>y.uses end)
        for _,p in ipairs(sorted) do
            info(p.tag.."   /   "..Core.voices[p.voice][2].."   /   "..p.uses.." plays\n"..p.text)
            buttons({{"Play",function()
                if a.say(p.text,p.voice) then p.uses+=1; refresh(true) end
            end,true},{"Load",function()
                s.drafts.speech=p.text; s.drafts.language=p.tag; pick(p.voice)
            end},{"Delete",function()
                table.remove(s.phrases,table.find(s.phrases,p)); s.filter=nil; refresh(true)
            end}})
        end
        heading("Pronunciation dictionary")
        info("Replace individual English words before playback. Phrases can use any supported language.")
        field("word","Word",32)
        field("pronounce","Say it like…",80)
        buttons({{"Add pronunciation",function()
            local word=Core.trim(s.drafts.word or ""):lower()
            local value=Core.trim(s.drafts.pronounce or "")
            if not word:match("^[%w_']+$") or value=="" then done("Enter word and sound"); return end
            local count=0
            for _ in pairs(s.dictionary) do count+=1 end
            if count>=32 and not s.dictionary[word] then done("Dictionary full"); return end
            s.dictionary[word]=value
            s.drafts.word=""; s.drafts.pronounce=""; done("Saved pronunciation")
        end}})
        for word,replacement in pairs(s.dictionary) do
            info(word.."   →   "..replacement)
            buttons({{"Remove",function() s.dictionary[word]=nil; refresh(true) end}})
        end
    end
    local function social()
        heading("Social dashboard")
        info("Private to this session. Add people manually. Plans and preferences never send invites or change another player's settings.")
        buttons({{"Conversation mode",function() command("conversation mode") end,true}})
        field("name","Name or nickname",40)
        field("note","Where did you meet?",180)
        buttons({{"Save contact",function()
            local name=Core.trim(s.drafts.name or "")
            if name=="" then done("Enter a name"); return end
            local found
            for _,c in ipairs(s.contacts) do if c.name:lower()==name:lower() then found=c end end
            if not found then
                if #s.contacts>=40 then done("Contacts full"); return end
                found={name=name,level=100}
                table.insert(s.contacts,found)
            end
            found.note=s.drafts.note or ""
            s.drafts.name=""; s.drafts.note=""; done("Contact saved")
        end}})
        local members={}
        for _,c in ipairs(s.contacts) do if s.group[c] then table.insert(members,c.name) end end
        heading("Group planner")
        field("plan","Activity and time",100)
        info("Include only people who agreed.  "..table.concat(members,", "))
        buttons({{"Log plan",function()
            local plan=Core.trim(s.drafts.plan or "")
            if plan=="" or #members==0 then done("Add a plan and people"); return end
            Core.log(s,plan.." • "..table.concat(members,", ")); done("Plan in journal")
        end},{"Reset group",function() table.clear(s.group); s.drafts.plan=""; refresh(true) end}})
        heading("My participation preferences")
        info("Personal reminders only. Always ask the other person before participating.")
        local choices={}
        for _,k in ipairs({"Duos","Photos","Groups"}) do
            table.insert(choices,{k..(s.consent[k] and " yes" or " ask"),function()
                s.consent[k]=not s.consent[k]; refresh(true)
            end,s.consent[k]})
        end
        buttons(choices)
        heading("Session journal")
        field("entry","What happened?",400,true)
        buttons({{"Add entry",function()
            if Core.log(s,s.drafts.entry or "") then s.drafts.entry=""; done("Entry saved") end
        end},{"Clear journal",function() table.clear(s.journal); refresh(true) end}})
        for i,line in ipairs(s.journal) do info(tostring(i).."   "..line) end
        heading("Contacts   /   Favorites first")
        info("Volume is a reminder for Roblox's voice controls. It does not alter their audio.")
        for _,favorite in ipairs({true,false}) do
            for i,c in ipairs(s.contacts) do
                if (c.favorite==true)==favorite then
                    info(c.name.."   ·   "..c.note)
                    buttons({{favorite and "Unstar" or "Favorite",function() c.favorite=not favorite; refresh(true) end,favorite},
                        {s.group[c] and "Leave plan" or "Add to plan",function() s.group[c]=not s.group[c]; refresh(true) end,s.group[c]},
                        {"Vol "..c.level.."%",function() c.level=(c.level+25)%125; refresh(true) end}})
                    buttons({{"Edit note",function()
                        s.drafts.name=c.name; s.drafts.note=c.note; refresh(true); view.top()
                    end},{"Forget",function() s.group[c]=nil; table.remove(s.contacts,i); refresh(true) end}})
                end
            end
        end
    end
    local function settings()
        heading("Speech profiles")
        profiles()
        info("Profiles set your Speak voice, pace, volume and caption style. Changes affect new queue entries.")
        step("Volume "..math.round(s.volume*100).."%",function() return s.volume end,function(n) s.volume=n end,0.05,0,1)
        step(string.format("Pace %.2fx",s.speed),function() return s.speed end,function(n) s.speed=n end,0.05,0.5,2)
        buttons({{"Reset audio settings",function() command("reset audio settings") end}})
        heading("Performance")
        info("Performance mode reduces dashboard updates to once per second. Voice and touch inputs remain immediate.")
        buttons({{UIAPI.lowEnd() and "Disable performance mode" or "Enable performance mode",function()
            command(UIAPI.lowEnd() and "disable performance mode" or "enable performance mode")
        end,UIAPI.lowEnd()}})
        heading("Privacy")
        info("Your notes, settings, contacts and phrases stay in this session. Eclipse sends no messages or invitations. Roblox processes microphone and speech requests. Closing the panel leaves listening active.")
        buttons({{"Stop listening",function() a.stop() end},{"Stop playback",a.clear}})
    end
    local pages={Voice=voice,Access=access,Speak=speak,Social=social,Settings=settings}
    render=function()
        view.begin()
        pages[s.page]()
    end
    local session={}
    local function shutdown(external)
        if not alive then return end
        alive=false
        if current==session then current=nil end
        if ticker then task.cancel(ticker) end
        a.destroy()
        if not external then gui:Destroy() end
    end
    function session.destroy() shutdown(false) end
    current=session
    gui.Destroying:Connect(function() shutdown(true) end)
    refresh(true)
    ticker=task.spawn(function()
        while alive do
            task.wait(UIAPI.lowEnd() and 1 or 0.25)
            if not alive then break end
            Core.tick(s,os.clock())
            refresh(false)
        end
    end)
    return session
end
return Eclipse
