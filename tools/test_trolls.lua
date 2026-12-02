-- Trolls bridge test: lua5.4 tools/test_trolls.lua PuppyAdmin.lua
-- Driving Novoline's Plus module / tag client: routing, the Plus paywall, cooldowns, non-Novoline
-- targets, the command forms.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("-- Trolls on Novoline users (`UIAPI.Trolls`", 1, true))
local b = assert(src:find("-- Menu sounds (`UIAPI.MenuSound`", a, true))
local block = src:sub(a, b - 1)

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

local me = { UserId = 1, Name = "Me", DisplayName = "Me" }
local victim = { UserId = 20, Name = "NovoGuy", DisplayName = "Novo Guy" }
local plain = { UserId = 40, Name = "Plain", DisplayName = "Plain" }
local players = { me, victim, plain }
local notes = {}
-- a fake Novoline Plus module + client
local sent = {}
local plus = {
    canUse = true, cd = {},
    cmds = {},
}
plus.client = function() return { can_use_commands = function() return plus.canUse end, cooldowns = plus.cd } end
plus.canFire = function(name) return plus.canUse and (tonumber(plus.cd[name]) or 0) <= 0 and (tonumber(plus.cd.global) or 0) <= 0 end
plus.cdLeft = function(name) return name == "global" and (tonumber(plus.cd.global) or 0) or (tonumber(plus.cd[name]) or 0) end
plus.fire = function(uid, name, payload) sent[#sent + 1] = { uid = uid, name = name, payload = payload } end
local genv = {}
local Cfg = { trollFreeze = 10 }
local H, cmds, cmdDocs, ALIASES = {}, {}, {}, {}
local ScriptUsers = { novo = { [20] = { user_id = 20 } }, novoClient = function() return genv.nametags_client end }
local env = setmetatable({
    UIAPI = { ScriptUsers = ScriptUsers, togglePanel = function(k) TOGGLED = k end }, H = H, cmds = cmds, cmdDocs = cmdDocs, ALIASES = ALIASES,
    plr = me, Players = { GetPlayers = function() return players end },
    getgenv = function() return genv end, note = function(_, m) notes[#notes + 1] = m end, RED = 1, LIGHT = 2,
    Cfg = Cfg, cfgSave = function() end,
    resolveTargets = function(t) t = tostring(t or ""); if t == "" then return {} end
        for _, p in ipairs(players) do if p.Name:lower() == t:lower() then return { p } end end return {} end,
    math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
    table = setmetatable({}, { __index = table }),
}, { __index = _G })
assert(load(block, "trolls", "t", env))()
local T = env.UIAPI.Trolls

check(#T.CMDS == 8 and T.byName("freeze").name == "freeze" and T.byName("Flashbang").name == "flashbang" and not T.byName("bang"), "the 8 Novoline trolls")
check(T.payload("freeze").seconds == 10 and next(T.payload("flip")) == nil, "freeze carries seconds, others are empty")

-- no client at all
check(T.blocked():find("client isn't running", 1, true), "no Novoline: says to run it / load the client")
local ok, why = T.send(20, "freeze")
check(not ok and why:find("client isn't running", 1, true), "cannot send without Novoline")

-- Novoline running (its Plus module on getgenv)
genv._nv_plus = plus
genv.nametags_client = { send_command_request = function() end, can_use_commands = function() return plus.canUse end, cooldowns = plus.cd }
check(T.blocked() == nil, "ready when Novoline Plus is available")
ok = T.send(20, "freeze")
check(ok and #sent == 1 and sent[1].uid == 20 and sent[1].name == "freeze" and sent[1].payload.seconds == 10, "freeze sent through Novoline's fire()")
ok = T.send(20, "flip")
check(ok and sent[2].name == "flip", "flip sent")

-- a non-Novoline player cannot be targeted
ok, why = T.send(40, "freeze")
check(not ok and why:find("not showing as a Novoline user", 1, true), "non-Novoline player refused")
ok, why = T.send(1, "freeze")
check(not ok and why:find("you", 1, true), "cannot troll yourself")

-- the Plus paywall
plus.canUse = false
check(T.blocked():find("Novoline Plus", 1, true), "no Plus: says it is Novoline's paywall")
ok, why = T.send(20, "weed")
check(not ok and why:find("Plus", 1, true), "send refused without Plus")
plus.canUse = true

-- cooldown
plus.cd.weed = 2.5
ok, why = T.send(20, "weed")
check(not ok and why:find("cooldown", 1, true) and why:find("2.5", 1, true), "cooldown reported from Novoline")
plus.cd.weed = nil

-- force: skip Novoline's Plus check, call send_command_request directly
plus.canUse = false
plus.cd = {}
local forced = {}
genv.nametags_client = { send_command_request = function(uid, name, pl) forced[#forced + 1] = { uid, name } end, can_use_commands = function() return false end, cooldowns = { weed = 9 } }
genv._nv_plus = plus
Cfg.trollForce = true
ok = T.send(20, "weed")
check(ok and #forced == 1 and forced[1][2] == "weed", "force sends through send_command_request despite no Plus")
ok, why = T.send(40, "weed")
check(not ok and why:find("not showing", 1, true), "force still refuses non-Novoline players")
ok, why = T.send(1, "weed")
check(not ok and why:find("you", 1, true), "force still refuses yourself")
Cfg.trollForce = false

-- raw client fallback (no _nv_plus, only the client)
genv._nv_plus = nil
local raw = {}
genv.nametags_client = { send_command_request = function(uid, name, p) raw[#raw + 1] = { uid, name } end, can_use_commands = function() return true end, cooldowns = {} }
ok = T.send(20, "spasm")
check(ok and #raw == 1 and raw[1][2] == "spasm", "falls back to the client's send_command_request")

-- command forms
notes = {}
genv._nv_plus = plus; plus.canUse = true; plus.cd = {}; sent = {}
env.H.troll({ "NovoGuy", "drunk" })
check(#sent == 1 and sent[1].name == "drunk" and sent[1].uid == 20, "troll <player> <name>")
env.H.troll({ "NovoGuy", "notathing" })
check(notes[#notes]:find("Unknown troll", 1, true), "unknown troll name told")
env.H.trolls({})
check(TOGGLED == "trolls", "trolls opens the window")
check(ALIASES.nvtroll == "troll" and cmdDocs.troll and cmdDocs.trolls, "commands registered")

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
