-- lua5.4 tools/test_auralib.lua Eclipse.lua : per-player aura libraries (build 231)
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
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
ok(src:find('if L.whitelisted() then return full end', 1, true) and src:find('if L.owned(e.id) then out[#out + 1] = e end', 1, true),
    "the library shows every aura only to whitelisted players, otherwise only owned ones")
ok(src:find('if id and not L.owned(id) then return false, "not in your aura library" end', 1, true), "wearing an aura you do not own is refused")
ok(src:find('if L.whitelisted() or not (AuraSync.lib.loaded and AuraSync.pulledOnce) then return end', 1, true),
    "wiping waits for both files (never wipes on a failed read)")
ok(src:find('{ path = "aura_library.json", pull = function() return AuraSync.libPull() end', 1, true), "aura_library.json is re-read by the repo check")
ok(src:find('A.wear(a[1], true)', 1, true) and src:find('is not in your aura library (roll for it', 1, true), "rolled rarity auras go into your library; others must be owned")
ok(src:find('L.FILE_BYTES = 610897', 1, true) and src:find('pcall(UIAPI.peerAuras.learn)', 1, true),
    "every copy loads the repository's AURAS.rbxm and re-learns the peer hashes after loading it")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
