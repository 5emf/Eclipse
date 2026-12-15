-- lua5.4 tools/test_auralib.lua Eclipse.lua [--dump] : per-player aura libraries (build 231), owner-only Gothic Tomes (232).
-- --dump prints libClean / libChange on credits/auralib_fixtures.json for tools/test_site_rules.mjs (website auralib.ts).
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
if arg[2] == "--dump" then
    local repo = (arg[1] or "Eclipse.lua"):match("^(.*)[/\\]") or "."
    local J = dofile(repo .. "/tools/jsonlite.lua")
    local a0 = assert(src:find("    --// AURALIB-BEGIN", 1, true))
    local b0 = assert(src:find("    --// AURALIB-END", a0, true))
    local A = {}
    assert(load("local AuraSync = ...\n" .. src:sub(a0, b0 - 1), "auralib", "t", _ENV))(A)
    local fx, n = J.decode(assert(io.open(repo .. "/credits/auralib_fixtures.json", "rb")):read("a"))
    local out = {}
    for i = 1, n do
        local clean = A.libClean(fx[i].data)
        local ch = fx[i].change
        local new, count = A.libChange(clean, ch[1], ch[2], ch[3])
        out[i] = { clean = clean, new = new, n = count }
    end
    io.write(J.encode(out))
    return
end
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) else print("ok   " .. m) end end
local a = assert(src:find("    --// AURALIB-BEGIN", 1, true))
local b = assert(src:find("    --// AURALIB-END", a, true))
local AuraSync = {}
assert(load("local AuraSync = ...\n" .. src:sub(a, b - 1), "auralib", "t", _G))(AuraSync)

