-- News (build 201): the script's pure news part (between the NEWS markers) on credits/news_fixtures.json.
-- With --dump it prints the results as JSON for tools/test_site_rules.mjs (website news.ts) and the
-- Pupdates tests (news.py, News.kt), which must clean the same data the same way.
-- usage: lua5.4 tools/test_news.lua Eclipse.lua [--dump]
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local a = assert(src:find("--// NEWS-BEGIN", 1, true))
local b = assert(src:find("--// NEWS-END", a, true))
local N = {}
assert(load("local N = ...\n" .. src:sub(a, b - 1), "=news", "t", _ENV))(N)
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
            if c == "\\" then
                local e = s:sub(i + 1, i + 1)
                if e == "u" then out[#out + 1] = utf8.char(tonumber(s:sub(i + 2, i + 5), 16)); i = i + 6
                else out[#out + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[e] or e; i = i + 2 end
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
        else local n = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i); i = i + #n; return tonumber(n) * 1.0 end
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
    if t == "number" then return string.format("%.17g", v) end
    if t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end
    if #v > 0 or next(v) == nil then local o = {}; for k = 1, #v do o[k] = encode(v[k]) end; return "[" .. table.concat(o, ",") .. "]" end
    local keys = {}; for k in pairs(v) do keys[#keys + 1] = k end; table.sort(keys)
    local o = {}; for _, k in ipairs(keys) do o[#o + 1] = encode(k) .. ":" .. encode(v[k]) end
    return "{" .. table.concat(o, ",") .. "}"
end

local fixtures, count = decode(assert(io.open(repo .. "/credits/news_fixtures.json", "rb")):read("a"))
local results = {}
for n = 1, count do
    local d = N.sanitize(fixtures[n])
    local order = {}
    for _, p in ipairs(N.sorted(d)) do order[#order + 1] = p.id end
    local unseen = {}
    for _, p in ipairs(N.unseen(d, "launch,nothing")) do unseen[#unseen + 1] = p.id end
    results[n] = { data = d, order = order, unseen = unseen, all = N.seenAll(d) }
end
if arg[2] == "--dump" then io.write(encode(results)); return end

local fails = 0
local function check(ok, what) print((ok and "ok   " or "FAIL ") .. what); if not ok then fails = fails + 1 end end
check(#results[1].data.posts == 0 and #results[2].data.posts == 0, "no file / a broken file: no posts")
local d = results[3].data
check(#d.posts == 7, "empty posts and non-tables dropped (" .. #d.posts .. ")")
check(d.posts[1].id == "launch" and d.posts[1].color == "#FF7A2F" and d.posts[1].link.label == "Discord", "a full post kept")
check(d.posts[2].id == "20260102-2" and d.posts[2].pinned, "a post without an id gets one from its date and place")
check(d.posts[3].id == "launch-3", "a repeated id is made unique")
check(d.posts[4].date == "" and d.posts[4].link == nil and d.posts[4].color == "#FF7A2F" and #d.posts[4].tag <= 16, "bad date, bad link, colour name and long tag cleaned")
check(d.posts[5].id == "werdid" and #d.posts[5].title <= 60 and utf8.len(d.posts[5].title) and not d.posts[5].body:find("\1"), "id characters, long title and control characters cleaned")
check(d.posts[6].link.label == "Open link" and d.posts[6].date == "", "a link without a label gets one; a number is no date")
check(table.concat(results[3].order, ",") == "20260102-2,launch,launch-3,werdid,20240229-9,post-5,post-8", "pinned first, then newest, then file order: " .. table.concat(results[3].order, ","))
check(not N.isSeen("launch,b", "laun") and N.isSeen("launch,b", "b"), "seen ids match whole ids only")
check(#results[3].unseen == 6, "everything but the seen post is new")
do -- a long post scrolls inside its card
    local h1, s1 = N.bodyBox(120)
    local h2, s2 = N.bodyBox(900)
    check(h1 == 120 and not s1 and h2 == N.BODY_MAX and s2, "short text shows whole, long text gets a scroll box of BODY_MAX")
    check(src:find('Name = "BodyScroll"', 1, true) and src:find('box:SetAttribute("EclipseKeepScroll", true)', 1, true)
        and src:find('"Scroll the text for more"', 1, true), "the card's text box is kept as its own scroll")
    -- build 245: the height never drops to one line: a floor from line breaks + length
    check(N.bodyGuess("a\nb\nc", 13, 300) >= 3 * 13 and N.bodyGuess(string.rep("x", 300), 13, 300) >= 6 * 13, "line breaks and long lines each count")
    check(src:find("GetTextBoundsAsync", 1, true) and src:find("N.bodyGuess(p.body, body.TextSize, w)", 1, true), "the box is sized from the largest of three measures")
end
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
