-- Space + Invincible fly test: lua5.4 tools/test_space.lua PuppyAdmin.lua
-- Pure rules (atmosphere zone with hysteresis, animation per input, speeds, easing), the seven
-- flying animations, entering / leaving space on a fake place (sky, lighting, effects and the hidden
-- world all put back), and a flight on a fake character (movers, boost, landing).
local src = io.open(arg[1]):read("a"):gsub("\r\n", "\n")
local a = assert(src:find("-- Space + Invincible fly (`UIAPI.Space`", 1, true))
local b = assert(src:find("-- Menu sounds (`UIAPI.MenuSound`", a, true))
local block = src:sub(a, b - 1)

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function near(x, y, e) return math.abs(x - y) <= (e or 1e-6) end

-- vectors (enough for the flight maths)
local V3mt = {}
local function V3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3mt) end
V3mt.__add = function(p, q) return V3(p.X + q.X, p.Y + q.Y, p.Z + q.Z) end
V3mt.__sub = function(p, q) return V3(p.X - q.X, p.Y - q.Y, p.Z - q.Z) end
V3mt.__mul = function(p, q) if type(p) == "number" then p, q = q, p end return V3(p.X * q, p.Y * q, p.Z * q) end
V3mt.__index = function(v, k)
    if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
    if k == "Unit" then local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z); return V3(v.X / m, v.Y / m, v.Z / m) end
end
local CFmt = {}
local function CF(t) return setmetatable(t or {}, CFmt) end
CFmt.__mul = function(p) return p end
CFmt.__index = function(_, k)
    if k == "LookVector" then return V3(0, 0, -1) elseif k == "RightVector" then return V3(1, 0, 0) elseif k == "UpVector" then return V3(0, 1, 0)
    elseif k == "Rotation" then return CF() end
end

local function signal() local s = { fns = {} }
    function s:Connect(fn) local c = { fn = fn }; table.insert(s.fns, c); function c:Disconnect() c.dead = true end; return c end
    function s:Fire(...) for _, c in ipairs(s.fns) do if not c.dead then c.fn(...) end end end
    return s end

-- a small instance tree
local KIND = {
    Part = { BasePart = true }, Decal = { Decal = true }, Texture = { Decal = true },
    BloomEffect = { PostEffect = true }, ColorCorrectionEffect = { PostEffect = true }, Clouds = {},
    ParticleEmitter = {}, PointLight = { Light = true },
}
local Inst = {}
local function new(cl, name, parent)
    local o = { ClassName = cl, Name = name or cl, _kids = {} }
    setmetatable(o, Inst)
    if parent then o.Parent = parent end
    return o
