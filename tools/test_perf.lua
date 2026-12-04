-- Optimisation checks: lua5.4 tools/test_perf.lua PuppyAdmin.lua
-- cfgSave coalesces writes (one write per burst, at once when asked or while shutting down).
local path = arg[1] or "PuppyAdmin.lua"
local src = assert(io.open(path)):read("a")
local a = assert(src:find("local cfgSave\ndo", 1, true))
local b = assert(src:find("\nend\n", src:find("cfgSave = function(now)", a, true), true))
local chunk = src:sub(a, b + 4) .. "\nreturn cfgSave"
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local writes, delayed = 0, {}
local genv = { PuppyAdminActive = true }
local env = setmetatable({
    writefile = function() writes = writes + 1 end, SETTINGS = { ConfigFile = "cfg.json" }, Cfg = { a = 1 }, genv = genv,
    HttpService = { JSONEncode = function() return "{}" end },
    task = { delay = function(_, fn) delayed[#delayed + 1] = fn end },
}, { __index = _G })
local cfgSave = assert(load(chunk, "cfgSave", "t", env))()
for _ = 1, 40 do cfgSave() end
check(writes == 0 and #delayed == 1, "40 saves in a burst: nothing written yet, one write scheduled")
delayed[1]()
check(writes == 1, "the burst becomes one write")
cfgSave(); check(#delayed == 2, "the next save schedules again")
cfgSave(true); check(writes == 2, "cfgSave(true) writes at once")
delayed[2](); check(writes == 2, "the scheduled write after an immediate one does nothing")
genv.PuppyAdminActive = false; cfgSave(); check(writes == 3, "while shutting down it writes at once")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
