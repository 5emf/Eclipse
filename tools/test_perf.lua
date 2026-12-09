-- Config save checks: lua5.4 tools/test_perf.lua PuppyAdmin.lua
-- cfgSave coalesces writes (one write per burst, at once when asked or while shutting down)
-- and merges per key, so several clients sharing puppyadmin.json (main + alts, or an older
-- build shutting down) never put back a setting another client just changed.
local path = arg[1] or "PuppyAdmin.lua"
local src = assert(io.open(path)):read("a")
local a = assert(src:find("local cfgSave, cfgLoad\ndo", 1, true))
local b = assert(src:find("\nend\n\ncfgLoad()", a, true))
local chunk = src:sub(a, b + 4) .. "\nreturn cfgSave, cfgLoad"
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- deterministic stand-in for Roblox's JSON: Lua literals, sorted keys, errors on functions
local function ser(v)
    local t = type(v)
    if t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
        local parts = {}
        for _, k in ipairs(keys) do parts[#parts + 1] = "[" .. ser(k) .. "]=" .. ser(v[k]) end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then return string.format("%q", v)
    elseif t == "number" or t == "boolean" then return tostring(v)
    else error("Cannot convert " .. t .. " to JSON") end
end
local HttpService = {
    JSONEncode = function(_, v) return ser(v) end,
    JSONDecode = function(_, s) return assert(load("return " .. s))() end,
}

local disk = {}
local writes = 0
local function client(cfg)
    local delayed, genv = {}, { PuppyAdminActive = true }
    local env = setmetatable({
        writefile = function(name, s) writes = writes + 1; disk[name] = s end,
        readfile = function(name) return disk[name] end,
        isfile = function(name) return disk[name] ~= nil end,
        SETTINGS = { ConfigFile = "cfg.json" }, Cfg = cfg, genv = genv, HttpService = HttpService,
        validatePrefix = function(p) return type(p) == "string" and #p == 1 end,
        task = { delay = function(_, fn) delayed[#delayed + 1] = fn end },
        warn = function() end,
    }, { __index = _G })
    local save, load_ = assert(load(chunk, "cfgSave", "t", env))()
    return { save = save, load = load_, delayed = delayed, genv = genv, cfg = cfg }
end
local function fresh() return { prefixes = { "." }, uiKey = "RightControl", cursor = "Default", cursorSize = 40, puppyTime = 0, theme = {} } end
local function file() return HttpService:JSONDecode(disk["cfg.json"]) end

-- coalescing
local c = client(fresh()); c.load()
for _ = 1, 40 do c.save() end
check(writes == 0 and #c.delayed == 1, "40 saves in a burst: nothing written yet, one write scheduled")
c.delayed[1]()
check(writes == 1, "the burst becomes one write")
c.save(); check(#c.delayed == 2, "the next save schedules again")
c.save(true); check(writes == 2, "cfgSave(true) writes at once")
c.delayed[2](); check(writes == 2, "the scheduled write after an immediate one does nothing")

-- two clients on one file (main + alt)
disk = {}
local main = client(fresh()); main.load()
local alt = client(fresh()); alt.load()
main.cfg.cursor = "Glove"; main.cfg.cursorSize = 64; main.save(true)
check(file().cursor == "Glove", "main's cursor is in the file")
alt.cfg.puppyTime = 30; alt.save(true) -- the alt's stale copy still says Default / 40
check(file().cursor == "Glove" and file().cursorSize == 64, "an alt with an old copy does not put the old cursor back")
main.cfg.puppyTime = 100; main.save(true)
check(file().puppyTime == 130, "PUPPYTIME adds each client's increase (" .. tostring(file().puppyTime) .. ")")
alt.cfg.cursor = "Light"; alt.save(true)
check(file().cursor == "Light", "a change made on the alt still saves")
local again = client(fresh()); again.load()
check(again.cfg.cursor == "Light" and again.cfg.cursorSize == 64, "the next start loads the merged settings")

-- a value that cannot be encoded does not stop the save
main.cfg.theme = { bad = function() end }; main.cfg.cursor = "Keyblade"; main.save(true)
check(file().cursor == "Keyblade", "a non-JSON value is skipped, the rest still saves")

-- shutting down writes at once
main.genv.PuppyAdminActive = false
local w = writes; main.save(); check(writes == w + 1, "while shutting down it writes at once")


-- two accounts on one PC writing at the same moment (owner: "themes don't save properly upon exit")
do
    disk = {}
    local main, alt = client(fresh()), client(fresh())
    main.load(); alt.load()
    main.cfg.theme = { preset = "Puppy" }; main.save(true)
    check(file().theme.preset == "Puppy", "main picks a theme: saved")
    -- the alt saves something else while the file is half-written by someone
    local good = disk["cfg.json"]
    disk["cfg.json"] = "{[\"theme\"]={[\"pre"
    alt.cfg.cursorSize = 60; alt.save(true)
    check(disk["cfg.json"]:sub(1, 12) == "{[\"theme\"]={" and #alt.delayed > 0, "file unreadable: the alt does not write its stale copy blind, it tries again")
    disk["cfg.json"] = good
    alt.delayed[#alt.delayed]()
    check(file().theme.preset == "Puppy" and file().cursorSize == 60, "once readable: the alt's change lands and the main's theme stays")
    -- a write that fails (file busy) is not counted as saved
    local failing = true
    local fakeFail = function() if failing then failing = false; error("busy") end end
    disk = {}
    local c3cfg = fresh()
    local delayed3 = {}
    local env3 = setmetatable({
        writefile = function(name, s2) fakeFail(); disk[name] = s2 end,
        readfile = function(name) return disk[name] end,
        isfile = function(name) return disk[name] ~= nil end,
        SETTINGS = { ConfigFile = "cfg.json" }, Cfg = c3cfg, genv = { PuppyAdminActive = true }, HttpService = HttpService,
        validatePrefix = function(p2) return type(p2) == "string" and #p2 == 1 end,
        task = { delay = function(_, fn) delayed3[#delayed3 + 1] = fn end },
        warn = function() end,
    }, { __index = _G })
    local save3, load3 = assert(load(chunk, "cfgSave", "t", env3))()
    load3()
    c3cfg.theme = { preset = "Forest" }
    save3(true)
    check(disk["cfg.json"] == nil and #delayed3 == 1, "a failed write is retried, not taken as saved")
    delayed3[1]()
    check(file().theme.preset == "Forest", "the retry saves the theme")
end
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
