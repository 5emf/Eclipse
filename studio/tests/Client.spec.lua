-- Test doubles only. This exercises state, subscriptions and UI actions,
-- not Roblox rendering, microphone access, ASR quality or live synthesis.
local modules={Core=Core}
local script={Parent={Core="Core"},Core="Core",Audio="Audio",View="View"}
local function require(name) return assert(modules[name]) end
local function signal()
    local sig={listeners={}}
    function sig:Connect(fn)
        local connection={Connected=true}
        function connection:Disconnect() self.Connected=false end
        self.listeners[connection]=fn
        return connection
    end
    function sig:fire(...)
        for c,f in pairs(self.listeners) do if c.Connected then f(...) end end
    end
    return sig
end
local objects={}
local function new(class)
    local obj={ClassName=class, signals={}, AbsoluteSize={Y=700},Text="",Active=true,
        IsReady=true,Connected=true,Muted=false, Destroying=signal(),Ended=signal(),
        Activated=signal(),AncestryChanged=signal(),FocusLost=signal()}
    function obj:IsA(k) return k==class or (k=="GuiObject" and (class=="Frame" or class:sub(1,4)=="Text")) end
    function obj:GetChildren()
        local kids={}
        for _,item in ipairs(objects) do if item.Parent==self then table.insert(kids,item) end end
        return kids
    end
    function obj:Destroy()
        if self.dead then return end
        self.dead=true
        self.Destroying:fire()
        for _,kid in ipairs(self:GetChildren()) do kid:Destroy() end
        self.Parent=nil
    end
    function obj:GetPropertyChangedSignal(key)
        self.signals[key]=self.signals[key] or signal()
        return self.signals[key]
    end
    function obj:Play() self.played=true end
    table.insert(objects,obj)
    return obj
end
local function live(class,text)
    local match
    for _,o in ipairs(objects) do
        if not o.dead and o.ClassName==class and (not text or o.Text==text) then
            assert(not match,"duplicate "..class.." "..tostring(text))
            match=o
        end
    end
    return match
end
local function tap(title)
    assert(live("TextButton",title),"missing "..title).Activated:fire()
end
local Instance={new=new}
local playerGui=new("PlayerGui")
local player={UserId=123}
function player:WaitForChild() return playerGui end
function player:FindFirstChildOfClass() return self.existing end
local allowed=true
local services={Players={LocalPlayer=player},SoundService=new("SoundService"),
    VoiceChatService={IsVoiceEnabledForUserIdAsync=function() return allowed end}}
local game={GetService=function(_,k) return services[k] end}
local dummy=function() return {} end
local Color3,UDim2,Vector2,UDim={fromRGB=dummy},{new=dummy,fromOffset=dummy},{new=dummy,zero={}},{new=dummy}
local Enum=setmetatable({},{__index=dummy})
local task={}
function task.wait() coroutine.yield() end
function task.spawn(fn)
    local t=coroutine.create(fn)
    local ok,err=coroutine.resume(t)
    assert(ok,err)
    return t
end
function task.delay(_,fn) return coroutine.create(fn) end
function task.cancel(t) coroutine.close(t) end
function task.defer(fn) fn() end
-- MODULES
local function transcript(text)
    local node=assert(live("AudioSpeechToText"))
    node.Text=text
    node.signals.Text:fire()
end
local original=modules.init.start()
assert(not live("AudioSpeechToText"))
tap("Start mic")
assert(not live("AudioSpeechToText"))
tap("Start listening")
local owned=assert(live("AudioDeviceInput"))
transcript("Eclipse open settings")
assert(live("TextLabel","Speech profiles"))
transcript("Eclipse open accessibility")
tap("Start dictation")
transcript("my note")
assert(live("TextBox","my note"))
transcript("Eclipse stop listening")
assert(owned.dead and not live("AudioSpeechToText"))
tap("Speak")
local box
for _,o in ipairs(objects) do
    if not o.dead and o.PlaceholderText and o.PlaceholderText:find("Type a phrase") then box=o end
end
box.Text="Hello"
box.signals.Text:fire()
tap("Play / queue")
local tts=assert(live("AudioTextToSpeech"))
assert(tts.played and tts.Text=="Hello" and live("AudioDeviceOutput").Player==player)
tap("Play / queue")
tts.Ended:fire()
assert(tts.dead and live("AudioTextToSpeech"))
tts.Ended:fire()
assert(live("AudioTextToSpeech"))
tap("Cancel")
assert(not live("AudioTextToSpeech"))
tap("Save phrase")
tap("Play")
tap("Stop and clear")
tap("Start mic"); tap("Start listening")
tap("Speak"); tap("Play")
transcript("Eclipse open settings")
assert(not live("TextLabel","Speech profiles"))
transcript("Eclipse stop playback")
assert(not live("AudioTextToSpeech"))
transcript("Eclipse stop listening")
tap("Social")
tap("Conversation mode")
tap("Eclipse")
allowed=false
tap("Start mic"); tap("Start listening")
assert(not live("AudioSpeechToText"))
allowed=true
player.existing=new("AudioDeviceInput")
player.existing.Player=player
player.existing.Parent=playerGui
player.existing.Muted=true
tap("Start mic"); tap("Start listening")
transcript("Eclipse open settings")
assert(not live("TextLabel","Speech profiles"))
local again=modules.init.start()
original.destroy()
assert(live("ScreenGui") and not live("AudioSpeechToText"))
again.destroy(); again.destroy()
assert(not live("ScreenGui") and not live("Folder"))
assert(not player.existing.dead and player.existing.Muted)
return "Client smoke passed"
