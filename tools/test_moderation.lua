-- lua5.4 tools/test_moderation.lua Eclipse.lua : kicks act once (build 227), server bans keep you out of one server
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) else print("ok   " .. m) end end
local a = assert(src:find("    Moderation.KICK_WINDOW, Moderation.SBAN_SECONDS", 1, true))
local b = assert(src:find("    -- when this player joined this server", a, true))
local M = {}
assert(load("local Moderation, KICK_WINDOW, SBAN_HOURS = ...\n" .. src:sub(a, b - 1), "mod", "t", _G))(M, 600, 24)
local now, job = 10000, "job-1"
local kick = { type = "kick", id = "k1", at = 9900, jobId = job, userId = "1" }
ok(M.kickApplies(kick, now, job, 9000, {}), "kick sent while you were in the server: kicked")
ok(not M.kickApplies(kick, now, job, 9950, {}), "you rejoined after it was sent: not kicked again")
ok(not M.kickApplies(kick, now, job, 9000, { k1 = true }), "already kicked by it once (seen file): not again")
ok(not M.kickApplies(kick, now, "job-2", 9000, {}), "another server: not kicked")
ok(not M.kickApplies(kick, 9900 + 601, job, 9000, {}), "older than 10 minutes: not kicked")
local sban = { type = "sban", id = "s1", at = 9000, jobId = job, userId = "1" }
ok(M.sbanApplies(sban, now, job), "server ban: kicked from that server, also after a rejoin")
ok(not M.sbanApplies(sban, now, "job-2"), "server ban: any other server is fine")
ok(not M.sbanApplies(sban, 9000 + 24 * 3600 + 1, job), "server ban ends after 24 h")
ok(src:find('{ "Server ban", function() H.serverban({ p.Name }) end }', 1, true), "player list has a Server ban button")
ok(src:find('uiButton(body, "Server ban"', 1, true) and src:find('"Lift server ban"', 1, true), "owner window has Server ban / Lift server ban")
ok(src:find('e.type == "sban"', 1, true) and src:find('sban = "serverban"', 1, true), "sban entries kept + alias")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
