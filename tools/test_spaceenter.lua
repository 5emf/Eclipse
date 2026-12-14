-- lua5.4 tools/test_spaceenter.lua Eclipse.lua : flying up to space never sends you straight back down
-- (build 214: S.enter waits for the landing spot to stream in before moving you; a tick in that wait saw your root
-- still over the map, far under the scene, and called it "fell back to Earth")
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local a = assert(src:find("    function S.floorY()", 1, true))
local b = assert(src:find("    function S.spawnPlanets()", a, true))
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
local p2 = seg:find("S.streamAround(S.earthTop", 1, true)
local p3 = seg:find("S.entering = false", 1, true)
ok(p1 and p2 and p3 and p1 < p2 and p2 < p3, "S.enter marks the jump around the stream wait")
ok(src:find("if S.entering then return end -- mid jump out", 1, true), "S.tick waits during the jump")
ok(src:find("S.inSpace, S.entering = false, false", 1, true), "S.leave clears it")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
