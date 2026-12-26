-- lua5.4 tools/test_esp_panel.lua Eclipse.lua
-- Exercise the actual panel callbacks and label layout with stand-ins for Roblox widgets.
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local function block(first,last)
    local a = assert(src:find(first,1,true))
    local b = assert(src:find(last,a+1,true))
    return src:sub(a,b-1)
end
local function signal()
    return {Connect=function(self,fn) self.fire=fn; return self end}
end
local function rgb(r,g,b)
    return {R=r/255,G=g/255,B=b/255,ToHex=function() return ("%02X%02X%02X"):format(r,g,b) end}
end
local buttons, switches, pages, sliders = {}, {}, {}, {}
local teams = {ChildAdded=signal(),ChildRemoved=signal(),GetTeams=function() return {{Name="Blue"}} end}
local window = {changed=signal(),GetPropertyChangedSignal=function(self) return self.changed end}
local noop = function() end
local esp = {mode="off", hidden={}, tint=rgb(226,226,226), avatar=true, distance=true, health=true, refresh=noop}
function esp.setMode(v) esp.mode=v end
function esp.setHitboxes(v) esp.hitboxes=v end
function esp.setTracers(v) esp.tracers=v end
function esp.makePill(e)
    for _,key in ipairs({"pill","avatar","name","sub","track","ring","fill","rim","scale"}) do e[key]={} end
    esp.sample=e
end
local env = setmetatable({
    Esp=esp, UIAPI={syncFns={}}, H={}, conns={}, PAL={}, corner=noop, label=function(_,props) return props end,
    plr={DisplayName="Tester",TeamColor={Color=rgb(255,0,0)}},
    Enum={Font={},ScrollingDirection={},TextTruncate={}}, UDim2={new=table.pack,fromOffset=table.pack,fromScale=table.pack},
    Color3={fromRGB=rgb,fromHex=function(hex) return rgb(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5),16)) end},
    game={GetService=function() return teams end}, uiWindow=function() window.SetAttribute=noop; return window end,
    math=setmetatable({round=function(n) return math.floor(n+0.5) end,clamp=function(n,a,b) return math.max(a,math.min(b,n)) end},{__index=math}),
    table=setmetatable({clear=function(t) for k in pairs(t) do t[k]=nil end end},{__index=table}),
    note=noop
},{__index=_G})
function env.make(kind,o,parent)
    o.ClearAllChildren=noop
    if kind=="ScrollingFrame" then pages[o.Name]=o end
    if kind=="TextButton" then
        o.Activated=signal()
        buttons[o.Text~="" and o.Text or parent.Name..o.Position[1].."/"..o.Position[2]]=o.Activated
    end
    return o
end
function env.uiButton(_,name,_,_,fn) buttons[name]={fire=fn} end
function env.uiSwitch(_,name,_,_,_,fn) switches[name]=fn; return {set=noop} end
function env.uiSlider(_,name,_,_,o)
    sliders[name]=o
    return {get=function() return o.value end,set=function(v) o.value=v end}
end
assert(load(block("function Esp.paintPill","local function espEnsure")..
    block("function H.unesp()", "\nend\n\nend").."\nend\n"..
    block("function buildEspPanel(", "--------"),"panel","t",env))()
env.buildEspPanel({})
window.Visible=true
window.changed.fire()
assert(pages.ESP.Visible and not pages.Settings.Visible)
buttons["ESP0/82"].fire()
assert(esp.mode=="esp")
switches.Tracers(true)
buttons["ESP0/134"].fire()
assert(esp.mode=="chams" and esp.tracers)
buttons.Visuals.fire()
assert(pages.Visuals.Visible and not pages.ESP.Visible)
switches.Avatar(false)
switches.Distance(false)
switches["Health bar"](false)
assert(not esp.sample.avatar.Visible and not esp.sample.sub.Visible and not esp.sample.track.Visible)
assert(esp.sample.name.Position[1]==14 and esp.sample.name.Position[2]==14)
buttons.Colors.fire()
buttons["Colors46/76"].fire()
assert(esp.tint:ToHex()=="87AAFF")
sliders.Red.value=0
sliders.Red.onChange()
assert(esp.tint:ToHex()=="00AAFF")
switches["Use team colors"](true)
assert(esp.sample.ring.Color:ToHex()=="FF0000")
buttons.Settings.fire()
switches.Blue(true)
assert(esp.hidden.Blue)
teams.GetTeams=function() local list={} for i=1,30 do list[i]={Name="T"..i} end return list end
teams.ChildAdded.fire()
assert(pages.Settings.CanvasSize[2]==76+31*40 and switches.T30)
buttons["Show all teams"].fire()
assert(not next(esp.hidden))
buttons["Disable all"].fire()
assert(esp.mode=="off" and not esp.tracers and not esp.hitboxes)
print("ESP panel tests passed")
