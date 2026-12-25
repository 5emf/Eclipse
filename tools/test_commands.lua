-- Command directory test: lua5.4 tools/test_commands.lua Eclipse.lua
-- Every command gets a category tab, and every "off" command is folded into its "on" row.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("-- Command directory tabs: every command has one category", 1, true))
local b = assert(src:find("------------------------------------------------------------------------\n-- Interface", a, true))
local block = src:sub(a, b - 1)
local env = setmetatable({ UIAPI = { panels = {} }, H = {}, task = { spawn = function(f) f() end } }, { __index = _G })
env.cmds = load("return " .. src:match("local cmds = (%b{})"), "cmds", "t", env)()
env.cmdDocs = {}
for k, v in src:gmatch('\n    ([%w_]+) = "([^"\n]*)",') do env.cmdDocs[k] = v end
for k, v in src:gmatch('cmdDocs%.([%w_]+) = "([^"\n]*)"') do env.cmdDocs[k] = v end
env.PUP_MOVE = load("return " .. src:match("local PUP_MOVE = (%b{})"), "m", "t", env)()
env.PUP_PERF = load("return " .. src:match("local PUP_PERF = (%b{})"), "p", "t", env)()
for _, c in ipairs(env.PUP_MOVE) do
    table.insert(env.cmds, c.name)
    env.cmdDocs[c.name] = env.cmdDocs[c.name] or (c.name .. (c.args ~= "" and (" " .. c.args) or "") .. " - " .. c.desc)
end
for _, c in ipairs(env.PUP_PERF) do
    table.insert(env.cmds, c.name)
    env.cmdDocs[c.name] = env.cmdDocs[c.name] or (c.name .. " - " .. c.desc)
end
for _, n in ipairs({ "cursor", "altcmds", "alt", "uistyle", "limbs", "menu" }) do
    table.insert(env.cmds, n)
    env.cmdDocs[n] = env.cmdDocs[n] or (n .. " - test")
end
assert(load(block, "cats", "t", env))()
local U = env.UIAPI
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

local other = {}
for _, c in ipairs(env.cmds) do if U.cmdCategory(c) == "Other" then other[#other + 1] = c end end
check(#other == 0, "every command has a real category (" .. table.concat(other, ", ") .. ")")

local rows = U.mergeOffDocs(env.cmds, env.cmdDocs)
local byName = {}
for _, r in ipairs(rows) do byName[r.name] = r end
for _, pair in ipairs({ { "esp", "unesp" }, { "aura", "unaura" }, { "infbaseplate", "uninfbaseplate" }, { "hide", "unhide" },
    { "mute", "unmute" }, { "form", "unform" } }) do
    local on, off = pair[1], pair[2]
    check(byName[on] and not byName[off] and byName[on].doc:find("off: " .. off, 1, true) ~= nil,
        string.format("%-12s carries %s", on, off))
end
-- single settings are not commands: each of these lives in a window, and typing one says where
do
    local from = src:find("UIAPI.MOVED = {}", 1, true)
    local to = src:find("\nend\n", src:find("local function processCommandString(input)", from, true), true)
    local said, ran = {}, {}
    local e = setmetatable({ UIAPI = {}, matchPrefix = function(s) return s end, Cfg = {}, ALIASES = {}, H = { fly = function() ran[1] = true end }, cmds = { "fly" }, LIGHT = 1, RED = 2,
        splitArgs = function(s) local o = {}; for w in s:gmatch("%S+") do o[#o + 1] = w end; return o end, note = function(_, m) said[#said + 1] = m end }, { __index = _G })
    e.table = setmetatable({ find = function(l, v) for i, x in ipairs(l) do if x == v then return i end end end }, { __index = table })
    local run = assert(load(src:sub(from, to + 4) .. "\nreturn processCommandString", "moved", "t", e))()
    run("lowend off"); check(#said == 1 and said[1]:find("Performance window", 1, true), "a removed command says where its switch is")
    run("whatever"); run("fly"); check(#said == 1 and ran[1], "others behave as before")
    local n, bad = 0, {}
    for name in pairs(e.UIAPI.MOVED) do
        n = n + 1
        if src:find("function H." .. name .. "(", 1, true) or src:find("cmdDocs." .. name .. " =", 1, true) or src:find("\n    " .. name .. " = \"" .. name .. " ", 1, true)
            or src:find('command("' .. name .. '"', 1, true) or src:find("ALIASES." .. name .. " =", 1, true) then bad[#bad + 1] = name end
    end
    check(n > 25 and #bad == 0, "none of them is a command or an alias any more (" .. table.concat(bad, ", ") .. ")")
end
local leftover = {}
check(not src:lower():find("antikick", 1, true) and not src:find("allowBring", 1, true),
    "retired moderation overrides have no command, toggle, setting or hook")
for _, name in ipairs({ "bring", "serverban", "serverunban" }) do
    check(byName[name] and U.cmdCategory(name) == "Owner", name .. " has a dedicated Owner row")
end
for _, r in ipairs(rows) do
    if r.name:sub(1, 2) == "un" and env.cmdDocs[r.name:sub(3)] then leftover[#leftover + 1] = r.name end
end
check(#leftover == 0, "no 'un' command left on its own (" .. table.concat(leftover, ", ") .. ")")
check(not byName.unban and byName.ban and byName.ban.doc:find("off: unban", 1, true) ~= nil, "unban is listed with ban (it undoes it)")
print(string.format("%d commands -> %d rows", #env.cmds, #rows))
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
