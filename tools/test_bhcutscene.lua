-- lua5.4 tools/test_bhcutscene.lua Eclipse.lua : the black hole cutscene (timeline, hold until home, hooks, animation file)
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local a = assert(src:find("--// BHCUT-BEGIN", 1, true))
local b = assert(src:find("--// BHCUT-END", a, true))
local CS = { AT = 400, HOME_AT = 11.9, HOLD = 12.5, HOLD_MAX = 8, LENGTH = 20 }
assert(load(src:sub(a, b - 1), "bhcut", "t", setmetatable({ CS = CS, V = function() end }, { __index = _G })))()

-- every moment of the 20 s has a camera shot, in order, without gaps
local last = 0
for _, s in ipairs(CS.SHOTS) do ok(math.abs(s[1] - last) < 1e-9, "shot starts where the last ended at " .. s[1]); last = s[2] end
ok(last >= CS.LENGTH, "shots cover the whole cutscene")
for t = 0, 19.99, 0.05 do ok(CS.shotAt(t) ~= nil, "a shot at " .. t) end
-- the black covers the way home: black from before HOME_AT until the white hole, and the hold sits inside it
local al, black = CS.flashAt(CS.HOME_AT)
ok(black and al > 0.99, "fully black when you are taken home")
al, black = CS.flashAt(CS.HOLD)
ok(black and al > 0.99, "still black while the clock is held")
al, black = CS.flashAt(12.7)
ok(not black and al > 0, "white flash as the white hole opens")
ok(CS.hidden(12.0) and not CS.hidden(11.0) and not CS.hidden(12.7), "you vanish only while sucked in")
-- the clock is held under the black until you are home, at most HOLD_MAX seconds
local t, held = 12.4, 0
t, held = CS.advance(t, 0.2, false, held); ok(t == CS.HOLD, "held at HOLD")
t, held = CS.advance(t, 0.2, false, held); ok(t == CS.HOLD, "still held")
t = CS.advance(t, 0.2, true, held); ok(math.abs(t - 12.7) < 1e-9, "runs on once home")
local tt, hh = 12.5, 0
for _ = 1, 100 do tt, hh = CS.advance(tt, 0.1, false, hh) end
ok(tt > CS.HOLD, "gives up holding after HOLD_MAX")
ok(CS.near(800, 400) and not CS.near(801, 400), "starts within AT studs of the edge")
ok(CS.floorDrop("R6", 0, 1) == 3 and CS.floorDrop("R15", 2, 1) == 3 and CS.floorDrop("R15", 1.35, 0.5) == 1.85, "feet under the root")
-- the owner's flash / white-hole moments
ok(CS.whiteAt(12.0) == 0 and CS.whiteAt(12.7) > 0.5, "white hole opens at 12.55")

-- hooks in the script
ok(src:find("if (hx or gone) and CS and CS.wants(p) then", 1, true), "gravity step starts the cutscene before the swallow")
ok(src:find("if BH and BH.cutscene then S.holePull = false; S.gravityOff(); return end", 1, true), "gravity step leaves you to the cutscene")
ok(src:find("if not BH.cutscene then pcall(BH.cardHide) end", 1, true), "the title card stays while the cutscene plays")
ok(src:find('Name = "EclipseBlackHoleCutsceneGui", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 44', 1, true), "cutscene screen under the card (46)")
ok(src:find("{ 11.75, function(R, x) x.kick(2); x.shockwave(11.75, x.HOLE, PURPLE, 45, 0.8); pcall(BH.cardBurst) end }", 1, true), "card bursts as you are sucked in")
ok(src:find('I.anim.cur = "BlackHoleCutscene"', 1, true), "animation played through ifly's keyframe player (R6 conversion inside)")
ok(src:find("if UIAPI.BlackHole and UIAPI.BlackHole.cutscene then", 1, true), "Evade's animations step aside")
ok(not src:find("PLAY BLACK HOLE", 1, true) and not src:find("BlackHoleButton", 1, true), "no B key toggle / button")

-- the animation file: the size pinned in the script, and it parses to the owner's 601 keyframes over 20 s
local size = tonumber(src:match('FILE = { "Swallowed_v1.lua", (%d+),'))
local f = assert(io.open("assets/blackhole/Swallowed_v1.lua", "rb"))
local body = f:read("a"); f:close()
ok(size == #body, "pinned size matches the file (" .. tostring(size) .. " vs " .. #body .. ")")
local pa = assert(src:find("    function I.parseKeyframes(src)", 1, true))
local pb = assert(src:find("    -- pure: the pose table at time t", pa, true))
local I = {}
assert(load("local I = ...\n" .. src:sub(pa, pb - 1), "parse", "t", setmetatable({ CFrame = { new = function(...) return { ... } end } }, { __index = _G })))(I)
local frames, name = I.parseKeyframes(body)
ok(frames and #frames == 601 and frames[#frames].Time == 20 and name == "Swallowed by a black hole", "601 keyframes over 20 s")
ok(frames and frames[1].Data.UpperTorso ~= nil, "R15 keyframes (R6 bodies get the conversion)")
-- second trip (build 222): a failed start rolls back, planet walk's camera is put back first, the camera is
-- never given back as Scriptable, the root is never left anchored or PlatformStanding, a watchdog ends it
ok(src:find("local ok, started = pcall(CS.begin)", 1, true) and src:find("if CS.run then pcall(CS.stop) else BH.cutscene = false end", 1, true), "failed start rolled back")
ok(src:find("if W and W.on then pcall(W.stop) end", 1, true), "planet walk stopped before the camera is saved")
ok(src:find("if oldType == Enum.CameraType.Scriptable then oldType = Enum.CameraType.Custom end", 1, true), "never saves Scriptable as the camera to give back")
ok(src:find("if t == Enum.CameraType.Scriptable then t = Enum.CameraType.Custom end", 1, true) and src:find("cam.CameraSubject = hum", 1, true), "camera back to Custom on your humanoid")
ok(src:find("R.root.Anchored = false", 1, true) and src:find("hum.PlatformStand = false", 1, true), "root unanchored and PlatformStand off at the end")
ok(src:find("task.delay(CS.LENGTH + CS.HOLD_MAX + 6", 1, true), "watchdog")
ok(not src:find("wasAnchored", 1, true), "no anchored state carried from before")
ok(src:find("R.from:Lerp(base, k)", 1, true) and src:find("R.camFrom:Lerp(want", 1, true), "eased into the hold and the first shot")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
