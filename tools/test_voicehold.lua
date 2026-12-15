-- Hidden / muted players stay muted (UIAPI.VoiceHold): the pure part, and that the block re-applies the
-- pause on voice changes and on a timer. usage: lua5.4 tools/test_voicehold.lua Eclipse.lua
local src = assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local fails = 0
local function check(ok, what) print((ok and "ok   " or "FAIL ") .. what); if not ok then fails = fails + 1 end end
local a = assert(src:find("    function VH.wanted(hidden, muted, me)", 1, true))
local b = assert(src:find("    local function deviceOf(p)", a, true))
local VH = {}
assert(load("local VH = ...\n" .. src:sub(a, b - 1)))(VH)
local w = VH.wanted({ [5] = {}, [1] = {} }, { [7] = true, [8] = false, [1] = true }, 1)
check(w[5] and w[7] and not w[8] and not w[1], "hidden + muted players are held, not yourself, not unmuted ones")
check(next(VH.wanted({}, {}, 1)) == nil, "nobody hidden or muted = nothing held")
local blk = src:sub(a - 2000, b + 3000)
check(blk:find("ParticipantsStateChanged", 1, true) and blk:find("voicePause(uid, true)", 1, true) and blk:find("RunService.Heartbeat", 1, true),
  "the pause is put back on voice changes and on a timer")
check(blk:find('d.Volume = 0', 1, true) and blk:find('EclipseVoiceVol', 1, true), "the Audio API voice is turned down locally and put back")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
