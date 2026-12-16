-- lua5.4 tools/test_moderation.lua Eclipse.lua [--dump] : kicks act once (build 227), server bans keep you out of one server,
-- the staff audit log (228 / 229). --dump prints the script's results on credits/moderation_fixtures.json as JSON
-- for tools/test_site_rules.mjs (the website's moderation.ts must clean the same data the same way).
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
if arg[2] == "--dump" then
    local repo = (arg[1] or "Eclipse.lua"):match("^(.*)[/\\]") or "."
    local function decode(s)
        local i = 1
        local function ws() i = s:find("[^ \t\r\n]", i) or #s + 1 end
        local val
        local function str()
            i = i + 1
            local out = {}
            while true do
                local c = s:sub(i, i)
                if c == '"' then i = i + 1; break end
                if c == "\\" then out[#out + 1] = ({ n = "\n", t = "\t" })[s:sub(i + 1, i + 1)] or s:sub(i + 1, i + 1); i = i + 2
                else out[#out + 1] = c; i = i + 1 end
            end
            return table.concat(out)
        end
        function val()
            ws()
            local c = s:sub(i, i)
            if c == "{" then
                local t = {}; i = i + 1; ws()
                if s:sub(i, i) == "}" then i = i + 1; return t end
                while true do ws(); local k = str(); ws(); i = i + 1; t[k] = val(); ws(); local d = s:sub(i, i); i = i + 1; if d == "}" then return t end end
            elseif c == "[" then
                local t = {}; i = i + 1; ws()
                if s:sub(i, i) == "]" then i = i + 1; return t end
                local n = 0
                while true do n = n + 1; t[n] = val(); ws(); local d = s:sub(i, i); i = i + 1; if d == "]" then return t end end
            elseif c == '"' then return str()
            elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
            elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
            elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
            -- whole numbers stay integers: Luau's tostring(123.0) is "123" like Lua 5.4's tostring(123)
            else local n = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i); i = i + #n; return math.tointeger(tonumber(n)) or tonumber(n) end
        end
        ws(); i = i + 1
        local list, n = {}, 0
        while true do ws(); if s:sub(i, i) == "]" then break end; n = n + 1; list[n] = val(); ws(); if s:sub(i, i) == "," then i = i + 1 end end
        return list, n
    end
    local function encode(v)
        local t = type(v)
        if t == "nil" then return "null" end
        if t == "boolean" then return tostring(v) end
        if t == "number" then return math.type(v) == "integer" and tostring(v) or string.format("%.17g", v) end
        if t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end
        if #v > 0 or next(v) == nil then local o = {}; for k = 1, #v do o[k] = encode(v[k]) end; return "[" .. table.concat(o, ",") .. "]" end
        local keys = {}; for k in pairs(v) do keys[#keys + 1] = k end; table.sort(keys)
        local o = {}; for _, k in ipairs(keys) do o[#o + 1] = encode(k) .. ":" .. encode(v[k]) end
        return "{" .. table.concat(o, ",") .. "}"
    end
    local sa = assert(src:find("    local function sanitize(list)", assert(src:find("Moderation = { etag = nil", 1, true)), true))
    local sb = assert(src:find("    local function kickSelf", sa, true))
    local sanitize = assert(load(src:sub(sa, sb - 1) .. "\nreturn sanitize", "=sanitize", "t", _ENV))()
    local a2 = assert(src:find("    --// AUDIT-BEGIN", 1, true))
    local b2 = assert(src:find("    --// AUDIT-END", a2, true))
    local A = {}
    assert(load("local Moderation = ...\n" .. src:sub(a2, b2 - 1), "=audit", "t", _ENV))(A)
    local fixtures, count = decode(assert(io.open(repo .. "/credits/moderation_fixtures.json", "rb")):read("a"))
    local results = {}
    for n = 1, count do
        local fx = fixtures[n]
        if fx.kind == "mod" then results[n] = sanitize(fx.data) or {}
        else
            local d = A.auditClean(fx.data)
            local lines = {}
            for i, e in ipairs(d) do lines[i] = A.auditLine(e, "T", "abc") end
            results[n] = { data = d, lines = lines }
        end
    end
    io.write(encode(results))
    return
end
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
ok(src:find('{ "Server ban", UIAPI.confirmed("Server ban "', 1, true) and src:find('function() H.serverban({ p.Name }) end, "Server ban") }', 1, true), "player list has a Server ban button (asks first, build 255)")
ok(src:find('uiButton(body, "Server ban"', 1, true) and src:find('"Lift server ban"', 1, true), "owner window has Server ban / Lift server ban")
ok(src:find('e.type == "sban"', 1, true) and src:find('sban = "serverban"', 1, true), "sban entries kept + alias")
-- staff audit log (build 228): the pure part
do
    local a2 = assert(src:find("    --// AUDIT-BEGIN", 1, true))
    local b2 = assert(src:find("    --// AUDIT-END", a2, true))
    local A = {}
    assert(load("local Moderation = ...\n" .. src:sub(a2, b2 - 1), "audit", "t", _G))(A)
    local clean = A.auditClean({
        { at = 100, by = "12", byName = "Owner", action = "kick", targets = { { userId = "5", name = "bob" }, { userId = "x" } }, reason = "spam", jobId = "j" },
        { at = 101, action = "delete_everything" },
        "junk",
        { at = "nope", action = "ban" },
    })
    ok(#clean == 1 and clean[1].action == "kick" and #clean[1].targets == 1, "auditClean keeps known staff actions and valid targets only")
    local many = {}
    for i = 1, 520 do many[i] = { at = i, by = "1", action = "ban" } end
    local trimmed = A.auditClean(many)
    ok(#trimmed == 500 and trimmed[1].at == 21 and trimmed[500].at == 520, "audit keeps the newest 500")
    local line = A.auditLine(clean[1], "2026-12-15 10:00", "j")
    ok(line:find("Owner", 1, true) and line:find("KICK", 1, true) and line:find("bob", 1, true) and line:find("spam", 1, true)
        and line:find("(this server)", 1, true), "audit line: who, what, whom, why, where")
end
ok(src:find("Moderation.auditRecord(action, uids, reason, msg)", 1, true), "staff actions are recorded after a successful write")
ok(src:find('function H.auditlog', 1, true) and src:find('audit = "auditlog"', 1, true) and src:find('"Staff audit log"', 1, true), "auditlog command, alias, owner window button")
ok(src:find('btns[#btns + 1] = { "Server ban", "serverban", true }', 1, true), "Hub players page has Server ban for staff")
-- build 229: only whitelisted people read the audit log
do
    local a3 = assert(src:find("    function Moderation.canAudit()", 1, true))
    local b3 = assert(src:find("\n    end\n", a3, true))
    local function canAudit(uid, perms)
        local M2 = {}
        local env = setmetatable({ plr = { UserId = uid }, UIAPI = { Staff = { can = function(_, perm) return perms[perm] == true end } },
            SETTINGS = { OwnerIds = { [1] = true }, AuditViewers = { [2] = true } } }, { __index = _G })
        assert(load("local Moderation = ...\n" .. src:sub(a3, b3 + 8), "canAudit", "t", env))(M2)
        return M2.canAudit()
    end
    ok(canAudit(1, {}), "owner can read the audit log")
    ok(canAudit(2, {}), "SETTINGS.AuditViewers can read the audit log")
    ok(canAudit(3, { audit = true }), "a staff rank with the audit perm can read it")
    ok(not canAudit(3, { kick = true, ban = true }), "other staff cannot")
    ok(src:find('function H.auditlog(a)\n    if not Moderation.canAudit() then', 1, true), "auditlog command checks the whitelist")
    ok(src:find('if Moderation.canAudit() then\n        y = add(38)\n        uiButton(body, "Staff audit log"', 1, true), "owner window shows the button only to whitelisted staff")
end
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
