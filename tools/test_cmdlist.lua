-- Command list window test: lua5.4 tools/test_cmdlist.lua Eclipse.lua
-- The pure parts of UIAPI.CmdList (split, aliases, entries, search, favourites, pages, buttons), run on the
-- script's real command table, plus the wiring: dock cell, help / showDirectory, builder.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("-- Command directory tabs: every command has one category", 1, true))
local b = assert(src:find("------------------------------------------------------------------------\n-- Interface", a, true))
local block = src:sub(a, b - 1)
local env = setmetatable({ UIAPI = { panels = {} }, H = {}, task = { spawn = function(f) f() end } }, { __index = _G })
env.cmds = load("return " .. src:match("local cmds = (%b{})"), "cmds", "t", env)()
env.cmdDocs = {}
for k, v in src:gmatch('\n    ([%w_]+) = "([^"\n]*)",') do env.cmdDocs[k] = v end
for k, v in src:gmatch('cmdDocs%.([%w_]+) = "([^"\n]*)"') do
    env.cmdDocs[k] = v
    local listed = false
    for _, c in ipairs(env.cmds) do if c == k then listed = true end end
    if not listed then table.insert(env.cmds, k) end
end
env.ALIASES = load("return " .. src:match("local ALIASES = (%b{})"), "al", "t", env)()
for k, v in src:gmatch('\nALIASES%.([%w_]+) = "([%w_]+)"') do env.ALIASES[k] = v end
env.PUP_MOVE = load("return " .. src:match("local PUP_MOVE = (%b{})"), "m", "t", env)()
env.PUP_PERF = load("return " .. src:match("local PUP_PERF = (%b{})"), "p", "t", env)()
assert(load(block, "cats", "t", env))()
local U = env.UIAPI
local CL = assert(U.CmdList, "UIAPI.CmdList")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- split
local u, d = CL.split("fov", "fov [1-120 | reset] - Camera field of view, kept even if the game changes it (also: fieldofview)")
check(u == "[1-120 | reset]" and d == "Camera field of view, kept even if the game changes it", "split: usage and description, (also: ...) removed")
u, d = CL.split("xray", "xray [10-95] - See through the map, players stay solid (your screen; also: xrays)")
check(d == "See through the map, players stay solid (your screen)", "split: '; also: ...' inside brackets removed (" .. d .. ")")
u, d = CL.split("altlite", "altlite [on|off] - low-power alt mode")
check(d == "Low-power alt mode", "split: description starts with a capital")
u, d = CL.split("odd", "odd")
check(u == "" and d == "", "split: a doc without a dash")

-- aliases
local als = CL.aliasesOf({ wh = "esp", wallhack = "esp", gb = "gameboy" })
check(table.concat(als.esp, ",") == "wallhack,wh" and als.gameboy[1] == "gb", "aliases per command, sorted")

-- entries on the real commands
local es = CL.entries(env.cmds, env.cmdDocs, env.ALIASES, U.cmdCategory, U.CMD_CATEGORIES, U.mergeOffDocs)
local by = {}
for _, e in ipairs(es) do by[e.name] = e end
check(#es > 100, #es .. " entries")
check(by.esp and not by.unesp and by.esp.offs[1] and by.esp.offs[1]:find("unesp", 1, true) == 1, "off command folded into its on command")
check(by.esp and table.concat(by.esp.aliases, ","):find("wh", 1, true), "esp lists its aliases")
check(by.commands and by.commands.cat == "Settings", "the command list itself is listed (Settings)")
local noDesc = {}
for _, e in ipairs(es) do if e.desc == "" then noDesc[#noDesc + 1] = e.name end end
check(#noDesc == 0, "every command has a description (" .. table.concat(noDesc, ", ") .. ")")
local order = {}
for i, c in ipairs(U.CMD_CATEGORIES) do order[c] = i end
local sorted = true
for i = 2, #es do
    local p, q = es[i - 1], es[i]
    if (order[p.cat] or 99) > (order[q.cat] or 99) or (p.cat == q.cat and p.name > q.name) then sorted = false end
end
check(sorted, "sorted by category, then name")

-- search, filter, favourites
check(CL.match(by.esp, "WALLHACK"), "search finds an alias")
check(CL.match(by.fov, "field of view"), "search finds the description")
check(not CL.match(by.fov, "zzzz"), "search misses")
local favs = CL.favSet("fly,esp")
check(favs.fly and favs.esp, "favourites parse")
check(CL.favToggle("fly,esp", "esp") == "fly" and CL.favToggle("fly", "esp") == "esp,fly", "favourite toggle")
local inFav = CL.filter(es, "Favourites", "", CL.favSet("esp,fov"))
check(#inFav == 2, "Favourites tab shows only favourites")
local cam = CL.filter(es, "Camera", "", {})
local allCam = true
for _, e in ipairs(cam) do if e.cat ~= "Camera" then allCam = false end end
check(#cam > 0 and allCam, "a category shows its own commands")
check(#CL.filter(es, "Camera", "wallhack", {}) >= 1, "a search looks through every category")
local tabs = CL.tabs(es, U.CMD_CATEGORIES, {})
check(tabs[1][1] == "All" and tabs[1][2] == #es and tabs[2][1] == "Favourites", "tabs: All, Favourites, then categories")

-- pages
local p, n, f, l = CL.slice(95, 3)
check(p == 3 and n == 3 and f == 81 and l == 95, "page 3 of 95 = 81..95")
p, n, f, l = CL.slice(95, 9)
check(p == 3, "page clamped")
p, n, f, l = CL.slice(0, 1)
check(p == 1 and n == 1 and l == 0, "empty list = one empty page")

-- buttons
check(CL.action({ name = "esp", usage = "" }, true) == "Open", "a window command opens")
check(CL.action({ name = "fov", usage = "[1-120 | reset]" }, false) == "Run", "optional arguments: Run")
check(CL.action({ name = "tp", usage = "<player>" }, false) == "Use", "needs an argument: Use (typed in the bar)")
check(CL.action({ name = "stop", usage = "" }, false) == "Use" and CL.action({ name = "kill", usage = "" }, false) == "Use", "stop / kill are never one click")
check(CL.action({ name = "commands", usage = "" }, true) == "Use", "the list itself does not close itself")

-- wiring
local order_ = src:match("D%.ICON_ORDER = (%b{})")
check(order_ and order_:find('"commands"', 1, true), "dock icon cell for commands")
check(src:find('{ "commands", "', 1, true) and src:find('D.ICON_ART = "assets/dock/icons_v3.png"', 1, true), "dock entry + icon sheet v3")
local names = io.open("tools/make_dock_icons.py"):read("a"):match("NAMES = (%b[])")
local lua = {}
for n_ in order_:gmatch('"([%w_]+)"') do lua[#lua + 1] = n_ end
local py = {}
for n_ in names:gmatch('"([%w_]+)"') do py[#py + 1] = n_ end
check(table.concat(lua, ",") == table.concat(py, ","), "dock order matches make_dock_icons.py")
local fh = io.open("assets/dock/icons_v3.png", "rb")
check(fh ~= nil, "icons_v3.png exists")
if fh then fh:close() end
check(src:find("B.commands = function() UIAPI.buildCommandsPanel(screenGui) end", 1, true), "builder registered")
check(src:find('UIAPI.togglePanel("commands")', 1, true) and not src:find("helpFrame", 1, true), "help opens the new window; the old one is gone")
print(string.format("%d entries", #es))
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
