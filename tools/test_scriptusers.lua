-- Script users test: lua5.4 tools/test_scriptusers.lua PuppyAdmin.lua
-- AK's global user list and rank file, Novoline's tag client rows, the tags shown, the switches.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("-- Script users (`UIAPI.ScriptUsers`", 1, true))
local b = assert(src:find("-- Evade movement (`UIAPI.Evade`", a, true))
local block = src:sub(a, b - 1)

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function signal() local s = {}; function s:Connect() return { Disconnect = function() end } end; return s end

local JOB = "job-here"
local function P(id, name) return { UserId = id, Name = name, DisplayName = name, Character = nil } end
local me, ak1, ak2, nv, both, nobody = P(1, "Me"), P(10, "Akfan"), P(11, "BossMan"), P(20, "Novo"), P(30, "Both"), P(40, "Plain")
local players = { me, ak1, ak2, nv, both, nobody }
local web = {}
local requests = {}
local genv = {}
local Cfg = { scriptUsers = {} }
local H, cmds, cmdDocs, ALIASES = {}, {}, {}, {}
local env = setmetatable({
    UIAPI = { togglePanel = function(k) UIAPI_TOGGLED = k end }, H = H, cmds = cmds, cmdDocs = cmdDocs, ALIASES = ALIASES,
    conns = {}, cleanups = {}, Cfg = Cfg, cfgSave = function() end, plr = me,
    Players = { GetPlayers = function() return players end, PlayerRemoving = signal() },
    game = { JobId = JOB, HttpGet = function(_, url) return web[url] end },
    request = function(o) requests[#requests + 1] = o.Url; if web[o.Url] then return { StatusCode = 200, Body = web[o.Url] } end return { StatusCode = 404 } end,
    HttpService = { JSONDecode = function(_, t) local f = load("return " .. t); if not f then error("bad") end return f() end },
    getgenv = function() return genv end,
    Color3 = { fromRGB = function() return {} end, new = function() return {} end },
    note = function() end, RED = 1, LIGHT = 2,
    task = { spawn = function() end, defer = function() end, wait = function() end },
    Instance = { new = function(c) return { ClassName = c, Destroy = function(self) self.Parent = nil; self.destroyed = true end } end },
    make = function(c, props, parent) local o = { ClassName = c }; for k, v in pairs(props or {}) do o[k] = v end; o.Parent = parent; return o end,
    Vector3 = { new = function(x, y, z) return { X = x, Y = y, Z = z } end }, UDim2 = { fromOffset = function(x, y) return { x, y } end, fromScale = function() return {} end },
    UDim = { new = function() return {} end },
    Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, v) return k .. "." .. v end }) end }),
    CoreGui = { Name = "CoreGui" },
    table = setmetatable({ find = function(t, v) for i, x in ipairs(t) do if x == v then return i end end end }, { __index = table }),
}, { __index = _G })
assert(load(block, "scriptusers", "t", env))()
local S = env.UIAPI.ScriptUsers
check(S.opt("on") and S.opt("ak") and S.opt("tags") and S.opt("novo"), "defaults: on/ak/tags/novo on")
check(not S.opt("novoShield") and S.loadNovo == nil, "loading Novoline's client is off by default, and only exists behind the shield")

