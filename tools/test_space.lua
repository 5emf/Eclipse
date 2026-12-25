-- Space + Invincible fly test: lua5.4 tools/test_space.lua Eclipse.lua
-- Pure rules (atmosphere zone with hysteresis, animation per input, speeds, easing), the seven
-- flying animations, entering / leaving space on a fake place (sky, lighting, effects and the hidden
-- world all put back), and a flight on a fake character (movers, boost, landing).
local src = io.open(arg[1]):read("a"):gsub("\r\n", "\n")
local a = assert(src:find("-- Space + Invincible fly (`UIAPI.Space`", 1, true))
local b = assert(src:find("-- VFX library (`UIAPI.Vfx`", a, true) or src:find("-- Menu sounds (`UIAPI.MenuSound`", a, true))
local block = src:sub(a, b - 1)
-- the black hole (its own block after the VFX library) runs on the same Space tables
do
    local h1 = src:find("-- Black hole (`UIAPI.BlackHole`", 1, true)
    -- up to the Millennium Falcon block (tools/test_station.lua tests that one)
    local h2 = src:find("-- Millennium Falcon in space (`UIAPI.Station`", h1 or 1, true) or src:find("-- Menu sounds (`UIAPI.MenuSound`", h1 or 1, true)
    if h1 then block = block .. src:sub(h1, assert(h2) - 1) end
end

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function near(x, y, e) return math.abs(x - y) <= (e or 1e-6) end

-- vectors (enough for the flight maths)
local V3mt = {}
local function V3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3mt) end
V3mt.__add = function(p, q) return V3(p.X + q.X, p.Y + q.Y, p.Z + q.Z) end
V3mt.__sub = function(p, q) return V3(p.X - q.X, p.Y - q.Y, p.Z - q.Z) end
V3mt.__mul = function(p, q)
    if type(p) == "number" then p, q = q, p end
    if getmetatable(q) == V3mt then return V3(p.X * q.X, p.Y * q.Y, p.Z * q.Z) end
    return V3(p.X * q, p.Y * q, p.Z * q)
end
V3mt.__unm = function(p) return V3(-p.X, -p.Y, -p.Z) end
V3mt.__index = function(v, k)
    if k == "Cross" then return function(a, c) return V3(a.Y * c.Z - a.Z * c.Y, a.Z * c.X - a.X * c.Z, a.X * c.Y - a.Y * c.X) end end
    if k == "Dot" then return function(a, c) return a.X * c.X + a.Y * c.Y + a.Z * c.Z end end
    if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
    if k == "Unit" then local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z); return V3(v.X / m, v.Y / m, v.Z / m) end
end
local CFmt = {}
local function CF(t) return setmetatable(t or {}, CFmt) end
CFmt.__mul = function(p) return p end
CFmt.Lerp = function(a, b, k) if k >= 1 then return b end return a end
CFmt.__add = function() return CF({ moved = true }) end
CFmt.__sub = function() return CF() end
CFmt.__index = function(_, k)
    if k == "LookVector" then return V3(0, 0, -1) elseif k == "RightVector" then return V3(1, 0, 0) elseif k == "UpVector" then return V3(0, 1, 0)
    elseif k == "Rotation" then return CF() elseif k == "Lerp" then return CFmt.Lerp elseif k == "Position" then return V3(0, 0, 0) end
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
workspace.Raycast = function() return nil end
local cam = new("Camera", "Camera", workspace); cam.FieldOfView = 70; cam.CFrame = CF()
workspace.CurrentCamera = cam
local terrain = new("Terrain", "Terrain", workspace)
terrain.WaterTransparency, terrain.WaterReflectance, terrain.WaterWaveSize = 0.3, 1, 0.15
local map = new("Model", "Map", workspace)
local wall = new("Part", "Wall", map); wall.LocalTransparencyModifier = 0
local sign = new("Decal", "Sign", wall); sign.LocalTransparencyModifier = 0
local glow = new("PointLight", "Glow", wall); glow.Enabled = true
local flash = new("ParticleEmitter", "MuzzleFlash", wall); flash.Enabled = true -- a game's pooled effect
local nameTag = new("BillboardGui", "NameTag", wall); nameTag.Enabled = true
local boardOff = new("BillboardGui", "Board", wall); boardOff.Enabled = true
local char = new("Model", "Me", workspace)
local root = new("Part", "HumanoidRootPart", char); root.LocalTransparencyModifier = 0
root.Position, root.AssemblyLinearVelocity, root.AssemblyMass, root.CFrame = V3(0, 3, 0), V3(0, 0, 0), 20, CF()
local hum = new("Humanoid", "Humanoid", char); hum.Health, hum.PlatformStand, hum.FloorMaterial = 100, false, "Plastic"
hum.RigType = "R6"
local animator = new("Animator", "Animator", hum)
local torso = new("Part", "Torso", char)
local rootJoint = new("Motor6D", "RootJoint", root); rootJoint.Part1 = torso; rootJoint.Transform = "rest"
local leftArm = new("Part", "Left Arm", char)
local shoulder = new("Motor6D", "Left Shoulder", torso); shoulder.Part1 = leftArm; shoulder.Transform = "rest"
animator.LoadAnimation = function(_, an) local tr = { id = an.AnimationId }; function tr.Play() PLAYED = tr.id end; function tr.Stop() end; return tr end
hum.Sit = false; root.Anchored = false
local plr = { Character = char, CharacterAdded = signal(), PlayerScripts = new("PlayerScripts") }

