-- Anti VC ban (VCB) against fake voice services, CoreGui and getconnections.
-- lua5.4 tools/test_vcb.lua Eclipse.lua
local path = arg[1] or "Eclipse.lua"
local src = assert(io.open(path)):read("a")
local a = src:find("local VCB = { state", 1, true)
local b = src:find("-- Commands (terminal and chat share this table)", a, true)
assert(a and b, "VCB block not found")
local block = src:sub(a, b - 1):gsub("\nlocal VCB =", "\nVCB =")
block = block:gsub("^local VCB =", "VCB =")

local fails = 0
local function check(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end

-- fakes ------------------------------------------------------------------
local files, notes = {}, {}
local function node(name, class, kids)
    local n = { Name = name, ClassName = class or "Frame", kids = kids or {}, Parent = true,
        AbsolutePosition = { X = 200, Y = 4 }, Visible = true }
    function n:IsA(c) return c == "GuiObject" or c == self.ClassName end
    function n:GetDescendants()
        local out = {}
        local function walk(x) for _, k in ipairs(x.kids) do out[#out + 1] = k; walk(k) end end
        walk(self); return out
    end
    function n:FindFirstChild(nm, rec)
        for _, k in ipairs(self:GetDescendants()) do
            if k.Name == nm and (rec or self.kids[1] == k or true) then return k end
        end
    end
    return n
end

local function setup(opts)
    files, notes = {}, {}
    local disabled = {}
    local conns = {}
    for i = 1, opts.handlers do
        conns[i] = { Function = function() end, Disable = function() disabled[i] = true end, Enable = function() disabled[i] = nil end,
            Fire = function(_, a, b) if opts.onFire then opts.onFire(i, a.Name, b.Name) end end }
    end
    local paused = true
    local icon = node("1", "ImageLabel"); icon.Image = "rbxasset://textures/ui/VoiceChat/MicLight/Muted.png"
    local core = node("CoreGui")
    if opts.topbar then
        local holder = node("IntegrationIcon", "Frame", { icon })
        core.kids = { node("toggle_mic_mute", "Frame", { node("IntegrationIconFrame", "Frame", { holder }) }),
            node("RedVoiceDot", "Frame") }
    end
    local stateChanged = { Connect = function() return { Disconnect = function() end } end }
    local vi = { StateChanged = stateChanged }
    function vi:IsPublishPaused() return paused end
    function vi:PublishPause(v) paused = v end
    local vs = { joinVoice = function() if opts.onJoin then opts.onJoin(disabled) end end, leaveVoice = function() end }
    local services = { VoiceChatService = vs, VoiceChatInternal = vi, CoreGui = core }
    local env = setmetatable({}, { __index = _G })
    env.game = { GetService = function(_, n) return services[n] end }
    env.cloneref = nil
    env.getconnections = function(sig) assert(sig == stateChanged); return conns end
    if opts.noGc then env.getconnections = nil end
    env.isfolder = function() return true end
    env.makefolder = function() end
    env.isfile = function(f) return files[f] ~= nil end
    env.writefile = function(f, t) files[f] = t end
    env.readfile = function(f) return files[f] end
    env.appendfile = function(f, t) files[f] = files[f] .. t end
    env.SCRIPT_BUILD = "test"
    env.LIGHT, env.RED = "light", "red"
    env.note = function(t, m, c) notes[#notes + 1] = { m, c } end
    env.cleanups = {}
    env.genv = { EclipseVCB = opts.already }
    env.plr = {}
    env.UIAPI = { Mic = { device = function() return opts.device end } }
    env.game.JobId = "job"
    env.parentGui = function() end
    env.make = function(class, props, parent)
        local o = props or {}
        o.MouseButton1Click = { Connect = function() end }
        return o
    end
    env.Instance = { new = function() return {} end }
    env.Enum = { VoiceChatState = { Ended = { Name = "Ended" }, Joining = { Name = "Joining" }, Joined = { Name = "Joined" } }, ZIndexBehavior = { Sibling = 1 }, ScaleType = { Fit = 1 } }
    env.UDim2 = { fromOffset = function() return {} end, new = function() return {} end, fromScale = function() return {} end }
    env.debug = { info = function() return "CoreGui.RobloxGui.Modules.VoiceChat.Fake" end }
    -- task: run spawned functions at once; wait advances a clock and flips the mic open
    local clock = 0
    env.task = {
        spawn = function(f, ...) f(...) end,
        wait = function(t)
            clock = clock + (t or 0)
            if clock >= (opts.openAt or 3) then
                if opts.topbar then icon.Image = "rbxasset://textures/ui/VoiceChat/MicLight/Unmuted0.png" end
                if opts.publishOpens ~= false then paused = false end
            end
        end,
    }
    env.table = table; env.os = os
    local fn = assert(load(block, "vcb", "t", env))
    fn()
    return env, disabled
end

local function lastNote() return notes[#notes] and notes[#notes][1] or "" end
local LOG = "Eclipse/vcb_log.txt"

-- 1: top bar present, 9 handlers -> handlers 7..9 disabled, active
do
    local env, dis = setup({ topbar = true, handlers = 9 })
    env.VCB.run()
    check(env.VCB.state == "active", "topbar run active (got " .. tostring(env.VCB.state) .. " / " .. lastNote() .. ")")
    check(not dis[1] and not dis[6] and dis[7] and dis[8] and dis[9], "handlers 7-9 disabled, 1-6 kept")
    check(env.VCB.muted == true and env.genv.EclipseVCB == "job", "starts muted, remembered for this server")
    check(files[LOG]:find("told by the top bar icon", 1, true), "log: icon unmute")
    check(files[LOG]:find("#7 DISABLED CoreGui.RobloxGui", 1, true), "log: handler source")
    check(files[LOG]:find("StateChanged handlers: 9", 1, true), "log: count")
end

-- 2: no top bar mic (renamed by Roblox) -> falls back to IsPublishPaused, still active
do
    local env, dis = setup({ topbar = false, handlers = 8 })
    env.VCB.run()
    check(env.VCB.state == "active", "no topbar: active via publish state (" .. lastNote() .. ")")
    check(files[LOG]:find("toggle_mic_mute MISSING", 1, true), "log: missing mic node")
    check(files[LOG]:find("told by the voice switch", 1, true), "log: publish fallback")
    check(dis[7] and dis[8], "no topbar: handlers disabled")
end

-- 3: no top bar and the mic never opens -> clear failure text + log
do
    local env = setup({ topbar = false, handlers = 8, publishOpens = false })
    env.VCB.run()
    check(env.VCB.state == "idle", "never open: idle")
    check(lastNote():find("never saw your mic open", 1, true), "never open: says why (" .. lastNote() .. ")")
    check(lastNote():find("vcb_log.txt", 1, true), "never open: points at the log")
    check(files[LOG]:find("FAILED", 1, true), "log: FAILED line")
end

-- 4: no handlers at all -> warned
do
    local env = setup({ topbar = true, handlers = 0 })
    env.VCB.run()
    check(env.VCB.state == "idle" and env.genv.EclipseVCB == nil and lastNote():find("does not work in this game", 1, true), "nothing to switch off: not called active (" .. lastNote() .. ")")
    env = setup({ topbar = true, handlers = 6 }); env.VCB.run()
    check(env.VCB.state == "idle", "six handlers (the owner's fifth report): the same")
end

-- 5: no getconnections
do
    local env = setup({ topbar = true, handlers = 9, noGc = true })
    env.VCB.run()
    check(files[LOG]:find("no getconnections", 1, true) and env.VCB.state == "idle", "no getconnections logged, not active")
end

-- Roblox's own voice handler hears about the rejoin, then is quiet again
do
    local told, joins, dev = {}, 0, { Muted = false, Active = false }
    local env, dis = setup({ topbar = true, handlers = 7, device = dev, onJoin = function() joins = joins + 1 end,
        onFire = function(i, a, b) told[#told + 1] = i .. a .. b; if b == "Joined" then dev.Active = true end end })
    env.VCB.run()
    check(table.concat(told, " ") == "7EndedJoining 7JoiningJoined", "only the quiet handler is told: " .. table.concat(told, " "))
    check(joins == 1 and env.VCB.micCame == true and dis[7] and env.VCB.state == "active", "the mic is back, one join, handler quiet again")
    -- an executor whose Fire does nothing: a second join with the handler on
    joins, dev.Active = 0, false
    local seenOn
    env, dis = setup({ topbar = true, handlers = 7, device = dev, onJoin = function(d) joins = joins + 1; if joins == 2 then seenOn = not d[7]; dev.Active = true end end })
    env.VCB.run()
    check(joins == 2 and seenOn and dis[7] and env.VCB.micCame == true, "otherwise it joins once more with the handler on, then quiet")
end

-- the mic signs: any clear one counts, a muted or unknown one never does
do
    local V = setup({ handlers = 1 }).VCB
    local on, off = "rbxasset://textures/ui/VoiceChat/MicLight/Unmuted0.png", "rbxasset://textures/ui/VoiceChat/MicLight/Muted.png"
    check(V.openSign({ icon = on, paused = true }) and V.openSign({ icon = on, muted = true, paused = true }), "Unmuted0.png is an open mic")
    check(not V.openSign({ icon = "rbxasset://textures/ui/VoiceChat/MicLight/Connecting.png" }), "still connecting")
    check(V.openSign({ icon = "rbxasset://textures/ui/VoiceChat/MicLight/Talking0.png", paused = true }), "icon open")
    check(not V.openSign({ icon = off, muted = true, paused = true }) and not V.openSign({}) and not V.openSign({ icon = "" }), "muted or nothing to read")
    check(V.openSign({ icon = off, muted = false, paused = false }), "a stale muted icon does not hide an open mic")
    check(V.openSign({ muted = false, active = true }) and not V.openSign({ muted = false, active = false }), "the device alone")
    check(not V.openSign({ muted = false, active = true, paused = true }) and not V.openSign({ muted = true, paused = false }), "closed in either place = closed")
end

-- Continue works when nothing can be read; the mute comes after "active"
do
    local env = setup({ handlers = 7, publishOpens = false })
    local V, order = env.VCB, {}
    V.applyPaused = function(v) order[#order + 1] = V.state .. ":" .. tostring(v) end
    local wait0 = env.task.wait
    env.task.wait = function(n) if V.waiting then V.run() end; return wait0(n) end
    V.run()
    check(V.state == "active", "Continue goes on (" .. lastNote() .. ")")
    check(order[1] == "active:true", "muted while already active, so the mute holds")
end

-- pure plan
do
    local env = setup({ topbar = true, handlers = 1 })
    local p = env.VCB.handlerPlan(9)
    check(#p == 3 and p[1] == 7 and p[3] == 9 and #env.VCB.handlerPlan(6) == 0, "plan: from the 7th on")
    check(not src:find("internal.StateChanged:Connect", 1, true) and not src:find("vci.StateChanged", 1, true) and not src:find('"ParticipantsStateChanged", "StateChanged"', 1, true), "Eclipse adds no handler of its own to that list")
    check(setup({ handlers = 1, already = "job" }).VCB.state == "active", "a re-executed Eclipse in the same server is already active")
    check(setup({ handlers = 1, already = "other" }).VCB.state == "idle", "a new server is not")
end

if fails == 0 then print("vcb: ALL OK") else print(fails .. " failure(s)"); os.exit(1) end
