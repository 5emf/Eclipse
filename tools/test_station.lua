-- Aegis Station (build 191): runs the real station module (space/station-<version>.lua) against Roblox
-- stand-ins with working vector / rotation maths, then Eclipse's station block (UIAPI.Station).
--   lua5.4 tools/test_station.lua Eclipse.lua
local src = io.open(arg[1]):read("a")
local repo = arg[1]:match("^(.*)[/\\]") or "."
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

local ver = assert(src:match('ST%.MODULE = { version = "(%x+)"'), "ST.MODULE in Eclipse.lua")
local bytes = tonumber(src:match('ST%.MODULE = { version = "%x+", bytes = (%d+) }'))
local mf = assert(io.open(repo .. "/space/station-" .. ver .. ".lua", "rb"), "space/station-" .. ver .. ".lua is in the repository")
local mod = mf:read("a"); mf:close()
check(#mod == bytes, "the module's size matches ST.MODULE.bytes (" .. #mod .. ")")
check(mod:sub(1, #("-- Eclipse station " .. ver) + 1) == "-- Eclipse station " .. ver .. "\n", "the module's header names its version")

------------------------------------------------------------------ maths
local V3 = {}
local function v3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3) end
V3.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
    if type(a) == "number" then a, b = b, a end
    if type(b) == "number" then return v3(a.X * b, a.Y * b, a.Z * b) end
    return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b) return v3(a.X / b, a.Y / b, a.Z / b) end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V3.__index = function(t, k)
    if k == "Magnitude" then return math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z) end
    if k == "Unit" then local m = math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z); return m > 0 and v3(t.X / m, t.Y / m, t.Z / m) or v3() end
    if k == "Cross" then return function(a, b) return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end end
    if k == "Dot" then return function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end end
    if k == "Lerp" then return function(a, b, f) return a + (b - a) * f end end
end
local Vector3 = { new = v3, zero = v3(), one = v3(1, 1, 1) }

-- CFrame: position p and rotation rows r (r[i][j]); columns are the right / up / back vectors
local CF = {}
local function cf(p, r) return setmetatable({ p = p, r = r }, CF) end
local ID = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
local function mm(A, B)
    local C = {}
    for i = 1, 3 do C[i] = {} for j = 1, 3 do C[i][j] = A[i][1] * B[1][j] + A[i][2] * B[2][j] + A[i][3] * B[3][j] end end
    return C
end
local function tr(A) return { { A[1][1], A[2][1], A[3][1] }, { A[1][2], A[2][2], A[3][2] }, { A[1][3], A[2][3], A[3][3] } } end
local function rot(A, v) return v3(A[1][1] * v.X + A[1][2] * v.Y + A[1][3] * v.Z, A[2][1] * v.X + A[2][2] * v.Y + A[2][3] * v.Z, A[3][1] * v.X + A[3][2] * v.Y + A[3][3] * v.Z) end
CF.__mul = function(a, b)
    if getmetatable(b) == V3 then return a.p + rot(a.r, b) end
    return cf(a.p + rot(a.r, b.p), mm(a.r, b.r))
end
CF.__add = function(a, v) return cf(a.p + v, a.r) end
CF.__eq = function(a, b) return a.p == b.p and a.r[1][1] == b.r[1][1] and a.r[2][2] == b.r[2][2] and a.r[1][2] == b.r[1][2] end
local function inverse(a) local it = tr(a.r); return cf(-rot(it, a.p), it) end
CF.__index = function(t, k)
    if k == "Position" then return t.p end
    if k == "X" then return t.p.X elseif k == "Y" then return t.p.Y elseif k == "Z" then return t.p.Z end
    if k == "LookVector" then return v3(-t.r[1][3], -t.r[2][3], -t.r[3][3]) end
    if k == "UpVector" then return v3(t.r[1][2], t.r[2][2], t.r[3][2]) end
    if k == "RightVector" then return v3(t.r[1][1], t.r[2][1], t.r[3][1]) end
    if k == "Inverse" then return inverse end
    if k == "ToObjectSpace" then return function(a, b) return inverse(a) * b end end
    if k == "PointToObjectSpace" then return function(a, v) return inverse(a) * v end end
    if k == "PointToWorldSpace" then return function(a, v) return a * v end end
    if k == "ToOrientation" then return function(a) return math.asin(-a.r[2][3]), math.atan(a.r[1][3], a.r[3][3]), math.atan(a.r[2][1], a.r[2][2]) end end
    if k == "Lerp" then return function(a, b) return b end end
