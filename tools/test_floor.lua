-- lua5.4 tools/test_floor.lua Eclipse.lua : the infinite baseplate's default grass picture
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local a = assert(src:find("Baseplate.ART = {", 1, true))
local b = assert(src:find("local function bpFloorY", a, true))
local Color3 = { fromRGB = function(r, g, b) return { r, g, b } end, new = function(r, g, b) return { r * 255, g * 255, b * 255 } end }
local made, spawned, fetched = {}, {}, {}
local env = setmetatable({
    Baseplate = {}, Color3 = Color3, LEAFY = "LeafyGrass", GRASS_GREEN = { 83, 160, 61 },
    Enum = { Material = setmetatable({}, { __index = function(_, k) return k end }), NormalId = { Top = "Top", Bottom = "Bottom" } },
    SETTINGS = { Auras = { assetBase = "https://x/" } },
    urlImageAsset = function(url, tag) fetched[#fetched + 1] = url; return "rbxasset://grass" end,
    task = { spawn = function(f) spawned[#spawned + 1] = f end, delay = function() end },
    make = function(cls, props, parent) made[#made + 1] = { cls = cls, props = props, parent = parent } end,
    os = os, pcall = pcall, ipairs = ipairs, pairs = pairs,
}, { __index = _G })
local chunk = src:sub(a, b - 1):gsub("\nfor _, m in ipairs%(%{.-\nend\n", "\n", 1)
assert(load(chunk .. "\nreturn bpApply", "floor", "t", env))
local bpApply = load(chunk .. "\nreturn bpApply", "floor", "t", env)()
local B, fails = env.Baseplate, 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
ok(env.BASEPLATE_PRESETS[1].name == "Grass (default)" and env.BASEPLATE_PRESETS[1].art == B.ART, "grass picture is the first (default) preset")
ok(B.ART.file == "assets/floor/grass_v1.png", "picture file")
local f = io.open("assets/floor/grass_v1.png", "rb"); ok(f ~= nil, "picture is in the repo"); if f then f:close() end
B.kind, B.studs = "art", 24
env.bpApplyAll = function() end
local part = { GetChildren = function() return {} end }
bpApply(part)
ok(part.Material == "SmoothPlastic" and part.Color[2] == 186, "green while the picture loads")
ok(#made == 0 and #spawned == 1, "download started, no texture yet")
spawned[1]()
ok(fetched[1] == "https://x/assets/floor/grass_v1.png", "fetched from the repo")
bpApply(part)
ok(#made == 2 and made[1].props.Texture == "rbxasset://grass" and made[1].props.StudsPerTileU == 24, "texture on top and bottom")
ok(#spawned == 1, "downloaded once")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