local clean = AuraSync.libClean({ version = 1, owners = {
    ["123"] = { "Chain_God", "chain_god", "bad id!", "lightning" },
    ["abc"] = { "x" }, ["456"] = {}, ["789"] = "nope",
} })
ok(clean["123"] and #clean["123"] == 2 and clean["123"][1] == "chain_god" and clean["123"][2] == "lightning", "ids lower-cased, deduped, bad ids dropped, sorted")
ok(clean.abc == nil and clean["456"] == nil and clean["789"] == nil, "bad user ids, empty and broken lists dropped")
ok(next(AuraSync.libClean(nil)) == nil and next(AuraSync.libClean({ owners = 5 })) == nil, "no file / broken file = nobody owns anything")

-- giving ONE aura gives only that aura (the reported bug: everyone got every aura)
local owners = {}
local new, n = AuraSync.libChange(owners, { 5, 6 }, "chain_god", true)
ok(n == 2 and #new["5"] == 1 and new["5"][1] == "chain_god" and #new["6"] == 1, "give: exactly the selected aura, to each player named")
ok(next(owners) == nil, "the old table is not changed")
local again, n2 = AuraSync.libChange(new, { 5 }, "chain_god", true)
ok(n2 == 0 and #again["5"] == 1, "giving it twice changes nothing")
local more = AuraSync.libChange(again, { 5 }, "lightning", true)
ok(#more["5"] == 2 and AuraSync.libHas(more, 5, "lightning") and not AuraSync.libHas(more, 6, "lightning"), "a second aura only for that player")
local less, n3 = AuraSync.libChange(more, { 5 }, "chain_god", false)
ok(n3 == 1 and #less["5"] == 1 and less["5"][1] == "lightning", "take back one aura")
local none, n4 = AuraSync.libChange(less, { 5, 6 }, nil, false)
ok(n4 == 2 and none["5"] == nil and none["6"] == nil, "take back all: the players drop out of the file")

-- wiring
ok(src:find('H.giveaura({ selected, target() })', 1, true) and not src:find('H.unaura({ "all", who.Text', 1, true),
    "Give to library sends only the selected aura; Take back no longer takes every aura")
ok(src:find('if L.owned(e.id) then out[#out + 1] = e end', 1, true) and src:find('return L.whitelisted() or AuraSync.owns(plr.UserId, id) or L.rolled(id)', 1, true),
    "the library shows every aura to whitelisted players (owned = all), otherwise only owned ones")
ok(src:find('if id and not L.owned(id) then return false, "not in your aura library" end', 1, true), "wearing an aura you do not own is refused")
ok(src:find('if not (AuraSync.lib.loaded and AuraSync.pulledOnce) then return end', 1, true),
    "wiping waits for both files (never wipes on a failed read)")
ok(src:find('{ path = "aura_library.json", pull = function() return AuraSync.libPull() end', 1, true), "aura_library.json is re-read by the repo check")
ok(src:find('A.wear(a[1], true)', 1, true) and src:find('is not in your aura library (roll for it', 1, true), "rolled rarity auras go into your library; others must be owned")
ok(src:find('L.FILE_BYTES = 610897', 1, true) and src:find('pcall(UIAPI.peerAuras.learn)', 1, true),
    "every copy loads the repository's AURAS.rbxm and re-learns the peer hashes after loading it")

-- build 232: owner-only auras (Gothic Tomes)
ok(src:find('SETTINGS.AuraOwner = 11506817656', 1, true) and src:find('SETTINGS.OwnerOnlyAuras = { gothic_tomes = true,', 1, true), "Gothic Tomes is owner-only, owner = InternetPuppyboy")
do -- build 245: the eight removed RNG auras and every rarity aura are given only by owners; rolled rarity auras stay yours
    local a = assert(src:find("    function AuraSync.ownerOnly(id)", 1, true))
    local b = assert(src:find("\n    end\n", a, true))
    local SETTINGS = {}
    assert(load("local SETTINGS = ...\n" .. src:match("SETTINGS%.OwnerOnlyAuras = %b{}"), "o", "t", {}))(SETTINGS)
    local AuraSync = {}
    assert(load("local AuraSync, SETTINGS = ...\n" .. src:sub(a, b + 8), "oo", "t", { type = type }))(AuraSync, SETTINGS)
    local all = true
    for _, id in ipairs({ "accurate_archangel", "infinite_reality", "universal_keys", "solar_eclipse", "lunar_eclipse", "sun_necromancer", "apostolos", "incognito", "gothic_tomes", "r_voltage" }) do
        all = all and AuraSync.ownerOnly(id)
    end
    ok(all and not AuraSync.ownerOnly("sonar_star") and not AuraSync.ownerOnly(nil), "the eight removed auras, Gothic Tomes and rarity auras are owner-only; others are not")
    ok(src:find('or (id:sub(1, 2) == "r_" and L.rolled(id)) end', 1, true), "a rolled rarity aura stays in your library")
    ok(src:find('if not AuraSync.ownerOnly(m.id) then list[#list + 1]', 1, true), "owner-only auras are left out of the RNG roll")
end
ok(src:find('if AuraSync.ownerOnly(id) and not AuraSync.isAuraOwner() then return false, "Only the owner can give or take " .. id, 0 end', 1, true),
    "library writes of an owner-only aura are refused for everyone else")
ok(select(2, src:gsub('if AuraSync.ownerOnly%(name%) and not AuraSync.isAuraOwner%(%) then note', '')) == 3, "aura / giveaura / unaura refuse it too")
ok(src:find('function AuraSync.isAuraOwner() return plr.UserId == SETTINGS.AuraOwner or AuraSync.hasOwnerTag() end', 1, true)
    and select(2, src:gsub('if not AuraSync.mayGive%(name%) then note', '')) == 4
    and src:find('if not AuraSync.mayGive(id) then return false, "Only tag managers can change aura libraries", 0 end', 1, true),
    "every Owner Tag wearer may give / take Gothic Tomes with the commands and the Library buttons")
ok(src:find('if AuraSync.ownerOnly(id) then return AuraSync.isAuraOwner() or L.hasOwnerTag() or AuraSync.owns(plr.UserId, id)', 1, true)
    and src:find('SETTINGS.OwnerTag = "Owner Tag"', 1, true) and not src:find('SETTINGS.OwnerIds[plr.UserId] == true or AuraSync.owns', 1, true),
    "everyone with the Owner Tag nametag has it (not every owner id); others only once the aura owner gave it")
ok(src:find('-- "take back all" by anyone else leaves the owner-only auras where they are', 1, true), "take back all keeps owner-only auras for non-owners")
do
    local g1 = assert(src:find("    --// GOTHIC-BEGIN", 1, true))
    local g2 = assert(src:find("    --// GOTHIC-END", g1, true))
    local GT = { CONFIG = { orbitCount = 6, visualizerBars = 48, maxDandelions = 28 }, LITE = { orbitCount = 4, visualizerBars = 24, maxDandelions = 8 } }
    assert(load("local GT = ...\n" .. src:sub(g1, g2 - 1), "gothic", "t", _G))(GT)
    local fake = 'local BOOK_TEXTURES = {\n\tinner = "QUJD",\n\touter = "REVG",\n}\nlocal BOOK_MESHES = {\n'
        .. '\t{ part = "boardL", tex = "inner", center = Vector3.new(0.6350, -0.0003, 0.1190),\n\t\tdata = "AAAA" },\n'
        .. '\t{ part = "spine", tex = "outer", center = Vector3.new(-0.0002, -0.0003, 0.0952),\n\t\tdata = "BBBB" },\n}\n'
    local d = GT.parseBookData(fake)
    ok(d and #d.meshes == 2 and d.meshes[1].part == "boardL" and d.meshes[1].center[1] == 0.635 and d.textures.inner == "QUJD" and d.meshes[2].tex == "outer",
        "the owner's book data is read from the file as text")
    ok(GT.parseBookData("print('hi')") == nil and GT.parseBookData(fake:gsub('inner = "QUJD",', '')) == nil, "no / incomplete book data = plain books")
    local r, sw = GT.turnState(1.25, true, false, 10, 2.5)
    ok(r == 1 and math.abs(sw - 0.5) < 1e-9, "turning a page: hand out, halfway across")
    ok(select(1, GT.turnState(0, false, false, 10, 2.5)) == 0, "between turns the hand rests")
    ok(GT.barDelay(1, 48) == 1 and GT.barDelay(25, 48) == 25 and GT.barDelay(48, 48) == 2, "the visualizer ripples from the front to the back")
    local mine, theirs = GT.configFor(true, false), GT.configFor(false, false)
    ok(mine.orbitCount == 6 and theirs.orbitCount == 4 and theirs.visualizerBars == 24 and GT.configFor(true, true).maxDandelions == 8,
        "lighter scenes for other wearers and in low-end mode")
    -- build 246: the owner's texture sheets become PNG faces on the plain books
    ok(GT.b64decode("QUJD") == "ABC" and GT.b64decode("QUI=") == "AB", "base64 without a bit library")
    local pal = string.char(255, 0, 0, 0, 0, 255) .. string.rep("\0", 42)
    local rle = pal .. string.char(0, 4, 1, 2)   -- 4 red then 2 blue = a 3 x 2 picture
    local rows = GT.rleRows(rle, 3, 2)
    ok(rows and rows[1] == string.char(255, 0, 0):rep(3) and rows[2] == string.char(255, 0, 0, 0, 0, 255, 0, 0, 255), "palette runs wrap onto the next row")
    ok(GT.rleRows(pal .. string.char(0, 5), 3, 2) == nil, "a short picture is refused")
    local crop = GT.cropRows(rows, 1, 3)
    ok(#crop[1] == 6 and crop[2] == string.char(0, 0, 255, 0, 0, 255), "a face is cut out by x range")
    local bit = assert(load("return { bxor = function(a, b) return a ~ b end }"))()
    local png = GT.png(crop, bit)
    ok(png:sub(1, 8) == "\137PNG\r\n\26\n" and png:find("IHDR\0\0\0\2\0\0\0\2", 1, true) and png:sub(-8, -5) == "IEND", "a PNG with the cut size")
    local r0, g0, b0 = GT.eclipseColor(88, 96, 119)
    local r1, g1, b1 = GT.eclipseColor(176, 186, 188)
    ok(r0 < 40 and g0 < 40 and b0 < 50 and r1 > 200 and g1 > 90 and g1 < 160 and b1 < 90,
        "build 247: leather turns near black, silver tooling the black hole's orange")
    ok(select(1, GT.eclipseColor(252, 253, 247, true)) == 252 and #GT.recolorSheet(pal .. "xy", false) == #pal + 2, "pages stay light; only the palette changes")
    ok(GT.FILE_CROPS.cover[2] == 232 and GT.FILE_CROPS.back[3] == 168 and GT.FILE_CROPS.spine[1] == "inner", "crops follow the model's UVs")
end
ok(src:find('GT.face(board, Enum.NormalId.Back, side == 1 and "cover" or "back")', 1, true) and src:find('GT.face(spine, Enum.NormalId.Back, "spine")', 1, true)
    and src:find('if not templates then GT.loadArt() end', 1, true), "the plain books wear cover, spine, endpaper and page pictures")
ok(src:find('RollOffMode = Enum.RollOffMode.InverseTapered, RollOffMinDistance = GT.ROLLOFF_MIN, RollOffMaxDistance = GT.ROLLOFF }, root)', 1, true),
    "the music plays from the wearer with a rolloff distance")
ok(src:find('Aura.register(GT.ID,', 1, true) and src:find('if entry.h and entry.h.destroy then pcall(entry.h.destroy) end', 1, true),
    "Gothic Tomes is an aura (peer-synced like every aura) and cleans up through its destroy hook")
-- build 237: the page can reach every list
ok(src:find('local tab, selected, shown = "all", nil, 90', 1, true) and src:find('{ "special", "Special" }', 1, true)
    and src:find('if tab == "special" then return special() end', 1, true), "the Library opens on All (special + model + rarity auras) with list buttons")
do
    local a1 = assert(src:find("    function L.niceName(id)", 1, true))
    local b1 = assert(src:find("\n    end\n", a1, true))
    local L = {}
    assert(load("local L = ...\n" .. src:sub(a1, b1 + 8), "nice", "t", _G))(L)
    ok(L.niceName("gothic_tomes") == "Gothic Tomes", "gothic_tomes reads as Gothic Tomes")
end
-- build 239: the peer signal survives a carrier animation that does not load
ok(src:find('local GRACE = 8', 1, true) and src:find('if missed >= GRACE then', 1, true), "an aura is only taken off after 8 missed polls (was 3)")
ok(src:find('local function checkCarrier(track, id)', 1, true) and select(2, src:gsub('checkCarrier%(track, id%)', '')) == 3
    and src:find('or (s.id and badCarrier[s.id]) then stop(name) end', 1, true),
    "carriers whose track never loads are dropped and the signal re-sent on another one")
ok(src:find('if anim and anim.AnimationId ~= "" and okL and (len or 0) > 0 and math.abs(track.Speed) < BASE - 1 then', 1, true),
    "an animation the Animator is already playing (loaded) is preferred as the carrier")
ok(src:find('function H.peeraura()', 1, true) and src:find('auradebug = "peeraura"', 1, true), "peeraura shows what is sent and read")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
