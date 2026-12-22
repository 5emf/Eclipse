-- Each session owns just its own graph. Never change an existing voice route,
-- microphone mute setting, player volume or Roblox communication permissions.
local Players = game:GetService("Players")
local Voice = game:GetService("VoiceChatService")
local SoundService = game:GetService("SoundService")
local Core = require(script.Parent.Core)
local Audio = {}

function Audio.new(s, receive, update)
    local player = Players.LocalPlayer
    local self = {}
    local disposed, capture, playback = false, nil, nil
    local token = 0
    local function close(group)
        if not group then return end
        if group.timeout then task.cancel(group.timeout) end
        for _,connection in ipairs(group.connections) do connection:Disconnect() end
        group.folder:Destroy()
    end
    local function graph(name)
        local folder = Instance.new("Folder")
        folder.Name = name
        folder.Parent = SoundService
        return {folder=folder,connections={}}
    end
    local function watch(group,signal,callback)
        table.insert(group.connections,signal:Connect(callback))
    end
    local function connect(group,a,b)
        local wire = Instance.new("Wire")
        wire.Parent=group.folder
        wire.SourceInstance=a
        wire.TargetInstance=b
        return wire
    end
    function self.stop(reason)
        token+=1
        local old=capture
        capture=nil
        if s.listening then Core.event(s,"Listening stopped",os.clock()) end
        s.listening=false
        s.dictating=false
        s.mic="Off"
        s.caption=""
        s.status=reason or "Listening off"
        close(old)
        if not disposed then update(true) end
    end
    function self.start()
        if disposed or capture or s.listening then return end
        token+=1
        local id=token
        s.listening=true
        s.mic="Checking"
        s.status="Checking microphone"
        update(true)
        task.spawn(function()
            local ok, eligible=pcall(function()
                return Voice:IsVoiceEnabledForUserIdAsync(player.UserId)
            end)
            if disposed or id~=token then return end
            if not ok then self.stop("Voice check failed"); return end
            if not eligible then self.stop("Voice unavailable"); return end
            local success=pcall(function()
                local g=graph("EclipseMic")
                capture=g
                local input=player:FindFirstChildOfClass("AudioDeviceInput")
                if not input or input.Player~=player then
                    input=Instance.new("AudioDeviceInput")
                    input.Player=player
                    input.Parent=g.folder
                end
                local stt=Instance.new("AudioSpeechToText")
                stt.Parent=g.folder
                local wire=connect(g,input,stt)
                local function state()
                    if capture~=g then return end
                    if not input.Parent then self.stop("Mic disconnected"); return end
                    if input.Muted then s.mic="Muted"
                    elseif not input.Active or not input.IsReady then s.mic="Inactive"
                    elseif not wire.Connected then s.mic="No route"
                    elseif stt.VoiceDetected then s.mic="Speaking"
                    else s.mic="Listening" end
                    update(false)
                end
                for _,p in ipairs({"Active","Muted","IsReady"}) do
                    watch(g,input:GetPropertyChangedSignal(p),state)
                end
                watch(g,input.AncestryChanged,state)
                watch(g,wire:GetPropertyChangedSignal("Connected"),state)
                watch(g,stt:GetPropertyChangedSignal("VoiceDetected"),state)
                watch(g,stt:GetPropertyChangedSignal("Text"),function()
                    if capture~=g or disposed then return end
                    local text=stt.Text
                    if text=="" then return end
                    stt.Text=""
                    if input.Active and not input.Muted then
                        if not playback then
                            receive(text)
                        elseif s.commands then
                            -- While previewing, permit only explicit stop commands.
                            local action=Core.parse(text,true)
                            if action=="quiet" or action=="off" then receive(text) end
                        end
                    end
                end)
                stt.Enabled=true
                Core.event(s,"Listening started",os.clock())
                s.status="Mic connected"
                state()
                update(true)
            end)
            if not success and id==token then self.stop("Check voice setup") end
        end)
    end

    -- Ended, cancellation and timeout all compete for the same item.
    -- A late callback can never remove the next item in the queue.
    local pump
    local function finish(g,reason)
        if playback~=g or disposed then return end
        playback=nil
        Core.remove(s,g.id)
        close(g)
        s.status=reason
        update(false)
        task.defer(pump)
    end
    pump=function()
        if disposed or playback or not s.queue[1] then return end
        local item=s.queue[1]
        local g=graph("EclipseSpeak")
        playback=g
        g.id=item.id
        local ok=pcall(function()
            local output=Instance.new("AudioDeviceOutput")
            output.Player=player
            output.Parent=g.folder
            local tts=Instance.new("AudioTextToSpeech")
            tts.Parent=g.folder
            tts.AutoLocalize=false
            tts.VoiceId=item.voice
            tts.Text=item.text
            tts.Speed=item.speed
            tts.Volume=item.volume
            connect(g,tts,output)
            watch(g,tts.Ended,function() finish(g,"Played") end)
            g.timeout=task.delay(120,function()
                g.timeout=nil
                finish(g,"Speech timed out")
            end)
            tts:Play()
        end)
        if not ok then finish(g,"Speech unavailable") end
    end
    function self.say(text,voice)
        if disposed then return false end
        local item,reason=Core.enqueue(s,text,voice)
        if not item then s.status=reason; update(false); return false end
        s.status="Queued"
        pump()
        update(false)
        return true
    end
    function self.cancel(id)
        if playback and playback.id==id then finish(playback,"Canceled")
        else Core.remove(s,id); update(false) end
    end
    function self.clear()
        table.clear(s.queue)
        local g=playback
        playback=nil
        close(g)
        s.status="Queue cleared"
        if not disposed then update(false) end
    end
    function self.destroy()
        if disposed then return end
        disposed=true
        self.stop()
        self.clear()
    end
    return self
end
return Audio
