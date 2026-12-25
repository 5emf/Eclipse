-- Build 318: airwalk on E / Q, animcopy / sync / mimic, widgets that follow their setting, the background image on
-- every surface. usage: lua5.4 tools/test_build318.lua Eclipse.lua
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a"):gsub("\r\n", "\n")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function slice(from, to)
    local a = assert(src:find(from, 1, true), from)
    local b = assert(src:find(to, a + 1, true), to)
    return src:sub(a, b - 1)
end
local mathx = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math })
local function signal()
    local s = { fns = {} }
    function s:Connect(fn) local c = { fn = fn }; s.fns[#s.fns + 1] = c; function c:Disconnect() c.dead = true end; return c end
    function s:Fire(...) for _, c in ipairs(s.fns) do if not c.dead then c.fn(...) end end end
    return s
end
local EnumX = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, v) return k .. "." .. v end }) end })
local V = {}; V.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end end
local function v3(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end

-- airwalk ------------------------------------------------------------------
do
    local keys, typing, freecam, ground, ceiling = {}, nil, false, 0, nil
    local root = { Size = v3(2, 2, 1), AssemblyLinearVelocity = v3(3, -20, 4) }
    setmetatable(root, { __index = function(r, k) if k == "Position" then return rawget(r, "pos") elseif k == "CFrame" then return rawget(r, "pos") end end,
        __newindex = function(r, k, v) if k == "CFrame" then rawset(r, "pos", v) else rawset(r, k, v) end end })
    root.pos = v3(0, 3, 0) -- standing on the ground at 0 (hip 2 + half the root 1)
    local hum = { Health = 100, HipHeight = 2, FloorMaterial = "Material.Grass" }
    local char = { FindFirstChild = function() return root end, FindFirstChildOfClass = function() return hum end }
    local parts, notes, beat = {}, {}, signal()
    local env = setmetatable({
        UIAPI = { TpTool = { lift = function() return 3.1 end }, IFly = {}, Extra = { isOn = function() return freecam end } }, math = mathx, Enum = EnumX,
        Cfg = { airwalkUp = "E", airwalkDown = "Q", airwalkSpeed = 24 }, plr = { Character = char }, pupModel = function() end,
        Pup = { state = { flying = function() return false end, superfly = function() return false end } },
        UserInputService = { IsKeyDown = function(_, k) return keys[k] == true end, GetFocusedTextBox = function() return typing end },
        Players = { GetPlayers = function() return {} end }, RaycastParams = { new = function() return {} end },
        Vector3 = { new = v3 }, CFrame = { new = v3 }, RunService = { Heartbeat = beat },
        workspace = { Raycast = function(_, from, dir)
            if dir.Y < 0 and ground and from.Y + dir.Y <= ground and from.Y >= ground then return { Position = v3(0, ground, 0) } end
            if dir.Y > 0 and ceiling and from.Y + dir.Y >= ceiling then return { Position = v3(0, ceiling, 0) } end
        end },
        make = function(_, p, parent) p.Parent = parent; function p:Destroy() p.Parent = nil end; parts[#parts + 1] = p; return p end,
        note = function(_, m) notes[#notes + 1] = m end, LIGHT = 1, H = {}, cleanups = {}, warn = print,
    }, { __index = _G })
    assert(load(slice("UIAPI.Airwalk = {", "-- Copy / sync / mimic another player"), "airwalk", "t", env))()
    local AW, H = env.UIAPI.Airwalk, env.H
    local function run(sec) for _ = 1, math.floor(sec * 60 + 0.5) do local ok, e = pcall(AW.step, 1 / 60); if not ok then error(e) end end end
    H.airwalk()
    check(AW.on and notes[#notes]:find("hold E to go up, Q to go down", 1, true), "airwalk says which keys")
    run(1 / 60)
    local p = parts[1]
    check(p.Anchored and p.CanCollide and math.abs(p.CFrame.Y + 0.5) < 1e-6, "the platform's top is under your feet")
    keys["KeyCode.E"] = true; run(1)
    check(math.abs(root.pos.Y - 27) < 0.01, "E for one second = 24 studs up")
    check(math.abs(p.CFrame.Y - (root.pos.Y - 3 - 0.5)) < 1e-6, "the platform comes along under your feet")
    check(root.AssemblyLinearVelocity.X == 3 and root.AssemblyLinearVelocity.Y == 0, "sideways speed is kept, falling speed is not")
    keys["KeyCode.Q"] = true; local y = root.pos.Y; run(0.5)
    check(root.pos.Y == y, "both keys together: you stay level")
    keys["KeyCode.E"] = false; run(0.5)
    check(math.abs(root.pos.Y - (y - 12)) < 0.01, "Q goes down")
    run(3)
    check(math.abs(root.pos.Y - 3) < 1e-6, "going down stops on the ground, not through it")
    keys["KeyCode.Q"] = false; keys["KeyCode.E"] = true; ceiling = 10; run(2)
    check(root.pos.Y + 2.5 <= 10.001 and root.pos.Y > 7, "going up stops under a ceiling")
    ceiling, typing = nil, true; y = root.pos.Y; run(0.5)
    check(root.pos.Y == y, "typing an e in chat does not move you")
    typing, freecam = nil, true; run(0.5)
    check(root.pos.Y == y, "freecam keeps E / Q for itself")
    freecam = false; keys["KeyCode.E"] = false
    -- a jump: the platform must stay where it was
    local floor = AW.floorY
    for i = 1, 20 do root.pos = v3(0, y + i * 0.3, 0); run(1 / 60) end
    check(AW.floorY == floor, "a jump does not take the platform up with it")
    ground = floor + 4; root.pos = v3(0, ground + 3, 0); run(1 / 60)
    check(math.abs(AW.floorY - ground) < 1e-6, "stepping onto higher ground takes the platform along")
    ground = nil; root.pos = v3(500, -80, 0); run(1 / 60)
    check(math.abs(AW.floorY + 83) < 1e-6, "teleported far below: it starts again under your feet")
    env.UIAPI.IFly.flying = true; run(1 / 60)
    check(p.CanCollide == false, "Invincible fly: the platform is out of the way")
    env.UIAPI.IFly.flying = false; run(1 / 60)
    check(p.CanCollide == true, "and back after it")
    hum.HipHeight = 2
    H.unairwalk()
    check(not AW.on and p.Parent == nil and AW.conns[1] == nil, "unairwalk removes it")
end

-- animcopy / sync / mimic --------------------------------------------------
do
    local clock, reanim, notes, beat = 0, false, {}, signal()
    local function track(id, weight, speed, time, looped)
        local t = { Animation = { AnimationId = id }, IsPlaying = true, WeightTarget = weight, Speed = speed, TimePosition = time, Looped = looped, Priority = "P" .. id, Length = 2 }
        function t:Stop() t.IsPlaying = false end
        function t:Destroy() t.destroyed = true end
        function t:Play(_, w, s) t.IsPlaying, t.WeightTarget, t.Speed, t.plays = true, w, s, (t.plays or 0) + 1 end
        function t:AdjustSpeed(s) t.Speed = s end
        function t:AdjustWeight(w) t.WeightTarget = w end
        return t
    end
    local function player(name, x)
        local tracks, loaded = {}, {}
        local animator = { GetPlayingAnimationTracks = function() local o = {}; for _, t in ipairs(tracks) do if t.IsPlaying then o[#o + 1] = t end end; return o end }
        function animator:LoadAnimation(an) local t = track(an.AnimationId, 0, 1, 0, false); t.IsPlaying = false; loaded[#loaded + 1] = t; return t end
        local animate = { Enabled = true, Parent = true, IsA = function() return true end }
        local hum = { Health = 100, RigType = "R15", FindFirstChildOfClass = function() return animator end }
        local root = { Position = v3(x, 0, 0) }
        local char = { FindFirstChildOfClass = function() return hum end, FindFirstChild = function(_, n) return n == "Animate" and animate or root end }
        return { Name = name, DisplayName = name:upper(), Character = char, Parent = true, tracks = tracks, loaded = loaded, animate = animate, root = root, hum = hum }
    end
    local me, bob, cat = player("me", 0), player("bob", 10), player("cat", 30)
    local list = { me, bob, cat }
    local rs = { log = {}, syncing = false }
    function rs.setSyncTarget(p) rs.log[#rs.log + 1] = "target " .. p.Name end
    function rs.isSyncing() return rs.syncing end
    function rs.startSync() rs.log[#rs.log + 1] = "start"; rs.syncing = true; return true end
    function rs.stopSync() rs.log[#rs.log + 1] = "stop"; rs.syncing = false end
    function rs.startMimic() rs.log[#rs.log + 1] = "mimic " .. rs.mimicTarget.Name end
    local cmds, docs, args, H = {}, {}, {}, {}
    local env = setmetatable({
        UIAPI = {}, math = mathx, plr = me, Players = { GetPlayers = function() return list end }, H = H, cmds = cmds, cmdDocs = docs, PLAYER_ARG = args, ALIASES = {},
        cleanups = {}, RunService = { Heartbeat = beat }, os = { clock = function() return clock end }, Instance = { new = function() return {} end },
        resolveTargets = function(t) for _, p in ipairs(list) do if p.Name:sub(1, #t) == t:lower() then return { p } end end return {} end,
        pupApi = function() return { is_reanimated = function() return reanim end } end,
        Pup = { panelState = function() return rs end, setActive = function(on) reanim = on end }, _G = { _pup_reanimState = rs },
        task = { spawn = function(f) f() end, wait = function() clock = clock + 0.1 end },
        note = function(_, m) notes[#notes + 1] = m end, LIGHT = 1, GREY = 2, RED = 3, warn = function(m) print(m); fails = fails + 1 end,
    }, { __index = _G })
    assert(load(slice("UIAPI.AnimCopy = {", "\n" .. string.rep("-", 72) .. "\n-- Orbit / tail / wings panels"), "animcopy", "t", env))()
    local C = env.UIAPI.AnimCopy
    local function step(s) for _ = 1, math.floor((s or 0.2) * 10 + 0.5) do clock = clock + 0.11; beat:Fire(0.1) end end

    check(H.animcopy and H.unanimcopy and H.sync and H.unsync and H.mimic and H.unmimic and docs.animcopy and args.sync == 1, "the commands are registered with help")
    local plan = C.plan({ { id = "a", playing = true, weight = 1, speed = 1 }, { id = "a", playing = true, weight = 0.4, speed = 2 },
        { id = "sig", playing = true, weight = 0.001, speed = 999983 }, { id = "off", playing = false, weight = 1, speed = 1 } })
    check(plan.a and plan.a.weight == 1 and not plan.sig and not plan.off, "peer signal tracks, stopped and doubled ones are left out")
    check(not C.drifted(1.95, 0.05, 2, true, 0.2) and C.drifted(1.95, 0.05, 2, false, 0.2), "a looping animation is compared round its loop")

    local own = track("walk", 1, 1, 0, true); me.tracks[1] = own
    local signalTrack = track("mark", 0.001, 999983, 0, true); me.tracks[2] = signalTrack
    bob.tracks[1] = track("dance", 1, 1.5, 0.7, true)
    H.animcopy({}); step()
    local copy = me.loaded[1]
    check(C.target == bob and C.auto, "no name = the nearest player")
    check(copy and copy.IsPlaying and copy.Speed == 1.5 and copy.Looped and copy.Priority == "Pdance" and copy.TimePosition == 0.7, "their dance plays on you, at their speed and time")
    check(not own.IsPlaying and me.animate.Enabled == false, "your own walk makes room")
    check(signalTrack.IsPlaying, "Eclipse's own signal track keeps playing")
    bob.tracks[1].Speed = 0.5; step()
    check(copy.Speed == 0.5 and #me.loaded == 1, "a speed change follows, without loading it again")
    bob.tracks[1].IsPlaying = false; bob.tracks[2] = track("wave", 1, 1, 0, false); step()
    check(copy.destroyed and me.loaded[2].Animation.AnimationId == "wave" or (copy.destroyed and me.loaded[2].IsPlaying), "their next move replaces it")
    me.root.Position = v3(29, 0, 0); step(1.5)
    check(C.target == cat, "walk up to someone else: they are copied now")
    H.unanimcopy({})
    check(C.target == nil and me.animate.Enabled == true and next(C.mine) == nil, "stopping gives your own animations back")
    me.root.Position = v3(0, 0, 0)
    H.animcopy({ "cat" }); step(2)
    check(C.target == cat and not C.auto, "a named player stays the target")
    cat.Parent = nil; step()
    check(C.target == nil and notes[#notes]:find("left", 1, true), "they leave: it stops and says so")
    cat.Parent = true

    H.animcopy({ "bob" }); reanim = true; step()
    check(C.target == nil and rs.syncing and rs.log[#rs.log] == "start", "reanimated meanwhile: the engine's sync takes over")
    local n = #rs.log
    H.sync({ "cat" })
    check(rs.log[n + 1] == "target cat" and rs.log[n + 2] == nil, "switching the sync target does not start it twice")
    H.unsync({}); check(not rs.syncing, "unsync")
    reanim = false
    H.mimic({ "cat" })
    check(reanim and rs.log[#rs.log] == "mimic cat", "mimic reanimates first, then follows them")
    H.animcopy({ "nobody" })
    check(notes[#notes]:find("No player matches", 1, true), "an unknown name is refused")
end

-- widgets that follow their setting ----------------------------------------
do
    local queue = {}
    local env = setmetatable({ UIAPI = { syncFns = {} }, genv = { EclipseActive = true }, task = { delay = function(_, f) queue[#queue + 1] = f end } }, { __index = _G })
    local from = assert(src:find("UIAPI.bound = {}", 1, true))
    local _, to = src:find("\nend\n", assert(src:find("function UIAPI.queueSync()", from, true)), true)
    assert(load(src:sub(from, to), "bind", "t", env))()
    local U = env.UIAPI
    local function widget(v) local o = { v = v, sets = 0, root = { Parent = true } }; function o.get() return o.v end; function o.set(x) o.v = x; o.sets = o.sets + 1 end; return o end
    local value, sw, sl, dead = true, widget(false), widget(1), widget(1)
    U.bind(sw, function() return value end)
    U.bind(sl, function() return 5 end); sl.isDragging = function() return true end
    U.bind(dead, function() return 2 end); dead.root.Parent = nil
    U.queueSync(); U.queueSync(); U.queueSync()
    check(#queue == 1, "a burst of saves is one pass")
    queue[1]()
    check(sw.v == true and sw.sets == 1, "a switch follows its setting")
    check(sl.sets == 0, "a slider you are dragging is left alone")
    check(dead.sets == 0 and #U.bound == 2, "a widget that is gone is dropped")
    U.syncBound(); check(sw.sets == 1, "nothing is redrawn when nothing changed")
    check(slice("    cfgSave = function(now)", "end)()"):find("UIAPI.queueSync()", 1, true), "every saved setting queues a pass")
    for _, w in ipairs({ '"UI style: "', '"Font: "', '"Cursor: "', '"Cursor size"', '"Sun size (degrees across the sky)"', '"Keep running while reanimated' }) do
        local hit, at = false, src:find(w, 1, true)
        while at and not hit do
            hit = src:sub(at - 60, at):find("UIAPI.bind(", 1, true) ~= nil
            at = src:find(w, at + 1, true)
        end
        check(hit, "bound: " .. w)
    end
end

-- the background image ------------------------------------------------------
do
    local env = setmetatable({ UIAPI = {} }, { __index = _G })
    assert(load(slice("function UIAPI.notMedia", "local function urlImageAsset"), "media", "t", env))()
    local bad = env.UIAPI.notMedia
    check(bad("<!DOCTYPE html><html>") and bad("  \n<html>") and bad('{"error":1}') and bad(""), "web pages and errors are not pictures")
    check(not bad("\137PNG\r\n\26\n") and not bad("\255\216\255\224") and not bad("GIF89a") and not bad("RIFF....WEBP"), "PNG, JPG, GIF and WEBP are")

    local function frame(z, t) return setmetatable({ ZIndex = z, BackgroundTransparency = t, BackgroundColor3 = "navy", Parent = true, kids = {}, sig = signal(),
        FindFirstAncestorWhichIsA = function() return { ZIndexBehavior = "ZIndexBehavior.Global" } end },
        { __index = { FindFirstChild = function(f, n) for _, k in ipairs(f.kids) do if k.Name == n and k.Parent then return k end end end,
            GetPropertyChangedSignal = function(f) return f.sig end } }) end
    local layers = {}
    env = setmetatable({ Enum = EnumX, UDim2 = { fromScale = function() end }, UDim = { new = function() end }, make = function() end, UIAPI = {},
        Theme = { backdrops = {}, image = { tex = "pic", visibility = 0.35 } },
        Instance = { new = function() local l = { Destroy = function(l) l.Parent = nil end }; layers[#layers + 1] = l
            return setmetatable({}, { __index = l, __newindex = function(_, k, v) if k == "Parent" and type(v) == "table" then v.kids[#v.kids + 1] = l end; l[k] = v end }) end },
    }, { __index = _G })
    assert(load(slice("    local function paintBackdrop(frame, rec)", "    -- the picture behind what the player typed"), "backdrop", "t", env))()
    local T = env.Theme
    local win, dock = frame(1, 0.1), frame(20, 0.2)
    T.addBackdrop(win, 8); T.addBackdrop(dock, 20)
    check(layers[1].ZIndex == 0 and layers[2].ZIndex == 19, "the layer sits just under its own surface, also on raised ones")
    check(win.BackgroundTransparency == 1 and layers[1].BackgroundTransparency == 0.1 and math.abs(layers[1].ImageTransparency - 0.65) < 1e-9, "the surface's look moves onto the layer")
    win.BackgroundColor3 = "pink"; win.sig:Fire()
    check(layers[1].BackgroundColor3 == "pink", "the layer follows a colour change")
    local fill = { Name = "EclipseKHPanelFill", Parent = win, ImageTransparency = 0 }
    win.kids[#win.kids + 1] = fill
    T.paintBackdrop(win)
    check(fill.ImageTransparency == 0.35 and layers[1].ImageTransparency == 0, "Kingdom Hearts panels let the image through")
    T.image = nil; T.paintBackdrops()
    check(win.BackgroundTransparency == 0.1 and dock.BackgroundTransparency == 0.2 and fill.ImageTransparency == 0, "image off: everything as it was")
    local _, n = src:gsub("Theme%.addBackdrop%(", "")
    check(n >= 13, "surfaces with a background image: " .. n)
    for _, s in ipairs({ "Theme.addBackdrop(back, 8)", "Theme.addBackdrop(card, 12)", "Theme.addBackdrop(P, 18)", "Theme.addBackdrop(strip,12)", "pcall(Theme.addBackdrop, nFrame, 0)" }) do
        check(src:find(s, 1, true), s)
    end
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