end
Inst.__index = function(o, k)
    if k == "Parent" then return rawget(o, "_parent") end
    if k == "IsA" then return function(self, c) return self.ClassName == c or (KIND[self.ClassName] or {})[c] == true end end
    if k == "GetChildren" then return function(self) local t = {}; for _, c in ipairs(self._kids) do t[#t + 1] = c end; return t end end
    if k == "GetDescendants" then return function(self)
        local t = {}
        local function walk(n) for _, c in ipairs(n._kids) do t[#t + 1] = c; walk(c) end end
        walk(self); return t end end
    if k == "FindFirstChild" then return function(self, n) for _, c in ipairs(self._kids) do if c.Name == n then return c end end end end
    if k == "FindFirstChildOfClass" then return function(self, n) for _, c in ipairs(self._kids) do if c.ClassName == n then return c end end end end
    if k == "IsDescendantOf" then return function(self, r) local p = self.Parent; while p do if p == r then return true end; p = p.Parent end; return false end end
    if k == "Destroy" then return function(self) self.Parent = nil; self.destroyed = true end end
    if k == "Play" or k == "Stop" or k == "Emit" then return function() end end
end
Inst.__newindex = function(o, k, v)
    if k == "Parent" then
        local old = rawget(o, "_parent")
        if old then for i, c in ipairs(old._kids) do if c == o then table.remove(old._kids, i); break end end end
        rawset(o, "_parent", v)
        if v then table.insert(v._kids, o); if v.ChildAdded then v.ChildAdded:Fire(o) end end
    else rawset(o, k, v) end
end

-- the place: Lighting with the game's sky, atmosphere and bloom; a map; me
local Lighting = new("Lighting"); Lighting.ChildAdded = signal()
Lighting.Brightness, Lighting.Ambient, Lighting.FogEnd, Lighting.ClockTime = 3, "grey", 500, 14
local gameSky = new("Sky", "Sky", Lighting)
local gameAtmo = new("Atmosphere", "Atmosphere", Lighting); gameAtmo.Density, gameAtmo.Haze, gameAtmo.Glare = 0.4, 2, 1
local bloom = new("BloomEffect", "Bloom", Lighting); bloom.Enabled = true
local workspace = new("Workspace"); workspace.Gravity = 196.2; workspace.DescendantAdded = signal()
local cam = new("Camera", "Camera", workspace); cam.FieldOfView = 70; cam.CFrame = CF()
workspace.CurrentCamera = cam
local terrain = new("Terrain", "Terrain", workspace)
terrain.WaterTransparency, terrain.WaterReflectance, terrain.WaterWaveSize = 0.3, 1, 0.15
local map = new("Model", "Map", workspace)
local wall = new("Part", "Wall", map); wall.LocalTransparencyModifier = 0
local sign = new("Decal", "Sign", wall); sign.LocalTransparencyModifier = 0
local glow = new("PointLight", "Glow", wall); glow.Enabled = true
local char = new("Model", "Me", workspace)
local root = new("Part", "HumanoidRootPart", char); root.LocalTransparencyModifier = 0
root.Position, root.AssemblyLinearVelocity, root.AssemblyMass, root.CFrame = V3(0, 3, 0), V3(0, 0, 0), 20, CF()
local hum = new("Humanoid", "Humanoid", char); hum.Health, hum.PlatformStand, hum.FloorMaterial = 100, false, "Plastic"
hum.RigType = "R6"
local plr = { Character = char, CharacterAdded = signal(), PlayerScripts = new("PlayerScripts") }

local keys, hb, notes = {}, signal(), {}
local Cfg = {}
local H, cmds, cmdDocs, ALIASES, cleanups, conns = {}, {}, {}, {}, {}, {}
local env = setmetatable({
    UIAPI = { togglePanel = function(k) TOGGLED = k end, Retarget = { buildSequence = function(fr, n) return new("KeyframeSequence", n) end } },
    H = H, cmds = cmds, cmdDocs = cmdDocs, ALIASES = ALIASES, cleanups = cleanups, conns = conns, Cfg = Cfg, cfgSave = function() end,
    plr = plr, workspace = workspace, note = function(t, m) notes[#notes + 1] = t .. ": " .. m end, LIGHT = 1, RED = 2, pupApi = function() return nil end,
    RunService = { Heartbeat = hb },
    UserInputService = { IsKeyDown = function(_, kc) return keys[kc] == true end, GetFocusedTextBox = function() return nil end, InputBegan = signal() },
    TweenService = { Create = function(_, o, _, props) return { Play = function() for k, v in pairs(props) do o[k] = v end end } end },
    TweenInfo = { new = function() return {} end },
    Vector3 = { new = V3, zero = V3(0, 0, 0) }, Vector2 = { new = function() return {} end },
    CFrame = { new = function(...) return CF({ ... }) end, lookAt = function() return CF() end, Angles = function() return CF() end },
    Color3 = { new = function() return "colour" end, fromRGB = function() return "colour" end },
    NumberRange = { new = function() return {} end }, NumberSequence = { new = function() return {} end }, ColorSequence = { new = function() return {} end },
    RaycastParams = { new = function() return {} end },
    Enum = setmetatable({ Material = { Air = "Air" }, HumanoidRigType = { R15 = "R15" } },
        { __index = function(_, k) return setmetatable({}, { __index = function(_, v) return k .. "." .. v end }) end }),
    Instance = { new = function(cl) local o = new(cl); if cl == "Sky" or cl == "ColorCorrectionEffect" then o.Enabled = true end; return o end },
    game = { GetService = function(_, n)
        if n == "Lighting" then return Lighting end
        if n == "KeyframeSequenceProvider" then return { RegisterKeyframeSequence = function(_, s) return "rbxassetid://local-" .. s.Name end } end
        return new(n) end },
    encodeFrames = function(name, frames) return "return {" .. name .. "," .. #frames .. "}" end,
    writefile = function(p, s) WROTE = WROTE or {}; WROTE[p] = s end, isfolder = function() return true end, makefolder = function() end,
    task = { defer = function(fn) fn() end, spawn = function(fn, ...) fn(...) end, delay = function() end, wait = function() end },
    make = function() return new("TextButton") end, corner = function() end, CoreGui = new("CoreGui"),
    math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
    os = os, table = table,
}, { __index = _G })
env.table = setmetatable({ unpack = table.unpack or unpack }, { __index = table })
assert(load(block, "space", "t", env))()
local S, I = env.UIAPI.Space, env.UIAPI.IFly

-- pure rules
check(S.cfg().height == 1500 and S.cfg().on == true and I.cfg().key == "F" and I.cfg().floatSpeed == 100 and I.cfg().flySpeed == 500,
    "defaults: edge 1500 studs, space on, key F, floating 100 / boost 500 (the flying system's numbers)")
local t, want = S.zone(0, 1500, 400, false)
check(t == 0 and want == false, "on the ground: normal sky")
t, want = S.zone(1300, 1500, 400, false)
check(near(t, 0.5) and want == false, "halfway into the thin air: half faded, not space yet")
t, want = S.zone(1500, 1500, 400, false)
check(t == 1 and want == true, "at the edge: space")
t, want = S.zone(1450, 1500, 400, true)
check(want == true, "just under the edge while in space: stays (hysteresis)")
t, want = S.zone(1400, 1500, 400, true)
check(want == false, "80+ studs under the edge: back in the atmosphere")
t, want = S.zone(0 / 0, 1500, 400, true)
check(t == 0 and want == true, "NaN altitude changes nothing")
check(I.slotFor(true, 1, 1) == "Flying" and I.slotFor(false, 1, 0) == "Forward" and I.slotFor(false, -1, 1) == "Backward"
    and I.slotFor(false, 0, 1) == "Right" and I.slotFor(false, 0, -1) == "Left" and I.slotFor(false, 0, 0) == "Floating",
    "animation per input: boost = Flying, W / S / D / A, still = Floating")
local c = I.cfg()
check(I.speedFor(c, false, false) == 100 and I.speedFor(c, true, false) == 500 and I.speedFor(c, true, true) == 1500, "speeds: float, boost, boost x3 in space")
local fa, fb = I.mix(false, 1, 1)
check(near(fa * fa + fb * fb, 1), "diagonal floating is not faster")
fa, fb = I.mix(true, 0, 0)
check(fa == 1 and fb == 0, "boosting always goes along the camera")
check(near(I.ease(0, 100, 0.1), 50) and I.ease(0, 100, 1) == 100, "velocity eases by dt * 5 (never overshoots)")

-- animations
local names = { "Floating", "Flying", "Forward", "Backward", "Left", "Right", "Land" }
local allOk = true
for _, n in ipairs(names) do
    local fr = I.frames(n)
    if #fr < 2 or not fr[1].Data["Left Arm"] then allOk = false end
end
check(allOk, "all seven flying animations build, each with at least two keyframes")
check(#I.frames("Land") == 4 and I.ANIMS.Land.loop == false and I.ANIMS.Flying.loop == true, "Land has four keyframes and plays once; the rest loop")
check(I.frames("Flying")[1].Data.Torso == nil and I.frames("Floating")[2].Time == 1, "Flying keeps the torso still; a one-pose animation gets a second frame")
local p = I.filePath("Flying")
check(p == "PuppyAdmin/custom/IFly/Flying.lua" and WROTE[p] == "return {IFly Flying,2}", "reanim file written once per animation")

-- entering space
Cfg.space = { height = 100, fade = 50 }
hb:Fire(0.25) -- standing: the ground is here
check(S.baseY == 3 and not S.inSpace, "the ground you stand on is the base")
hum.FloorMaterial = "Air"
root.Position = V3(0, 83, 0)
hb:Fire(0.25)
check(not S.inSpace and S.fadeT > 0 and near(gameAtmo.Density, 0.4 * (1 - S.fadeT)), "on the way up the atmosphere thins")
check(Lighting:FindFirstChild("PuppySpaceThin") ~= nil, "thin-air colour filter")
root.Position = V3(0, 110, 0)
hb:Fire(0.25)
check(S.inSpace, "past the edge: space")
check(gameSky.Parent == nil and gameAtmo.Parent == nil and bloom.Enabled == false, "the game's sky and atmosphere are out, its bloom off")
local sky = Lighting:FindFirstChild("PuppySpaceSky")
check(sky and sky.SkyboxBk:find("168387023") and sky.SkyboxUp:find("168387135") and sky.StarCount == 3000, "the owner's Space Sky is up")
check(Lighting.Brightness == 2 and Lighting.FogEnd == 1e6 and Lighting:FindFirstChild("PuppySpaceThin") == nil, "space light, no fog, no thin-air filter")
check(wall.LocalTransparencyModifier == 1 and sign.LocalTransparencyModifier == 1 and glow.Enabled == false, "the world is hidden on your screen")
check(root.LocalTransparencyModifier == 0, "your own body stays")
check(terrain.WaterTransparency == 1 and terrain.WaterReflectance == 0, "terrain water goes clear (Terrain ignores LocalTransparencyModifier)")
local late = new("Part", "Late", map); late.LocalTransparencyModifier = 0
workspace.DescendantAdded:Fire(late)
check(late.LocalTransparencyModifier == 1, "parts that stream in later are hidden too")
local newSky = new("Sky", "GameSky2", Lighting)
check(newSky.Parent == nil, "a sky the game adds while you are in space is taken out too")
Lighting.Brightness = 5
hb:Fire(0.25)
check(Lighting.Brightness == 2, "space light is held against the game's day / night script")

-- leaving
root.Position = V3(0, 15, 0) -- under the edge minus the 80-stud hysteresis
hb:Fire(0.25)
check(not S.inSpace and gameSky.Parent == Lighting and gameAtmo.Parent == Lighting and bloom.Enabled == true, "back down: sky, atmosphere and bloom are back")
check(Lighting:FindFirstChild("PuppySpaceSky") == nil and Lighting.Brightness == 3 and Lighting.FogEnd == 500, "the space sky is gone and the lighting from before space is back")
check(wall.LocalTransparencyModifier == 0 and sign.LocalTransparencyModifier == 0 and glow.Enabled == true and late.LocalTransparencyModifier == 0, "the world is visible again")
check(terrain.WaterTransparency == 0.3 and terrain.WaterReflectance == 1 and terrain.WaterWaveSize == 0.15, "terrain water is back")
hum.FloorMaterial = "Plastic"; root.Position = V3(0, 3, 0)
hb:Fire(0.25)
check(S.fadeT == 0 and near(gameAtmo.Density, 0.4) and Lighting:FindFirstChild("PuppySpaceThin") == nil, "on the ground the atmosphere is whole again")
Cfg.space.on = false
root.Position = V3(0, 500, 0); hum.FloorMaterial = "Air"
hb:Fire(0.25)
check(not S.inSpace, "space switched off: nothing loads")
Cfg.space.on = true

-- flying
H.ifly({})
check(I.mode and I.flying and hum.PlatformStand == true, "ifly: on, flying, platform-standing")
local att = root:FindFirstChild("PuppyIFlyAtt")
local lv = att and att:FindFirstChild("PuppyIFlyVel")
check(lv and att:FindFirstChild("PuppyIFlyGyro") ~= nil and lv.VectorVelocity.Y == 15, "LinearVelocity + AlignOrientation on your root, lift-off at 15")
keys["KeyCode.W"] = true
hb:Fire(0.1)
check(near(lv.VectorVelocity.Z, 15 + (-100 - 15) * 0.5) or lv.VectorVelocity.Z < 0, "W floats along the camera")
check(I.anim.cur == "Forward", "Forward animation while W is held")
keys["KeyCode.LeftShift"] = true
hb:Fire(0.1)
check(I.boosting and cam.FieldOfView == 110 and I.anim.cur == "Flying", "Shift boosts: FOV 110, Flying animation")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "F" } }, false)
check(I.flying, "no landing at full speed (like the original)")
keys["KeyCode.LeftShift"] = nil; keys["KeyCode.W"] = nil
hb:Fire(0.1)
check(not I.boosting and cam.FieldOfView == 70, "boost released: FOV back")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "F" } }, false)
check(not I.flying and I.mode and hum.PlatformStand == false and root:FindFirstChild("PuppyIFlyAtt") == nil, "F lands: movers gone, standing again, mode still on")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "F" } }, false)
check(I.flying, "F takes off again")
H.unifly()
check(not I.mode and not I.flying and root:FindFirstChild("PuppyIFlyAtt") == nil, "unifly: off and landed")

-- fly up to space
hum.FloorMaterial = "Plastic"; root.Position = V3(0, 3, 0); hb:Fire(0.25); hum.FloorMaterial = "Air"
H.tospace()
check(I.flying and I.climb, "tospace: takes off and climbs")
hb:Fire(0.1)
lv = root:FindFirstChild("PuppyIFlyAtt"):FindFirstChild("PuppyIFlyVel")
check(lv.VectorVelocity.Y > 15 and near(lv.VectorVelocity.X, 0), "climbs straight up")
root.Position = V3(0, 200, 0); hb:Fire(0.25); hb:Fire(0.05)
check(S.inSpace and not I.climb, "stops climbing once in space")

-- commands and shutdown
check(cmdDocs.ifly and cmdDocs.space and cmdDocs.tospace and cmdDocs.unifly and ALIASES.invinciblefly == "ifly", "commands documented")
H.space({}); check(TOGGLED == "ifly", "space with no word opens the window")
for i = #cleanups, 1, -1 do cleanups[i]() end
check(not S.inSpace and not I.flying and gameSky.Parent == Lighting and wall.LocalTransparencyModifier == 0, "shutdown lands you and puts the place back")

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
