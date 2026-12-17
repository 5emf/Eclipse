-- Credits window data rules (build 197). Runs the script's own pure credits part (between the CREDITS
-- markers) on credits/fixtures.json and checks it. With --dump it prints the results as JSON for
-- tools/test_credits.mjs, which runs the website's credits/web/credits.ts on the same data and compares.
-- usage: lua5.4 tools/test_credits.lua Eclipse.lua [--dump]
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local a = assert(src:find("--// CREDITS-BEGIN", 1, true))
local b = assert(src:find("--// CREDITS-END", a, true))
local C = {}
assert(load("local C = ...\n" .. src:sub(a, b - 1), "=credits", "t", _ENV))(C)
local repo = (arg[1] or "Eclipse.lua"):match("^(.*)[/\\]") or "."

-- a small JSON reader / writer (test only)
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
                if e == "u" then
                    local cp = tonumber(s:sub(i + 2, i + 5), 16)
                    out[#out + 1] = utf8.char(cp); i = i + 6
                else
                    out[#out + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[e] or e; i = i + 2
                end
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
            while true do
                ws(); local k = str(); ws(); i = i + 1
                t[k] = val(); ws()
                local d = s:sub(i, i); i = i + 1
                if d == "}" then return t end
            end
        elseif c == "[" then
            local t = {}; i = i + 1; ws()
            if s:sub(i, i) == "]" then i = i + 1; return t end
            while true do
                t[#t + 1] = val(); ws()
                local d = s:sub(i, i); i = i + 1
                if d == "]" then return t end
            end
        elseif c == '"' then return str()
        elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
        elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
        elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
        else
            local n = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
            i = i + #n
            return tonumber(n) * 1.0 -- JSON numbers are doubles in Roblox too
        end
    end
    -- the top-level array may hold null: keep positions
    ws(); i = i + 1
    local list, n = {}, 0
    while true do
        ws()
        if s:sub(i, i) == "]" then break end
        n = n + 1
        list[n] = val() ; ws()
        if s:sub(i, i) == "," then i = i + 1 end
    end
    return list, n
end
local function encode(v)
    local t = type(v)
    if t == "nil" then return "null" end
    if t == "boolean" then return tostring(v) end
    if t == "number" then
        if v ~= v then return "null" end
        return string.format("%.17g", v)
    end
    if t == "string" then
        return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    end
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

local fixtures, count = decode(assert(io.open(repo .. "/credits/fixtures.json", "rb")):read("a"))
local results = {}
for n = 1, count do
    local d = C.sanitize(fixtures[n])
    local lay = C.layout(d)
    local parts = {}
    for _, it in ipairs(lay.items) do
        local e = d.entries[it.i]
        if e.kind == "person" then parts[#parts + 1] = C.cardParts(d.layout, it.w, it.h, #C.buttonsOf(e)) end
    end
    local subs = {}
    for _, e in ipairs(d.entries) do if e.kind == "person" then subs[#subs + 1] = C.subText(e) end end
    results[n] = { data = d, layout = lay, parts = parts, subs = subs }
end
local timing = {}
for _, style in ipairs(C.INTROS) do
    for _, k in ipairs({ -0.5, 0, 0.3, 0.7, 1, 2 }) do
        local x, y, s, al = C.introAt(style, k)
        timing[#timing + 1] = { style, k, x, y, s, al }
    end
end
local rings = {}
for _, style in ipairs(C.RINGS) do
    for _, t in ipairs({ 0, 0.5, 1.7, 13.25 }) do
        for _, sp in ipairs({ 120, -300 }) do
            local r, w = C.ringAt({ style = style, speed = sp, width = 3 }, t)
            rings[#rings + 1] = { style, t, sp, r, w }
        end
    end
end

if arg[2] == "--dump" then
    io.write(encode({ results = results, timing = timing, rings = rings }))
    return
end

-- checks of the script side alone
local fails = 0
local function check(ok, what) if ok then print("ok   " .. what) else fails = fails + 1; print("FAIL " .. what) end end
local def = results[1].data
check(#def.entries == 3 and def.entries[1].name == "INTERNETPUPPY" and def.entries[2].links[1].label == "TikTok", "nothing saved yet: the built-in three cards")
check(results[2].data.title == "Credits", "a broken file gives the built-in list")
local g = results[3].data
check(g.layout == "grid" and g.columns == 3 and g.accent == "#8A5CFF" and g.ring.style == "pulse", "options kept")
check(g.entries[2].userId == "11506817656", "a user id sent as a number keeps its digits")
local sharp = g.entries[3]
check(#sharp.links == 3 and sharp.links[3].label == "Discord", "links: bad urls dropped, at most 3")
check(g.entries[4].userId == "" and g.entries[4].profile == false, "no profile button without a user id")
local kinds = {}
for _, e in ipairs(g.entries) do kinds[#kinds + 1] = e.kind end
check(table.concat(kinds, ",") == "header,person,person,person,divider,header,person,person,text", "empty people / headers and unknown kinds are dropped")
local junk = results[4].data
check(junk.width == 720 and junk.columns == 3 and junk.stagger == 0 and junk.ring.speed == -720 and junk.ring.width == 1, "numbers clamped")
check(junk.titleFont == "GothamBlack" and junk.title == "Credits" and junk.accent == "#FFCD5A", "unknown font, blank title, colour names fall back")
check(#junk.entries[1].name <= 40 and utf8.len(junk.entries[1].name) ~= nil, "long names cut without breaking a letter")
check(not junk.entries[1].role:find("\t"), "control characters gone")
local lay3 = results[3].layout
local top = {}
for _, it in ipairs(lay3.items) do top[it.y] = (top[it.y] or 0) + 1 end
check(lay3.items[2].y == lay3.items[3].y and lay3.items[2].h == lay3.items[3].h and lay3.items[3].x > lay3.items[2].x, "grid: cards side by side, one height per row")
check(lay3.height <= C.MAX_H and lay3.height >= C.MIN_H, "window height kept between the limits")
local hiddenShown = false
for _, it in ipairs(lay3.items) do if g.entries[it.i].hidden then hiddenShown = true end end
check(not hiddenShown, "hidden entries take no room")
local x, y, s, al = C.introAt("slide", 0)
check(x == -40 and al == 1 and select(4, C.introAt("slide", 1)) == 0, "slide starts 40 px left and see-through, ends in place")
check(select(1, C.ringAt({ style = "spin", speed = 120, width = 3 }, 1.5)) == 180, "the ring turns 120 degrees a second")
check(results[6].layout.height == C.MIN_H, "no entries: the smallest window")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
