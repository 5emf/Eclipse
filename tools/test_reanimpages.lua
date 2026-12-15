-- lua5.4 tools/test_reanimpages.lua Eclipse.lua : Reanim lists in pages of 40, a cheaper folder scan, and other
-- features' animations (Evade) kept out of Your animations (build 219)
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
-- the page maths
local a = assert(src:find("    function Pg.slice(total, page, per)", 1, true))
local b = assert(src:find("    -- the Prev / \"Page x / y\" / Next row", a, true))
local Pg = { PER = 40 }
assert(load("local Pg = ...\n" .. src:sub(a, b - 1), "pages", "t", _G))(Pg)
local p, n, f, l = Pg.slice(1006, 1)
ok(p == 1 and n == 26 and f == 1 and l == 40, "1006 animations: 26 pages of 40")
p, n, f, l = Pg.slice(1006, 26)
ok(f == 1001 and l == 1006, "the last page holds the rest")
p = Pg.slice(1006, 99); ok(p == 26, "a page past the end shows the last")
p, n, f, l = Pg.slice(0, 3); ok(p == 1 and n == 1 and l == 0, "no animations: one empty page")
ok(src:find("for mi = first, last do", 1, true) and src:find("for i = first, last do", 1, true), "Library and Preloaded draw one page")
ok(not src:find("MAX_ROWS", 1, true) and not src:find("if i > 300 then break end", 1, true), "the old 150 / 300 row lists are gone")
ok(src:find("if not page.Visible then lastSig = nil; return end", 1, true), "the Library is built only while its tab shows")
-- the folder scan
local s1 = assert(src:find("Pup.NOT_CUSTOM = { evade = true }", 1, true))
local s2 = assert(src:find("-- Recordings: the engine keeps", s1, true))
local folderCalls = 0
local FS = {
    ["Eclipse/custom"] = { "Eclipse/custom/Wave.lua", "Eclipse/custom/Dance.json", "Eclipse/custom/Recorded", "Eclipse/custom/Evade" },
    ["Eclipse/custom/Recorded"] = { "Eclipse/custom/Recorded/Take1.json" },
    ["Eclipse/custom/Evade"] = { "Eclipse/custom/Evade/Idle.lua", "Eclipse/custom/Evade/Walk.lua" },
}
local RS = { customItems = { { name = "Old", url = "Eclipse/custom/Evade/Run.lua" } } }
function RS.reanimAddItem(name, url, list) list[#list + 1] = { name = name, url = url } end
local env = setmetatable({
    Pup = {}, _G = { _pup_reanimState = RS }, Perf = { since = function() end },
    listfiles = function(d) return FS[d] or {} end,
    isfolder = function(p) folderCalls = folderCalls + 1; return FS[p] ~= nil end,
    migrateLegacyData = function() end, os = os,
}, { __index = _G })
assert(load(src:sub(s1, s2 - 1) .. "\nreturn Pup", "scan", "t", env))()
local Pup = env.Pup
local total = Pup.reloadCustom(true)
local urls = {}
for _, it in ipairs(RS.customItems) do urls[#urls + 1] = it.url end
table.sort(urls)
ok(total == 3 and table.concat(urls, ",") == "Eclipse/custom/Dance.json,Eclipse/custom/Recorded/Take1.json,Eclipse/custom/Wave.lua",
    "Your animations: top level + Recorded, nothing from Evade (" .. table.concat(urls, ",") .. ")")
ok(folderCalls <= 6, "isfolder only for folders, not every file (" .. folderCalls .. " calls)")
ok(Pup.looksLikeFile("A.lua") and Pup.looksLikeFile("B.JSON") and not Pup.looksLikeFile("Recorded"), "file vs folder by name")
-- Evade saves elsewhere
ok(src:find('V.DIR = "Eclipse/evade"', 1, true) and src:find('local path = V.DIR .. "/" .. name .. ".lua"', 1, true), "Evade's pack saves to Eclipse/evade")
ok(src:find("function V.clearOldDir()", 1, true), "the old Eclipse/custom/Evade is cleared once")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
