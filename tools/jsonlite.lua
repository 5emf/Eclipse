-- tiny JSON reader / writer for the tests' --dump modes (whole numbers stay integers, like Luau's tostring)
local M = {}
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

M.decode, M.encode = decode, encode
return M
