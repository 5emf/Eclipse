-- Pure session state. No game services, arbitrary command dispatch or transcripts on disk.
local Core = {}
Core.voices = {
    {"1","UK M"},{"2","UK F"},{"3","US M1"},{"4","US F1"},{"5","US M2"},{"6","US F2"},
    {"7","AU M"},{"8","AU F"},{"9","Retro 1"},{"10","Retro 2"},{"11","Host"},
    {"101","ES M"},{"102","ES F"},{"201","DE M"},{"202","DE F"},{"301","IT M"},{"302","IT F"},
    {"401","FR M"},{"402","FR F"},{"501","ZH M"},{"502","ZH F"},{"601","HI M"},{"602","HI F"},
    {"701","JA M"},{"702","JA F"},{"801","AR M"},{"802","AR F"},{"901","KO M"},{"902","KO F"},
    {"1001","PT M"},{"1002","PT F"},
}
Core.profiles = {
    {"Standard",4,1,0.65,20,false},
    {"Podcast",11,0.95,0.75,22,true},
    {"Clear",2,0.8,0.8,28,true},
}

function Core.trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function Core.limit(s, max)
    if not utf8.len(s) then return "" end
    return string.sub(s, 1, (utf8.offset(s, max+1) or (#s+1))-1)
end

function Core.profile(s, i)
    local p = Core.profiles[i]
    s.profile, s.voice, s.speed, s.volume, s.size, s.contrast = i,p[2],p[3],p[4],p[5],p[6]
end

function Core.new()
    local s = {
        page="Voice", visible=true, lowEnd="off", commands=true, captions=true, dictating=false,
        listening=false, mic="Off", status="Ready", caption="", captionUntil=0,
        events={}, samples={}, scratch="", drafts={}, phrases={}, dictionary={}, stars={},
        queue={}, serial=0, contacts={}, journal={}, group={}, consent={},
    }
    Core.profile(s,1)
    return s
end

local function push(list, data, max)
    table.insert(list, 1, data)
    if #list > max then table.remove(list) end
end

function Core.event(s, label, now)
    push(s.events, {at=now, label=label}, 24)
end

local actions = {
    ["open settings"]="Settings", ["settings"]="Settings",
    ["open accessibility"]="Access", ["open voice"]="Voice",
    ["open speak"]="Speak", ["open social"]="Social",
    ["enable performance mode"]="eco", ["performance mode on"]="eco",
    ["disable performance mode"]="normal", ["performance mode off"]="normal",
    ["switch to my podcast profile"]="podcast", ["podcast profile"]="podcast",
    ["hide interface"]="hide", ["show interface"]="show", ["open eclipse"]="show",
    ["reset my audio settings"]="reset", ["reset audio settings"]="reset",
    ["conversation mode"]="conversation", ["enable conversation mode"]="conversation",
    ["start dictation"]="dictate", ["stop dictation"]="finish",
    ["captions on"]="captions", ["captions off"]="silent",
    ["stop listening"]="off", ["cancel timer"]="cancel", ["stop timer"]="cancel",
    ["stop playback"]="quiet",
}
local numbers = {one=1,two=2,three=3,four=4,five=5,six=6,seven=7,eight=8,nine=9,ten=10,
    fifteen=15,twenty=20,thirty=30,forty=40,fortyfive=45,sixty=60}
local pages = {Settings=true, Access=true, Voice=true, Speak=true, Social=true}

function Core.parse(text, needsWake)
    local line = Core.trim(text:lower():gsub("[%p%s]+"," "))
    local spoken = line:match("^eclipse (.+)$")
    if needsWake and not spoken then return nil end
    line = spoken or line
    if line == "start a timer" or line == "start timer" then return "timer", 300 end
    local pair = line:match("^start a timer for (.+)$") or line:match("^start timer for (.+)$")
        or line:match("^set a timer for (.+)$")
    if pair then
        local amount,unit = pair:match("^(%w+) (%a+)$")
        local n = numbers[amount] or tonumber(amount or "")
        local scale = ({second=1,seconds=1,minute=60,minutes=60})[unit]
        if n and n%1 == 0 and scale and n>=1 and n*scale<=3600 then return "timer", n*scale end
    end
    return actions[line] or "unknown"
end

-- Actions with external work are returned for the client to handle.
function Core.input(s, text, fromMic, now)
    text = Core.trim(text)
    if text == "" or (fromMic and not s.listening) then return end
    if fromMic then
        local _, count = text:gsub("%S+", "")
        push(s.samples, {at=now, words=count}, 180)
        Core.event(s, tostring(count).." words", now)
        if s.captions then
            s.caption, s.captionUntil = Core.limit(text,300), now+10
        end
    end
    local action, duration = Core.parse(text,fromMic)
    if fromMic and (not s.commands or not action or action=="unknown") then
        if s.dictating then
            local joined = (s.scratch == "" and "" or s.scratch.."\n")..text
            s.scratch = Core.limit(joined,4000)
            if #s.scratch < #joined then s.status="Notepad full" end
        elseif s.commands and action=="unknown" then
            s.status="Unknown command"
        end
        return
    end
    s.status = "Done"
    if pages[action] then s.visible=true; s.page=action
    elseif action=="hide" then s.visible=false
    elseif action=="show" then s.visible=true
    elseif action=="eco" then s.lowEnd="on"; s.status="Performance on"
    elseif action=="normal" then s.lowEnd="off"; s.status="Performance off"
    elseif action=="podcast" then Core.profile(s,2); s.status="Podcast profile"
    elseif action=="reset" then Core.profile(s,1); s.status="Audio reset"
    elseif action=="timer" then s.deadline=now+duration; s.status="Timer started"
    elseif action=="cancel" then s.deadline=nil; s.status="Timer canceled"
    elseif action=="conversation" then s.visible=false; s.captions=true; s.status="Conversation"
    elseif action=="captions" then s.captions=true
    elseif action=="silent" then s.captions=false; s.caption=""
    elseif action=="dictate" then
        s.dictating=true; s.page="Access"; s.visible=true
        s.status = s.listening and "Dictating" or "Start mic to dictate"
    elseif action=="finish" then s.dictating=false; s.status="Dictation off"
    elseif action=="quiet" or action=="off" then return action
    else s.status="Unknown command" end
    return action
end

function Core.words(s,now)
    local count = 0
    for _,sample in ipairs(s.samples) do
        if now-sample.at >= 60 then break end
        count += sample.words
    end
    return count
end

function Core.tick(s,now)
    if s.captionUntil<=now then s.caption="" end
    if s.deadline and now >= s.deadline then
        s.deadline=nil
        s.status="Time is up"
        return true
    end
    return false
end

function Core.phrase(s, text, language)
    text = Core.trim(text)
    if text=="" or (utf8.len(text) or 301)>300 then return false end
    if #s.phrases>=40 then return false end
    local tag = Core.limit(Core.trim(language),12)
    table.insert(s.phrases,{text=text, voice=s.voice, uses=0, tag=tag~="" and tag or "General"})
    return true
end

function Core.enqueue(s,text,voice)
    if #s.queue>=10 then return nil,"Queue full" end
    text=Core.trim(text)
    if text=="" or (utf8.len(text) or 301)>300 then return nil,"Use 1–300 characters" end
    text=text:gsub("[%w_']+", function(word) return s.dictionary[word:lower()] or word end)
    if utf8.len(text)>300 then return nil,"Expanded text too long" end
    s.serial+=1
    local row={id=s.serial,text=text,voice=Core.voices[voice or s.voice][1],speed=s.speed,volume=s.volume}
    table.insert(s.queue,row)
    return row
end

function Core.remove(s,id)
    for i,row in ipairs(s.queue) do
        if row.id==id then return table.remove(s.queue,i) end
    end
end

function Core.log(s,text)
    if Core.trim(text)=="" then return false end
    push(s.journal, Core.limit(Core.trim(text),400), 40)
    return true
end
return Core
