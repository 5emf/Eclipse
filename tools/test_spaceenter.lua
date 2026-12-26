-- lua5.4 tools/test_spaceenter.lua Eclipse.lua : flying up to space never sends you straight back down
-- (build 214: S.enter waits for the landing spot to stream in before moving you; a tick in that wait saw your root
-- still over the map, far under the scene, and called it "fell back to Earth")
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local a = assert(src:find("    function S.floorY()", 1, true))
local _, b = assert(src:find("\n    end\n", assert(src:find("    function S.fellOut(root)", a, true)), true))
local S = { EXIT = { floor = 3000 } }
assert(load("local S = ...\n" .. src:sub(a, b - 1), "fell", "t", _G))(S)
local root = { Position = { Y = 1500 } } -- still over the map
S.origin, S.shiftV = { Y = 3100 }, { Y = 50000 }
S.entering, S.voidAt = true, nil
ok(not S.fellOut(root), "not 'fallen out' while the jump is still waiting to stream in")
S.entering = false
ok(not S.fellOut(root), "not 'fallen out' before you have arrived (no voidAt)")
S.voidAt = {}
ok(S.fellOut(root), "out there, dropping under the solar system still takes you home")
root.Position.Y = 53000
ok(not S.fellOut(root), "out there in the scene: fine")
-- the order in S.enter / S.tick / S.leave
local e = assert(src:find("    function S.enter()", 1, true))
local seg = src:sub(e, e + 4000)
local p1 = seg:find("S.entering = true", 1, true)
local p2 = seg:find("root.CFrame = CFrame.new(top)", 1, true)
local p3 = seg:find("S.entering = false", 1, true)
ok(p1 and p2 and p3 and p1 < p2 and p2 < p3, "S.enter protects the jump until the root moves")
ok(src:find("if S.entering then return end -- mid jump out", 1, true), "S.tick waits during the jump")
ok(src:find("S.inSpace, S.entering = false, false", 1, true), "S.leave clears it")
-- streaming ahead (build 222): where it asks for, and that it runs while in space / flying fast
local sa = assert(src:find("    function S.streamTarget(", 1, true))
local sb = assert(src:find("    S.streamNext, S.streamBusy", sa, true))
local T = {}
assert(load("local S = ...\n" .. src:sub(sa, sb - 1), "st", "t", _G))(T)
local x, y, z = T.streamTarget(0, 50000, 0, 1500, 0, 0, 1.5, 3000)
ok(x == 2250 and y == 50000 and z == 0, "1.5 s ahead along the velocity")
x = T.streamTarget(0, 0, 0, 10000, 0, 0, 1.5, 3000)
ok(math.abs(x - 3000) < 1e-9, "never more than 3000 studs ahead")
x, y = T.streamTarget(5, 6, 7, 0 / 0, 0, 0, 1.5, 3000)
ok(x == 5 and y == 6, "NaN speed asks for where you are")
ok(src:find("table.insert(conns, RunService.Heartbeat:Connect(function() pcall(S.streamStep) end))", 1, true), "stream step runs every frame")
ok(src:find("if S.inSpace then S.quietPause(2) end", 1, true), "pause notice kept off in space")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
