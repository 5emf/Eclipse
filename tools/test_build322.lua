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
    MC.mute(true); check(closed and not mic.Muted and mic.Active, "self mute closes the voice switch and touches nothing else")
    closed, mic.Active = false, true; tick(); check(not closed and mic.Active and not mic.Muted, "Roblox's own mic button opens it again in toggle mode, nothing stays muted")
    MC.setMode("talk"); check(closed and not mic.Muted, "push to talk starts closed")
    UIS.InputBegan:fire(key("V")); check(not closed, "held: open")
    UIS.InputEnded:fire(key("V")); check(not closed, "a short tail after letting go")
    delayed[#delayed](); check(closed, "then closed")
    UIS.InputBegan:fire(key("V")); UIS.WindowFocusReleased:fire(); delayed[#delayed](); check(closed, "losing the window closes it")
    UIS.InputBegan:fire(key("V")); UIS.InputEnded:fire(key("V")); UIS.InputBegan:fire(key("V")); delayed[#delayed](); check(not closed, "pressing again during the tail keeps it open")
    UIS.InputEnded:fire(key("V")); delayed[#delayed]()
    closed = false; tick(); check(closed, "something else opening the switch is closed again")
    publishes, closed = false, false; tick(); tick(); tick(); check(mic.Muted, "a switch that will not close: the mic device is muted instead")
    publishes = true; closed = true; tick(); check(not mic.Muted, "and given back once the switch is closed")
    publishes, closed = false, false; tick(); tick(); tick(); MC.unstick(); check(not mic.Muted, "anti VC ban takes our device mute off before it looks"); publishes = true; tick()
    MC.setMode("mute"); check(not closed, "push to mute starts open")
    UIS.InputBegan:fire(key("V")); check(closed, "held: closed"); UIS.InputEnded:fire(key("V")); check(not closed, "open again")
    MC.setMode("toggle"); VCB.state = "idle"
    -- push to talk on while the bypass works: the mic must stay open; then it starts and STAYS muted
    MC.setMode("talk"); VCB.state = "running"; closed, mic.Muted = false, false; tick(); tick()
    check(not closed and not mic.Muted, "Eclipse leaves the mic alone while the bypass is working")
    MC.setMode("toggle"); VCB.state = "active"; VCB.applyPaused(true); tick(); tick(); check(closed and not mic.Muted and MC.muted(), "after activating you stay muted")
    MC.setMode("mute"); VCB.applyPaused(true); UIS.InputBegan:fire(key("V")); check(not closed, "push to mute: the first press opens a hand-made mute"); UIS.InputEnded:fire(key("V")); MC.setMode("toggle")
    VCB.state = "active"; VCB.applyPaused(true); check(closed and VCB.muted, "anti VC ban: starts muted")
    closed = false; tick(); check(closed, "and holds it when something else opens the voice switch")
    MC.setDeaf(true); check(muted[2], "mute everyone"); MC.setDeaf(false); check(not muted[2], "and back")
    VCB.state = "idle"; MC.setMode("talk"); for _, f in ipairs(cleanups) do f() end; check(closed, "closing Eclipse never leaves the mic open")
    check(MC.smooth(0, 1) > 0.7 and MC.smooth(1, 0) == 0.8 and MC.smooth(0.5, 0 / 0) == 0.4, "level: quick up, slow down, no NaN")
end

-- unmuting after the bypass against four kinds of Roblox, on a small scheduler with real waits ---------------------
do
    local function world(kind)
        local W = { closed = true, active = false, t = 0, jobs = {}, notes = {}, presses = 0, talking = true }
        local d = setmetatable({ Muted = false, Parent = { ClassName = "Player" } }, { __index = function(_, k) if k == "Active" then return W.active end end,
            __newindex = function(o, k, v)
                if k ~= "Active" then rawset(o, k, v); return end
                W.active = v
                if v and kind == "roblox" and not W.server then W.revert = W.t + 0.1 end -- set only on this PC: undone, switch too
            end })
        local function sounding() return W.talking and not W.closed and (kind == "old" or W.active) end
        local remote = { Parent = true, FireServer = function(_, v) W.fired = (W.fired or 0) + 1; W.server = v; if kind == "roblox" or kind == "manager" then W.answer, W.say = W.t + 0.1, v end end }
        local internal = { VoiceChatState = { Name = "Joined" }, IsPublishPaused = function() return W.closed end, PublishPause = function(_, v)
            if kind == "locked" and not v then W.closed = false; W.revert = W.t + 0.2; return end
            W.closed = v
        end }
        local hit = { Name = "IconHitArea_toggle_mic_mute", Activated = {}, IsA = function() return true end }
        local pic = { Image = "rbxasset://x/MicLight/Muted.png" }
        W.pic = pic
        local toggle = { Parent = true, Visible = true, GetDescendants = function() return { hit } end,
            FindFirstChild = function(_, n) return n == "IntegrationIcon" and { FindFirstChild = function() return pic end } or nil end }
        W.manager = false -- what Roblox's voice manager believes: is the mic open?
        local HB = signal()
        local function thread(f, ...)
            local co = coroutine.create(f)
            local ok, n = coroutine.resume(co, ...)
            assert(ok, n)
            if coroutine.status(co) ~= "dead" then W.jobs[#W.jobs + 1] = { W.t + (n or 0), co } end
        end
        local env = setmetatable({ typeof = type, UIAPI = { isAltClient = function() return true end, lowEnd = function() return false end },
            VCB = { state = "active", step = "", listeners = {}, micToggle = toggle, LOG = "" }, conns = {}, cleanups = {}, genv = {}, Pup = {}, H = {}, cmds = {}, cmdDocs = {}, ALIASES = {},
            Cfg = { micMode = "toggle", micKey = "V", micPill = {}, micIcons = false }, cfgSave = function() end, UserInputService = inputs(), RunService = { Heartbeat = HB },
            plr = { UserId = 1, FindFirstChildWhichIsA = function() return kind ~= "old" and d or nil end }, Players = { GetPlayers = function() return {} end }, Mute = { players = {} }, Hide = { map = {} },
            Enum = EnumS, os = { clock = function() return W.t end }, math = math2, table = table2, game = { GetService = function(_, n) if n == "RobloxReplicatedStorage" then return { FindFirstChild = function(_, x) return x == "SetUserActive" and kind ~= "old" and remote or nil end } end if n == "VoiceChatService" then return { UseNewAudioApi = kind ~= "old", IsVoiceEnabledForUserIdAsync = function() return W.allowed ~= false end } end return internal end },
            make = function(c, p, parent)
                local o = { Parent = parent or true, InputBegan = signal(), MouseButton1Click = signal(), SetAttribute = function() end, Position = { X = { Offset = 0, Scale = 0 }, Y = { Offset = 0, Scale = 0 } } }
                function o:Destroy() self.Parent = nil end
                if c == "AudioAnalyzer" then setmetatable(o, { __index = function(_, k) if k == "PeakLevel" then return sounding() and 0.02 or 0 end end }) end
                return o
            end, label = function() return { SetAttribute = function() end } end, corner = function() end, stroke = function() return {} end, parentGui = function() end, PAL = {},
            UDim2 = { new = function() end, fromOffset = function() end, fromScale = function() end }, Vector2 = { new = function() end }, Color3 = { fromRGB = function() end }, note = function(_, m) W.notes[#W.notes + 1] = m end, LIGHT = 1, RED = 2,
            firesignal = function() if kind == "manager" then W.presses = W.presses + 1; W.manager = not W.manager; W.pic.Image = "rbxasset://x/MicLight/" .. (W.manager and "Unmuted0.png" or "Muted.png") end end,
            task = { spawn = thread, defer = function(f) f() end, delay = function() end, wait = function(n) return coroutine.yield(n) end } }, { __index = _G })
        assert(load(slice("-- BEGIN ECLIPSE MIC\n", "-- END ECLIPSE MIC"), "mic", "t", env))()
        W.internal = internal
        W.MC, W.env, W.toggle = env.UIAPI.Mic, env, toggle
        function W.run(sec)
            for _ = 1, math.floor(sec * 20) do
                W.t = W.t + 0.05
                if W.answer and W.t >= W.answer then W.answer, W.active = nil, W.say end
                if kind == "manager" and W.active ~= W.manager then W.active, W.server, W.closed = W.manager, W.manager, not W.manager end -- it enforces its own idea
                if W.revert and W.t >= W.revert then W.revert, W.closed, W.active = nil, true, false end
                for i = #W.jobs, 1, -1 do
                    local j = W.jobs[i]
                    if W.t >= j[1] then
                        table.remove(W.jobs, i)
                        local ok, n = coroutine.resume(j[2]); assert(ok, n)
                        if coroutine.status(j[2]) ~= "dead" then W.jobs[#W.jobs + 1] = { W.t + (n or 0), j[2] } end
                    end
                end
                HB:fire()
            end
        end
        function W.sounding() return sounding() end
        return W
    end
    local A = world("roblox"); A.MC.mute(true); A.run(1); check(A.closed and A.server == false, "muted: switch closed and the server told")
    A.MC.mute(false); check(not A.closed and A.server == true, "unmute acts at once"); A.run(3)
    check(A.sounding() and A.MC.way == 1 and not A.MC.unsure and #A.notes == 0, "Roblox as its server script works: switch + SetUserActive, first try")
    A.talking = false; A.MC.mute(true); A.run(1); A.MC.mute(false); A.run(4); check(not A.closed and A.active and A.MC.way == 1 and #A.notes == 0, "being quiet changes nothing")
    local fired = A.fired; A.run(10); check(A.fired == fired, "and nothing is sent over and over")
    A.active = false; A.run(4); check(A.active, "recording dropped: asked for again")
    local F = world("manager"); F.manager = true; F.pic.Image = "rbxasset://x/MicLight/Unmuted0.png"; F.active = true; F.closed = false
    F.MC.mute(true); F.run(1); check(F.closed and not F.active and F.presses == 1, "a Roblox voice manager with its own mind: muting presses its button once")
    F.run(3); check(F.closed and F.presses == 1, "and it stays muted")
    F.MC.mute(false); F.run(3); check(F.sounding() and F.presses == 2 and F.MC.way == 1, "unmuting too, and it stays open")
    -- Eclipse's voice display without anti VC ban: Roblox's button stays in charge and follows
    local G = world("manager"); G.env.VCB.state = "idle"; G.env.UIAPI.isAltClient = function() return false end; G.manager = true; G.pic.Image = "rbxasset://x/MicLight/Unmuted0.png"; G.active = true; G.closed = false
    G.run(1); check(not G.MC.pill, "no mic button of its own by default")
    G.env.Cfg.micUi = true; G.run(1); check(G.MC.pill and not G.MC.muted() and G.toggle.Visible, "always show: the button is there, Roblox's stays")
    check((G.MC.pillLevel or 0) > 0.01, "the line shows your level")
    G.MC.press(); G.run(2); check(G.closed and not G.active and G.presses == 1 and G.MC.muted(), "muted through Roblox's own button")
    G.MC.press(); G.run(2); check(G.sounding() and G.presses == 2 and not G.MC.muted(), "and open again")
    G.MC.setDeafened(true); G.run(1); check(G.closed and G.MC.deaf and G.MC.buttonText():find("Deafened", 1, true), "deafen: mic closed, everyone muted")
    G.MC.setDeafened(false); G.run(1); check(G.sounding() and not G.MC.deaf, "undeafen: the mic is open as before")
    G.MC.mute(true); G.run(1); G.MC.setDeafened(true); G.run(1); G.MC.setDeafened(false); G.run(1); check(G.closed and not G.MC.deaf, "it was muted before: stays muted")
    G.MC.setDeafened(true); G.run(1); G.MC.mute(false); G.run(1); check(G.sounding() and not G.MC.deaf and not G.MC.deafMic, "unmuting ends it")
    local B = world("active"); B.MC.mute(false); B.run(6); check(B.sounding() and B.MC.way == 2, "a mic that must also be set here: the second way (" .. tostring(B.MC.way) .. ")")
    local C = world("old"); C.MC.mute(false); C.run(8); check(not C.closed and C.MC.way == 1 and not C.MC.unsure and #C.notes == 0 and C.MC.told == "not needed (older voice)", "older voice: the switch is the mic, no false alarm")
    C.allowed = false; C.internal.VoiceChatState = { Name = "Ended" }; C.run(2)
    check(#C.notes == 1 and C.notes[1]:find("may not use voice", 1, true) and C.MC.allowed == false, "voice suspended: said once, with the reason")
    C.MC.mute(true); C.MC.mute(false); C.run(5); check(#C.notes == 1 and not C.MC.opening, "and no more tries while voice is off")
    C.internal.VoiceChatState = { Name = "Joined" }; C.run(1); check(C.MC.toldOffline == nil, "back after voice joins again")
    local D = world("locked"); D.toggle.Visible = false; D.MC.mute(false); D.run(12)
    check(D.MC.handedOver and D.toggle.Visible and #D.notes == 1, "nothing works: Roblox's own button is back, with one note")
    local before = #D.MC.events; D.run(5); check(#D.MC.events - before <= 2, "and Eclipse stops fighting it")
    D.MC.mute(true); D.run(1); check(D.closed, "a mute works even then")
    D.env.isfile = nil; check(table.concat(D.MC.report(), "\n"):find("SetUserActive remote: found", 1, true), "the function scan runs"); check(table.concat(D.MC.report(), "\n"):find("GIVEN BACK", 1, true), "the report tells")
    local E = world("roblox"); E.MC.mute(true); E.run(1); E.closed = false; E.run(0.2); check(E.closed, "muted: an opened switch is closed within 0.2 s")
end

-- icons above heads: the real step on stand-in players, mic devices and meters ----------------------------------
do
    local UIS, HB, ev, joined = inputs(), signal(), signal(), signal()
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
    local function vec(x, y, z)
        return setmetatable({ X = x, Y = y, Z = z, Magnitude = 10 }, { __add = function(a) return a end, __sub = function(a) return a end })
    end
    local function person(id, dev)
        local root = { Parent = "char", Position = vec(id * 100, 100, 5) }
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
        Cfg = Cfg, typeof = type, cfgSave = function() end, H = H, cmds = {}, cmdDocs = {}, ALIASES = {}, genv = {}, Pup = {},
        UserInputService = UIS, RunService = { Heartbeat = HB }, plr = plr, Enum = EnumS, os = os2, math = math2, table = table2,
        workspace = { CurrentCamera = { CFrame = { Position = vec(0, 0, 0) }, WorldToScreenPoint = function(_, p) return p, true end } },
        SETTINGS = { Auras = { assetBase = "r/" } }, urlImageAsset = function(u) return "own:" .. u end, readfile = function() return "log" end,
        Players = { GetPlayers = function() return people end, PlayerAdded = joined, GetPlayerByUserId = function(_, id) for _, q in ipairs(people) do if q.UserId == id then return q end end end },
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
    check(not MC.iconError and MC.items[2] and MC.items[2].gui.Parent == "CoreGui" and MC.items[2].gui.Adornee == bob.root, "an icon is ready over each player (" .. tostring(MC.iconError) .. ")")
    local it, m = MC.items[2], MC.meters[2]
    check(m.analyzer.Parent == d2 and m.wire.SourceInstance == d2 and m.wire.TargetInstance == m.analyzer and d2.Muted == false, "the meter is wired to their mic, which stays open")
    check(it.gui.Enabled and it.look == "idle" and MC.items[1] and MC.items[1].gui.Enabled and not MC.items[3].gui.Enabled, "bypass on: a quiet player in voice and you keep an icon, someone without voice has none")
    m.analyzer.PeakLevel = 0.2; tick()
    check(it.gui.Enabled == true and it.pic.Image == "own:r/assets/voice/mic_v1.png", "talking: shown with Eclipse's own picture")
    m.analyzer.PeakLevel = 0; for _ = 1, 40 do tick() end; check(it.gui.Enabled and it.look == "idle", "quiet again: still there to click")
    d2.Active = false; tick(); check(it.look == "closed" and it.pic.Image:find("mic_off", 1, true), "someone who muted themselves shows the crossed-out mic"); d2.Active = true; tick()
    it.chip.MouseButton1Click:fire(); tick(); check(muted[2] and it.gui.Enabled and it.pic.Image == "own:r/assets/voice/mic_off_v1.png", "a click mutes them and shows the crossed-out mic")
    ev:fire(nil, nil, { { userId = 3, isSignalActive = true, isMuted = false } }); tick(); check(MC.items[3].gui.Enabled, "older voice without a mic device: the talking flag is used")
    ev:fire(nil, nil, { { userId = 3, isSignalActive = false } }); for _ = 1, 40 do tick() end; check(MC.items[3].look == "idle", "and rests")
    MC.setDeaf(true); local late = person(9, nil); people[#people + 1] = late; joined:fire(late); check(muted[9], "someone joining while everyone is muted is muted at once"); MC.setDeaf(false); check(not muted[9], "and heard again after")
    -- clicks by position, when the icon's own button does not get them (or a nametag lies over it)
    do
        tick()
        local function click(x, y, taken, upX)
            clock = clock + 1
            UIS.InputBegan:fire({ UserInputType = "UserInputType.MouseButton1", KeyCode = { Name = "" }, Position = { X = x, Y = y } }, taken)
            UIS.InputEnded:fire({ UserInputType = "UserInputType.MouseButton1", KeyCode = { Name = "" }, Position = { X = upX or x, Y = y } })
        end
        local was = muted[2]
        click(205, 100); check(muted[2] ~= was, "a click at the icon's place counts")
        it.chip.MouseButton1Click:fire(); check(muted[2] ~= was, "the same click from the button is not counted twice")
        click(205, 100); check(muted[2] == was, "and back")
        click(205, 100, true); click(300, 100); click(205, 100, false, 300); check(muted[2] == was, "not under a window, beside it, or let go elsewhere")
        MC.pointer = { X = 200, Y = 100 }; check(MC.iconUnder(nil) == 2, "a nametag can ask for the icon under the pointer")
        local mine = MC.base; click(100, 100); check(MC.base ~= mine and muted[1] == nil, "your own icon switches your mic")
        check(MC.pick({ { uid = 1, x = 0, y = 0, depth = 9 }, { uid = 2, x = 0, y = 0, depth = 3 } }, 1, 1, 16) == 2, "two on one spot: the nearer player")
        if muted[2] then click(205, 100) end
        MC.setDeaf(true); check(muted[2], "everyone muted"); click(205, 100); tick(); tick(); check(not muted[2], "one unmuted by a click stays unmuted"); MC.setDeaf(false)
    end
    people = { plr, old }; tick(); check(it.gui.dead and m.analyzer.dead and not MC.items[2], "someone leaving takes their icon along")
    check(table.concat(MC.report(), "\n"):find("Player 2: device none", 1, true), "the voice report builds")
    VCB.state = "idle"; Cfg.micUi = true; tick(); check(next(MC.items), "icons without the bypass when always shown"); Cfg.micUi = false; tick(); check(not next(MC.items) and not next(MC.meters), "off with the bypass")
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
