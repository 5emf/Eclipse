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
local folderCalls, listings = 0, 0
local FS = {
    ["Eclipse/custom"] = { "Eclipse/custom/Wave.lua", "Eclipse/custom/Dance.json", "Eclipse/custom/Recorded", "Eclipse/custom/Evade" },
    ["Eclipse/custom/Recorded"] = { "Eclipse/custom/Recorded/Take1.json" },
    ["Eclipse/custom/Evade"] = { "Eclipse/custom/Evade/Idle.lua", "Eclipse/custom/Evade/Walk.lua" },
}
local RS = { customItems = { { name = "Old", url = "Eclipse/custom/Evade/Run.lua" } } }
function RS.reanimAddItem(name, url, list) list[#list + 1] = { name = name, url = url } end
local env = setmetatable({
    Pup = {}, _G = { _pup_reanimState = RS }, Perf = { since = function() end },
    listfiles = function(d) listings = listings + 1; return FS[d] or {} end,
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
ok(listings == 2, "one listing per included directory during a refresh")
local reloads, waits = 0, 0
env.task = { wait = function() waits = waits + 1 end }
Pup.pupL = { reloadCustom = function() reloads = reloads + 1 end }
Pup.reloadCustom()
ok(reloads == 0, "unchanged library keeps the engine rows")
local base = "Eclipse/custom/Wave.lua"
RS.localAnimCache = { [base] = {}, [base .. "#R6"] = {}, ["Eclipse\\custom\\Dance.json"] = {}, other = {} }
Pup.reloadCustom(true)
ok(reloads == 1 and next(RS.localAnimCache) == "other" and not next(RS.localAnimCache, "other"),
    "manual reload clears both versions of edited custom files only")
Pup.customList = nil
RS.customLoadGen = 1
FS["Eclipse/custom"][5] = "Eclipse/custom/Pack"
FS["Eclipse/custom/Pack"] = {}
for i = 1, 1000 do FS["Eclipse/custom/Pack"][i] = "Eclipse/custom/Pack/" .. i .. ".Lua" end
local count, added = Pup.reloadCustom()
ok(count == 1003 and added == 1000 and waits >= 40 and reloads == 1, "startup reuses loaded files and batches a thousand additional files")
ok(folderCalls <= 6, "isfolder only for folders, not every file (" .. folderCalls .. " calls)")
ok(Pup.looksLikeFile("A.lua") and Pup.looksLikeFile("B.JSON") and not Pup.looksLikeFile("Recorded"), "file vs folder by name")
-- Evade saves elsewhere
ok(src:find('V.DIR = "Eclipse/evade"', 1, true) and src:find('local path = V.DIR .. "/" .. name .. ".lua"', 1, true), "Evade's pack saves to Eclipse/evade")
ok(src:find("function V.clearOldDir()", 1, true), "the old Eclipse/custom/Evade is cleared once")
-- build 224: Preloaded rows get the Library's menu, a Favorites tab for both, animation keys deletable by right-click
ok(src:find("Pg.menu, Pg.favSlotOf = openMenu, favSlotOf", 1, true) and src:find("if Pg.menu then Pg.menu({ name = e.name, url = path }, anchor) end", 1, true), "Preloaded rows open the Library's menu (after the file is downloaded)")
ok(src:find("local page = pages.Favorites", 1, true) and src:find("local items = type(rs) == \"table\" and rs.favsItems or {}", 1, true), "Favorites tab lists the engine's favourites")
local fa = assert(src:find("        function FV.kind(url)", 1, true))
local fb = assert(src:find("        local info = label(page", fa, true))
local FV = {}
assert(load("local FV = ...\n" .. src:sub(fa, fb - 1), "fv", "t", _G))(FV)
ok(FV.kind("Eclipse/preloaded/Wave.lua") == "Preloaded" and FV.kind("Eclipse/custom/A.lua") == "Custom" and FV.kind("https://x/y") == "Link" and FV.kind("1234") == "Link", "favourite kinds")
ok(src:find("row.MouseButton2Click:Connect(function() unbind(k) end)", 1, true), "animation keys: right-click deletes")
ok(src:find("button.MouseButton2Click:Connect(function()", 1, true) and src:find("if listening or os.clock() - (UIAPI.keySetAt or -10) < 0.6 then return end", 1, true), "every clearable key button: right-click deletes (not the right click just bound)")
-- Sidebar reachability and real pager clicks are exercised in test_reanim.lua.
ok(src:find('if type(now) == "table" and now.reanimCurrentName == e.name then call("stopCurrent"); return end', 1, true), "Preloaded: a second click stops")
ok(src:find("if E.track and E.trackId == id then E.stop(); return true end", 1, true), "Emotes: a second click stops")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
