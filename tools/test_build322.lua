-- Build 322: reanim speed 0-3 with two key pairs, the mic module, run on load / custom commands, last server.
-- usage: lua5.4 tools/test_build322.lua Eclipse.lua
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a"):gsub("\r\n", "\n")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function slice(from, to) local a = assert(src:find(from, 1, true), from); return src:sub(a, assert(src:find(to, a, true), to) - 1) end
local math2 = setmetatable({ clamp = function(v, a, b) return math.max(a, math.min(b, v)) end }, { __index = math })
local table2 = setmetatable({ find = function(l, x) for i, v in ipairs(l) do if v == x then return i end end end, clear = function(l) for k in pairs(l) do l[k] = nil end end }, { __index = table })
local clock = 0
local os2 = setmetatable({ clock = function() return clock end }, { __index = os })
local function signal()
    local s = { fns = {} }
    function s:Connect(f) s.fns[#s.fns + 1] = f; return { Disconnect = function() for i, g in ipairs(s.fns) do if g == f then table.remove(s.fns, i) end end end } end
    function s:fire(...) for _, f in ipairs({ table.unpack(s.fns) }) do f(...) end end
    return s
end
local function inputs()
    return { InputBegan = signal(), InputEnded = signal(), WindowFocusReleased = signal(), GetFocusedTextBox = function(s) return s.box end }
end
local EnumS = setmetatable({}, { __index = function(_, k) return setmetatable({ GetEnumItems = function() return { { Name = "V" }, { Name = "B" } } end }, { __index = function(_, n) return k .. "." .. n end }) end })
local function key(n) return { KeyCode = { Name = n }, UserInputType = "UserInputType.Keyboard" } end

-- reanim speed ------------------------------------------------------------------------------------------------
do
    local UIS, api, stops = inputs(), nil, 0
    local rs = { reanimSpeed = 1, playBinds = { speedUp2 = "V", speedDown2 = "B" }, setReanimSpeedStep = function() end, bumpReanimSpeed = function() end,
        stopSpeedHold = function() stops = stops + 1 end }
    rs.startSpeedHold = function(dir) rs.bumpReanimSpeed(dir) end
    local Cfg = { fasterSteps = 1, slowerSteps = 30, fasterSteps2 = 10, slowerSteps2 = 10 }
    local env = setmetatable({ Pup = {}, UIAPI = {}, Cfg = Cfg, conns = {}, UserInputService = UIS, Enum = EnumS, math = math2, table = table2,
        _G = { _pup_reanimState = rs, _reanimAPI = { set_animation_speed = function(v) api = v end } } }, { __index = _G })
    assert(load(slice("function Pup.installSpeeds(rs)", "-- Keep the engine's name -> key format."), "speeds", "t", env))()
    env.Pup.installSpeeds(rs)
    rs.setReanimSpeedStep(0); check(rs.reanimSpeed == 0 and api == 0 and rs.speedStep() == 0, "speed 0 is kept")
    rs.setReanimSpeedStep(99); check(api == 3, "3x at most")
    rs.startSpeedHold(-1); check(api == 0, "one press can take the full 3x")
    rs.startSpeedHold(1); check(math.abs(api - 0.1) < 1e-9, "first pair uses its own step")
    UIS.InputBegan:fire(key("V")); check(math.abs(api - 1.1) < 1e-9, "second pair: up by 1x")
    UIS.InputBegan:fire(key("B")); check(math.abs(api - 0.1) < 1e-9, "second pair: down by 1x")
    UIS.InputEnded:fire(key("B")); check(stops == 1, "letting go stops the repeat")
    UIS.box = true; UIS.InputBegan:fire(key("V")); check(math.abs(api - 0.1) < 1e-9, "quiet while typing")
    check(src:find('min = 0, max = 3, step = 0.1, value = 1', 1, true) and src:find('min = 0, max = 30, step = 1, value = tonumber(sb.speed)', 1, true), "both sliders start at 0")
end

-- mic ---------------------------------------------------------------------------------------------------------
do
    local UIS, HB = inputs(), signal()
    local closed, publishes = false, true
    local mic = { Muted = false, Active = true }
    local internal = { PublishPause = function(_, v) if publishes then closed = v end end, IsPublishPaused = function() return closed end }
    local delayed = {}
    local plr = { UserId = 1, FindFirstChildWhichIsA = function() return mic end }
    local bob = { UserId = 2, Name = "bob" }
    local muted = {}
    local VCB = { state = "idle", listeners = {} }
    local cleanups, H = {}, {}
    local function widget() return setmetatable({ Position = { X = { Offset = 0, Scale = 0 }, Y = { Offset = 0, Scale = 0 } }, InputBegan = signal(), MouseButton1Click = signal() },
        { __index = { Destroy = function(s) s.Parent = nil end, SetAttribute = function() end } }) end
    local function env_()
        return setmetatable({ UIAPI = { isAltClient = function() return false end, lowEnd = function() return false end }, VCB = VCB, conns = {}, cleanups = cleanups,
            Cfg = { micMode = "toggle", micKey = "V", micPill = {}, micIcons = true }, cfgSave = function() end, H = H, cmds = {}, cmdDocs = {}, ALIASES = {}, genv = {}, Pup = {},
            UserInputService = UIS, RunService = { Heartbeat = HB }, plr = plr, Enum = EnumS, os = os2, math = math2, table = table2,
            Players = { GetPlayers = function() return { plr, bob } end, GetPlayerByUserId = function(_, id) return id == 2 and bob or nil end },
            Mute = { players = muted, set = function(p, on) muted[p.UserId] = on or nil end }, Hide = { map = {} },
            game = { GetService = function(_, n) return n == "VoiceChatInternal" and internal or {} end },
            make = function(_, _, parent) local w = widget(); w.Parent = parent or true; return w end, label = function() return widget() end, corner = function() end, stroke = function() return {} end,
            parentGui = function(g) g.Parent = true end, PAL = {}, UDim2 = { new = function() return {} end, fromOffset = function() return {} end, fromScale = function() return {} end },
            Color3 = { fromRGB = function(...) return { ... } end }, Vector2 = { new = function() end }, Vector3 = { new = function() end }, note = function() end, LIGHT = 1,
            parseToggle = function(v, cur) if v == nil then return not cur end return v == "on" end,
            task = { delay = function(_, f) delayed[#delayed + 1] = f end, defer = function(f) f() end, spawn = function(f) f() end, wait = function() end } }, { __index = _G })
    end
    local env = env_()
    assert(load(slice("-- BEGIN ECLIPSE MIC\n", "-- END ECLIPSE MIC"), "mic", "t", env))()
    local MC = env.UIAPI.Mic
    local function tick() clock = clock + 1; HB:fire() end
    check(not mic.Muted and not closed, "nothing touches the mic until you use it")
    MC.mute(true); check(closed and not mic.Muted and not mic.Active, "self mute closes the voice switch and stops recording, Muted stays alone")
    closed, mic.Active = false, true; tick(); check(not closed and mic.Active and not mic.Muted, "Roblox's own mic button opens it again in toggle mode, nothing stays muted")
    MC.setMode("talk"); check(closed and not mic.Muted, "push to talk starts closed")
    UIS.InputBegan:fire(key("V")); check(not closed and mic.Active, "held: open and recording")
    UIS.InputEnded:fire(key("V")); check(not closed, "a short tail after letting go")
    delayed[#delayed](); check(closed and not mic.Active, "then closed")
    UIS.InputBegan:fire(key("V")); UIS.WindowFocusReleased:fire(); delayed[#delayed](); check(closed, "losing the window closes it")
    UIS.InputBegan:fire(key("V")); UIS.InputEnded:fire(key("V")); UIS.InputBegan:fire(key("V")); delayed[#delayed](); check(not closed, "pressing again during the tail keeps it open")
    UIS.InputEnded:fire(key("V")); delayed[#delayed]()
    closed = false; tick(); check(closed, "something else opening the switch is closed again")
    publishes, closed = false, false; tick(); tick(); tick(); check(mic.Muted, "a switch that will not close: the mic device is muted instead")
    publishes = true; closed = true; tick(); check(not mic.Muted, "and given back once the switch is closed")
    publishes, closed = false, false; tick(); tick(); tick(); MC.unstick(); check(not mic.Muted, "anti VC ban takes our device mute off before it looks"); publishes = true; tick()
    MC.setMode("mute"); check(not closed, "push to mute starts open")
    UIS.InputBegan:fire(key("V")); check(closed, "held: closed"); UIS.InputEnded:fire(key("V")); check(not closed, "open again")
    MC.setMode("toggle"); VCB.state = "active"; MC.mute(false)
    do -- an unmute Roblox ignores until it has been closed once more
        local calls, stuck = {}, true
        local real = internal.PublishPause
        internal.PublishPause = function(_, v) calls[#calls + 1] = v; if v then stuck = false end; closed = v or stuck end
        closed = true; tick(); tick(); tick()
        check(not closed, "an unmute that does not take is closed and opened again")
        internal.PublishPause = real
    end
    VCB.state = "idle"
    -- push to talk on while the bypass works: the mic must stay open; then it starts and STAYS muted
    MC.setMode("talk"); VCB.state = "running"; closed, mic.Muted = false, false; tick(); tick()
    check(not closed and not mic.Muted, "Eclipse leaves the mic alone while the bypass is working")
    MC.setMode("toggle"); VCB.state = "active"; VCB.applyPaused(true); tick(); tick(); check(closed and not mic.Muted and MC.muted(), "after activating you stay muted")
    MC.setMode("mute"); VCB.applyPaused(true); UIS.InputBegan:fire(key("V")); check(not closed, "push to mute: the first press opens a hand-made mute"); UIS.InputEnded:fire(key("V")); MC.setMode("toggle")
    -- the owner's report: voice joined again with the mic not recording
    VCB.state = "active"; VCB.applyPaused(true); MC.mute(false); check(not closed and mic.Active, "unmuting after the bypass starts the mic recording again")
    mic.Active = false; tick(); check(mic.Active, "and it is switched back on when it drops")
    MC.listening = true; MC.mute(true); check(not mic.Active, "muted: voice commands do not keep the mic on by themselves")
    env.Cfg.micHearMuted = true; MC.setListening(true); check(closed and mic.Active, "unless you asked for it"); env.Cfg.micHearMuted = false; MC.setListening(false); check(not mic.Active, "and off again")
    do -- an executor that refuses the write: Roblox's button comes back
        local real, shown_ = mic, { Visible = false }
        mic = setmetatable({}, { __index = function(_, k) if k == "Active" then return false end return real[k] end, __newindex = function(_, k, v) if k == "Active" then error("read only") end real[k] = v end })
        VCB.micToggle = shown_
        MC.mute(false); for _ = 1, 6 do tick() end
        check(MC.needRoblox and shown_.Visible and MC.activeHow:find("REFUSED", 1, true), "refused: Roblox's own mic button is shown again")
        mic, VCB.micToggle, MC.needRoblox = real, nil, nil
    end
    VCB.state = "active"; VCB.applyPaused(true); check(closed and VCB.muted, "anti VC ban: starts muted")
    closed = false; tick(); check(closed, "and holds it when something else opens the voice switch")
    MC.setDeaf(true); check(muted[2], "mute everyone"); MC.setDeaf(false); check(not muted[2], "and back")
    VCB.state = "idle"; MC.setMode("talk"); for _, f in ipairs(cleanups) do f() end; check(closed, "closing Eclipse never leaves the mic open")
    check(MC.smooth(0, 1) > 0.7 and MC.smooth(1, 0) == 0.8 and MC.smooth(0.5, 0 / 0) == 0.4, "level: quick up, slow down, no NaN")
end

-- icons above heads: the real step on stand-in players, mic devices and meters ----------------------------------
do
    local UIS, HB, ev = inputs(), signal(), signal()
    local made = {}
    local function inst(class, props, parent)
        for k in pairs(props or {}) do assert(k ~= "ZIndexOffset", "BillboardGui has no ZIndexOffset") end
        local o = { ClassName = class, MouseButton1Click = signal(), InputBegan = signal(), Parent = parent, PeakLevel = class == "AudioAnalyzer" and 0 or nil, Connected = true }
        for k, v in pairs(props or {}) do o[k] = v end
        function o:Destroy() self.Parent, self.dead = nil, true end
        function o:SetAttribute() end
        made[#made + 1] = o
        return o
    end
    local function person(id, dev)
        local root = {}
        return { UserId = id, Name = "p" .. id, FindFirstChildWhichIsA = function(_, c) return c == "AudioDeviceInput" and dev or nil end,
            Character = { FindFirstChildWhichIsA = function() end, FindFirstChild = function() return root end }, root = root }
    end
    local parent = { ClassName = "Player" }
    local d2 = { Muted = false, Active = true, Parent = parent }
    local plr, bob, old = person(1, { Muted = false, Active = true, Parent = parent }), person(2, d2), person(3, nil)
    local people, muted, H = { plr, bob, old }, {}, {}
    local VCB = { state = "active", step = "", listeners = {}, LOG = "x" }
    local internal = { PublishPause = function() end, IsPublishPaused = function() return true end, ParticipantsStateChanged = ev }
    local Cfg = { micMode = "toggle", micKey = "", micPill = {}, micIcons = true }
    local env = setmetatable({ UIAPI = { isAltClient = function() return false end, lowEnd = function() return false end }, VCB = VCB, conns = {}, cleanups = {},
        Cfg = Cfg, cfgSave = function() end, H = H, cmds = {}, cmdDocs = {}, ALIASES = {}, genv = {}, Pup = {}, SCRIPT_BUILD = "t",
        UserInputService = UIS, RunService = { Heartbeat = HB }, plr = plr, Enum = EnumS, os = os2, math = math2, table = table2,
        SETTINGS = { Auras = { assetBase = "r/" } }, urlImageAsset = function(u) return "own:" .. u end, readfile = function() return "log" end,
        Players = { GetPlayers = function() return people end, GetPlayerByUserId = function() end },
        Mute = { players = muted, set = function(p, on) muted[p.UserId] = on or nil end }, Hide = { map = {} },
        game = { PlaceId = 1, GetService = function() return internal end }, make = inst, label = function(p, o) return inst("TextLabel", o, p) end,
        corner = function() end, stroke = function() return {} end, parentGui = function(g) g.Parent = "CoreGui" end, PAL = {},
        UDim2 = { new = function() return { X = { Offset = 0, Scale = 0 }, Y = { Offset = 0, Scale = 0 } } end, fromOffset = function() end, fromScale = function(x) return x end },
        Color3 = { fromRGB = function(...) return { ... } end, new = function() return "white" end }, Vector2 = { new = function() end }, Vector3 = { new = function() end },
        note = function() end, LIGHT = 1, parseToggle = function() end, task = { delay = function() end, defer = function(f) f() end, spawn = function(f, ...) f(...) end, wait = function() end } }, { __index = _G })
    assert(load(slice("-- BEGIN ECLIPSE MIC\n", "-- END ECLIPSE MIC"), "mic", "t", env))()
    local MC = env.UIAPI.Mic
    local function tick() clock = clock + 0.3; HB:fire() end
    tick()
    check(not MC.iconError and MC.items[2] and MC.items[2].gui.Parent == "CoreGui" and MC.items[2].gui.Adornee == bob.root and not MC.items[1], "an icon is ready over each other player, not over you (" .. tostring(MC.iconError) .. ")")
    local it, m = MC.items[2], MC.meters[2]
    check(m.analyzer.Parent == d2 and m.wire.SourceInstance == d2 and m.wire.TargetInstance == m.analyzer and d2.Muted == false, "the meter is wired to their mic, which stays open")
    check(it.gui.Enabled == false, "quiet: hidden")
    m.analyzer.PeakLevel = 0.2; tick()
    check(it.gui.Enabled == true and it.pic.Image == "own:r/assets/voice/mic_v1.png", "talking: shown with Eclipse's own picture")
    m.analyzer.PeakLevel = 0; for _ = 1, 40 do tick() end; check(it.gui.Enabled == false, "quiet again: hidden")
    it.chip.MouseButton1Click:fire(); tick(); check(muted[2] and it.gui.Enabled and it.pic.Image == "own:r/assets/voice/mic_off_v1.png", "a click mutes them and shows the crossed-out mic")
    ev:fire(nil, nil, { { userId = 3, isSignalActive = true, isMuted = false } }); tick(); check(MC.items[3].gui.Enabled, "older voice without a mic device: the talking flag is used")
    ev:fire(nil, nil, { { userId = 3, isSignalActive = false } }); for _ = 1, 40 do tick() end; check(not MC.items[3].gui.Enabled, "and goes away")
    people = { plr, old }; tick(); check(it.gui.dead and m.analyzer.dead and not MC.items[2], "someone leaving takes their icon along")
    check(table.concat(MC.report(), "\n"):find("Player 2: device none", 1, true), "the voice report builds")
    VCB.state = "idle"; tick(); check(not next(MC.items) and not next(MC.meters), "off with the bypass")
end

-- custom commands and run on load --------------------------------------------------------------------------------
do
    local jobs, H, cmds, ran, notes = {}, {}, {}, {}, {}
    for _, n in ipairs({ "fly", "speed", "rejoin" }) do cmds[#cmds + 1] = n; H[n] = function(a) ran[#ran + 1] = n .. " " .. table.concat(a, " ") end end
    local ALIASES = { rj = "rejoin" }
    local Cfg = { prefixes = { "." }, customCmds = { old = "fly 9", fly = "speed 1" }, runOnLoad = { "old", "rejoin", "fly 2" } }
    local function split(s) local t = {}; for w in s:gmatch("%S+") do t[#t + 1] = w end; return t end
    local waits = 0
    local env = setmetatable({ UIAPI = { isAltClient = function() return false end, Hub = {}, finder = {} }, Cfg = Cfg, H = H, cmds = cmds, cmdDocs = {}, ALIASES = ALIASES, genv = { EclipseActive = true },
        cfgSave = function() end, note = function(_, m) notes[#notes + 1] = m end, LIGHT = 1, RED = 2, table = table2, math = math2, splitArgs = split, firstPrefix = function() return "." end,
        matchPrefix = function(s) return s:sub(1, 1) == "." and s:sub(2) or nil end, Reanim = {},
        processCommandString = function(l) local a = split((l:gsub("^%.", ""))); local c = table.remove(a, 1); H[ALIASES[c] or c](a) end,
        task = { defer = function(f) jobs[#jobs + 1] = f end, spawn = function(f, ...) f(...) end, wait = function(n) waits = waits + (n or 0) end } }, { __index = _G })
    assert(load(slice("-- BEGIN ECLIPSE AUTO\n", "-- END ECLIPSE AUTO"), "auto", "t", env))()
    local AU = env.UIAPI.Auto
    jobs[1]()
    check(table.concat(ran, "|") == "fly 9|fly 2", "run on load: your command, then fly; rejoin is skipped (" .. table.concat(ran, "|") .. ")")
    ran = {}
    check(AU.add("go", ".fly $1; wait 2; speed $*") and table2.find(cmds, "go"), "a custom command becomes a real one")
    waits = 0; H.go({ "3", "4" }); check(ran[1] == "fly 3" and ran[2] == "speed 3 4" and waits == 2, "values and waits")
    check(not AU.add("speed", "fly") and not AU.add("rj", "fly") and not AU.add("a b", "fly") and not AU.add("x", " ; "), "taken, bad or empty names refused")
    AU.add("loop", "loop"); H.loop({}); check(notes[#notes]:find("keeps calling itself", 1, true), "a command that calls itself stops")
    AU.add("away", "fly; rj"); check(not AU.setOnLoad("away", true) and not AU.setOnLoad(".rejoin", true) and not AU.setOnLoad("loop", true), "nothing that would rejoin forever can run at start")
    check(AU.setOnLoad("go 1 2", true) and AU.onLoad("go 1 2") and AU.setOnLoad("go 1 2", false) and not AU.onLoad("go 1 2"), "add and remove")
    check(AU.remove("go") and not H.go and not table2.find(cmds, "go"), "remove")
    AU.remove("fly"); check(H.fly and table2.find(cmds, "fly"), "a built-in command is never removed")
    local list = { { name = "Sharp_Strut" }, { name = "Sharp Strut 2" }, { name = "Krill Dance 1" } }
    check(AU.bestName(list, "sharp strut").name == "Sharp_Strut" and AU.bestName(list, "krill").name == "Krill Dance 1" and not AU.bestName(list, "zz"), "animations found by spoken name")
end

-- last server ---------------------------------------------------------------------------------------------------
do
    local F = {}
    assert(load(slice("    function F.nextLast(", "    task.spawn(function()\n        pcall(function()\n            if game.JobId"), "last", "t", setmetatable({ F = F }, { __index = _G })))()
    local a = F.nextLast(nil, 1, "A", 1); check(a.cur.job == "A" and not a.prev, "first server: nothing before it")
    local b = F.nextLast(a, 1, "B", 2); check(b.prev.job == "A" and b.cur.job == "B", "the old server is remembered")
    check(F.nextLast(b, 1, "B", 3).prev.job == "A", "running Eclipse again keeps it")
end
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
