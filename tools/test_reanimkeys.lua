-- lua5.4 tools/test_reanimkeys.lua Eclipse.lua
-- Use the pinned engine's actual keyboard, Point and Stretch handlers.
local path = arg[1] or "Eclipse.lua"
local main = assert(io.open(path, "rb")):read("a")
local version = assert(main:match('local ENGINE_VERSION = "(%x+)"'))
local engine = assert(io.open((path:match("^(.*)/") or ".") .. "/engine/engine-" .. version .. ".lua", "rb")):read("a")
assert(engine:find("-- Eclipse engine " .. version, 1, true) == 1)
assert(#engine == tonumber(main:match("local ENGINE_BYTES = (%d+)")))
local function slice(s, first, after)
    local a = assert(s:find(first, 1, true), first)
    return s:sub(a, assert(s:find(after, a + #first, true), after) - 1)
end
local function signal()
    local callbacks = {}
    return {
        Connect = function(_, f)
            callbacks[f] = true
            return {Disconnect = function() callbacks[f] = nil end}
        end,
        fire = function(...)
            local copy = {}
            for f in pairs(callbacks) do copy[#copy+1] = f end
            for _, f in ipairs(copy) do f(...) end
        end,
    }
end
local uis = {InputBegan=signal(), InputEnded=signal(), WindowFocusReleased=signal()}
function uis:GetFocusedTextBox() return self.typing end
function uis:GetMouseLocation() return {} end
local ui, gui, conns = {}, {}, {}
local rs = {
    playBinds={point="E", stretch="R", headTrack="H", rewind="Z", pause="P"},
    favKeybinds={E={name="Conflict"}, K={name="Dance",url="Dance.lua"}},
    speedBinds={}, reanimActive=true, reanimDir=1,
}
local arms, plays, stops, rests = {}, 0, 0, 0
local api = {
    trick_point = function(side,target) arms[side] = target; return true end,
    trick_point_rest = function() rests=rests+1 end,
    is_reanimated = function() return rs.reanimActive end,
}
local env = setmetatable({
    UserInputService=uis, userInputService=uis, UIAPI=ui, genv={EclipseActive=true},
    game={GetService=function() return gui end}, conns=conns,
    _G={_pup_reanimState=rs, _reanimAPI=api}, _RS=rs, _pupAny=next,
    runService={RenderStepped=signal()}, tick=function() return 1 end,
    Enum={UserInputType={Keyboard=1,MouseButton1=2,MouseButton2=3}},
    reanimPlayByName=function(n,url) plays=plays+1; rs.reanimCurrentName=n; rs.url=url end,
    reanimStopCurrent=function() stops=stops+1; rs.reanimCurrentName=nil end,
}, {__index=_G})
local function run(code) return assert(load(code,"keys","t",env))() end
local L = run("return {\n" .. slice(main, "        connectKey = function(signal, callback)", "        parentGui = parentGui,") .. "}")
env._pupL = L
function L.notify() end
function L.keyInChord() return false end
function L.chordMatches(v,k) return v=="LeftShift+E" and k=="E" and uis.shift end
function rs.setHeadTrack(v) rs.headTrack=v end
function rs.setRewind(v) rs.reanimDir=v and -1 or 1 end
function rs.setPause(v) rs.reanimPaused=v end
rs.poleReady = api.is_reanimated
function rs.poleOverUi() return false end
local code = slice(engine, "_RS.\nsetStretch=function(on)", "_RS.setStretchReach=function")
    .. "\n" .. slice(engine,"_RS.pointOn=false", "_RS.\nblockClicks=false")
    .. "\n" .. slice(engine,"-- Reanim keyboard dispatch.", "end -- Reanim keyboard dispatch") .. "end"
-- Luau generalized iteration to Lua 5.4.
code = code:gsub("%-%-[^\n]*", ""):gsub("%.\n", "."):gsub("in ([_%w%.]+) do", "in pairs(%1) do")
    :gsub("in table.clone%(_RS.pointHeld%)do","in pairs(_RS.pointHeld) do")
run(code)
rs.stretchSide = rs.pointSide
function rs.freeRelease() end
function rs.pointTarget() return "target" end
local function begin(k,gp,t) uis.InputBegan.fire({KeyCode={Name=k},UserInputType=t or 1},gp) end
local function finish(k) uis.InputEnded.fire({KeyCode={Name=k},UserInputType=1}) end
local function tap(k,gp) begin(k,gp); finish(k) end
assert(#conns==3)
for _, first in ipairs({false,true}) do
    for _, second in ipairs({false,true}) do
        begin("E",first); begin("E",not first); finish("E")
        assert(rs.pointOn, "one toggle per press")
        begin("Unknown",false,2); begin("Unknown",false,3)
        assert(arms.left and arms.right and rs.pointDrag)
        local before = rests
        tap("E",second)
        assert(not rs.pointOn and not rs.pointBegin and not rs.pointEnd and not rs.pointDrag)
        assert(not next(arms) and not next(rs.pointHeld) and rests==before+1)
        begin("Unknown",false,2)
        assert(not next(arms) and plays==0, "Point owns E and releases both buttons")
    end
end
tap("R",false); assert(rs.stretchOn)
tap("R",true); assert(not rs.stretchOn and not rs.stretchBegin and not rs.stretchEnd)
tap("H",true); assert(rs.headTrack); tap("H",false); assert(not rs.headTrack)
rs.playBinds.headTrack="LeftShift+E"
uis.shift=true; tap("E",true); assert(rs.headTrack and not rs.pointOn); uis.shift=false
uis.typing=true; tap("E",true); tap("E",false); uis.typing=nil
gui.MenuIsOpen=true; tap("E",true); gui.MenuIsOpen=false
L.keybindListening=true; tap("E",false); L.keybindListening=false
ui.capturingKey=true; tap("E",true); ui.capturingKey=false
begin("E",true,2); tap("Unknown",true); tap("Q",true)
assert(not rs.pointOn and not rs.pointBegin and plays==0)
begin("E",false); uis.WindowFocusReleased.fire(); tap("E",true)
assert(not rs.pointOn, "missed release on focus loss")
tap("K",true); assert(plays==1 and rs.url=="Dance.lua"); tap("K",true); assert(stops==1)
rs.reanimActive=false; tap("K",true); assert(plays==1); rs.reanimActive=true
begin("Z",true); assert(rs.reanimDir==-1); finish("Z"); assert(rs.reanimDir==1)
tap("Z",false); assert(rs.reanimDir==-1); tap("Z",false); assert(rs.reanimDir==1)
tap("P",true); assert(rs.reanimPaused); tap("P",false); assert(not rs.reanimPaused)
env._G._pup_reanimState={}
tap("E",false); assert(not rs.pointOn, "stale engine")
env._G._pup_reanimState=rs
for _,c in ipairs(conns) do c:Disconnect() end
tap("E",false); assert(not rs.pointOn, "shutdown")

-- Replace a pre-287 engine. Its old listener reads the retired state, while
-- the new session should still load its original saved keys.
local saved = rs.playBinds
env.genv.EclipseShutdown = function() env._G._pup_reanimState=nil end
env.task = {wait=function() end}
run(slice(main, "    local previous = _G._pup_reanimState", "    task.wait(0.5)"))
assert(not next(rs.playBinds) and not next(rs.favKeybinds) and not next(rs.speedBinds))
assert(saved.point=="E", "retiring the listener must not edit saved binds")
print("Reanim keyboard, held arms, focus, chords, favorites, playback and reload passed")
