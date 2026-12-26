-- Low-end PC mode test: lua5.4 tools/test_lowend.lua Eclipse.lua
local src = io.open(arg[1]):read("a")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local a = assert(src:find("UIAPI.LOW_FPS = 45", 1, true))
local b = assert(src:find("\n\n%-%-%-%-%-%-%-%-", a))
local s1 = assert(src:find("UIAPI.lowSample = {", 1, true))
local s2 = assert(src:find("table.insert(conns, RunService.RenderStepped:Connect(function(dt)", s1, true))
local notes, changed = {}, 0
local Cfg = { lowEnd = "auto" }
local env = setmetatable({ UIAPI = { lowChanged = function() changed = changed + 1 end }, Cfg = Cfg,
    note = function(_, t) notes[#notes + 1] = t end, LIGHT = "l" }, { __index = _G })
assert(load(src:sub(a, b) .. "\n" .. src:sub(s1, s2 - 1), "low", "t", env))()
local U = env.UIAPI
check(U.lowEnd() == false, "auto starts off")
Cfg.lowEnd = "on"; check(U.lowEnd() == true, "on = on")
Cfg.lowEnd = "off"; U.lowAuto = true; check(U.lowEnd() == false, "off wins over the auto result")
Cfg.lowEnd = "auto"; U.lowAuto = false
-- 20 s at 30 FPS after the 10 s start-up wait
local t0 = U.lowSample.since
for i = 0, 620 do U.lowSampleStep(t0 + i / 30) end -- a little past 20 s (float rounding at t0 = clock + 45)
check(U.lowAuto == true and U.lowEnd() and #notes == 1 and notes[1]:find("30 FPS", 1, true) and changed == 1, "auto turns on under 45 FPS and says so once (" .. tostring(notes[1]) .. ")")
-- a fast PC stays off
U.lowAuto = false; notes = {}
U.lowSample.since, U.lowSample.frames = 0, 0
for i = 0, 1200 do U.lowSampleStep(i / 60) end
check(U.lowAuto == false and #notes == 0, "60 FPS: stays off")
check(src:find("if not c.on or inSpace then", 1, true) ~= nil and src:find('not (sun.lite and em.layer.name ~= "Photosphere")', 1, true) ~= nil,
    "low-end mode keeps the sky sun with its photosphere only (build 259)")
check(src:find("since = os.clock() + 45", 1, true) ~= nil, "the first FPS sample waits 45 s (downloads at start-up)")
check(src:find("task.wait(UIAPI.lowEnd() and 1 or 0.5)", 1, true) ~= nil, "peer auras poll every second in low-end mode")
check(src:find("Aura.step(t, L.auraAcc)", 1, true) ~= nil, "auras step 30 times a second in low-end mode")
check(src:find("(low and 0.25 or 0.1)", 1, true) ~= nil and src:find("Tags.rainbowAt", 1, true) ~= nil, "nametag view / rainbow slowed in low-end mode")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