-- Novoline troll shield (pure parts: the env's decoder reads Lua-literal tables)
local N = S.Shield
check(N.isTroll('{ type = "command", name = "freeze", payload = { seconds = 10 } }') == true, "a freeze command is a troll")
local okF, nameF = N.isTroll('{ op = "relay", data = { cmd = "flashbang", from = 123 } }')
check(okF and nameF == "flashbang", "a troll nested in a relay envelope (" .. tostring(nameF) .. ")")
check(N.isTroll('{ event = "command_request", data = { name = "newtroll" } }') == true, "an envelope marked as a command blocks even an unknown troll name")
check(N.isTroll('{ command = { name = "x" } }') == true, "a table under a command key blocks")
check(not N.isTroll('{ type = "users", users = { { user_id = 5, name = "flip" } } }'), "a user list with a player named 'flip' passes (name is not a command field)")
check(not N.isTroll('{ type = "active_users", users = { { user_id = 5, job_id = "x" } } }'), "the active-users answer passes")
check(not N.isTroll('{ type = "cooldowns", commands = 3 }'), "cooldown info passes")
check(N.isTroll("COMMAND spasm from 99") == true and not N.isTroll("hello flip"), "plain text: a command word next to a troll name")
check(not N.isTroll("") and not N.isTroll(nil), "empty / nil pass")
local sh = N.shape('{ type = "command", name = "freeze", from = 123456, user = { id = 99, name = "Someone" } }')
check(sh:find("name=freeze", 1, true) and sh:find("from:number", 1, true) and not sh:find("123456", 1, true) and not sh:find("Someone", 1, true),
    "the log shape keeps command names but never ids or player names (" .. sh .. ")")
-- the socket handed to Novoline's client
local function fakeSock()
    local sk = { sent = {}, listeners = {} }
    sk.OnMessage = { Connect = function(_, fn) sk.listeners[#sk.listeners + 1] = fn end }
    sk.OnClose = { tag = "close" }
    function sk:Send(m) self.sent[#self.sent + 1] = m end
    function sk.push(m) for _, fn in ipairs(sk.listeners) do fn(m) end end
    return sk
end
local relays = {}
local realInstance = env.Instance
env.Instance = { new = function(c)
    if c == "BindableEvent" then
        local b = { got = {} }
        b.Event = { Connect = function(_, fn) b.fn = fn end }
        function b:Fire(m) self.got[#self.got + 1] = m; if self.fn then self.fn(m) end end
        relays[#relays + 1] = b
        return b
    end
    return { ClassName = c, Destroy = function(self) self.Parent = nil end }
end }
local sock = fakeSock()
local connect = N.wrapConnect(function() return sock end)
local px = connect("wss://ugh.rawth.net/ws")
local seen = {}
px.OnMessage:Connect(function(m) seen[#seen + 1] = m end)
sock.push('{ type = "active_users", users = {} }')
sock.push('{ type = "command", name = "drunk" }')
check(#seen == 1 and seen[1]:find("active_users", 1, true), "the client gets normal messages, not the troll")
check(N.blocked == 1 and N.last == "drunk", "the troll is counted (" .. N.text() .. ")")
px:Send("hello"); check(sock.sent[1] == "hello", "sending goes to the real socket")
check(px.OnClose.tag == "close", "other events are the real socket's")
local other = fakeSock()
check(N.wrapConnect(function() return other end)("wss://example.com/x") == other, "sockets to other hosts are untouched")
-- HTTP answers
local req = N.wrapRequest(function(o) return { StatusCode = 200, Body = o.Url:find("poll") and '{ type = "command", name = "weed" }' or '{ ok = true }' } end)
check(req({ Url = "https://ugh.rawth.net/poll" }).Body == "{}" and N.blocked == 2, "an HTTP answer carrying a troll is blanked")
check(req({ Url = "https://ugh.rawth.net/users" }).Body == "{ ok = true }", "other HTTP answers pass")
check(req({ Url = "https://example.com/poll" }).Body ~= "{}", "other hosts are untouched")
-- installing on the executor's functions, refusing when Novoline already runs, putting back
local origConnect = function() return fakeSock() end
local origReq = function() return { Body = "" } end
genv.WebSocket = { connect = origConnect }
genv.request = origReq
local okI = N.install()
check(okI and genv.WebSocket.connect ~= origConnect and genv.request ~= origReq and N.installed, "install wraps WebSocket.connect and request")
check(N.install() == true and #N.orig == 2, "installing twice does not wrap twice")
N.uninstall()
check(genv.WebSocket.connect == origConnect and genv.request == origReq and not N.installed, "uninstall puts the originals back")
genv.nametags_client = { get_active_users = function() return {} end }
local okL, whyL = N.install()
check(not okL and whyL:find("rejoin", 1, true) and N.late, "Novoline already running: refuses and says to rejoin, execute Puppy Admin first")
genv.nametags_client = nil; N.late = false
-- the loader only runs behind the shield
genv.WebSocket = nil; genv.request = nil
local loadedBefore = #requests
S.loadShielded()
check(#requests == loadedBefore and not S.loading, "no shield possible (no functions to guard): the client is not loaded")
env.Instance = realInstance

-- pure parts
local here, n = S.parseAk({ servers = { ["123"] = { [JOB] = { 10, "11", 30 }, other = { 99 } }, ["place 456"] = { x = { [77] = true } } } }, JOB)
check(here[10] and here[11] and here[30] and not here[99] and n == 3, "AK's list: the users of this server (" .. tostring(n) .. " servers listed)")
local here2 = S.parseAk({ servers = { p = { [JOB] = { ["12"] = true, ["13"] = true } } } }, JOB)
check(here2[12] and here2[13], "AK's list as a set of ids")
check(S.parseAk({ nope = 1 }, JOB) == nil and S.parseAk(nil, JOB) == nil, "a broken answer is not an empty server")
local order = S.parseOrder('local d = { tagOrder = { "OWNER", \'STAFF\', "VIP" }, RankData = { OWNER = { emoji = "x" } } } return d')
check(order[1] == "OWNER" and order[2] == "STAFF" and order[3] == "VIP" and #order == 3, "rank order read from the text, not run")
local ranks = S.parseRanks({ VIP = { "BossMan", "akfan" }, OWNER = { "bossman" }, ZETA = { "Other" } }, order)
check(ranks.bossman == "OWNER" and ranks.akfan == "VIP" and ranks.other == "ZETA", "highest rank wins, names lower-cased")
local rows = S.parseNovo({ { user_id = 20, job_id = JOB }, { user_id = "30", job_id = JOB, tag = "Cool" }, { user_id = 50, job_id = "elsewhere" } }, JOB)
check(rows[20] and rows[30] and not rows[50], "Novoline rows: only this server")

-- fetching AK through fakes
local function lua(t) return t end
web[S.AK_USERS] = '{ servers = { ["1"] = { ["' .. JOB .. '"] = { 10, 11, 30 } } } }'
web[S.AK_TAGS] = '{ OWNER = { "bossman" } }'
web[S.AK_DATA] = 'return { tagOrder = { "OWNER" } }'
S.refreshAk()
check(S.ak[10] and S.ak[11] and S.status.ak:find("3 here", 1, true), "AK users here: " .. S.status.ak)
check(S.akRanks.bossman == "OWNER", "AK ranks loaded")
for _, u in ipairs(requests) do check(not tostring(u):find("rawth", 1, true), "nothing downloads Novoline's client (" .. tostring(u) .. ")") end
web[S.AK_USERS] = nil
S.refreshAk()
check(S.status.ak:find("could not read", 1, true) and S.ak[10], "AK down: says so, keeps the last list")

-- Novoline: no client -> nothing; a running client -> its users
S.refreshNovo()
check(next(S.novo) == nil and S.status.novo:find("not running", 1, true), "no Novoline client: says to run Novoline or load it")
genv.nametags_client = { get_active_users = function(all) return { { user_id = 20, job_id = JOB }, { user_id = 30, job_id = JOB, tag = "Cool" }, { user_id = 1, job_id = JOB } } end }
S.refreshNovo()
check(S.novo[20] and S.novo[30] and not S.novo[1], "Novoline users from its running client, not yourself")

-- labels
local l = S.labels(ak2)
check(#l == 1 and l[1].kind == "ak" and l[1].text == "OWNER", "AK rank as the tag")
l = S.labels(ak1)
check(l[1].text == "AK USER", "AK user without a rank: AK USER")
l = S.labels(both)
check(#l == 2 and l[1].text == "AK USER" and l[2].text == "Cool", "both scripts: two tags (Novoline's own tag text when it has one)")
check(#S.labels(nobody) == 0 and S.labels(nv)[1].text == "NOVOLINE", "plain player: none; Novoline: NOVOLINE")

-- tags above heads
local head = { Name = "Head" }
ak2.Character = { FindFirstChild = function(_, n) if n == "Head" then return head end end }
S.paintTag(ak2)
local t = S.tags[11]
check(t and t.gui.Adornee == head and t.gui.Parent and t.gui.Parent.Name == "CoreGui" and t.gui.Name == "PuppyScriptTag", "a tag on the head")
S.paintTag(ak2)
check(S.tags[11] == t, "painting again keeps the same tag")
Cfg.scriptUsers.tags = false
S.paintTag(ak2)
check(S.tags[11] == nil and t.gui.destroyed, "tags off: removed")
Cfg.scriptUsers.tags = nil

-- switches
S.set("ak", false)
S.refreshAk()
check(next(S.ak) == nil and S.status.ak == "off", "AK off: list cleared")
check(type(H.scriptusers) == "function" and ALIASES.admincheck == "scriptusers" and cmdDocs.scriptusers, "command scriptusers (alias admincheck)")

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