end
local function axisAngle(ax, a)
    local u = ax.Unit
    local c, s, t = math.cos(a), math.sin(a), 1 - math.cos(a)
    local x, y, z = u.X, u.Y, u.Z
    return { { t * x * x + c, t * x * y - s * z, t * x * z + s * y }, { t * x * y + s * z, t * y * y + c, t * y * z - s * x },
        { t * x * z - s * y, t * y * z + s * x, t * z * z + c } }
end
local CFrame = {
    identity = cf(v3(), ID),
    new = function(x, y, z, ...)
        if getmetatable(x) == V3 then return cf(x, ID) end
        local r = { ... }
        if #r == 9 then return cf(v3(x, y, z), { { r[1], r[2], r[3] }, { r[4], r[5], r[6] }, { r[7], r[8], r[9] } }) end
        return cf(v3(x, y, z), ID)
    end,
    Angles = function(rx, ry, rz)
        return cf(v3(), mm(mm(axisAngle(v3(1, 0, 0), rx), axisAngle(v3(0, 1, 0), ry)), axisAngle(v3(0, 0, 1), rz)))
    end,
    fromAxisAngle = function(ax, a) return cf(v3(), axisAngle(ax, a)) end,
    lookAt = function(from, to, up)
        up = up or v3(0, 1, 0)
        local back = (from - to).Unit
        local right = up:Cross(back).Unit
        local u2 = back:Cross(right)
        return cf(from, { { right.X, u2.X, back.X }, { right.Y, u2.Y, back.Y }, { right.Z, u2.Z, back.Z } })
    end,
}
do -- a rotation check: the rows must stay orthonormal
    local a = CFrame.Angles(0.3, 1.1, -0.4) * CFrame.fromAxisAngle(v3(1, 2, 3), 0.7)
    local r = a.r
    local d = r[1][1] * r[1][2] + r[2][1] * r[2][2] + r[3][1] * r[3][2]
    check(math.abs(d) < 1e-9 and math.abs((inverse(a) * a).r[1][1] - 1) < 1e-9, "stand-in rotation maths is sound")
end

