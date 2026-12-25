-- Build 321: keyframe text whose poses are products (CFrame.new * CFrame.Angles), and re-downloading repaired
-- preloaded animations. usage: lua5.4 tools/test_animfix.lua Eclipse.lua
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a"):gsub("\r\n", "\n")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function slice(from, to) local a = assert(src:find(from, 1, true), from); return src:sub(a, assert(src:find(to, a, true), to) - 1) end
local M = {}
local function new(x, y, z, ...)
    if select("#", ...) == 9 then return setmetatable({ x, y, z, ... }, M) end
    return setmetatable({ x or 0, y or 0, z or 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, M)
end
M.__mul = function(p, q)
    local r = {}
    for i = 0, 2 do
        r[i + 1] = p[i + 1] + p[4 + i * 3] * q[1] + p[5 + i * 3] * q[2] + p[6 + i * 3] * q[3]
        for j = 0, 2 do r[4 + i * 3 + j] = p[4 + i * 3] * q[4 + j] + p[5 + i * 3] * q[7 + j] + p[6 + i * 3] * q[10 + j] end
    end
    return setmetatable(r, M)
end
local function rot(k, t)
    local c, s = math.cos(t), math.sin(t)
    if k == 1 then return new(0, 0, 0, 1, 0, 0, 0, c, -s, 0, s, c) elseif k == 2 then return new(0, 0, 0, c, 0, s, 0, 1, 0, -s, 0, c) end
    return new(0, 0, 0, c, -s, 0, s, c, 0, 0, 0, 1)
end
local CFrame = { new = new, Angles = function(x, y, z) return rot(1, x) * rot(2, y) * rot(3, z) end,
    fromOrientation = function(x, y, z) return rot(2, y) * rot(1, x) * rot(3, z) end }
local env = setmetatable({ CFrame = CFrame, I = {} }, { __index = _G })
assert(load(slice("    I.POSE_FN = {", "    -- pure: the pose table at time t"), "parse", "t", env))()
local text = [[return { ["Strut"] = {
  {Time = 0.0000, Data = { ["Head"] = CFrame.new(0.1, 0.2, 0.3) * CFrame.Angles(math.rad(-15.41), math.rad(30), math.rad(-2.5)),
     ["Torso"] = CFrame.new(1, 2, 3, 1, 0, 0, 0, 1, 0, 0, 0, 1), ["Odd"] = CFrame.lookAt(a, b) }},
  {Time = .5, Data = { ["Head"] = CFrame.new(), ["Torso"] = CFrame.new(-.5, 0, 0) }} } }]]
local frames, name = env.I.parseKeyframes(text)
local truth = load(text:gsub(', %["Odd"%] = CFrame.lookAt%(a, b%)', ""):gsub('%["Odd"%] = CFrame.lookAt%(a, b%)', ""), "t", "t", { CFrame = CFrame, math = math })()
local same = true
for i, k in ipairs(truth.Strut) do for part, cf in pairs(k.Data) do for j = 1, 12 do
    if math.abs(frames[i].Data[part][j] - cf[j]) > 1e-12 then same = false end
end end end
check(name == "Strut" and #frames == 2 and same, "products read as text give exactly what running the file gives")
check(math.abs(frames[1].Data.Head[6] - 0.5) < 1e-9, "the rotation is there")
check(frames[1].Data.Odd == nil, "a pose it cannot read is left out, not turned into a wrong one")

-- repaired downloads
local files = { ["Eclipse/preloaded/A.lua"] = "old!", ["Eclipse/preloaded/B.lua"] = "fine" }
local index, down, saved = "INDEX", {}, 0
local list = { { file = "A.lua", bytes = 6 }, { file = "B.lua", bytes = 4 }, { file = "C.lua", bytes = 9 } }
local rs = { localAnimCache = { ["Eclipse/preloaded/A.lua"] = 1, ["Eclipse/preloaded/A.lua#R6"] = 1 } }
local broken = true
env = setmetatable({
    UIAPI = { AKImport = { sig = function(t) return t end } }, SETTINGS = { Auras = { assetBase = "http://r/" } }, Cfg = { preloadedSig = "" }, cfgSave = function() saved = saved + 1 end,
    genv = { EclipseActive = true }, note = function() end, LIGHT = 1, task = { wait = function() end, delay = function() end }, _G = { _pup_reanimState = rs },
    HttpService = { JSONDecode = function() return list end }, isfolder = function() return true end,
    listfiles = function() local o = {}; for p in pairs(files) do o[#o + 1] = p end; return o end,
    readfile = function(p) return files[p] end, writefile = function(p, b) files[p] = b end,
    game = { HttpGet = function(_, u) if u:find("index", 1, true) then return index end; down[#down + 1] = u; return broken and "404" or "fixed!" end },
}, { __index = _G })
assert(load(slice(";(function()\n    local AR = {", "-- Reaper. Each wearer"), "refresh", "t", env))()
local AR = env.UIAPI.AnimRefresh
check(AR.run() == 0 and files["Eclipse/preloaded/A.lua"] == "old!" and env.Cfg.preloadedSig == "", "a failed download keeps the old file and is tried again next time")
broken = false
check(AR.run() == 1 and files["Eclipse/preloaded/A.lua"] == "fixed!", "the outdated file is replaced")
check(#down == 2 and files["Eclipse/preloaded/C.lua"] == nil, "nothing else is downloaded")
check(rs.localAnimCache["Eclipse/preloaded/A.lua"] == nil and rs.localAnimCache["Eclipse/preloaded/A.lua#R6"] == nil, "the engine reads the new one")
check(AR.run() == 0 and #down == 2 and saved == 1, "an unchanged list is not checked again")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