local keys, hb, notes = {}, signal(), {}
local stepped = signal()
local CFrame_identity = "identity"
local rstep = signal()
local SUN = V3(0, 0.7, -0.7)
Lighting.GetSunDirection = function() return SUN end
local COLmt = {}
COLmt.__index = { Lerp = function(a, b, k) return setmetatable({ lerp = k, to = b }, COLmt) end }
local function colour(r, g, b) return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, COLmt) end
local function colourRGB(r, g, b) return colour((r or 0) / 255, (g or 0) / 255, (b or 0) / 255) end
local Cfg = {}
local H, cmds, cmdDocs, ALIASES, cleanups, conns = {}, {}, {}, {}, {}, {}
local env = setmetatable({ warn = function(m) print("WARN " .. m) end,
    UDim = { new = function() return {} end },
    UDim2 = { fromOffset = function() return {} end, fromScale = function() return {} end, new = function() return {} end },
    UIAPI = { togglePanel = function(k) TOGGLED = k end, Retarget = { buildSequence = function(fr, n) return new("KeyframeSequence", n) end } },
    H = H, cmds = cmds, cmdDocs = cmdDocs, ALIASES = ALIASES, cleanups = cleanups, conns = conns, Cfg = Cfg, cfgSave = function() end,
    plr = plr, workspace = workspace, note = function(t, m) notes[#notes + 1] = t .. ": " .. m end, LIGHT = 1, RED = 2, pupApi = function() return nil end,
    RunService = { Heartbeat = hb, Stepped = stepped, RenderStepped = rstep },
    NumberSequenceKeypoint = { new = function(t, v) return { t, v } end },
    UserInputService = { IsKeyDown = function(_, kc) return keys[kc] == true end, GetFocusedTextBox = function() return nil end, InputBegan = signal() },
    TweenService = { Create = function(_, o, _, props) return { Play = function() for k, v in pairs(props) do o[k] = v end end } end },
    TweenInfo = { new = function() return {} end },
    Vector3 = { new = V3, zero = V3(0, 0, 0) }, Vector2 = { new = function() return {} end },
    CFrame = { identity = CFrame_identity, new = function(...) return CF({ ... }) end, lookAt = function() return CF() end, Angles = function() return CF() end,
        fromMatrix = function(p) return CF({ p }) end },
    typeof = function(v) local mt = getmetatable(v); if mt == V3mt then return "Vector3" end return type(v) end,
    Color3 = { new = colour, fromRGB = colourRGB },
    NumberRange = { new = function(a, b) return { Min = a, Max = b or a } end }, NumberSequence = { new = function(v) return { v = v } end }, ColorSequence = { new = function() return {} end },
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
    make = function(cl) local o = new(cl); o.MouseButton1Click = signal(); return o end, corner = function() end, CoreGui = new("CoreGui"),
    math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
    os = os, table = table,
    Reanim = { isClone = function() return false end },
}, { __index = _G })
env.table = setmetatable({ unpack = table.unpack or unpack }, { __index = table })
math.randomseed(20261209) -- prominences pick random places / sizes: the same run every time
-- the owner's space pictures (assets/space): a fake download that counts and names what it fetched
local ARTS = {}
env.SETTINGS = { Auras = { assetBase = "https://repo/" } }
env.genv = env.genv or {} -- build 189: the space scene publishes genv.EclipseSpace for other scripts
env.Players = env.Players or { GetPlayers = function() return {} end, GetPlayerFromCharacter = function() return nil end } -- build 189: S.carried looks for players you carry; 192: S.ofPlayer
local CARD_ARTS = {} -- the black hole's title card pictures (build 155), counted apart from the Sun's
env.urlImageAsset = function(url, tag)
    local list = url:find("/blackhole_", 1, true) and CARD_ARTS or ARTS
    list[#list + 1] = url
    return "rbxasset://" .. tag .. "/" .. url:match("[^/]+$")
end
assert(load(block, "space", "t", env))()
local S, I = env.UIAPI.Space, env.UIAPI.IFly

-- lua5.4 tools/test_space.lua Eclipse.lua --load
if arg[2] == "--load" then
    -- Simulate streaming, including a Heartbeat before the landing zone is ready.
    env.genv.EclipseBuild = assert(src:match('local SCRIPT_BUILD = "([^"]+)"'))
    local output
    env.UIAPI.showOutput = function(_, lines) output = table.concat(lines, "\n") end
    H.space({ "debug" })
    check(output:find(env.genv.EclipseBuild, 1, true) and output:find("arriving false", 1, true)
        and output:find("planets folder false", 1, true), "ground status shows build and explicit state")
    local stalled, queued = nil, {}
    env.task.spawn = function(fn, ...)
        local thread = coroutine.create(fn)
        assert(coroutine.resume(thread, ...))
        if coroutine.status(thread) ~= "dead" then queued[#queued + 1] = thread end
    end
    env.task.wait = coroutine.yield
    local function resumeTasks()
        for _, t in ipairs(queued) do
            if t ~= stalled and coroutine.status(t) ~= "dead" then assert(coroutine.resume(t)) end
        end
    end
    workspace.StreamingEnabled = true
    function plr:RequestStreamAroundAsync(pos)
        if S.entering and not stalled then
            stalled = coroutine.running()
            root.Position = V3(0, 4177, 0)
            S.tick()
            check(S.alt == 1514 and S.baseY == 2 and not S.folder and S.entering and S.inSpace,
                "crossed the edge and kept flying during entry")
            coroutine.yield()
        end
    end
    Cfg.space = { height = 1500, fade = 400, cinematic = false }
    root.Position = V3(0, 2, 0)
    H.tospace()
    check(I.flying and I.climb, "tospace starts a climb")
    hum.FloorMaterial = "Air"
    root.Position = V3(0, 1516, 0)
    local crossing = coroutine.create(function() hb:Fire(0.25) end)
    assert(coroutine.resume(crossing))
    check(stalled and coroutine.status(stalled) == "suspended", "landing stream is still pending")
    H.space({ "debug" })
    if not S.sceneReady() then print(output) end
    assert(coroutine.status(crossing) == "dead" and S.sceneReady() and S.inSpace and not S.entering,
        "flight crossing must load all planets without waiting for streaming")
    check(output:find("entry stream pending", 1, true) and output:find("planets folder true, bodies 10", 1, true),
        "debug shows all ten bodies while the stream is pending")
    -- The fake part stores CFrame.new's arguments but does not mirror Position.
    local landing = root.CFrame[1]
    check(landing and (landing - (S.earthTop(S.origin) + S.shiftV)).Magnitude < 0.01,
        "jump reaches the shared Earth while the stream is pending")
    root.Position = landing
    S.voidAt = root.Position
    resumeTasks(); resumeTasks()
    check(S.coverFrame.BackgroundTransparency == 1, "entry cover fades after publishing the scene")
    check(not S.belt, "entry cover and player movement are independent of asteroid construction")
    for _=1,8 do resumeTasks() end
    check(S.belt and #S.belt.rocks == 756, "background construction finishes with a stalled stream")
    local first = S.folder
    first:Destroy()
    S.tick()
    check(S.sceneReady() and S.folder ~= first and S.renderConn, "lost folder restored with RenderStepped fallback")
    local original = S.spawnPlanets
    S.spawnPlanets = function(simple)
        if not simple then error("detail unavailable") end
        return original(simple)
    end
    S.folder:Destroy()
    S.tick()
    check(S.sceneReady() and S.simple and S.lastErr:find("detail unavailable"), "optional graphics failure retries basic graphics")
    H.space({ "debug" })
    check(output:find("planets folder true, bodies 10", 1, true), "status reports the mounted scene")
    S.spawnPlanets = function() error("simulated load failure") end
    S.folder:Destroy()
    S.tick()
    check(not S.inSpace and not S.entering and not S.folder and not S.renderConn and not S.coverGui
        and gameSky.Parent == Lighting and S.lastErr:find("simulated load failure"), "total failure rolls back and records the error")
    S.spawnPlanets = original
    function plr:RequestStreamAroundAsync() error("stream unavailable") end
    root.Position = V3(0, 1516, 0)
    H.tospace()
    S.tick()
    check(S.sceneReady() and not S.simple and not S.lastErr and S.entryStream == "failed",
        "manual retry works immediately even if the stream fails")
    local retryFolder = S.folder
    assert(coroutine.resume(stalled))
    check(S.sceneReady() and S.folder == retryFolder and not S.entering and S.entryStream == "failed",
        "late stream cannot change the new trip or its status")
    S.leave(true, true)
    resumeTasks()
    check(not S.coverGui and not S.folder and not S.renderConn, "stale tasks cannot re-cover the map")
    root.Position = V3(0, 3, 0)
    workspace.StreamingEnabled = false
    H.space({ "load" })
    check(S.sceneReady() and I.flying and not I.climb and S.entryStream == "disabled",
        "space load reaches the scene from the ground without streaming")
    root.Position = S.earthTop(S.origin) + S.shiftV
    S.gravityStep()
    check(not S.diving, "rising over Earth does not start the white dive effect")
    -- Keep both the stream and the descent coroutine suspended. Neither owns
    -- the deadline for removing the white GUI.
    local timers, stream = {}, nil
    env.task.delay = function(seconds,fn) timers[seconds] = fn end
    hb.Wait = coroutine.yield
    env.CFrame.lookAt = function(p) return CF({ Position=p }) end
    workspace.StreamingEnabled = true
    plr.GameplayPaused = true
    function plr:RequestStreamAroundAsync()
        stream = coroutine.running()
        coroutine.yield()
    end
    Cfg.space.cinematic = true
    S.diveCover(9)
    check(S.coverFrame.BackgroundTransparency>0, "hovering above Earth never whites out the screen")
    S.diveCover(nil)
    S.wayOut()
    local fall = coroutine.create(assert(timers[S.REENTRY.whiteIn]))
    assert(coroutine.resume(fall))
    check(stream and coroutine.status(stream)=="suspended" and not S.inSpace and not S.arriving
        and root.AssemblyLinearVelocity.Y<0 and not S.folder and root.CFrame.Position.Y<1500,
        "re-entry releases movement even while streaming and gameplay pause stall")
    assert(timers[1.6])()
    check(not S.coverGui and not S.coverFrame, "independent deadline removes white overlay during suspended descent")
    root.Position = V3(0,4,0)
    plr.GameplayPaused = false
    workspace.StreamingEnabled = false
    H.space({"load"})
    local nextCover = S.coverGui
    assert(coroutine.resume(stream))
    if coroutine.status(fall)=="suspended" then assert(coroutine.resume(fall)) end
    timers[1.6]()
    check(nextCover and S.coverGui==nextCover and S.sceneReady() and not S.reentering,
        "stale stream, fall and timeout cannot affect the next trip")
    S.wayOut()
    local delayed = assert(timers[S.REENTRY.whiteIn])
    plr.CharacterAdded:Fire(char)
    delayed()
    check(not S.coverGui and not S.reentering and not S.arriving, "character replacement cancels a pending fade")
    S.leave(true, true)
    print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
    os.exit(fails == 0 and 0 or 1)
end

-- lua5.4 tools/test_space.lua Eclipse.lua --art
-- Exercise the shared system directly, independently of the legacy travel modes below.
if arg[2] == "--art" then
    local provider, seen, missing = {}, {}, nil
    function provider:PreloadAsync(objects, callback)
        local mesh = objects[1]
        seen[mesh.TextureId] = mesh.MeshId
        callback(mesh.MeshId, env.Enum.AssetFetchStatus.Success)
        callback(mesh.TextureId, mesh.TextureId == missing and env.Enum.AssetFetchStatus.Failure or env.Enum.AssetFetchStatus.Success)
    end
    local service = env.game.GetService
    env.game.GetService = function(g, n)
        if n == "ContentProvider" then return provider end
        return service(g, n)
    end
    env.math.noise = function() return 0 end
    S.enter()
    local sky = Lighting:FindFirstChild("EclipseSpaceSky")
    for face, id in pairs({ Bk = 168387023, Dn = 168387089, Ft = 168387054, Lf = 168534432, Rt = 168387190, Up = 168387135 }) do
        check(sky and sky["Skybox" .. face]:match("%d+$") == tostring(id), "original Space Sky face " .. face)
    end
    check(sky.StarCount == 3000 and sky.CelestialBodiesShown and sky.SunTextureId == "rbxassetid://0"
        and sky.MoonTextureId == "rbxassetid://0", "original star field without duplicate Sun and Moon sprites")
    check(S.folder and not S.folder:FindFirstChild("EclipseSpaceGalaxy"), "no geometry blocking the sky")
    check(#S.BODIES == 9, "all eight planets and the Moon")
    local origin = S.origin + S.shiftV
    local rocks = assert(S.belt).rocks
    local counts, arcs, total = {}, {}, 0
    local jupiter
    for _,b in ipairs(S.BODIES) do if b.name=="Jupiter" then jupiter=b end end
    for _,r in ipairs(rocks) do
        local d = r.center-origin
        local radius = math.sqrt(d.X*d.X+d.Z*d.Z)
        local angle = math.atan(d.Z,d.X)%(2*math.pi)
        if r.band=="Main belt" then
            assert(radius>4134 and radius<4561)
            arcs[math.floor(angle*12/math.pi)] = true
        else
            local delta = angle-jupiter.angle-(r.band=="L4" and 1 or -1)*math.pi/3
            assert(math.abs(delta)<0.38 and math.abs(radius-jupiter.dist)<162)
        end
        for _,b in ipairs(S.bodies) do
            assert((r.center-b.center).Magnitude>b.size/2+r.size,"asteroid intersects "..b.name)
        end
        assert(not r.core.CanCollide and not r.core.CanQuery)
        counts[r.band] = (counts[r.band] or 0)+1
    end
    for _ in pairs(arcs) do total=total+1 end
    check(total==24 and counts["Main belt"]==540 and counts.L4==108 and counts.L5==108,
        "full main belt and two Trojan arcs, clear of all bodies")
    local first = rocks[1]
    local bulk
    function workspace:BulkMoveTo(parts, poses)
        assert(#parts==#poses)
        bulk = #parts
        for i,p in ipairs(parts) do p.CFrame=poses[i] end
    end
    S.drawBelt(first.center,{})
    check(first.facets and first.scale==1 and bulk>0, "nearby rocks have crags and use full scale")
    S.drawBelt(origin,{})
    check(not first.facets and first.scale<0.12 and bulk==#rocks, "distant rocks use scaled copies in a single batch")
    for _, body in ipairs(S.BODIES) do
        local look = S.folder:FindFirstChild("EclipseSpace" .. body.name .. "Look")
        local mesh = look:FindFirstChildOfClass("SpecialMesh")
        check(mesh and mesh.TextureId == "rbxassetid://" .. body.tex and mesh.MeshId == "rbxassetid://" .. body.mesh
            and seen[mesh.TextureId] == mesh.MeshId and look.Transparency ~= 1 and not look.CanCollide
            and near(mesh.Scale.X / look.Size.X, 1 / body.native), body.name .. " keeps its visible textured mesh")
    end
    missing = "rbxassetid://481781385"
    S.spawnPlanets()
    local earth = S.folder:FindFirstChild("EclipseSpaceEarthLook")
    check(not earth:FindFirstChildOfClass("SpecialMesh") and earth.Transparency ~= 1 and earth.Color.R ~= 1
        and not S.viewOf.Earth.items[1].mesh, "missing Earth texture with no EditableMesh budget leaves a colored sphere")
    check(S.folder:FindFirstChild("EclipseSpaceMarsLook"):FindFirstChildOfClass("SpecialMesh"), "Mars stays textured")
    S.leave(true, true)
    check(not S.folder and not S.sky and gameSky.Parent == Lighting and gameAtmo.Parent == Lighting,
        "leaving restores the game sky and atmosphere")
    check(not S.belt, "leaving releases the belt")
    print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
    os.exit(fails == 0 and 0 or 1)
end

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
check(I.slotFor(false, 1, 0, true) == "Up" and I.slotFor(false, 0, 0, true) == "Up" and I.slotFor(true, 0, 0, true) == "Flying",
    "build 249: holding Space plays Flying straight up (boost still wins)")
do -- build 249: rod ragdoll posing (pure parts)
    local order = I.rodOrder({ { part = "Head", parent = "UpperTorso" }, { part = "LowerTorso", parent = "HumanoidRootPart" },
        { part = "UpperTorso", parent = "LowerTorso" }, { part = "Stray", parent = "Nowhere" } }, "HumanoidRootPart")
    check(#order == 3 and order[1].part == "LowerTorso" and order[3].part == "Head", "joints ordered parents first, unreachable ones left out")
    -- translation-only stand-in CFrames: a * b adds, Inverse negates
    local mt = {}
    local function T(x) return setmetatable({ x = x }, mt) end
    mt.__mul = function(a, b) return T(a.x + b.x) end
    mt.__index = { Inverse = function(a) return T(-a.x) end }
    local realNew = env.CFrame.new
    env.CFrame.new = function() return T(0) end
    local placed = I.rodPlace(T(10), "Root", { { part = "A", parent = "Root", c0 = T(1), c1 = T(0.5) }, { part = "B", parent = "A", c0 = T(2), c1 = T(0) } }, { A = T(3) })
    env.CFrame.new = realNew
    check(placed.A.x == 13.5 and placed.B.x == 15.5, "each part = parent * C0 * pose * C1^-1 (a missing pose = rest)")
end
local c = I.cfg()
check(I.speedFor(c, false, false) == 100 and I.speedFor(c, true, false) == 500 and I.speedFor(c, true, true) == 1500, "speeds: float, boost, boost x3 in space")
local fa, fb = I.mix(false, 1, 1)
check(near(fa * fa + fb * fb, 1), "diagonal floating is not faster")
fa, fb = I.mix(true, 0, 0)
check(fa == 1 and fb == 0, "boosting always goes along the camera")
check(near(I.ease(0, 100, 0.1), 50) and I.ease(0, 100, 1) == 100, "velocity eases by dt * 5 (never overshoots)")

-- animations (build 196): the owner's six R15 files in assets/ifly, read and posed by ifly itself
do
    local repo = arg[1]:match("^(.*)[/\\]") or "."
    local allOk, why = true, ""
    for _, slot in ipairs({ "Floating", "Up", "Flying", "Forward", "Backward", "Left", "Right", "Land" }) do
        local f = I.KF.files[slot]
        local h = f and io.open(repo .. "/assets/ifly/" .. f[1], "rb")
        local body = h and h:read("a")
        if h then h:close() end
        local okL, data = pcall(function() return load(body or "", f and f[1] or "?", "t", { CFrame = { new = function(...) return { ... } end } })() end)
        local kfs = okL and type(data) == "table" and select(2, next(data))
        -- ifly's own text reader gives the same keyframes as running the file
        local mine, name = I.parseKeyframes(body)
        local same = mine and kfs and #mine == #kfs and name == select(1, next(data))
        if same then
            for i = 1, #kfs do
                if math.abs(mine[i].Time - kfs[i].Time) > 1e-9 then same = false; break end
                for part, cf in pairs(kfs[i].Data) do
                    local m = mine[i].Data[part]
                    if not m or #m ~= #cf then same = false; break end
                    for j = 1, #cf do if math.abs(m[j] - cf[j]) > 1e-9 then same = false end end
                end
            end
        end
        if not (body and #body == f[2] and type(kfs) == "table" and #kfs > 1 and kfs[1].Data.UpperTorso and same) then allOk = false; why = why .. " " .. slot end
        if slot == "Land" and kfs and math.abs(kfs[#kfs].Time - I.KF.LAND_TIME) > 0.01 then allOk = false; why = why .. " land length" end
    end
    check(allOk, "every flight slot has its file in assets/ifly: right size, R15 keyframes, read the same by ifly's own parser" .. why)
    local bare = I.parseKeyframes('{{Time=.5,Data={["Head"]=CFrame.new(1,2,3)}},{Time=0,Data={["Head"]=CFrame.new()}},{Time=1,Data={}}}')
    check(bare and #bare == 2 and bare[1].Time == 0 and bare[2].Data.Head[3] == 3 and I.parseKeyframes("return {}") == nil,
        "the parser takes files without a name wrapper, sorts by time, drops empty keyframes, refuses non-animations")
    check(I.KF.files.Floating[1] == "HoverIdle_v1.lua" and I.KF.files.Up[1] == "FlyUp_v1.lua" and I.kfPath("Flying") == "Eclipse/ifly/FlyForwardBoost_v2.lua" and I.KF.files.Forward[1] == "FlyForward_v2.lua" and I.kfPath("x") == nil,
        "build 249: hovering plays Hero Hover Idle, Space plays Flying straight up; files go to Eclipse/ifly")
    local m = I.ascend(V3(5, -3, 0), true, 100)
    check(m.Y == 100 and m.X == 5 and I.ascend(V3(1, 2, 3), false, 100).Y == 2, "Space adds a straight climb (and cancels a dive)")
end

-- entering space (the old way first: the map hidden on your screen; the void is checked further down)
Cfg.space = { height = 100, fade = 50, travel = "hide" }
hb:Fire(0.25) -- standing: the ground is here
check(S.baseY == 3 and not S.inSpace, "the ground you stand on is the base")
hum.FloorMaterial = "Air"
root.Position = V3(0, 83, 0)
hb:Fire(0.25)
check(not S.inSpace and S.fadeT > 0 and near(gameAtmo.Density, 0.4 * (1 - S.fadeT)), "on the way up the atmosphere thins")
check(Lighting:FindFirstChild("EclipseSpaceThin") ~= nil, "thin-air colour filter")
root.Position = V3(0, 110, 0)
hb:Fire(0.25)
check(not S.inSpace, "only Invincible fly goes to space: past the edge without it, nothing loads")
H.ifly({ "on" })
hb:Fire(0.25)
check(S.inSpace, "past the edge: space")
check(gameSky.Parent == nil and gameAtmo.Parent == nil and bloom.Enabled == false, "the game's sky and atmosphere are out, its bloom off")
local sky = Lighting:FindFirstChild("EclipseSpaceSky")
check(sky and sky.SkyboxBk:find("168387023") and sky.SkyboxUp:find("168387135") and sky.StarCount == 3000, "the owner's Space Sky is up")
check(Lighting.Brightness == 2 and Lighting.FogEnd == 1e6 and Lighting:FindFirstChild("EclipseSpaceThin") == nil, "space light, no fog, no thin-air filter")
check(wall.LocalTransparencyModifier == 1 and sign.LocalTransparencyModifier == 1 and nameTag.Enabled == false, "the world is hidden on your screen (parts, decals, labels)")
check(glow.Enabled == true and flash.Enabled == true, "lights and particle effects are left alone (far below, over hidden parts)")
flash.Enabled = false -- the game puts its effect back in its pool while you are in space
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
check(Lighting:FindFirstChild("EclipseSpaceSky") == nil and Lighting.Brightness == 3 and Lighting.FogEnd == 500, "the space sky is gone and the lighting from before space is back")
check(wall.LocalTransparencyModifier == 0 and sign.LocalTransparencyModifier == 0 and glow.Enabled == true and late.LocalTransparencyModifier == 0 and nameTag.Enabled == true, "the world is visible again")
check(flash.Enabled == false, "an effect the game switched off while you were in space stays off (it used to come back on for good: lag after every trip)")
check(Lighting.Brightness == 3 and (S.coverGui == nil or S.coverFrame ~= nil), "coming down: a cloud cover over the switch")
check(terrain.WaterTransparency == 0.3 and terrain.WaterReflectance == 1 and terrain.WaterWaveSize == 0.15, "terrain water is back")
hum.FloorMaterial = "Plastic"; root.Position = V3(0, 3, 0)
hb:Fire(0.25)
check(S.fadeT == 0 and near(gameAtmo.Density, 0.4) and Lighting:FindFirstChild("EclipseSpaceThin") == nil, "on the ground the atmosphere is whole again")
Cfg.space.on = false
root.Position = V3(0, 500, 0); hum.FloorMaterial = "Air"
hb:Fire(0.25)
check(not S.inSpace, "space switched off: nothing loads")
Cfg.space.on = true

H.unifly()
-- flying
H.ifly({})
check(I.mode and I.flying and hum.PlatformStand == true, "ifly: on, flying, platform-standing")
local att = root:FindFirstChild("EclipseIFlyAtt")
local lv = att and att:FindFirstChild("EclipseIFlyVel")
check(lv and att:FindFirstChild("EclipseIFlyGyro") ~= nil and lv.VectorVelocity.Y == 15, "LinearVelocity + AlignOrientation on your root, lift-off at 15")
keys["KeyCode.W"] = true
hb:Fire(0.1)
check(near(lv.VectorVelocity.Z, 15 + (-100 - 15) * 0.5) or lv.VectorVelocity.Z < 0, "W floats along the camera")
check(I.slotFor(false, 1, 0) == "Forward", "Forward animation while W is held")
keys["KeyCode.LeftShift"] = true
hb:Fire(0.1)
check(I.boosting and cam.FieldOfView == 110, "Shift boosts: FOV 110")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "F" } }, false)
check(I.flying, "no landing at full speed (like the original)")
keys["KeyCode.LeftShift"] = nil; keys["KeyCode.W"] = nil
hb:Fire(0.1)
check(not I.boosting and cam.FieldOfView == 70, "boost released: FOV back")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "F" } }, false)
check(not I.flying and I.mode and hum.PlatformStand == false and root:FindFirstChild("EclipseIFlyAtt") == nil, "F lands: movers gone, standing again, mode still on")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "F" } }, false)
check(I.flying, "F takes off again")
H.unifly()
check(not I.mode and not I.flying and root:FindFirstChild("EclipseIFlyAtt") == nil, "unifly: off and landed")

-- fly up to space
hum.FloorMaterial = "Plastic"; root.Position = V3(0, 3, 0); hb:Fire(0.25); hum.FloorMaterial = "Air"
H.tospace()
check(I.flying and I.climb, "tospace: takes off and climbs")
hb:Fire(0.1)
lv = root:FindFirstChild("EclipseIFlyAtt"):FindFirstChild("EclipseIFlyVel")
check(lv.VectorVelocity.Y > 15 and near(lv.VectorVelocity.X, 0), "climbs straight up")
root.Position = V3(0, 200, 0); hb:Fire(0.25); hb:Fire(0.05)
check(S.inSpace and not I.climb, "stops climbing once in space")

-- the solar system: pure rules
local L = S.layout(0, 0, 0)
local byName = {}
for _, b in ipairs(L) do byName[b.name] = b end
check(#L == 10 and byName.Sun.sun and byName.Sun.size == 2000 and byName.Sun.x == 0, "the Sun (2000 studs) and nine bodies from the owner's planets")
check(byName.Earth.size == 560 and byName.Jupiter.size == 1300 and byName.Saturn.size == 1230 and byName.Moon.size == 360,
    "bigger planets (owner: \"more fitting sizes\"): Earth 560, Jupiter 1300, Saturn 1230, the Moon 360")
do
    local formulaOk, smallest, biggest = true, 1e9, 0
    for _, b in ipairs(L) do
        if not b.sun then
            local want = math.floor(230.67 * b.body.d ^ 0.35 / 10 + 0.5) * 10
            if b.size ~= want then formulaOk = false end
            smallest, biggest = math.min(smallest, b.size), math.max(biggest, b.size)
        end
    end
    check(formulaOk, "every size = 230.67 x (real diameter in thousands of km)^0.35, rounded to 10 (real order kept, range squeezed)")
    check(smallest >= 350 and biggest < byName.Sun.size, "every planet is big enough to walk round, and the Sun is still the biggest")
    local E0, M0 = byName.Earth, byName.Moon
    local ex, ez = E0.x - byName.Sun.x, E0.z - byName.Sun.z
    local mx, my, mz = M0.x - E0.x, M0.y - E0.y, M0.z - E0.z
    local md = math.sqrt(mx * mx + my * my + mz * mz)
    local gap = md - E0.size / 2 - M0.size / 2
    check(near(gap, 650, 1e-6) and ex * mx + ez * mz > 0 and md - M0.size / 2 > S.reach(E0.size),
        "the Moon is on Earth's far side from the Sun, 650 studs of space between them, outside Earth's pull")
    check(my ~= 0 and math.abs(my) <= md * math.sin(math.rad(5.14)) + 1e-6, "the Moon's orbit is tipped 5.14 degrees to the ecliptic")
    local overlap = false
    for i, a in ipairs(L) do
        for j, b in ipairs(L) do
            if i < j and math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) < a.size / 2 + b.size / 2 + 300 then overlap = false or true end
        end
    end
    check(not overlap, "no two bodies within 300 studs of each other")
end
do -- real orbits (owner: "fix the planet height leveling making it accurate to real life")
    local formula, within, lowest = true, true, 0
    for _, b in ipairs(L) do
        if not b.sun and not b.body.around then
            local want = b.body.dist * math.sin(math.rad(b.body.incl)) * math.sin(b.body.angle - math.rad(b.body.node))
            if not near(b.y, want, 1e-6) then formula = false end
            if math.abs(b.y) > b.body.dist * math.sin(math.rad(b.body.incl)) + 1e-6 then within = false end
        end
        lowest = math.min(lowest, b.y - b.size / 2)
    end
    check(formula and within, "every planet orbits in the Sun's plane, tipped by its real inclination about its real node: height = dist x sin(incl) x sin(angle - node)")
    check(byName.Earth.y == 0 and byName.Mercury.body.incl == 7 and math.abs(byName.Mercury.y) > 100 and math.abs(byName.Jupiter.y) < 130,
        "Earth lies exactly in the plane, Mercury rides well off it (7 degrees), Jupiter close to it (1.3)")
    check(byName.Venus.tilt == 177.4 and byName.Uranus.tilt == 97.77 and byName.Earth.tilt == 23.44 and byName.Sun.tilt == 7.25, "real axial tilts on the bodies (Venus upside down, Uranus on its side)")
    check(S.SUN_RISE + lowest > 500, string.format("the lowest underside (%.0f studs under the Sun's centre) stays well above the edge of the atmosphere", -lowest))
end
-- drawing far bodies: Roblox drops parts more than about 500 studs away at low graphics (measured in Studio)
do
    check(S.viewDist(100) == 100 and S.viewDist(S.VIEW.near) == S.VIEW.near, "near bodies are drawn where they are")
    local a, b2, c = S.viewDist(1000), S.viewDist(10000), S.viewDist(13000)
    check(a < b2 and b2 < c and c < S.VIEW.far and S.VIEW.far < 500, "far bodies come in, keep their order, and always stay under the 500-stud draw limit")
    local cx, cy, cz, k = S.viewPlace(0, 0, 0, 0, 0, -5000, 1000, 0)
    local s2 = -cz - 1000 * k
    check(k < 1 and near(1000 * k / -cz, 1000 / 5000, 1e-9) and near(s2, S.viewDist(4000), 1e-6) and cx == 0 and cy == 0,
        "a far body's copy covers exactly the same part of the screen, its surface at the eased distance")
    local nx, ny, nz, nk = S.viewPlace(0, 0, 0, 0, 0, -300, 200, 0)
    check(nk == 1 and nz == -300, "a body near you is itself (scale 1)")
    check(S.behind(0, 0, 0, 0, 0, -1, 0, 0, -300, 200) == 505 and S.behind(0, 0, 0, 1, 0, 0, 0, 0, -300, 200) == 0,
        "a copy behind a full-size body is pushed past its far side; a ray that misses it is not")
    local _, _, pz, pk = S.viewPlace(0, 0, 0, 0, 0, -5000, 1000, 505)
    check(near(-pz - 1000 * pk, 505, 1e-6), "the push puts the copy's surface behind the near body")
    -- the Sun (big, nearer) and Uranus (small, far behind its edge), as in Studio
    local function copy(x, z, r)
        local d = math.sqrt(x * x + z * z)
        local _, _, _, kk = S.viewPlace(0, 0, 0, x, 0, z, r, 0)
        return { ux = x / d, uy = 0, uz = z / d, d = d, r = r, D = d * kk }
    end
    local sun, ura = copy(1003, -2934, 1000), copy(6103, -10591, 455)
    local before = sun.D * (1 + sun.r / sun.d) > ura.D * (1 - ura.r / ura.d)
    S.viewSolve({ sun, ura })
    check(before and sun.D * (1 + sun.rho) <= ura.D * (1 - ura.rho) and ura.D == copy(6103, -10591, 455).D,
        "a far copy that overlaps a nearer one on screen stays behind it: the nearer copy is pulled in, the far one is left where it was")
    local side = copy(5000, 0, 455)
    local sideD = side.D
    local sun2 = copy(0, -5000, 1000)
    local sunD = sun2.D
    S.viewSolve({ sun2, side })
    check(sun2.D == sunD and side.D == sideD, "copies that do not overlap on screen are left alone")
end
local ax, ay, az = S.pullAt(0, 100, 0, 0, 0, 0, 100, 1)
check(ax == 0 and near(ay, -196.2) and az == 0, "over a planet's top: straight down at its gravity")
ax, ay, az = S.pullAt(80, 0, 0, 0, 0, 0, 100, 0.5)
check(ax < 0 and ay > 0 and near(math.sqrt(ax * ax + ay * ay + az * az), 98.1), "beside it: pulled up and in, toward its top")
local w, d = S.wellOf(L, byName.Earth.x, byName.Earth.y + 80, byName.Earth.z)
check(w and w.name == "Earth" and near(d, 80 - byName.Earth.size / 2), "the gravity you are in, and your height over that surface")
check(S.wellOf(L, 0, 20000, 0) == nil, "far from everything: no gravity well")
check(S.commas(1234567) == "1,234,567" and S.commas(12) == "12" and S.labelText("Earth", 1234.4, 1) == "Earth\n1,234 studs  |  1.00g", "label: name, distance, gravity")
check(S.isCrash(-300, -10, true) and not S.isCrash(-50, 0, true) and not S.isCrash(-300, -290, true) and not S.isCrash(-300, 0, false), "a crash = a fast fall that stops on the ground")

-- in space: bodies, labels, way out, gravity
H.ifly({ "on" })
root.Position = V3(0, 110, 0); hum.FloorMaterial = "Air"
hb:Fire(0.25)
check(S.inSpace, "back in space with Invincible fly")
local objs = workspace:FindFirstChild("EclipseSpaceObjects")
local earth = objs and objs:FindFirstChild("EclipseSpaceEarth")
local mesh = earth and earth:FindFirstChildOfClass("SpecialMesh")
check(objs and objs:FindFirstChild("EclipseSpaceSun") and objs:FindFirstChild("EclipseSpaceSunVisual") and objs:FindFirstChild("EclipseSpaceSun").Transparency == 1 and objs:FindFirstChild("EclipseSpaceWayOutNeptune"), "the realistic sun (visual) over an invisible ball you stand on, planets and way-out rings are built")
local earthLook = objs and objs:FindFirstChild("EclipseSpaceEarthLook")
mesh = earthLook and earthLook:FindFirstChildOfClass("SpecialMesh")
check(earth and earth.Transparency == 1 and earthLook and earthLook.CanCollide == false and earthLook.CanQuery == false,
    "every body: an invisible ball you collide with + a look part (no collision) that is drawn")
check(mesh and mesh.MeshId == "rbxassetid://481781277" and mesh.TextureId == "rbxassetid://481781385" and near(mesh.Scale.X, 560 / 199.6), "Earth is the owner's mesh, scaled from its 199.6-stud native size to 560 studs")
local labels = 0
for _, c in ipairs(objs:GetChildren()) do if c.Name == "EclipseSpaceLabel" then labels = labels + 1 end end
check(labels == 10 and S.labels[4].text.Text:find("Earth", 1, true) and S.labels[4].text.Text:find("studs", 1, true), "a name / distance / gravity label over every body")
check(Lighting:FindFirstChild("EclipseSpaceBloom") ~= nil and S.hudGui ~= nil, "the Sun glows (bloom) and the space HUD is up")
-- the space Sun's detail from the owner's pictures (owner: "make it so the sun is more detailed only in space")
do
    local RSd = env.UIAPI.RealSun
    check(#ARTS == 4 and ARTS[1] == "https://repo/assets/space/sun_corona_flip_v1.png" and RSd.tex.fireball == "rbxasset://space/reentry_fireball_flip_v1.png"
        and RSd.tex.column == "rbxasset://space/sun_column_flip_v1.png" and RSd.tex.arch == "rbxasset://space/sun_arch_flip_v1.png",
        "the four flipbooks are fetched from the repo (corona, column, arch, re-entry fireball) once Invincible fly starts")
    check(RSd.tex.corona == nil and RSd.tex.trail == nil, "the older single pictures are not fetched when the flipbooks load")
    local vis = objs:FindFirstChild("EclipseSpaceSunVisual")
    local star = vis and vis:FindFirstChild("Star")
    local parts = star and star:FindFirstChild("Particles")
    local corona = parts and parts:FindFirstChild("Corona")
    check(corona and corona.Texture == "rbxasset://space/sun_corona_flip_v1.png" and corona.LightEmission == 1 and #parts:GetChildren() == 5
        and corona.FlipbookStartRandom == true and RSd.coronaHole == RSd.CORONA_FLIP.hole,
        "the space Sun gets the boiling corona flipbook as a fifth particle layer (added light, from a random frame, its own hole size)")
    local proms = 0
    for _, c in ipairs(vis and vis:GetChildren() or {}) do
        if c.Name:match("^EclipseProminence%d$") then
            proms = proms + 1
            local a = c:FindFirstChildOfClass("Attachment")
            local e = a and a:FindFirstChild("Prominence")
            if not (c.Anchored and c.CanCollide == false and c.CanQuery == false and c.Transparency == 1 and e and e.LockedToPart == true and e.LightEmission == 1 and e.Rate == 0) then proms = -99 end
        end
    end
    check(proms == RSd.PROM.count, "five prominences: a flipbook particle each on a small see-through anchored part, locked to it, added light")
    local sunObj
    for _, sp in ipairs(RSd.parts) do if sp.prom then sunObj = sp end end
    local sunB = S.bodies[1]
    local vS = S.viewOf and S.viewOf.Sun
    check(sunObj and sunObj.model == vis and sunObj.viewed and vS and vS.sun == sunObj and sunObj.r <= 1000 and near(sunObj.r, 1000 * vS.k, 1e-6),
        "the space Sun is framed by the view step: its centre and radius are those of the copy that is drawn")
    local star = vis:FindFirstChild("Star")
    check(star:FindFirstChild("Surface") == nil and sunObj.mesh == nil and star.Color == RSd.BALL and objs:FindFirstChild("EclipseSpaceSun"):FindFirstChild("Hum") ~= nil,
        "build 143: the space Sun is the plain neon ball again (no Studio mesh); its hum stays at the real Sun")
    local photo = star:FindFirstChild("Particles"):FindFirstChild("Photosphere")
    check(photo and photo.Transparency.v[1][2] == 0, "the photosphere is at full strength again")
    sunObj.center, sunObj.r = sunB.center, 1000 -- the prominence geometry below, at the real size
    -- framing from 3,000 studs: every prominence that shows stands on the edge as seen from the camera
    local camPos = sunObj.center + V3(0, 0, 3000)
    for _, p in ipairs(sunObj.prom) do p.t0 = os.clock() - p.life * 0.5 end -- all in the middle of their lives
    RSd.frameDetail(sunObj, camPos, V3(0, 1, 0), 70, 720)
    local okEnds, shown = true, 0
    local c0 = sunObj.center
    for _, p in ipairs(sunObj.prom) do
        if near(p.e.Transparency.v, 0, 1e-9) then
            shown = shown + 1
            local K = RSd.PROM_KINDS[p.kind]
            local midD = rawget(p.part.CFrame, 1)
            local sizeD = p.e.Size.v
            local lc, lr, _, e1, e2 = RSd.limbFrame(c0, camPos, 1000, V3(0, 1, 0))
            local _, s = RSd.promLook(os.clock() - p.t0, p.life)
            local A, B, L = RSd.promEnds(c0, 1000, lc, lr, e1, e2, p.angle, p.height * s, p.lean, K.sink)
            -- build 153: drawn as a perspective copy RSd.PROM_NEAR studs out (low graphics skip emitters past ~420);
            -- undo it (the same factor on the size and the distance) and check the real geometry
            if not ((midD - camPos).Magnitude <= RSd.PROM_NEAR + 1e-6) then okEnds = false end
            local kk = sizeD / (L / K.fill / RSd.SPAN)
            local mid = camPos + (midD - camPos) * (1 / kk)
            local size = sizeD / kk
            local base = mid - (B - A).Unit * (size * RSd.SPAN * (0.5 - RSd.PROM_PAD))
            if not (mid and (mid - c0).Magnitude > 1000 and (base - c0).Magnitude < 1000) then okEnds = false end
            local base2 = mid - (B - A).Unit * (size * RSd.SPAN * (0.5 - RSd.PROM_PAD))
            if not (near(size * RSd.SPAN, L / K.fill, L * 0.02) and near((base2 - A).Magnitude, 0, L * 0.02)) then okEnds = false end
        end
    end
    check(shown == RSd.PROM.count and okEnds, "in mid-life every prominence shows: the fire stands on its base inside the ball's edge, its picture sized so the fire reaches its height")
    RSd.frameDetail(sunObj, sunObj.center + V3(0, 0, 400000), V3(0, 1, 0), 70, 720)
    check(sunObj.prom[1].e.Transparency.v == 1, "a Sun only a few pixels across: the prominences are hidden")
    RSd.frameDetail(sunObj, sunObj.center + V3(0, 0, 1020), V3(0, 1, 0), 70, 720)
    check(sunObj.prom[1].e.Transparency.v == 1, "standing on the Sun: hidden too")
    local p1 = sunObj.prom[1]
    p1.t0 = os.clock() - p1.life - 1
    local oldAngle = p1.angle
    RSd.frameDetail(sunObj, camPos, V3(0, 1, 0), 70, 720)
    check(near(p1.t0, os.clock(), 0.5) and p1.angle ~= oldAngle and p1.e.Transparency.v == 1 and near(p1.e.Rotation.Min, RSd.promRotation(p1.angle, p1.lean), 1e-9)
        and near(p1.e.Lifetime.Min, p1.life, 0.5), "a prominence at the end of its life comes back somewhere else, starting invisible, turned to stand out from the edge, one particle for its life")
    local gapOk = true
    for i, a in ipairs(sunObj.prom) do
        for j, b in ipairs(sunObj.prom) do
            if i < j then
                local d = math.abs((a.angle - b.angle + math.pi) % (2 * math.pi) - math.pi)
                if d < math.rad(10) then gapOk = false end
            end
        end
    end
    check(gapOk, "prominences are spread round the edge (no two on top of each other)")
end
local E
for _, b in ipairs(S.bodies) do if b.name == "Mars" then E = b end end
root.Position = E.center + V3(0, E.size / 2 + 10, 0)
hb:Fire(0.05)
check(root:FindFirstChild("EclipseSpaceGravAtt") == nil, "no planet gravity while Invincible fly flies you")
H.unifly()
check(not S.crashArmed, "landing ifly inside a planet's gravity does not arm a crash")
S.setKey("walk", false) -- the plain pull first; planet walk is checked further down
hb:Fire(0.05)
local att = root:FindFirstChild("EclipseSpaceGravAtt")
local vf = att and att:FindFirstChild("EclipseSpaceGravity")
check(vf and near(vf.Force.Y, (196.2 - 0.38 * 196.2) * 20, 1e-3) and S.well == E, "on Mars: its pull (0.38 g) replaces the game's gravity, through your own root only")
check(workspace.Gravity == 196.2, "Workspace.Gravity is never touched (Evade and other commands keep theirs)")
local M
for _, b in ipairs(S.bodies) do if b.name == "Moon" then M = b end end
root.Position = M.center + V3(0, M.size / 2 + 5, 0)
hb:Fire(0.05)
check(vf.Force.Y > 0 and near(vf.Force.Y, (196.2 - 0.165 * 196.2) * 20, 1e-3), "on the Moon you weigh less")
hb:Fire(0.25)
check(S.hudText.Text:find("Moon", 1, true) ~= nil, "the HUD names the body you are on")
do
    local SA = env.UIAPI.SpaceAir
    local okS, smp = pcall(SA.sample)
    check(okS and smp and smp.body and smp.body.name == "Moon" and smp.air == 0 and smp.temp and smp.sunHeight, "atmospheres: on the Moon, no air, a day / night temperature from the Sun's height" .. (okS and "" or (": " .. tostring(smp))))
    local okL, light, k = pcall(SA.lightFor, smp)
    check(okL and type(light.Brightness) == "number" and light.Brightness > 0 and k.air == 0, "atmospheres: sunlight worked out where you stand" .. (okL and "" or (": " .. tostring(light))))
    SA.sampleNow = smp
    local okR, txt = pcall(SA.readout)
    check(okR and txt:find("Moon, no air", 1, true), "atmospheres: the HUD readout" .. (okR and (" (" .. txt .. ")") or (": " .. tostring(txt))))
    root.Position = E.center + V3(0, E.size / 2 + 10, 0) -- inside Mars' thin air
    local okM, m = pcall(SA.sample)
    check(okM and m and m.body and m.body.name == "Mars" and m.air > 0 and m.pressure < 0.006 and m.pressure > 0, "atmospheres: Mars has thin air (under 0.006 atm)")
    local okA, _, mk = pcall(SA.lightFor, m)
    check(okA and mk.air > 0, "atmospheres: inside Mars' air the sky turns its colour")
    local okSky = pcall(SA.applySky, mk)
    check(okSky and Lighting:FindFirstChild("EclipseSpaceAirSky") ~= nil, "atmospheres: a local Atmosphere for the planet's sky")
    pcall(SA.clear)
    check(Lighting:FindFirstChild("EclipseSpaceAirSky") == nil, "atmospheres: cleared again")
    root.Position = M.center + V3(0, M.size / 2 + 5, 0)
end
-- planet walk: standing UNDER a planet (owner: "gravity doesn't allow you to walk upside down")
do
    env.PhysicalProperties = { new = function() return {} end }
    env.UserInputService.InputEnded, env.UserInputService.InputChanged, env.UserInputService.JumpRequest = signal(), signal(), signal()
    env.UserInputService.MouseBehavior = "Default"
    env.RunService.BindToRenderStep = function() end
    env.RunService.UnbindFromRenderStep = function() end
    plr.CameraMinZoomDistance, plr.CameraMaxZoomDistance = 0.5, 128
    local camW = workspace.CurrentCamera
    camW.CFrame = CF(); camW.Focus = CF(); camW.CameraType = "Custom"
    S.setKey("walk", true)
    hum.AutoRotate, hum.WalkSpeed = true, 16
    local gyro = new("BodyGyro", "ShiftLockGyro", root); gyro.MaxTorque = V3(1e5, 1e5, 1e5) -- e.g. the reanim engine's
    root.Position = E.center + V3(0, -(E.size / 2 + 3), 0) -- under Mars, 3 studs from its surface
    root.AssemblyLinearVelocity = V3(0, 0, 0)
    local okG, errG = pcall(S.gravityStep)
    local Wk = env.UIAPI.PlanetWalk
    check(okG, "gravity step under a planet runs" .. (okG and "" or (": " .. tostring(errG))))
    check(Wk.on and Wk.up and near(Wk.up.Y, -1, 1e-6), "under Mars: walking, with your up pointing away from its centre (down the world)")
    local ga = root:FindFirstChild("EclipseSpaceGravAtt")
    local f = ga and ga:FindFirstChild("EclipseSpaceGravity")
    check(f and f.Force.Y > workspace.Gravity * 20, "the pull holds you up against its underside (toward its centre) and cancels the game's gravity")
    check(hum.PlatformStand == true and hum.AutoRotate == false, "the Humanoid stands aside: PlatformStand, no AutoRotate")
    check(gyro.MaxTorque.X == 0, "anything else turning the body (a shift-lock gyro) is muted: the camera no longer turns you")
    root.Position = E.center + V3(E.size / 2 + 150, 0, 0) -- 150 studs out beside it, still inside its reach (about 200)
    for _ = 1, 40 do Wk.t = os.clock() - 0.1; pcall(S.gravityStep) end -- "up" turns over smoothly, frame by frame
    check(Wk.on and near(Wk.up.X, 1, 0.2), "far out beside it: still its gravity, pulling to its centre (you land on the side you come down on)")
    Wk.stop()
    check(gyro.MaxTorque.X == 1e5 and hum.AutoRotate == true and hum.PlatformStand == false, "leaving puts the gyro, AutoRotate and PlatformStand back")
    gyro.Parent = nil
    S.setKey("walk", false)
    root.Position = M.center + V3(0, M.size / 2 + 5, 0)
end
-- Earth is not landed on: it pulls you in and puts you back on the map
local EH
for _, b in ipairs(S.bodies) do if b.name == "Earth" then EH = b end end
check(objs:FindFirstChild("EclipseSpaceEarth").CanCollide == false and S.labels[4].text.Text:find("takes you home", 1, true), "Earth: no collision, its label says it takes you home")
root.Position = EH.center + V3(EH.size / 2 + 60, 0, 0) -- beside Earth, inside its reach
hb:Fire(0.05)
local hatt = root:FindFirstChild("EclipseSpaceGravAtt"); local hv = hatt and hatt:FindFirstChild("EclipseSpaceGravity")
check(hv and hv.Force.X < 0, "near Earth: pulled toward its centre (not up to its top)")
root.Position = EH.center + V3(EH.size / 2 + 2, 0, 0)
S.setKey("cinematic", false) -- the plain way out first; the cinematic re-entry is checked further down
hb:Fire(0.05)
check(root.CFrame.moved and notes[#notes]:find("Earth pulled you back down", 1, true), "reaching Earth: back on the map")
check(not S.inSpace, "and space ends (left first, then put down)")
H.ifly({ "on" }); root.Position = V3(0, 110, 0); hum.FloorMaterial = "Air"; hb:Fire(0.25); H.unifly()
check(S.inSpace, "back up for the next checks")
root.Anchored = true
hb:Fire(0.05)
check(root:FindFirstChild("EclipseSpaceGravAtt") == nil, "anchored (or moved by anything else): gravity steps aside")
root.Anchored = false
root.Position = M.center + V3(0, M.size / 2 + 45, 0) -- through the Moon's way-out ring
hb:Fire(0.05)
check(root.CFrame.moved and notes[#notes]:find("Way out", 1, true), "the way-out ring takes you back to where you last stood")
-- the cinematic re-entry (owner: "fix the exit and reentry rendering")
do
    check(S.dropHeight(0) == S.REENTRY.drop and S.dropHeight(1) == 0 and S.dropHeight(0.5) < S.REENTRY.drop / 2, "the drop: fast at first, easing in to the ground")
    S.setKey("cinematic", true)
    H.ifly({ "on" }); root.Position = V3(0, 110, 0); hum.FloorMaterial = "Air"; hb:Fire(0.25)
    check(S.inSpace, "back in space for the re-entry")
    local delayOld, time0 = env.task.delay, S.REENTRY.time
    env.task.delay = function(_, fn) fn() end
    S.REENTRY.time = 0.02
    hb.Wait = function() end
    S.groundCF = CF({ ground = true })
    local positions = {}
    local rootMt = getmetatable(root)
    local crashes = 0
    local crashOld = I.crash
    I.crash = function() crashes = crashes + 1 end
    local ok = pcall(S.wayOut)
    I.crash = crashOld
    env.task.delay, S.REENTRY.time = delayOld, time0
    check(ok and not S.inSpace and not S.reentering, "re-entry: space taken down under the cloud cover")
    check(S.coverGui == nil and root:FindFirstChild("EclipseSpaceHeat") == nil, "re-entry: the cover and the heat streaks are gone once you land")
    check(crashes == 1 and notes[#notes]:find("Way out", 1, true), "re-entry: lands with the impact ring and dust")
    check(root.AssemblyLinearVelocity.Magnitude == 0, "re-entry: no speed left on landing (no fall damage)")
    check(root:FindFirstChild("EclipseSpaceFireball") == nil and root:FindFirstChild("EclipseSpaceTrail") == nil and root:FindFirstChild("EclipseSpaceTrailHead") == nil, "re-entry: the fireball is gone once you land")
    check(S.hazeSave == nil and Lighting:FindFirstChild("EclipseSpaceReentryHaze") == nil, "re-entry: the haze is put back once you land")
end
-- Hyperion-style dive and haze (owner's clip): the white builds as you dive at Earth, the sky clears as you fall
do
    check(S.diveShare(1000) == 0 and S.diveShare(S.DIVE.full) == 1 and S.diveShare(80) > 0 and S.diveShare(80) < 1 and S.diveShare(40) > S.diveShare(100),
        "the dive: clear far out, whiter the deeper you go, all white at the clouds")
    check(S.hazeAt(0) == 1 and S.hazeAt(1) == 0 and S.hazeAt(0.5) < 0.5, "the haze: thick up high, gone by the ground")
    check(S.dropHeight(0) >= 600 and S.REENTRY.time >= 4, "the drop starts high and takes a few seconds")
    local had = Lighting:FindFirstChildOfClass("Atmosphere")
    local atmo = had or new("Atmosphere", "Atmosphere", Lighting)
    local keep = { atmo.Density, atmo.Haze, atmo.Color, atmo.Decay }
    atmo.Density, atmo.Haze = 0.3, 1
    atmo.Color, atmo.Decay = env.Color3.fromRGB(10, 20, 30), env.Color3.fromRGB(40, 50, 60)
    S.haze(1)
    check(near(atmo.Density, S.HAZE.density) and near(atmo.Haze, S.HAZE.haze), "haze on: the game's Atmosphere thickens")
    S.haze(0.5)
    check(atmo.Density > 0.3 and atmo.Density < S.HAZE.density, "half way down: half the haze")
    S.haze(nil)
    check(near(atmo.Density, 0.3) and near(atmo.Haze, 1) and S.hazeSave == nil, "landed: the game's Atmosphere exactly as it was")
    if had then atmo.Density, atmo.Haze, atmo.Color, atmo.Decay = keep[1], keep[2], keep[3], keep[4] else atmo:Destroy() end
    S.diveCover(60)
    check(S.diving and S.coverFrame and S.coverFrame.BackgroundTransparency > 0 and S.coverFrame.BackgroundTransparency < 1, "diving at Earth: part white")
    S.diveCover(nil)
    check(not S.diving and S.coverGui == nil, "pulled away again: the white is gone")
end
-- the re-entry fireball flipbook (owner: "Use these for reentry vfx as you deem accurate")
do
    S.heat(root, true)
    local a = root:FindFirstChild("EclipseSpaceFireball")
    local e = a and a:FindFirstChild("EclipseSpaceFireballFx")
    local F = S.FIREBALL
    check(e and e.Texture == "rbxasset://space/reentry_fireball_flip_v1.png" and e.LockedToPart == true and e.Rate == 0 and e.LightEmission == 1
        and near(e.Lifetime.Min, S.REENTRY.time * S.REENTRY.heatShare, 1e-9) and near(e.Size.v * 2, F.size, 1e-9) and root:FindFirstChild("EclipseSpaceTrail") == nil,
        "the fireball flipbook: one particle locked to your root for the hot part of the drop (no beam)")
    check(near(a.Position.Y - (F.head - 0.5) * F.size, F.feet + F.lift, 1e-9), "its white-hot head just over your feet, the flames above")
    check(S.fireAt(0) == 0 and S.fireAt(0.3) == 1 and S.fireAt(S.REENTRY.heatShare) == 0, "the fireball fades in at once and out by the end of the hot part")
    root.Position = V3(0, 50, 0)
    S.trailStep(root, 0.3, 0.5)
    check(e.Transparency.v == 0, "during the drop: fully there")
    root.Position = V3(0, 1, 0)
    S.trailStep(root, 0.3, 0.5)
    check(e.Transparency.v == 1, "first person: the fireball is hidden")
    S.heat(root, false)
    check(root:FindFirstChild("EclipseSpaceFireball") == nil and root:FindFirstChild("EclipseSpaceHeat") == nil, "heat off: fireball and streaks go")
end
-- the older re-entry trail picture as a Beam, when the fireball flipbook did not load
do
    local RSt = env.UIAPI.RealSun.tex
    local savedFb = RSt.fireball
    RSt.fireball, RSt.trail = nil, "rbxasset://space/reentry_trail_v2.png"
    S.heat(root, true)
    local bm = root:FindFirstChild("EclipseSpaceTrail")
    local head, tail = root:FindFirstChild("EclipseSpaceTrailHead"), root:FindFirstChild("EclipseSpaceTrailEnd")
    local T = S.TRAIL
    check(bm and bm.Texture == "rbxasset://space/reentry_trail_v2.png" and bm.Attachment0 == head and bm.Attachment1 == tail and bm.FaceCamera == true,
        "the fireball picture as a camera-facing beam on your root")
    check(head and near(head.Position.Y + T.head * T.length, T.feet, 1e-9) and tail.Position.Y > 15 and near(bm.Width0, T.aspect * T.length, 1e-9),
        "its white-hot head at your feet, the smoke trailing up behind you")
    check(root:FindFirstChild("EclipseSpaceHeat") ~= nil, "the heat streaks still burn with it")
    local fa = S.trailAt(0, 0)
    local fb = S.trailAt(0.3, 0.5)
    local fc = S.trailAt(0.69, 1)
    check(fa == 0 and fb == 1 and fc < 0.01, "the trail flares up at once and fades as you slow down")
    root.Position = V3(0, 50, 0)
    S.trailStep(root, 0.3, 0.5)
    check(bm.Transparency.v == 0 and bm.CurveSize0 ~= nil, "during the drop: fully there, swaying")
    root.Position = V3(0, 1, 0) -- the camera (at 0, 0, 0 here) is in your head: first person
    S.trailStep(root, 0.3, 0.5)
    check(bm.Transparency.v == 1, "first person: the trail is hidden (the camera would be inside it)")
    S.heat(root, false)
    check(root:FindFirstChild("EclipseSpaceTrail") == nil and root:FindFirstChild("EclipseSpaceTrailHead") == nil and root:FindFirstChild("EclipseSpaceHeat") == nil, "heat off: trail, its ends and the streaks all go")
    local saved = env.UIAPI.RealSun.tex.trail
    env.UIAPI.RealSun.tex.trail = nil
    S.heat(root, true)
    check(root:FindFirstChild("EclipseSpaceTrail") == nil and root:FindFirstChild("EclipseSpaceHeat") ~= nil, "picture not downloaded: the streaks alone, as before")
    S.heat(root, false)
    env.UIAPI.RealSun.tex.trail = saved
    RSt.fireball, RSt.trail = savedFb, nil
    check(#ARTS == 4, "the pictures were downloaded once only")
end
-- lag spike / render fixes (owner: "space doesn't load properly unless you alter graphics settings";
-- "when exiting and reentering there is a major lag spike")
do
    local rendering = { QualityLevel = "QualityLevel.Automatic" }
    local seen = {}
    setmetatable(rendering, { __newindex = function(t, k, v) rawset(t, k, v) end })
    env.settings = function() return { Rendering = setmetatable({}, { __index = rendering, __newindex = function(_, k, v) seen[#seen + 1] = v; rendering[k] = v end }) } end
    rstep.Wait = function() end
    S.kickRender()
    check(seen[1] == "QualityLevel.Level01" and seen[2] == "QualityLevel.Automatic" and rendering.QualityLevel == "QualityLevel.Automatic",
        "the render rebuild: another quality level for two frames, then the player's own (Automatic) back")
    rendering.QualityLevel = "QualityLevel.Level01"; seen = {}
    S.kickRender()
    check(seen[1] == "QualityLevel.Level02" and rendering.QualityLevel == "QualityLevel.Level01", "already on level 1: nudged to 2 and back")
    S.setKey("renderKick", false); seen = {}
    S.kickRender()
    check(#seen == 0, "the rebuild can be switched off")
    S.setKey("renderKick", true)
    env.settings = nil
    -- a big map: hidden in one walk of the top-level children, your character skipped whole
    local big = new("Model", "BigMap", workspace)
    for i = 1, 3000 do new("Part", "P" .. i, big).LocalTransparencyModifier = 0 end
    S.inSpace = true
    S.hideWorld()
    local hidden = 0
    for _, d in ipairs(big:GetChildren()) do if d.LocalTransparencyModifier == 1 then hidden = hidden + 1 end end
    check(hidden == 3000 and S.hideDone == true, "a 3000-part model is hidden and the pass reports it is done")
    check(root.LocalTransparencyModifier == 0, "your character is skipped whole (never checked part by part)")
    local doneCalls = 0
    S.coverUntil(S.COVER_CLOUD, function() doneCalls = doneCalls + 1; return true end, 1, 0.1)
    check(doneCalls >= 1, "the cover waits for the work to finish before it clears")
    S.showWorld(true)
    check(big:GetChildren()[1].LocalTransparencyModifier == 0, "and it all comes back")
    S.inSpace = false
    big.Parent = nil
    pcall(S.uncover)
end
-- the world comes back over several frames; going up again before it is done hands the rest back
do
    local spawnOld = env.task.spawn
    local parked
    env.task.spawn = function(fn, ...) parked = fn end
    local partA = new("Part", "A", map); partA.LocalTransparencyModifier = 0
    S.inSpace = true
    S.hideOne(partA)
    check(partA.LocalTransparencyModifier == 1, "hidden")
    S.SHOW_CHUNK = 0
    S.showWorld()
    check(S.restoring ~= nil and partA.LocalTransparencyModifier == 1, "restoring is queued (spread over frames)")
    S.hideWorld()
    check(S.hidden[partA] ~= nil and S.restoring == nil, "going up again first takes back what was not restored yet")
    S.SHOW_CHUNK = 4000
    env.task.spawn = spawnOld
    S.showWorld(true)
    check(partA.LocalTransparencyModifier == 0, "and it is restored correctly later")
    S.inSpace = false
end
root.Position = V3(0, 3, 0); hum.FloorMaterial = "Plastic"; hum.PlatformStand = false
hb:Fire(0.25)
check(not S.inSpace and workspace:FindFirstChild("EclipseSpaceObjects") == nil and Lighting:FindFirstChild("EclipseSpaceBloom") == nil and S.hudGui == nil,
    "down again: planets, bloom and HUD are gone")

-- ifly off in open space: you come crashing down
H.ifly({ "on" })
hum.FloorMaterial = "Air"; root.Position = V3(0, 110, 0)
hb:Fire(0.25)
check(S.inSpace, "space again")
H.unifly()
check(S.crashArmed and root:FindFirstChild("EclipseSpaceGravAtt") == nil, "ifly off in open space: nothing holds you up")
root.AssemblyLinearVelocity = V3(0, -400, 0)
hb:Fire(0.05)
root.AssemblyLinearVelocity = V3(0, 0, 0); hum.FloorMaterial = "Plastic"
hb:Fire(0.05)
check(not S.crashArmed and cam:FindFirstChild("EclipseIFlyCrash") ~= nil, "hitting the ground: a crash (dust ring, boom, camera shake)")

-- animations posed by ifly itself (build 196; owner: "instead of running ifly off an entire reanim engine, operate
-- ifly like our limb manipulation but track the keyframe sequences used in our files")
do
    local FAKE = { sets = {}, plays = 0 }
    local apiOld, rsOld, delayOld = env.pupApi, _G._pup_reanimState, env.task.delay
    _G._pup_reanimState = { playAnim = function() FAKE.plays = FAKE.plays + 1 end, stopCurrent = function() end }
    env.Pup = { setActive = function(on) FAKE.sets[#FAKE.sets + 1] = on end }
    local delayed
    env.task.delay = function(t, fn) delayed = { t, fn } end
    -- stand-in keyframes: each slot moves the Left Arm joint to its own marker
    local function kf(tag) return { { Time = 0, Data = { ["Left Arm"] = CF({ tag, 0 }) } }, { Time = 1, Data = { ["Left Arm"] = CF({ tag, 1 }) } } } end
    for slot, f in pairs(I.KF.files) do I.KF.frames[f[1]] = kf(slot) end
    I.KF.ready = true
    H.ifly({ "on" })
    check(#FAKE.sets == 0 and FAKE.plays == 0, "taking off does not start the reanim engine or play through it")
    stepped:Fire(0, 0.05)
    check(type(shoulder.Transform) == "table" and shoulder.Transform[1] == "Floating", "hovering poses Hero Hover Idle on the joints")
    keys["KeyCode.D"] = true
    hb:Fire(0.05); stepped:Fire(0, 0.3)
    check(shoulder.Transform[1] == "Right", "D poses Fly right (after the cross-fade)")
    keys["KeyCode.D"] = nil
    keys["KeyCode.LeftShift"] = true
    hb:Fire(0.05); stepped:Fire(0, 0.3)
    check(shoulder.Transform[1] == "Flying", "boost poses Fly forward boost")
    keys["KeyCode.LeftShift"] = nil
    keys["KeyCode.Space"] = true
    for _ = 1, 20 do hb:Fire(0.1) end
    local lv2 = root:FindFirstChild("EclipseIFlyAtt"):FindFirstChild("EclipseIFlyVel")
    check(lv2.VectorVelocity.Y > 50, "Space ascends")
    keys["KeyCode.Space"] = nil
    hum.Jump = true
    hb:Fire(0.05)
    check(hum.Jump == false, "the jump button climbs instead of jumping")
    env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "F" } }, false)
    stepped:Fire(0, 0.3)
    check(not I.flying and I.anim.cur == "Land" and shoulder.Transform[1] == "Land", "landing with F poses the landing animation")
    check(delayed and math.abs(delayed[1] - I.KF.LAND_TIME) < 1e-9 and #FAKE.sets == 0, "it plays once, no reanim involved")
    delayed[2]()
    check(I.anim.cur == nil and shoulder.Transform == "identity", "after the landing the joints go back")
    -- an R6 body plays R15 files through the reanim window's R6 conversion
    local R = env.UIAPI.Retarget
    local convs = 0
    R.isR6Body = function() return true end
    R.jointRotations = function() return {} end
    R.toR6 = function(fr) convs = convs + 1; return { { Time = 0, Data = { ["Left Arm"] = CF({ "R6" }) } }, { Time = 1, Data = { ["Left Arm"] = CF({ "R6" }) } } } end
    local r15 = { { Time = 0, Data = { UpperTorso = CF({}) } }, { Time = 1, Data = { UpperTorso = CF({}) } } }
    for _, f in pairs(I.KF.files) do I.KF.frames[f[1]] = r15 end
    H.ifly({ "on" })
    stepped:Fire(0, 0.3); stepped:Fire(0, 0.05)
    check(shoulder.Transform[1] == "R6" and convs == 1 and I.animWhy:find("R6", 1, true), "R6 avatar: R15 files are converted once and posed")
    H.unifly()
    R.isR6Body, R.jointRotations, R.toR6 = nil, nil, nil
    env.pupApi, _G._pup_reanimState, env.task.delay, env.Pup = apiOld, rsOld, delayOld, nil
    I.KF.ready, I.KF.frames = nil, {}
end

-- the void (owner: "instead of unrendering the game's map to transport you to space, make it smoothly transport
-- you in and out of the void ... make the void not kill users")
do
    local x, y, z = S.shiftFor("void", true)
    check(x == 80000 and y == -30000 and z == 0, "void: the space scene sits 80,000 studs out and 30,000 under the map")
    x, y, z = S.shiftFor("void", false)
    check(x == 100000 and y == 0 and z == 0, "void refused by the game: far out at the map's height instead")
    x, y, z = S.shiftFor("hide", true)
    check(x == 0 and y == 0 and z == 0, "hide the map: nothing moves")
    check(S.killHeightOk(-math.huge, -30000) and S.killHeightOk(0 / 0, -30000) and S.killHeightOk(-50000, -30000)
        and not S.killHeightOk(-500, -30000) and not S.killHeightOk(-33000, -30000) and not S.killHeightOk(nil, 0),
        "kill height: -inf / NaN / far below = safe; the game's own -500 or just under you = not")
    check(S.travel() == "hide" and S.DEFAULTS.travel == "above", "above the map is the default way (this test ran the old way so far)")
    x, y, z = S.shiftFor("above", false)
    check(x == 0 and y == S.VOID.up and z == 0 and S.VOID.up > S.VOID.fogEnd, "above: straight up, past the black fog")
    do -- a saved "void" (the old default) becomes "above" once; chosen again by hand it stays
        local sp = Cfg.space
        Cfg.space = { travel = "void" }
        S.upgradeTravel()
        local a = Cfg.space.travel
        Cfg.space.travel = "void"
        S.upgradeTravel()
        check(a == "above" and Cfg.space.travel == "void" and Cfg.space.travelVer == S.TRAVEL_VER, "the old default moves to above once, a later choice stays")
        Cfg.space = sp
    end

    -- you are moved by CFrame: in this section the root's Position follows its CFrame
    local PCF = {}
    local function pcf(pos) return setmetatable({ p = pos }, PCF) end
    PCF.__index = function(c, k) if k == "Position" then return rawget(c, "p") end return CFmt.__index(c, k) end
    PCF.__add = function(c, v) return pcf(rawget(c, "p") + v) end
    PCF.__sub = function(c, v) return pcf(rawget(c, "p") - v) end
    PCF.__mul = function(c) return c end
    local savedCF = rawget(root, "CFrame")
    rawset(root, "CFrame", nil)
    setmetatable(root, {
        __index = function(o, k) if k == "CFrame" then return rawget(o, "_cf") end return Inst.__index(o, k) end,
        __newindex = function(o, k, v)
            if k == "CFrame" then
                rawset(o, "_cf", v)
                if getmetatable(v) == PCF then rawset(o, "Position", rawget(v, "p")) end
                return
            end
            Inst.__newindex(o, k, v)
        end })
    local cfNewOld = env.CFrame.new
    env.CFrame.new = function(a, ...) if getmetatable(a) == V3mt and select("#", ...) == 0 then return pcf(a) end return cfNewOld(a, ...) end
    local function noteHas(text) for _, n in ipairs(notes) do if n:find(text, 1, true) then return true end end return false end
    local function standOnMap(pos)
        if I.flying then H.unifly() end
        hum.FloorMaterial, hum.PlatformStand = "Plastic", false
        root.CFrame = pcf(pos or V3(0, 3, 0)); root.AssemblyLinearVelocity = V3(0, 0, 0)
        hb:Fire(0.25); hb:Fire(0.25) -- (the first tick may still be ending an earlier trip)
    end
    local function flyUp(pos)
        H.ifly({ "on" })
        hum.FloorMaterial = "Air"
        root.CFrame = pcf(pos or V3(10, 110, 20))
        hb:Fire(0.25)
    end
    workspace.FallenPartsDestroyHeight = -500
    S.setKey("travel", "void"); S.setKey("cinematic", false); S.setKey("walk", false)
    standOnMap()
    check(S.baseY == 3 and not S.inSpace and S.groundCF and near(S.groundCF.Position.Y, 3), "void: standing on the map first (that is the way home)")
    -- a streaming game (owner: "gives 'gameplay paused'"): the place you land is asked for BEFORE you are moved there
    local STREAMS, PAUSENOTE = {}, {}
    workspace.StreamingEnabled = true
    plr.RequestStreamAroundAsync = function(_, pos) STREAMS[#STREAMS + 1] = { pos = pos, rootY = root.Position.Y } end
    local gsOld = env.game.GetService
    local guiSvc = { SetGameplayPausedNotificationEnabled = function(_, on) PAUSENOTE[#PAUSENOTE + 1] = on end }
    env.game.GetService = function(g, n) if n == "GuiService" then return guiSvc end return gsOld(g, n) end
    Lighting.FogStart, Lighting.FogColor, Lighting.FogEnd = 0, colour(0.7, 0.7, 0.7), 500 -- the game's fog
    flyUp()
    check(S.inSpace and S.travelNow == "void", "past the edge with Invincible fly: into the void")
    local top = S.earthTop(S.origin) + S.shiftV
    local E0 = S.homeBody(S.origin)
    check(near(root.Position.X, top.X) and near(root.Position.Y, top.Y) and near(root.Position.Z, top.Z) and near(S.shiftV.X, 80000) and near(S.shiftV.Y, -30000),
        "out of the space Earth (owner: \"like hyperions\"): 80,000 out and 30,000 down, just over Earth's top")
    check(near(top.Y - (E0.y + S.shiftV.Y) - E0.size / 2, S.EXIT.clear) and S.EXIT.clear < env.UIAPI.SpaceAir.topOf(E0.size, 0.09),
        "inside Earth's thin air, " .. S.EXIT.clear .. " studs over its surface")
    check(root.AssemblyLinearVelocity.Y == S.EXIT.speed and I.exitUntil and I.exitUntil > os.clock(), "rising out of it")
    check(#STREAMS >= 1 and near(STREAMS[1].pos.Y, top.Y) and math.abs(STREAMS[1].rootY - top.Y) > 10000, "streaming: the spot in the void is loaded before the jump")
    check(PAUSENOTE[1] == false and S.pauseMuted, "streaming: Roblox's 'Gameplay Paused' notice is off for the trip")
    check(workspace.FallenPartsDestroyHeight == -math.huge and S.savedKill == -500, "anti-void: the kill height is down (Novoline's -math.huge), the game's own saved")
    check(wall.LocalTransparencyModifier == 0 and sign.LocalTransparencyModifier == 0 and nameTag.Enabled == true and S.hiddenCount() == 0,
        "the map is not touched at all (nothing hidden, nothing to catch up on)")
    check(Lighting.FogStart == S.VOID.fogStart and Lighting.FogEnd == S.VOID.fogEnd and Lighting.FogColor == S.VOID_FOG,
        "a black fog past the whole solar system keeps the far map from ever showing")
    local SA = env.UIAPI.SpaceAir
    local okL, held = pcall(function() return SA.lightFor(SA.sample()) end)
    check(okL and held and held.FogEnd == S.VOID.fogEnd and held.FogStart == S.VOID.fogStart and held.FogColor == S.VOID_FOG,
        "the atmospheres' light (held every frame) keeps the same fog" .. (okL and "" or (": " .. tostring(held))))
    local sunB = S.bodies and S.bodies[1]
    check(sunB and sunB.sun and near(sunB.x, S.origin.X + 80000) and near(sunB.y, S.origin.Y - 30000), "the solar system is built out there (the same sky, moved)")
    check(S.alt and S.alt > S.cfg().height, "out there your height (over the map's frame) never sends you back by itself (" .. tostring(S.alt) .. ")")
    check(S.travelText():find("In the void", 1, true) ~= nil and S.travelText():find("kill height off", 1, true) ~= nil, "the window says where you are: " .. S.travelText())
    hb:Fire(0.25)
    check(S.inSpace, "and you stay in space out there")
    root.CFrame = pcf(root.Position + V3(2500, -400, 0)) -- away from Earth and down a little: still in space (no edge out here)
    hb:Fire(0.25)
    check(S.inSpace, "flying down a bit out there (away from Earth) does not end space")
    root.CFrame = pcf(V3(root.Position.X, S.floorY() - 10, root.Position.Z)) -- dropped out of the solar system
    hb:Fire(0.25)
    check(not S.inSpace and near(root.Position.X, 0) and near(root.Position.Y, 6) and noteHas("You fell back to Earth"),
        "falling out of the solar system: back on the ground you last stood on")
    local last = STREAMS[#STREAMS]
    check(last and near(last.pos.Y, 3) and last.rootY < -10000, "streaming: the ground is loaded BEFORE you are put back on it (it used to be after)")
    S.pauseQuietUntil = 0
    hb:Fire(0.25)
    check(not S.pauseMuted and PAUSENOTE[#PAUSENOTE] == true, "streaming: the notice comes back once you are home and not paused")
    plr.GameplayPaused = true
    check(S.paused(), "streaming: a paused game is seen (the cover waits for it)")
    plr.GameplayPaused = nil
    check(workspace.FallenPartsDestroyHeight == -500 and S.savedKill == nil, "the game's kill height is back")
    check(Lighting.FogEnd == 500 and Lighting.FogStart == 0 and Lighting.FogColor ~= S.VOID_FOG, "the game's fog is back")
    check(workspace:FindFirstChild("EclipseSpaceObjects") == nil, "the planets are gone")

    -- respawning while out there: a new body on the map ends space and is not moved
    standOnMap()
    flyUp()
    check(S.inSpace and S.travelNow == "void", "up into the void again")
    rawset(root, "Position", V3(5, 3, 5)) -- the new body (the test reuses the root)
    plr.CharacterAdded:Fire()
    check(not S.inSpace and near(root.Position.X, 5) and near(root.Position.Y, 3) and workspace.FallenPartsDestroyHeight == -500,
        "respawning on the map while out there: space ends, the new body stays where it spawned, the kill height is back")

    -- flying back into the space Earth: home
    standOnMap()
    flyUp()
    check(S.inSpace and S.travelNow == "void", "up again")
    local Eb
    for _, b in ipairs(S.bodies) do if b.home then Eb = b end end
    rawset(root, "Position", Eb.center + V3(0, Eb.size / 2 + 2, 0))
    hb:Fire(0.05)
    check(not S.inSpace and near(root.Position.Y, 6) and workspace.FallenPartsDestroyHeight == -500 and noteHas("Earth pulled you back down"),
        "flying back into the space Earth: home (the ground you last stood on), kill height back")

    -- plain way out from the void: space ends first (back over the map), then you are put down
    standOnMap()
    flyUp()
    check(S.inSpace and S.travelNow == "void", "void again")
    S.wayOut()
    check(not S.inSpace and near(root.Position.X, 0) and near(root.Position.Y, 6) and workspace.FallenPartsDestroyHeight == -500,
        "way out (plain): back on the ground you last stood on, kill height back")

    -- safety net: a game that clamps the kill height, and you somehow sink close to it out there
    standOnMap()
    flyUp()
    S.killNow = -50000
    rawset(root, "Position", V3(80010, -49800, 20))
    S.voidGuard()
    check(near(root.Position.Y, S.voidAt.Y + 50), "sinking near a clamped kill height: put back up where you arrived")
    rawset(root, "Position", S.voidAt)
    S.leave(true, true)
    check(not S.inSpace and workspace.FallenPartsDestroyHeight == -500, "leave at once (shutdown): kill height back")

    -- a game that will not let the kill height change: far out at the map's height instead
    standOnMap()
    local fpdh = rawget(workspace, "FallenPartsDestroyHeight")
    local wsMt = getmetatable(workspace)
    rawset(workspace, "FallenPartsDestroyHeight", nil)
    setmetatable(workspace, {
        __index = function(o, k) if k == "FallenPartsDestroyHeight" then return fpdh end return Inst.__index(o, k) end,
        __newindex = function(o, k, v) if k == "FallenPartsDestroyHeight" then return end Inst.__newindex(o, k, v) end })
    flyUp(V3(0, 110, 0))
    local topF = S.earthTop(S.origin)
    check(S.inSpace and S.travelNow == "far" and near(root.Position.X, topF.X + 100000) and near(root.Position.Y, topF.Y) and near(root.Position.Z, topF.Z),
        "kill height refused: far out at the map's height (no void), still over the space Earth")
    check(noteHas("would not lower its kill height") and S.travelText():find("Far out", 1, true) ~= nil, "and it says why (note and window)")
    -- the cinematic way down from out there lands you back on the map
    S.setKey("cinematic", true)
    local delayOld, time0 = env.task.delay, S.REENTRY.time
    env.task.delay = function(_, fn) fn() end
    S.REENTRY.time = 0.02
    hb.Wait = function() end
    S.groundCF = pcf(V3(0, 3, 0))
    local crashOld = I.crash
    I.crash = function() end
    local okW, errW = pcall(S.wayOut)
    I.crash = crashOld
    env.task.delay, S.REENTRY.time = delayOld, time0
    check(okW and not S.inSpace and near(root.Position.X, 0) and root.Position.Y < 400, "cinematic way down from out there: the drop lands you back on the map" .. (okW and "" or (": " .. tostring(errW))))
    setmetatable(workspace, wsMt)
    rawset(workspace, "FallenPartsDestroyHeight", fpdh)
    S.setKey("cinematic", false)
    if I.flying then H.unifly() end

    -- above the map (default since build 157): straight up, the kill height never touched
    S.setKey("travel", "above")
    workspace.FallenPartsDestroyHeight = -500
    standOnMap()
    flyUp(V3(0, 110, 0))
    local topA = S.earthTop(S.origin)
    check(S.inSpace and S.travelNow == "above" and near(root.Position.X, topA.X) and near(root.Position.Y, topA.Y + S.VOID.up) and near(root.Position.Z, topA.Z),
        "above: out of the space Earth 50,000 studs straight over the map")
    check(workspace.FallenPartsDestroyHeight == -500 and S.savedKill == nil and S.killNow == nil, "above: the game's kill height is never touched")
    check(S.travelText():find("Above the map", 1, true) ~= nil and Lighting.FogEnd == S.VOID.fogEnd, "above: the window says so, the black fog hides the map")
    root.CFrame = pcf(V3(root.Position.X, S.floorY() - 10, root.Position.Z))
    hb:Fire(0.25)
    check(not S.inSpace and near(root.Position.X, 0) and root.Position.Y >= 6 and root.Position.Y <= 9 and workspace.FallenPartsDestroyHeight == -500, "above: falling out of it puts you back on the ground (where you last stood, up to 3 studs over it)")
    if I.flying then H.unifly() end

    -- back to the plain test root and the old way for the rest of the file
    env.CFrame.new = cfNewOld
    setmetatable(root, Inst)
    rawset(root, "_cf", nil)
    rawset(root, "CFrame", savedCF or CF())
    root.Position = V3(0, 3, 0)
    S.setKey("travel", "hide")
end

-- commands and shutdown
check(cmdDocs.ifly and cmdDocs.space and cmdDocs.tospace and cmdDocs.unifly and ALIASES.invinciblefly == "ifly", "commands documented")
H.space({}); check(TOGGLED == "ifly", "space with no word opens the window")
for i = #cleanups, 1, -1 do cleanups[i]() end
check(not S.inSpace and not I.flying and gameSky.Parent == Lighting and wall.LocalTransparencyModifier == 0, "shutdown lands you and puts the place back")

-- the realistic sun (owner's Studio model) in place of Roblox's sun
local RSun = env.UIAPI.RealSun
check(RSun.clockText(14.5) == "14:30" and RSun.clockText(23.9999) == "00:00" and RSun.clockText(-1) == "23:00", "game clock as text")
local sh, rd = RSun.horizon(0.5)
check(sh == 1 and rd == 0, "high sun: fully shown, its own colour")
sh, rd = RSun.horizon(0)
check(near(sh, 0.5) and rd > 0.9, "on the horizon: half shown and red (sunrise / sunset)")
check(RSun.horizon(-0.2) == 0 and RSun.phase(0.6) == "day" and RSun.phase(-0.5) == "night", "below the horizon: hidden; day / night from the sun's height")
check(RSun.distFor(1e5) == 320 and RSun.distFor(300) == 150 and RSun.distFor(20) == 60, "the sky sun stays inside the game's fog")
check(#RSun.LAYERS == 4 and RSun.LAYERS[1].tex == "rbxassetid://15574819697" and RSun.LAYERS[3].tex == "rbxassetid://1847258023", "the model's four particle layers (photosphere, heat wave, two flares)")
-- VFX framing: every layer in front of the near surface, sized to a share of the ball on screen
local function onScreen(size, dist) return math.atan(size / 2 / dist) end
local allRight = true
for _, V in ipairs({ 1200, 2500, 4000, 20000 }) do
    local r = 1000
    local z, sz = RSun.frameSizes(V, r)
    local ballAng = math.asin(r / V)
    if not (z and z > r and z < V) then allRight = false end
    if not near(onScreen(sz.Photosphere, V - z), ballAng, 1e-6) then allRight = false end
    if not near(onScreen(sz.Flare, V - z), math.min(1.45, 1.9 * ballAng), 1e-6) then allRight = false end
end
check(allRight, "space Sun from 1,200 to 20,000 studs: the photosphere covers exactly the disc, the flares twice it, all in front of the surface")
check(RSun.frameSizes(1040, 1000) == nil and RSun.frameSizes(900, 1000) == nil, "on (or in) the Sun: the layers are off, nothing blankets the screen")
-- the corona ring's dark disc sits on the ball (its bright edge 1 % inside the ball's edge) at any distance
local coronaOk = true
for _, V in ipairs({ 1060, 1200, 2500, 20000 }) do
    local z, sz = RSun.frameSizes(V, 1000)
    local holeHalf = sz.Corona * RSun.SPAN * (RSun.coronaHole or RSun.CORONA_HOLE) / 2 / (V - z)
    if not near(holeHalf, 0.99 * math.tan(math.asin(1000 / V)), 1e-9) then coronaOk = false end
end
check(coronaOk, "the corona's hole fits the ball from 1,060 to 20,000 studs (no dark gap up close)")
-- build 154 (owner: "conform to its shape"): the space Sun's layers are a fixed share of the disc ON SCREEN at any
-- distance. A particle draws 2 x Size studs wide (RSun.SPAN), so at the emitter's distance L its half-width in
-- screen units is Size / L; RS.frame gives it Size = fitSizes * L / V
do
    local fitOk = true
    for _, V in ipairs({ 1060, 1500, 4000, 30000 }) do
        local z, sz = RSun.fitSizes(V, 1000)
        local disc = math.tan(math.asin(1000 / V))
        for _, L in ipairs({ 40, 300 }) do
            local function half(name) return sz[name] * (L / V) * RSun.SPAN / 2 / L end
            if not (near(half("Photosphere") * 0.96, disc, disc * 1e-9) and near(half("Heatwave") * 0.9, 1.3 * disc, disc * 1e-9)
                and near(half("Flare") * 0.3, 0.85 * disc, disc * 1e-9)
                and near(half("Corona") * (RSun.coronaHole or RSun.CORONA_HOLE), RSun.CORONA_FIT * disc, disc * 1e-9)) then fitOk = false end
        end
        if not (z and z > 1000 and z < V) then fitOk = false end
    end
    check(fitOk, "space Sun fitted to its shape: the surface on the disc, the haze 1.3 radii, the flare's core over the middle, the ring's hole on the edge, at every distance")
    check(RSun.fitSizes(1040, 1000) == nil and RSun.FIT_T.Heatwave >= 0.98 and RSun.FIT_T.Flare2 >= 0.98, "fitted: off on the Sun; the haze and soft glow only a trace (they washed the surface white)")
end
-- build 153: low graphics skip emitters past ~420 studs, so the layers ride the line of sight at the drawn distance
-- (never past RSun.PNEAR) at size x L / V, the same picture the centre-mounted layers gave (ZOffset never changed size)
do
    local L, f = RSun.nearFactor(250, 1300)
    local L2, f2 = RSun.nearFactor(2000, 3000)
    check(L == 250 and near(f, 250 / 1300, 1e-12) and L2 == RSun.PNEAR and near(f2, RSun.PNEAR / 3000, 1e-12) and RSun.PNEAR < 420 and RSun.PROM_NEAR < 420,
        "space Sun layers: within " .. RSun.PNEAR .. " studs of the camera, sized x their distance / the centre's")
end
local xf = RSun.crossFade
check(xf(0) == 1 and near(xf(0.5), 0) and near((1 - xf(0.2)) + (1 - xf(0.7)), 1, 1e-9), "two corona particles half a life apart always add up to one (steady glow)")
do
    local fail = 0
    local c = V3(10, -20, 30)
    for _, cam0 in ipairs({ V3(0, 0, 3000), V3(1500, 2500, -800), V3(-1100, 30, 40), V3(0, 4000, 0) }) do
        local camP = c + cam0
        local lc, lr, n, e1, e2 = RSun.limbFrame(c, camP, 1000, V3(0, 1, 0))
        if not lc then fail = fail + 1 else
            for _, ang in ipairs({ 0, 1, 2.5, 4 }) do
                local A, B, L = RSun.promEnds(c, 1000, lc, lr, e1, e2, ang, 0.3, 0, 0.1)
                local P = A + (B - A) * 0.1 -- the edge point (10 % of the beam is inside)
                local onBall = near((P - c).Magnitude, 1000, 1e-6)
                local tangent = near((P - camP):Dot(P - c), 0, 1e-3 * (P - camP).Magnitude * 1000)
                local square = near((B - A).Unit:Dot((P - camP).Unit), 0, 1e-9)
                if not (onBall and tangent and square and near(L, 300 / 0.9, 1e-9)) then fail = fail + 1 end
            end
        end
    end
    check(fail == 0, "prominences stand on the edge your sight just touches, straight up from the surface and square to your sight (never foreshortened)")
    check(RSun.limbFrame(c, c + V3(0, 0, 1040), 1000, V3(0, 1, 0)) == nil, "no edge on (or in) the ball")
    local _, _, _, e1 = RSun.limbFrame(c, c + V3(0, 3000, 0), 1000, V3(0, 1, 0))
    check(e1 and near(e1.Magnitude, 1, 1e-9), "looking straight down at the Sun with the camera's up along the view: still a direction across it")
end
do
    -- prominence particles: the turn on screen and where the picture sits
    check(near(RSun.promRotation(0, 0), 0) and near(RSun.promRotation(math.pi / 2, 0), 90) and near(RSun.promRotation(0, 1), 45),
        "a prominence's turn: 0 at the top, 90 on the left (counterclockwise, like Rotation), tilted by its lean")
    local A, axis = V3(0, 1000, 0), V3(0, 1, 0)
    local size, mid = RSun.promParticle(A, axis, 300, 0.6)
    check(near(size * RSun.SPAN, 500) and near(mid.Y, 1000 + 500 * (0.5 - RSun.PROM_PAD)), "the picture is sized so the fire reaches its height (a particle is drawn SPAN x Size across), standing on its bottom edge")
end
local f0 = RSun.promLook(0, 20)
local fm, sm = RSun.promLook(10, 20)
local fe = RSun.promLook(19.99, 20)
check(f0 == 0 and fm == 1 and fe < 0.01 and sm > 0.8 and sm < 1.1 and RSun.promLook(-1, 20) == 0 and RSun.promLook(20, 20) == 0, "a prominence fades in, holds, fades out, and rises a little as it lives")
check(near(RSun.pixelRadius(2000, 10, 90, 1000), 500 * math.tan(math.asin(10 / 2000)), 1e-9), "the Sun's radius on screen in pixels")
local zs, ss = RSun.frameSizes(320, 11.15)
check(zs > 11.15 and near(onScreen(ss.Photosphere, 320 - zs), math.asin(11.15 / 320), 1e-6), "the sky sun is framed the same way")
gameSky.SunAngularSize = 21
for _, c in ipairs(cam._kids) do if c.Name == "EclipseRealSunSky" then c.Parent = nil end end
RSun.skyOff()
SUN = V3(0, 0.6, -0.8)
rstep:Fire(1 / 60)
local skySun = cam:FindFirstChild("EclipseRealSunSky")
check(skySun and skySun:FindFirstChild("Star") and gameSky.SunAngularSize == 0, "the realistic sun goes up under the camera and Roblox's sun sprite is hidden")
local star = skySun:FindFirstChild("Star")
check(star.CanCollide == false and star.CanQuery == false and star.CastShadow == false, "the sky sun cannot be touched, hit or cast shadows")
local att = star:FindFirstChild("Particles")
check(att and #att:GetChildren() == 4, "with all four particle layers")
SUN = V3(0, -0.5, -0.8)
rstep:Fire(1 / 60)
check(star.Parent == nil, "night (the game's sun under the horizon): the sun is down")
SUN = V3(0, 0.6, -0.8)
rstep:Fire(1 / 60)
check(star.Parent == skySun, "and back up in the morning")
env.UIAPI.RealSun.setOn(false)
rstep:Fire(1 / 60)
check(gameSky.SunAngularSize == 21 and cam:FindFirstChild("EclipseRealSunSky") == nil, "realsun off: Roblox's own sun is back")
local parked = {}
for _, c in ipairs(Lighting:GetChildren()) do if c.ClassName == "Sky" then parked[#parked + 1] = c; c.Parent = nil end end
env.UIAPI.RealSun.setOn(true)
rstep:Fire(1 / 60)
local own = Lighting:FindFirstChild("EclipseRealSunSky")
check(own and own.SunAngularSize == 0, "a game with no Sky (Roblox's default, sun included): a default Sky without the sun")
env.UIAPI.RealSun.setOn(false)
check(Lighting:FindFirstChild("EclipseRealSunSky") == nil, "and it goes when the sun is turned off")
for _, c in ipairs(parked) do c.Parent = Lighting end

-- atmospheres (UIAPI.SpaceAir): pure maths
local A, W = env.UIAPI.SpaceAir, env.UIAPI.PlanetWalk
check(A and W, "the atmospheres and planet walk blocks load")
-- Roblox: dir = (cos d sin h, -cos d cos h, sin d), d = latitude - 23.5, h = clock / 24 turns (measured in Studio)
local function robloxSun(lat, clock)
    local d, h = math.rad(lat - 23.5), clock / 24 * 2 * math.pi
    return math.cos(d) * math.sin(h), -math.cos(d) * math.cos(h), math.sin(d)
end
local okAim = true
for _, v in ipairs({ { 0.3, -0.5, 0.81 }, { 0, 1, 0 }, { -0.7, 0.1, -0.7 }, { 0.2, -0.9, 0.1 } }) do
    local lat, clock = A.sunAim(v[1], v[2], v[3])
    local x, y, z = robloxSun(lat, clock)
    local m = math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2)
    if not (near(x, v[1] / m, 1e-6) and near(y, v[2] / m, 1e-6) and near(z, v[3] / m, 1e-6)) then okAim = false end
end
check(okAim, "Roblox's sun is aimed exactly at the Sun model (latitude + clock)")
do
    local x, y, z = A.liftSun(1, -0.2, 0, 15)
    check(near(y, math.sin(math.rad(15)), 1e-9) and x > 0 and near(z, 0), "a Sun under the world's horizon is lifted to 15 degrees, same compass direction")
    x, y, z = A.liftSun(0, 0.8, 0.6, 15)
    check(near(y, 0.8) and near(z, 0.6), "a Sun high enough is left alone")
    x, y, z = A.liftSun(0, -1, 0, 15)
    check(y == 1, "standing on the Sun: light from straight above")
end
check(A.horizonDip(100, 0) == 0 and near(A.horizonDip(100, 100), 60, 1e-6), "the horizon dips as you climb")
check(near(A.sunHeight(0, 1, 0, 0, 1, 0, 100, 0), 90) and near(A.sunHeight(0, 1, 0, 1, 0, 0, 100, 0), 0, 1e-6) and A.sunHeight(0, 1, 0, 1, -0.05, 0, 100, 50) > 0,
    "the Sun's height over your horizon; from high up you still see it after it set below")
check(A.phase(10) == "day" and A.phase(2) == "sunset" and A.phase(-3) == "civil twilight" and A.phase(-10) == "nautical twilight" and A.phase(-20) == "night", "day / sunset / twilight / night like the owner's atmosphere model")
check(A.daylight(-14) == 0 and A.daylight(3.75) == 1 and A.sunsetMix(1) == 1 and A.sunsetMix(20) == 0, "daylight and sunset colour")
check(A.airShare(0, 60) == 1 and A.airShare(60, 60) == 0 and A.airShare(10, 60) < 1, "air thins on the way up and stops at the top")
check(near(A.airTemp(15, 0, 60), 15) and near(A.airTemp(15, 60, 60), -90) and near(A.airTemp(464, 30, 60), (464 - 90) / 2), "air gets colder toward the top")
check(A.spaceTemp(1000, 1000) > 5000 and A.spaceTemp(10000, 1000) < A.spaceTemp(3000, 1000), "open space: hot next to the Sun, colder further out")
check(near(A.mach(1225, 15), 1, 1e-6) and A.mach(1225, -50) > 1, "Mach number (slower sound in cold air)")
local full = A.shadow(0, 0, 0, 1000, 0, 0, 100, { { 500, 300, 0, 50 } })
local dark = A.shadow(0, 0, 0, 1000, 0, 0, 100, { { 500, 0, 0, 50 } })
local behind = A.shadow(0, 0, 0, 1000, 0, 0, 100, { { -500, 0, 0, 50 } })
check(full == 1 and dark == 0 and behind == 1, "a planet between you and the Sun puts you in its shadow; one behind you does not")
check(A.fmtTemp(-63.4) == "-63C" and A.fmtPressure(0) == "vacuum" and A.fmtPressure(92) == "92 atm" and A.fmtPressure(0.006) == "0.0060 atm", "readout formats")
check(A.topOf(560, 0.09) == 40 and near(A.topOf(1398.2, 0.06), 41.946, 1e-3), "every planet with air gets at least 40 studs of it")
-- planet walk (UIAPI.PlanetWalk): pure maths
check(W.wants(30, false) and not W.wants(50, false) and W.wants(50, true) and not W.wants(80, true), "no reach known: walking starts 40 studs over a surface and stops at 70")
check(W.wants(900, false, 1000) and not W.wants(1000, false, 1000), "with the body's reach: its whole gravity well walks you (land on any side)")
do
    local okT = true
    for _, c in ipairs({ { 0, 1, 0, 0, 1, 0 }, { 0, -1, 0, 0, 1, 0 }, { 1, 0, 0, 1, 0, 0 }, { 0, 0, 1, 0, 0, -1 } }) do
        local tx, ty, tz = W.anyTangent(c[1], c[2], c[3], c[4], c[5], c[6])
        local m = math.sqrt(tx * tx + ty * ty + tz * tz)
        if not (near(m, 1, 1e-6) and math.abs(tx * c[1] + ty * c[2] + tz * c[3]) < 1e-6) then okT = false end
    end
    check(okT, "facing / camera forward never collapses to zero when you look or face straight at the planet")
    local tx, ty, tz = W.anyTangent(0, 1, 0, 0, 1, 0, 0, 0, -1)
    check(near(tz, -1) and near(tx, 0), "the first usable candidate wins")
end
check(W.grounded(3.2, 3) and not W.grounded(4, 3), "standing = feet on the surface")
local tx, ty, tz = W.tangent(3, 4, 5, 0, 1, 0)
check(tx == 3 and ty == 0 and tz == 5, "velocity along the surface")
-- upside down (up = -Y), camera looking along +X: W walks you along +X, D to your right
local fx, fy, fz = W.moveDir(0, -1, 1, 0, 0, 0, -1, 0, 0, -1, 0)
local rx, ry, rz = W.moveDir(1, 0, 1, 0, 0, 0, -1, 0, 0, -1, 0)
check(near(fx, 1) and near(fy, 0) and near(fz, 0), "upside down: W walks where the camera looks")
check(near(rx, 0) and near(ry, 0) and near(rz, -1), "upside down: D walks to your right (the camera's right)")
local ux, uy, uz = W.moveDir(0, -1, 0, -1, 0, 1, 0, 0, 0, 1, 0)
check(near(ux, 1) and near(uy, 0) and near(uz, 0), "looking straight down: forward is the top of the screen")
local wfx, wfy, wfz = W.walkForce(0, -30, 0, 0, 1, 0, 16, 0, 0, 10)
local bigx = W.walkForce(0, 0, 0, 0, 1, 0, 100, 0, 0, 10)
check(wfx > 0 and wfy == 0 and near(wfx, 12 * 10 * 16) and near(bigx, 7000), "the walk force pushes along the surface only (gain 12), capped at 700 studs/s/s")
local sx = W.walkForce(16, 0, 0, 0, 1, 0, 16, 0, 0, 10)
check(sx == 0, "no force once you walk at your speed")
local lx, ly, lz = W.camLook(1, 0, 0, 0, -1, 0, 0.5)
check(ly > 0 and near(lx, math.cos(0.5)), "the camera pitches toward the planet (up = -Y: down is +Y)")
check(W.jumpSpeed(true, 50, 7.2) == 50 and near(W.jumpSpeed(false, 0, 7.2), math.sqrt(2 * 196.2 * 7.2)), "jump speed from JumpPower or JumpHeight")

-- effects, rebuilt with the roblox-vfx skill (layered emitters, thin rings, pooled dust, shell fade)
do
    for _, c in ipairs(cam:GetChildren()) do if c.Name == "EclipseIFlyCrash" or c.Name == "EclipseIFlyWave" then c.Parent = nil end end
    local ok = pcall(I.crash, root, 400)
    local crash = cam:FindFirstChild("EclipseIFlyCrash")
    local names = {}
    if crash then for _, d in ipairs(crash:GetDescendants()) do names[d.Name] = d end end
    check(ok and crash and crash.Transparency == 1 and names.Flash and names.Ring and names.Skirt and names.SkirtGrey and names.Grit,
        "crash: flash, thin ground ring, dust skirt + darker twin, grit (layered particles, no filled neon disc)")
    check(names.Ring and names.Ring.Texture:find("shockwave", 1, true) and names.Skirt.Texture:find("smoke", 1, true) and names.Skirt.LightInfluence == 1,
        "crash: real textures (ring, smoke lit by the scene)")
    local light = crash and crash:FindFirstChildOfClass("PointLight")
    check(light and light.Shadows == false and (light.Range <= 8 or light.Range == 38), "crash: a flash light that spreads as it fades (the test tween jumps to the end)")
    pcall(I.shockwave, root)
    local wave = cam:FindFirstChild("EclipseIFlyWave")
    local wn = {}
    if wave then for _, d in ipairs(wave:GetDescendants()) do wn[d.Name] = d end end
    check(wave and wn.Flash and wn.Ring and wn.Ring2 and wn.Streaks, "boost: sonic boom = flash, two thin rings, streaks")
    pcall(I.wind, true, root)
    local wind = root:FindFirstChild("EclipseIFlyWind")
    check(wind and wind:FindFirstChild("Lines") and wind:FindFirstChild("Rings") and wind:FindFirstChild("Lines").Texture ~= "rbxasset://textures/particles/sparkles_main.dds",
        "boost wind: speed lines + wind rings (no more invisible sparkle specks)")
    pcall(I.wind, false)
    check(root:FindFirstChild("EclipseIFlyWind") == nil, "boost wind: removed when the boost ends")
    I.dustAt = 0; pcall(I.dust, root); I.dustAt = 0; pcall(I.dust, root)
    local n = 0
    for _, c in ipairs(cam:GetChildren()) do if c.Name == "EclipseIFlyDust" then n = n + 1 end end
    check(n <= 1 and (n == 0 or I.dustPool), "dust: one reused emitter pair, not a new part every burst")
    local SA = env.UIAPI.SpaceAir
    check(SA.rimFade(50, 100) == 1 and near(SA.rimFade(200, 100), SA.RIM_T) and SA.rimFade(107.5, 100) > SA.RIM_T and SA.rimFade(107.5, 100) < 1,
        "air rims fade out as the camera comes into the air (no shell over the view)")
    local big = RSun.build(workspace, V3(0, 0, 0), 2000, { name = "BigSunTest" })
    local small = RSun.build(workspace, V3(0, 0, 0), 30, { name = "SmallSunTest" })
    check(#big.lights == 0 and #small.lights == 4, "sun: no PointLights inside a ball they cannot reach out of")
    local before = big.ball.CFrame
    pcall(RSun.spin, 1 / 60)
    check(big.ball.CFrame == before, "sun: the ball is no longer moved every frame")
    big.model.Parent = nil; small.model.Parent = nil
end

-- boosting into the ground: crash landing that really lands you
do
    check(I.landable(0.9, false) and not I.landable(0.1, false) and I.landable(-1, true), "land on ground facing up (anything solid in space)")
    check(near(I.lookAhead(500, 1 / 60), 500 / 60 * 2 + 4) and near(I.lookAhead(500, 0), 500 / 60 * 2 + 4), "looks two frames ahead plus the body")
    if S.inSpace then S.leave(true) end
    hum.FloorMaterial = "Plastic"; root.Position = V3(0, 3, 0); hb:Fire(0.25); hum.FloorMaterial = "Air"
    root.Position = V3(0, 40, 0)
    H.ifly({ "on" })
    hb:Fire(0.1)
    keys["KeyCode.LeftShift"] = true
    root.AssemblyLinearVelocity = V3(0, -400, 0)
    local ground = new("Part", "Ground", workspace); ground.Color = env.Color3.fromRGB(90, 160, 60)
    workspace.Raycast = function(_, origin, dir)
        if dir.Y < 0 and origin.Y + dir.Y <= 0 then return { Position = V3(origin.X, 0, origin.Z), Normal = V3(0, 1, 0), Instance = ground, Material = "Grass" } end
        return nil
    end
    for _, c in ipairs(cam:GetChildren()) do if c.Name == "EclipseIFlyCrash" then c.Parent = nil end end
    root.Position = V3(0, 10, 0)
    hb:Fire(1 / 60)
    keys["KeyCode.LeftShift"] = nil
    check(not I.flying and root:FindFirstChild("EclipseIFlyAtt") == nil and hum.PlatformStand == false, "boost into the ground: the flight stops (really landed)")
    check(root.AssemblyLinearVelocity.Magnitude == 0 and not S.crashArmed, "landed: speed zeroed, no second crash armed")
    check(cam:FindFirstChild("EclipseIFlyCrash") ~= nil, "a crash landing effect at that speed")
    workspace.Raycast = function() return nil end
    ground.Parent = nil
end

do
    local sun = RSun.build(workspace, V3(0, 0, 0), 30, { name = "FlipTest" })
    local photo
    for _, em in ipairs(sun.emitters) do if em.layer.name == "Photosphere" then photo = em.e end end
    check(photo and photo.FlipbookLayout ~= nil and photo.FlipbookMode ~= nil and photo.Lifetime ~= nil,
        "sun: the photosphere plays its 8x8 flipbook (not the whole 64-frame sheet as one picture)")
    sun.model.Parent = nil
    local src = io.open(arg[1]):read("a")
    check(src:find("EclipseSpaceSunVisual\", sound = true, far = true", 1, true) ~= nil, "space Sun: built with the sky sun's effects")
end

do -- the black hole far out (UIAPI.BlackHole)
    local BH = env.UIAPI.BlackHole
    check(BH ~= nil, "black hole: block loads")
    local x, y, z = BH.place(0, 0, 0)
    check(near(math.sqrt(x * x + z * z), BH.DIST) and y == BH.RISE and BH.DIST > 10600 + 900 + BH.SIZE, "black hole: far past Neptune's orbit")
    local ax, ay, az, gone, g = BH.pullAt(BH.SIZE * 2, 0, 0, 0, 0, 0, BH.SIZE / 2, BH.G, BH.REACH)
    check(not gone and ax < 0 and near(g, BH.G / 4, 1e-9) and near(-ax, g * 196.2, 1e-6), "black hole: pull falls off with distance (r / d), toward the centre")
    local _, _, _, _, gEdge = BH.pullAt(BH.SIZE / 2 * BH.REACH - 1, 0, 0, 0, 0, 0, BH.SIZE / 2, BH.G, BH.REACH)
    check(gEdge > 0.7, "black hole: still about 0.75 g at the edge of its reach (it really drags you in)")
    check(select(4, BH.pullAt(10, 0, 0, 0, 0, 0, BH.SIZE / 2, BH.G, BH.REACH)) == true, "black hole: past its edge you are taken")
    local fx = BH.pullAt(BH.SIZE * BH.REACH, 0, 0, 0, 0, 0, BH.SIZE / 2, BH.G, BH.REACH)
    check(fx == nil, "black hole: no pull past its reach")
    check(BH.labelText(12345.4, 0.0375) == "??? | 12,345 studs | 0.04G", "black hole: label '??? | distance | #G' (" .. BH.labelText(12345.4, 0.0375) .. ")")
    local seq = { 0.0, 0.5, 0.9, 0.9, 0.0, 0.3 }
    local i = 0
    local function rnd() i = i % #seq + 1; return seq[i] end
    local gl = BH.glitch("??? | 12 | 1G", 0.2, rnd)
    check(gl ~= "??? | 12 | 1G" and select(2, gl:gsub("|", "")) == 2 and select(2, gl:gsub(" ", "")) == 4, "black hole: glitch swaps letters, keeps the bars and spaces (" .. gl .. ")")
    check(BH.glitch("abc", 0, math.random) == "abc", "black hole: no glitch at 0")
    -- caught flying past it fast and sideways (owner: "Instead of pulling you in, the blackhole poorly orbits you"):
    -- the sideways speed dies away and you fall in, no orbit
    do
        local r = BH.SIZE / 2
        local px, py, pz = r * BH.REACH * 0.9, 0, 0
        local vx, vy, vz = 0, 0, 1500 -- boosting past it
        local t, minD, turned, sideAt1 = 0, math.huge, 0, nil
        local lastAng = math.atan(pz, px)
        while t < 30 do
            vx, vy, vz = BH.captureVelocity(px, py, pz, 0, 0, 0, vx, vy, vz, r, BH.REACH, 1 / 60)
            px, py, pz = px + vx / 60, py + vy / 60, pz + vz / 60
            t = t + 1 / 60
            local d = math.sqrt(px * px + py * py + pz * pz)
            local ang = math.atan(pz, px)
            local da = ang - lastAng
            if da > math.pi then da = da - 2 * math.pi elseif da < -math.pi then da = da + 2 * math.pi end
            turned, lastAng = turned + math.abs(da), ang
            if not sideAt1 and t >= 1 then sideAt1 = math.abs(vz) end
            if d <= r then break end
        end
        check(t < 12, string.format("black hole: caught at full boost, swallowed in %.1f s", t))
        check(turned < math.pi / 2, string.format("black hole: no orbit, it went round only %.0f degrees", math.deg(turned)))
        check(sideAt1 and sideAt1 < 1500 * 0.1, "black hole: the sideways speed is nearly gone after a second")
    end
    local z, comp = BH.depth(5000, 400)
    check(near(z, 400 * BH.RING * 1.02, 1e-9) and near(comp, (5000 - z) / 5000, 1e-12), "black hole fx: drawn just in front of the ring, shrunk to keep its size on screen")
    z, comp = BH.depth(420, 400)
    check(near(z, 420 - BH.NEAR, 1e-9) and comp > 0 and comp < 0.01, "black hole fx: never closer than BH.NEAR studs to the camera")
    check(src:find("parent = S.folder", 1, true) and src:find("X.start(h, false, true)", 1, true), "black hole fx: kept with the space scene, always-on emitters running")
    -- build 153: on low graphics Roblox skips emitters past ~420 studs (measured in Studio), so the effect rides an
    -- anchor on your line of sight, shrunk by L / d (the same on screen), wholly in front of the ball
    do
        local okN = true
        for _, d in ipairs({ 430, 700, 1500, 5000, 30000 }) do
            local r = 400
            local L = BH.nearDist(d, r)
            if not (L and L <= BH.PNEAR and L > 0) then okN = false
            else
                local fxR = BH.FX_R * r * L / d -- the shrunk effect's reach round the anchor
                if not (L + fxR < d - r) then okN = false end
            end
        end
        check(okN, "black hole fx: the anchor stays within " .. BH.PNEAR .. " studs (low graphics draw it) and the shrunk effect ends before the ball")
        check(BH.nearDist(405, 400) == nil and BH.nearDist(100, 400) == nil, "black hole fx: on / in the ball it stays at the centre")
    end
    check(not src:find("Material.ForceField", src:find("UIAPI.BlackHole = BH", 1, true), true), "black hole: no ForceField shell (it drew as a solid orange planet over the hole in Studio)")
    -- build 155: the title card while it pulls you in ("Eclipsed Moments..." / "Will Still Come To Light...")
    do
        local r, R = 400, 400 * BH.REACH
        check(BH.cardNear(R * 1.2, r, BH.REACH, false) == nil and BH.cardNear(R * 1.1, r, BH.REACH, false) == "show",
            "title card: shows as you come within " .. BH.CARD.at .. " x its reach")
        check(BH.cardNear(R * 1.3, r, BH.REACH, true) == nil and BH.cardNear(R * 1.6, r, BH.REACH, true) == "hide",
            "title card: stays while you hover near the edge of it, fades once you get away")
        check(BH.cardClose(R * BH.CARD.at, r, BH.REACH) == 0 and BH.cardClose(r, r, BH.REACH) == 1 and BH.cardClose(R * 3, r, BH.REACH) == 0,
            "title card: closeness 0 at its edge .. 1 at the hole's edge")
        local seq = { 0.99, 0.5, 0.99, 0.99, 0.99, 0.99, 0.99, 0.99, 0.99, 0.99 }
        local i = 0
        local function rnd() i = i % #seq + 1; return seq[i] end
        local txt, n = BH.reveal("Eclipsed Moments...", 0, 16, 0, rnd)
        check(n == 0 and txt == "Eclipsed Moments...", "title card: nothing shows before the line starts")
        txt, n = BH.reveal("Eclipsed Moments...", 100, 16, 0, rnd)
        check(n == 19 and txt == "Eclipsed Moments...", "title card: the whole line once typed, clean when there is no glitch")
        txt, n = BH.reveal("Will Still Come To Light...", 0.5, 16, 0, function() return 0 end)
        local count = 0
        for _ in txt:gmatch(utf8.charpattern) do count = count + 1 end
        check(n == 8 and count == 27 and txt:sub(1, 5) == "Will " and txt:sub(6, 6) ~= "S",
            "title card: typing in, the newest letters are glitch glyphs, the letter count never changes (no jumping text)")
        local s0 = BH.starLook(0, 0)
        local s1 = BH.starLook(0.5, 0)
        local sFar, sNear = BH.starLook(5, 0), BH.starLook(5, 1)
        check(s0 > s1 * 4 and sNear > sFar * 2.5, "title card: the glint flashes big, shrinks to a twinkle, grows as you are pulled closer")
        check(src:find("blackhole_star_v1.png", 1, true) and src:find("pcall(BH.cardBurst)", 1, true) and src:find("pcall(BH.cardUpdate, d", 1, true),
            "title card: its art, the burst when swallowed and the distance check are wired in")
        -- glitches in the style of the "???" label (build 156)
        local label = "??? | 12,345 studs | 0.40G"
        local first = true
        local piece = BH.fragText(label, function() if first then first = false; return 0 end return 0.99 end)
        local pc = 0
        for _ in piece:gmatch(utf8.charpattern) do pc = pc + 1 end
        check(pc == 12 and label:find(piece, 1, true) ~= nil, "glitches: a piece of the ??? label (3-12 letters of it)")
        local seqG = { 0.9, 0.0, 0.0, 0.0, 0.1 }
        local gi = 0
        local glyphy = BH.fragText(label, function() gi = gi % #seqG + 1; return seqG[gi] end)
        check(glyphy:sub(-3) == "???" and #glyphy >= 5, "glitches: otherwise a run of glitch glyphs, sometimes ending in ???")
        check(BH.fragText(nil, function() return 0.5 end) ~= "", "glitches: something shows before the label text is known")
        local wide = false
        for _, g in ipairs(BH.LINE_GLYPHS) do if #g > 1 then wide = true end end
        check(#BH.LINE_GLYPHS > 10 and not wide, "glitches: the big lines never use the solid shade / block glyphs")
        check(BH.COL.gRed and BH.COL.gCyan and src:find("pcall(BH.cardUpdate, d, text)", 1, true),
            "glitches: the label's red / cyan ghost colours, and the card is handed the label's text")
    BH.cardTex, BH.cardLoading = nil, false
    BH.cardArt(); BH.cardArt()
    do -- the card builds and steps (fragments, slices, star ghosts) with stand-in GUI objects
        local okC, errC = pcall(function()
            BH.cardShow()
            BH.cardUpdate(400 * 3, "??? | 800 studs | 1.00G")
            for _ = 1, 30 do BH.cardStep() end
            BH.cardBurst()
            for _ = 1, 10 do BH.cardStep() end
            BH.cardHide(true)
        end)
        check(okC, "title card: builds, steps through the glitches and the burst, and goes away (" .. tostring(errC) .. ")")
    end
    check(#CARD_ARTS >= 2 and BH.cardTex and BH.cardTex.star == "rbxasset://space/blackhole_star_v1.png" and BH.cardTex.vignette ~= nil,
        "title card: its two pictures are fetched from the repo (once per session)")
    end
    -- built with the space scene
    S.origin = S.origin or V3(0, 3000, 0)
    S.spawnPlanets()
    local hole = S.folder and S.folder:FindFirstChild("EclipseSpaceBlackHole")
    check(hole ~= nil and BH.center ~= nil and S.folder:FindFirstChild("EclipseSpaceBlackHoleLabel") ~= nil, "black hole: built in the space scene with its label")
    check(S.viewOf and S.viewOf["???"] and #S.viewOf["???"].items == 1, "black hole: drawn through the far-body copies (the horizon)")
    check(S.folder:FindFirstChild("EclipseSpaceBlackHoleFx") ~= nil and BH.anchor ~= nil, "black hole: its effect has its own anchor")
    local camV = workspace.CurrentCamera
    camV.ViewportSize = camV.ViewportSize or { X = 1280, Y = 720 }
    local okV, errV = pcall(S.viewStep)
    check(okV and hole.Size.X < BH.SIZE, "black hole: far away it is drawn as a smaller copy closer in")
    -- its pull in open space: it cuts Invincible fly first (owner: "make it disable ifly to pull you in")
    local wasIn, wasFly = S.inSpace, I.flying
    S.inSpace = true
    hum.Sit, root.Anchored, hum.Health = false, false, 100
    root.Position = BH.center + V3(BH.SIZE * 20, 0, 0)
    if not I.flying then I.start() end
    check(I.flying, "black hole: flying toward it with Invincible fly")
    pcall(S.gravityStep)
    check(I.flying and not BH.caught, "black hole: out of its reach your flight is yours")
    root.Position = BH.center + V3(BH.SIZE * 2, 0, 0)
    root.AssemblyLinearVelocity = V3(0, 0, 0)
    local okG, errG = pcall(S.gravityStep)
    local ga = root:FindFirstChild("EclipseSpaceGravAtt")
    local f = ga and ga:FindFirstChild("EclipseSpaceGravity")
    check(okG and f and root.AssemblyLinearVelocity.X < 0 and S.holePull, "black hole: takes you toward it in open space" .. (okG and "" or (": " .. tostring(errG))))
    check(near(f.Force.Y, workspace.Gravity * root.AssemblyMass, 1e-6) and hum.PlatformStand == true, "black hole: the force only cancels gravity, the Humanoid stands aside")
    check(not I.flying and BH.caught, "black hole: inside its reach your flight is cut")
    check(I.start() == false and not I.flying, "black hole: Invincible fly will not start while it holds you")
    local outs = {}
    local wo = S.wayOut
    S.wayOut = function(m) outs[#outs + 1] = m end
    root.Position = BH.center + V3(10, 0, 0)
    pcall(S.gravityStep)
    check(BH.eating == true, "black hole: crossing its edge swallows you")
    S.wayOut, S.inSpace, I.flying, BH.eating = wo, wasIn, wasFly, false
    S.clearPlanets()
    check(BH.center == nil, "black hole: gone with the space scene")
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