------------------------------------------------------------------ instances
local function signal()
    local s = { fns = {} }
    function s:Connect(f) self.fns[#self.fns + 1] = f return { Disconnect = function() for i, g in ipairs(self.fns) do if g == f then table.remove(self.fns, i) break end end end } end
    function s:Fire(...) for _, f in ipairs(self.fns) do f(...) end end
    return s
end
local Inst = {}
local all = {}
local function new(class)
    local o = { ClassName = class, Name = class, _kids = {}, _attr = {}, Parent = nil }
    all[#all + 1] = o
    if class == "Part" then o.Size, o.CFrame, o.Transparency, o.Anchored = v3(4, 1, 2), CFrame.identity, 0, false end
    return setmetatable(o, Inst)
end
local methods = {}
function methods:IsA(c)
    if c == self.ClassName then return true end
    if c == "BasePart" then return self.ClassName == "Part" end
    return false
end
function methods:GetChildren() local out = {} for _, k in ipairs(self._kids) do out[#out + 1] = k end return out end
function methods:GetDescendants()
    local out = {}
    local function walk(o) for _, k in ipairs(o._kids) do out[#out + 1] = k; walk(k) end end
    walk(self)
    return out
end
function methods:FindFirstChild(n) for _, k in ipairs(self._kids) do if k.Name == n then return k end end end
function methods:FindFirstChildOfClass(c) for _, k in ipairs(self._kids) do if k.ClassName == c then return k end end end
function methods:SetAttribute(k, v) self._attr[k] = v end
function methods:GetAttribute(k) return self._attr[k] end
function methods:Destroy() self.Parent = nil; self.destroyed = true end
function methods:GetPivot()
    if self.ClassName == "Model" then return rawget(self, "_pivot") or CFrame.identity end
    return self.CFrame
end
function methods:PivotTo(c)
    if self.ClassName ~= "Model" then self.CFrame = c return end
    local old = rawget(self, "_pivot") or CFrame.identity
    local delta = c * inverse(old)
    for _, d in ipairs(self:GetDescendants()) do if d.ClassName == "Part" then d.CFrame = delta * d.CFrame end end
    rawset(self, "_pivot", c)
end
Inst.__index = function(t, k) return methods[k] end
Inst.__newindex = function(t, k, v)
    if k == "Parent" then
        local old = rawget(t, "_parent")
        if old then for i, x in ipairs(old._kids) do if x == t then table.remove(old._kids, i) break end end end
        rawset(t, "_parent", v)
        if v then table.insert(v._kids, t) end
        return
    end
    rawset(t, k, v)
end
-- `Parent` reads through _parent
local idx = Inst.__index
Inst.__index = function(t, k)
    if k == "Parent" then return rawget(t, "_parent") end
    if k == "Position" then local c = rawget(t, "CFrame") return c and c.p end
    return idx(t, k)
end

local workspace = new("Workspace")
local bulk = 0
function workspace.BulkMoveTo(_, parts, cfs) bulk = bulk + 1 for i, p in ipairs(parts) do p.CFrame = cfs[i] end end
function workspace.Raycast() return nil end
local root = new("Part"); root.Name = "HumanoidRootPart"; root.CFrame = CFrame.new(0, 0, 0)
local char = new("Model"); root.Parent = char
local LocalPlayer = { Character = char, Name = "me" }
local Heartbeat = signal()
local services = {
    Players = { LocalPlayer = LocalPlayer },
    RunService = { Heartbeat = Heartbeat },
    ProximityPromptService = { PromptTriggered = signal() },
    UserInputService = { JumpRequest = signal() },
    AssetService = { CreateEditableImage = function() error("EditableImage is not available here") end },
}
local game = { GetService = function(_, n) return assert(services[n], n) end }
local enumMT = { __index = function(t, k) local v = setmetatable({ Name = k }, { __index = function(_, kk) return kk end }); rawset(t, k, v) return v end }
local Enum = setmetatable({}, { __index = function(t, k) local e = setmetatable({}, enumMT); rawset(t, k, e) return e end })
local function color(r, g, b) return setmetatable({ R = r, G = g, B = b }, { __index = { Lerp = function(a, c, f) return color(a.R + (c.R - a.R) * f, a.G + (c.G - a.G) * f, a.B + (c.B - a.B) * f) end } }) end
local Color3 = { new = color, fromRGB = function(r, g, b) return color(r / 255, g / 255, b / 255) end }
local function rnd(seed)
    local x = seed
    local function nxt() x = (x * 1103515245 + 12345) % 2147483648 return x / 2147483648 end
    return { NextNumber = function(_, a, b) local u = nxt() if a then return a + (b - a) * u end return u end,
        NextInteger = function(_, a, b) return a + math.floor(nxt() * (b - a + 1)) end }
end
local B = {}
local buffer = {
    fromstring = function(s) return { s = s } end,
    readu8 = function(b, o) return b.s:byte(o + 1) end,
    readu16 = function(b, o) return (string.unpack("<I2", b.s, o + 1)) end,
    readu32 = function(b, o) return (string.unpack("<I4", b.s, o + 1)) end,
    readi16 = function(b, o) return (string.unpack("<i2", b.s, o + 1)) end,
    readf32 = function(b, o) return (string.unpack("<f", b.s, o + 1)) end,
    readstring = function(b, o, n) return b.s:sub(o + 1, o + n) end,
}
local bit32 = {
    bor = function(...) local r = 0 for _, v in ipairs({ ... }) do r = r | v end return r end,
    band = function(a, b) return a & b end, lshift = function(a, n) return a << n end, rshift = function(a, n) return a >> n end,
}
local texAsked = {}
local genv = {}
local env = setmetatable({
    game = game, workspace = workspace, Instance = { new = new }, Vector3 = Vector3, CFrame = CFrame, Enum = Enum, Color3 = Color3,
    Vector2 = { new = function(x, y) return { X = x, Y = y } end, zero = { X = 0, Y = 0 } },
    UDim2 = { new = function() return {} end, fromScale = function() return {} end, fromOffset = function() return {} end },
    UDim = { new = function() return {} end },
    ColorSequence = { new = function() return {} end }, ColorSequenceKeypoint = { new = function() return {} end },
    RaycastParams = { new = function() return {} end },
    Random = { new = rnd }, buffer = buffer, bit32 = bit32, Content = { fromObject = function(x) return x end },
    task = { wait = function() end, spawn = function(f) f() end }, getgenv = function() return genv end,
    warn = function() end, print = function() end,
}, { __index = _G })
env.math = setmetatable({ atan2 = math.atan2 or math.atan, clamp = function(x, a, b) return math.max(a, math.min(b, x)) end }, { __index = math })
env.table = setmetatable({ create = function() return {} end, clear = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = table })

------------------------------------------------------------------ the module
local fn = assert(load(mod, "=station", "t", env))
local t0 = os.clock()
local api = fn({ genv = genv, float = false, textures = true,
    texture = function(kind) texAsked[kind] = true return "rbxasset://station/" .. kind .. "_v1.png" end })
local took = os.clock() - t0
check(type(api) == "table" and genv.AegisStation == api and api.alive, string.format("the module builds and registers genv.AegisStation (%.1f s here)", took))
local folder = api.root
local parts, models, tex, texKinds, lights, prompts = 0, 0, 0, {}, 0, 0
local badPos = 0
for _, d in ipairs(folder:GetDescendants()) do
    if d.ClassName == "Part" then
        parts = parts + 1
        local p = d.CFrame.p
        if not (p.X == p.X and p.Y == p.Y and p.Z == p.Z) or math.abs(p.X) > 2000 or math.abs(p.Z) > 2000 then badPos = badPos + 1 end
    elseif d.ClassName == "Model" then models = models + 1
    elseif d.ClassName == "Texture" then
        tex = tex + 1
        texKinds[d.Texture or "?"] = true
    elseif d.ClassName == "PointLight" then lights = lights + 1
    elseif d.ClassName == "ProximityPrompt" then prompts = prompts + 1 end
end
check(api.parts == 6714 and parts > 6714 + 185, "every part is built (" .. parts .. " parts: 6714 from the model + moving parts + hardware)")
check(models >= 185, "the 185 moving pieces are models (" .. models .. ")")
check(badPos == 0, "every part sits at a real place near the station")
check(tex > 5000 and api.faces() == tex, "surfaces are textured (" .. tex .. " faces)")
local n = 0
for k in pairs(texKinds) do n = n + 1 end
check(n >= 8 and texKinds["rbxasset://station/hull_v1.png"] and texKinds["rbxasset://station/floor_v1.png"],
    "the textures are Eclipse's picture files (" .. n .. " kinds), not runtime drawing")
check(texAsked.hull and texAsked.screen and texAsked.solar, "the module asks Eclipse for each kind")
check(lights > 100 and prompts > 4, "lamps (" .. lights .. ") and prompts (" .. prompts .. ": airlock, hangar, seats, bunks, consoles)")
check(folder.Parent == nil and api.shown() == false, "nothing shows until you are in space")

-- in space: the module places itself ahead of where you came out (Eclipse's bridge)
local exit, sun = v3(0, 50000, 0), v3(5000, 51600, 0)
local active = true
genv.EclipseSpace = { active = function() return active end, anchor = function() return exit, sun end }
Heartbeat:Fire(0.2)
check(api.shown() == true and folder.Parent == workspace, "in space it appears")
local c = api.centre()
local away = (v3(c.X, 0, c.Z) - v3(exit.X, 0, exit.Z)).Magnitude
check(math.abs(away - 760) < 30 and c.Y > exit.Y + 150 and c.Y < exit.Y + 300,
    string.format("it floats about 760 studs ahead and above where you came out (%.0f studs, %.0f up)", away, c.Y - exit.Y))
check(api.distance(c) == 0 and api.contains(c), "its middle is inside it (distance 0)")
local along = (api.cframe() * v3(0, 0, 1000)) - api.cframe().p -- 1000 studs along its own Z axis
local d = api.distance(c + along)
check(math.abs(d - (1000 - api.half.Z)) < 0.01, string.format("distance to its hull from 1000 studs off its middle: %.0f (1000 - half depth %.0f)", d, api.half.Z))
check(api.distance(api.airlock()) < 40, "the airlock is at its edge")
-- docking stands you at the airlock
api.dock()
check((root.CFrame.p - api.airlock()).Magnitude < 1, "dock puts you at the airlock")
-- no float: placed once, not moved every frame
local before = bulk
for _ = 1, 30 do Heartbeat:Fire(1 / 30) end
check(bulk == before, "holding still: no part moved again (" .. (bulk - before) .. " moves)")
api.setFloat(true)
for _ = 1, 10 do Heartbeat:Fire(1 / 30) end
check(bulk > before, "floating: it moves")
api.setFloat(false)
-- out of space it goes away
active = false
Heartbeat:Fire(0.2)
check(api.shown() == false and folder.Parent == nil, "back down: it is put away")
api.destroy()
check(genv.AegisStation == nil and api.alive == false and #Heartbeat.fns == 0, "destroy disconnects everything and unregisters")

------------------------------------------------------------------ Eclipse's block
local a = assert(src:find("-- AEGIS STATION in space (`UIAPI.Station`", 1, true))
local b = assert(src:find("-- Menu sounds (`UIAPI.MenuSound`", a, true))
local block = src:sub(a, b - 1)
local notes = {}
local S = { DEFAULTS = {}, cfgv = { station = true, stationTextures = true, stationFloat = false }, inSpace = false }
function S.cfg() return S.cfgv end
function S.setKey(k, v) S.cfgv[k] = v end
function S.commas(n2) local s2 = tostring(n2):reverse():gsub("(%d%d%d)", "%1,"):reverse() return (s2:gsub("^,", "")) end
function S.keepRoots() return {} end
local beat = signal()
local downloads, files = {}, {}
local env2 = setmetatable({
    UIAPI = { Space = S, IFly = { flying = false } }, Cfg = {}, H = {}, cmds = {}, cmdDocs = {}, ALIASES = {}, conns = {}, cleanups = {},
    genv = genv, note = function(_, m) notes[#notes + 1] = m end, RED = 1, LIGHT = 2,
    SETTINGS = { Auras = { assetBase = "https://repo/" } },
    urlImageAsset = function(url, tag) downloads[#downloads + 1] = url return "rbxasset://" .. tag .. "/" .. url:match("[^/]+$") end,
    game = { HttpGet = function(_, url) downloads[#downloads + 1] = url return mod end },
    isfile = function(p) return files[p] ~= nil end, readfile = function(p) return files[p] end,
    writefile = function(p, s2) files[p] = s2 end, isfolder = function() return true end, makefolder = function() end,
    loadstring = function(s2, name) return load(s2, name, "t", env) end,
    RunService = { Heartbeat = beat }, workspace = workspace, plr = LocalPlayer, getRootPart = function(ch) return ch and ch:FindFirstChild("HumanoidRootPart") end,
    Instance = { new = new }, Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum,
    UDim2 = { fromOffset = function() return {} end, fromScale = function() return {} end },
    task = { spawn = function(f) f() end, wait = function() end },
}, { __index = _G })
assert(load(block, "stationblock", "t", env2))()
local ST = env2.UIAPI.Station
check(ST and ST.labelText(1234.4) == "Aegis Station\n1,234 studs  |  STATION docks you" and ST.labelText(0, true) == "Aegis Station\naboard",
    "label text: name and studs to the hull, like the planets")
check(ST.valid(mod) and not ST.valid(mod:sub(1, -2)) and not ST.valid(("x"):rep(#mod)), "the size + header check")
beat:Fire(0.25)
check(ST.api == nil and #downloads == 0, "on the ground nothing is downloaded")
S.inSpace, S.folder = true, {}
genv.EclipseSpace.active = function() return true end
beat:Fire(0.25)
check(ST.api ~= nil and genv.AegisStation == ST.api, "in space: downloaded, built and registered")
local texDl = 0
for _, u in ipairs(downloads) do if u:find("assets/space/station/", 1, true) then texDl = texDl + 1 end end
check(texDl == 11 and downloads[#downloads] == "https://repo/space/station-" .. ver .. ".lua", "the 11 surface pictures, then the module, from the repository")
check(files["Eclipse/engine/station-" .. ver .. ".lua"] == mod, "the module is cached on the device")
Heartbeat:Fire(0.2) -- the module's own loop: it sees space and shows itself
beat:Fire(0.25)
check(ST.mark and ST.mark.Parent == workspace and ST.markText.Text:find("Aegis Station\n", 1, true) and ST.markText.Text:find("studs", 1, true),
    "the label over it shows its name and distance: " .. tostring(ST.markText and ST.markText.Text):gsub("\n", " / "))
check(ST.markGui.AlwaysOnTop == true and ST.markGui.MaxDistance >= 1e6, "the label is always on top, from any distance")
check(#S.keepRoots() == 1, "the label is kept visible by the hide-the-map way")
env2.H.station({})
check((root.CFrame.p - ST.api.airlock()).Magnitude < 1, "station (go) docks you at the airlock")
env2.H.station({ "off" })
check(ST.api == nil and genv.AegisStation == nil and ST.mark.Parent == nil, "station off: taken down")
local n2 = #downloads
env2.H.station({ "on" })
beat:Fire(0.25)
check(ST.api ~= nil and #downloads == n2, "station on again: built from the cached module and pictures (nothing downloaded)")
S.inSpace = false
genv.EclipseSpace.active = function() return false end
Heartbeat:Fire(0.2)
beat:Fire(0.25); beat:Fire(0.25)
check(ST.mark.Parent == nil, "back down: the label goes with it")
for _, f in ipairs(env2.cleanups) do f() end
check(genv.AegisStation == nil, "Eclipse stopping takes the station down")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
