-- Staff ranks (build 197): the script's pure staff part (between the STAFF markers). With --dump it prints
-- the results for tools/test_site_rules.mjs, which compares the website's credits/web/staff.ts.
-- usage: lua5.4 tools/test_staff.lua Eclipse.lua [--dump]
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local a = assert(src:find("--// STAFF-BEGIN", 1, true))
local b = assert(src:find("--// STAFF-END", a, true))
local Staff = {}
assert(load("local Staff = ...\n" .. src:sub(a, b - 1), "=staff", "t", _ENV))(Staff)

local FIX = {
    false,
    { ranks = { { id = "Owner!", label = "OWNER", color = "ffcd5a", order = "1", perms = { "kick", "nope", "kick", "ban" } },
        { id = "owner", label = "dupe" }, { id = "", label = "no id" }, { id = "x", label = "" },
        { id = "admin", label = "ECLIPSED ADMIN", color = "#ff7a2f", order = 250.6, tag = "Eclipsed Admin" },
        { id = "helper", label = "HELPER", color = "blue" } },
      members = { { userId = 11506817656.0, rank = "OWNER" }, { userId = "11506817656", rank = "admin" }, { userId = "abc", name = "Someone", rank = "helper" },
        { name = "someone", rank = "admin" }, { userId = "5", rank = "ghost" }, { name = "", userId = "", rank = "admin" }, { userId = "7", name = "Seven", rank = "admin" } } },
    { ranks = "no", members = "no" },
}
local function encode(v)
    local t = type(v)
    if t == "nil" then return "null" end
    if t == "boolean" then return tostring(v) end
    if t == "number" then return string.format("%.17g", v) end
    if t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end
    if #v > 0 or next(v) == nil then
        local out = {}
        for k = 1, #v do out[k] = encode(v[k]) end
        return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = encode(k) .. ":" .. encode(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
end
local results = {}
for n, fx in ipairs(FIX) do
    local d = Staff.sanitize(fx ~= false and fx or nil)
    local lookups = {}
    for _, q in ipairs({ { "11506817656", "x" }, { "999", "Someone" }, { "7", "" }, { "19137174", "" }, { "1", "Warsha5052" }, { "2", "nobody" } }) do
        local r = Staff.rankFor(d, q[1], q[2])
        lookups[#lookups + 1] = r and r.id or "-"
    end
    results[n] = { data = d, lookups = lookups }
end
if arg[2] == "--dump" then io.write(encode({ fixtures = FIX, results = results })); return end

local fails = 0
local function check(ok, what) if ok then print("ok   " .. what) else fails = fails + 1; print("FAIL " .. what) end end
local d1 = results[1].data
check(#d1.ranks == 4 and d1.ranks[3].label == "ECLIPSED ADMIN" and d1.ranks[3].tag == "Eclipsed Admin", "built-in ranks include Eclipsed Admin")
check(results[1].lookups[1] == "owner" and results[1].lookups[4] == "helper" and results[1].lookups[5] == "helper", "built-in members: owner by id, helper by id and by name")
local d2 = results[2].data
check(#d2.ranks == 3 and d2.ranks[1].id == "owner" and d2.ranks[1].color == "#FFCD5A" and d2.ranks[1].order == 1, "rank ids cleaned, duplicates / blanks dropped")
check(table.concat(d2.ranks[1].perms, ",") == "kick,ban", "only known perms, once each")
check(d2.ranks[2].order == 99 and d2.ranks[3].color == "#FFFFFF", "order clamped, bad colour white")
check(#d2.members == 3 and d2.members[1].userId == "11506817656" and d2.members[1].rank == "owner", "members: one rank per person, unknown ranks dropped")
check(results[2].lookups[2] == "helper", "a member without an id matches by name")
check(#results[3].data.ranks == 4, "a broken file gives the built-in ranks")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
