-- Build 258: ifly holds reanim's states whatever was turned on first, and poses the reanim body's joints
-- (no anchored limbs a frame behind). lua5.4 tools/test_ifly258.lua Eclipse.lua
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a"):gsub("\r\n", "\n")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function slice(from, to)
    local a = assert(src:find(from, 1, true), from)
    local b = assert(src:find(to, a + #from, true), to)
    return src:sub(a, b - 1)
end

-- I.keepHeld: puts the hold back after something undid it
do
    local code = slice("    function I.keepHeld()", "    function I.rodLoose(r)")
    local stopped, loopStops = 0, 0
    local an = { Enabled = true }
    local rs = { manualOverride = false, stateConn = {}, reanimCurrentName = "Walk" }
    function rs.stopCurrent() stopped = stopped + 1; rs.reanimCurrentName = nil; rs.manualOverride = false; rs.stateConn = {} end
    function rs.stopStateLoop() loopStops = loopStops + 1; rs.stateConn = nil end
    local clone = { FindFirstChild = function(_, n) return n == "Animate" and an or nil end }
    local env = setmetatable({ _G = { _pup_reanimState = rs } }, { __index = _G })
    local I = { statesHeld = {} }
    local f = assert(load("local I, reanimNow, pupApi = ...\n" .. code .. "\nreturn I", "keepHeld", "t", env))
    f(I, function() return true end, function() return { get_clone = function() return clone end } end)
    I.keepHeld()
    check(stopped == 1 and rs.reanimCurrentName == nil, "a reanim animation started mid-flight is stopped")
    check(rs.manualOverride == true and rs.stateConn == nil and loopStops == 1, "the state loop is held off again")
    check(an.Enabled == false and I.statesHeld.animate == an, "the clone's Animate is off again")
    I.keepHeld()
    check(stopped == 1 and loopStops == 1, "nothing to undo: nothing is called again")
    I.statesHeld = nil
    rs.manualOverride = false
    I.keepHeld()
    check(rs.manualOverride == false, "not holding: leaves reanim alone")
end

-- Evade stepping aside no longer resets the hold
do
    local code = slice("    function V.animStop()", "    -- R6 / R15 from the part names")
    check(code:find("not (IF and IF.statesHeld)", 1, true), "Evade's animStop skips stopCurrent while ifly holds the states")
end

-- reanimated, not puppet: the clone keeps its joints (Transform posing), no anchoring
do
    local code = slice("    function I.cloneBegin()", "    function I.holdStates(on)")
    local a = code:find("if not puppet then", 1, true)
    local b = code:find("Anchored = true", 1, true)
    check(a and b and a < b, "non-puppet reanim returns before anchoring the clone's limbs")
    check(code:find("transform = true", 1, true) and code:find("I.anim.char = nil", 1, true), "Transform mode re-reads the clone's joints")
    local step = slice("    function I.rodStep()", "    function I.rodEnd(why)")
    check(step:find("if r.transform then return end", 1, true), "rodStep leaves Transform mode to the pose player")
    check(src:find("if I.statesHeld then pcall(I.keepHeld) end", 1, true), "the flight step keeps the hold every frame")
    check(src:find("GetPlayingAnimationTracks()) do pcall(function() t:Stop(0.1) end) end", 1, true), "holding stops the clone's leftover tracks")
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
