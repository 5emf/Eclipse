-- Animated tag picture checks: lua5.4 tools/test_tags.lua PuppyAdmin.lua
-- Tags.cleanAnim (the limits the Pupdates apps write with), Tags.animFrame (which frame shows when)
-- and Tags.animRect (where that frame sits on the sheet); then the flipbook in Tags.build /
-- Tags.stepAnim with stand-in Roblox objects.
local path = arg[1] or "PuppyAdmin.lua"
local src = assert(io.open(path)):read("a")
local a = assert(src:find("--// TAGANIM-BEGIN", 1, true))
local b = assert(src:find("--// TAGANIM-END", a, true))
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

local Tags = {}
local env = setmetatable({ Tags = Tags }, { __index = _G })
assert(load(src:sub(a, b - 1), "taganim", "t", env))()

local good = { sheet = "https://raw.githubusercontent.com/5emf/PuppyAdmin/main/tags/anim/abc.png", src = "https://x/still.png",
    cols = 4, rows = 3, frames = 10, w = 256, h = 200, delays = { 100, 50, 0, 99999, "x" } }
local c = Tags.cleanAnim(good, "https://x/still.png")
check(c ~= nil and c.frames == 10 and #c.delays == 10, "a valid animation is kept with one delay per frame")
check(c.delays[1] == 100 and c.delays[2] == 50 and c.delays[3] == 20 and c.delays[4] == 10000 and c.delays[5] == 100 and c.delays[10] == 100,
    "delays are clamped to 20-10000 ms and missing ones are 100 ms")
check(Tags.cleanAnim(good, "https://x/other.png") == nil, "an animation for another image (the field changed) is dropped")
check(Tags.cleanAnim(good, "") == nil, "no image, no animation")
local function with(k, v) local t = {} for kk, vv in pairs(good) do t[kk] = vv end t[k] = v return Tags.cleanAnim(t, good.src) end
check(with("sheet", "http://x/a.png") == nil, "the sheet must be an https link")
check(with("sheet", "https://" .. string.rep("a", 300)) == nil, "sheet links over 300 characters are dropped")
check(with("frames", 1) == nil and with("frames", 13) == nil and with("frames", 65) == nil, "2 to cols x rows (at most 64) frames")
check(with("w", 300) == nil, "the sheet is at most 1024 px wide (cols x w)")
check(with("h", 400) == nil, "the sheet is at most 1024 px tall (rows x h)")
check(with("cols", 2.5) == nil and with("w", "256") ~= nil, "whole numbers only (numbers in strings are read like JSON numbers)")
check(Tags.cleanAnim("x", good.src) == nil and Tags.cleanAnim(nil, good.src) == nil, "anything but a table is no animation")

local delays, total = { 100, 50, 200 }, 350
check(Tags.animFrame(delays, total, 0) == 1, "t = 0: the first frame")
check(Tags.animFrame(delays, total, 0.099) == 1 and Tags.animFrame(delays, total, 0.1) == 2, "the second frame starts after the first's delay")
check(Tags.animFrame(delays, total, 0.149) == 2 and Tags.animFrame(delays, total, 0.15) == 3, "then the third")
check(Tags.animFrame(delays, total, 0.35) == 1 and Tags.animFrame(delays, total, 3.6) == 2, "the loop repeats (3.6 s = 10 loops + 0.1 s)")
check(Tags.animFrame(delays, 0, 5) == 1, "a zero-length loop stays on the first frame")

local x, y = Tags.animRect(c, 1); check(x == 0 and y == 0, "frame 1 at the top left")
x, y = Tags.animRect(c, 4); check(x == 768 and y == 0, "frame 4 at the end of the first row")
x, y = Tags.animRect(c, 5); check(x == 0 and y == 200, "frame 5 starts the second row")
x, y = Tags.animRect(c, 10); check(x == 256 and y == 400, "frame 10 in the third row")

-- the flipbook in Tags.build / Tags.stepAnim, with stand-ins
local bs = assert(src:find("function Tags.build(player, char)", 1, true))
local be = assert(src:find("\nfunction Tags.refresh(userId)", bs, true))
local ss = assert(src:find("function Tags.stepAnim(t)", 1, true))
local se = assert(src:find("\nfunction Tags.stepView()", ss, true))
check(src:find("Tags.stepAnim(t)\nend", 1, true) ~= nil, "Tags.step runs the flipbook every frame")
check(src:find("anim = Tags.cleanAnim(pf.anim", 1, true) ~= nil and src:find("anim = Tags.cleanAnim(bd.anim", 1, true) ~= nil,
    "TagSync.sanitize keeps a valid animation for both pictures")
check(src:find("anim = Tags.cleanAnim(oldPf.anim, pfImage)", 1, true) ~= nil, "the in-game editor keeps the animation while the image is unchanged")

local function V2(x2, y2) return { X = x2, Y = y2 } end
local made = {}
local function inst(class, props, parent)
    local o = { ClassName = class, Visible = true, Enabled = true, children = {} }
    for k, v in pairs(props or {}) do o[k] = v end
    o.Parent = parent
    function o:FindFirstChild(n) for _, ch in ipairs(self.children) do if ch.Name == n then return ch end end end
    function o:FindFirstChildOfClass() return nil end
    function o:IsDescendantOf() return true end
    function o:Destroy() self.Parent = nil end
    o.AncestryChanged = { Connect = function() return { Disconnect = function() end } end }
    o.MouseButton1Click = o.AncestryChanged
    if parent then table.insert(parent.children, o) end
    made[#made + 1] = o
    return o
end
local assets = { ["https://x/still.png"] = "rbxasset://still", [good.sheet] = "rbxasset://sheet" }
Tags.gui, Tags.view, Tags.rainbow, Tags.anims, Tags.watch, Tags.assets, Tags.pending = {}, {}, {}, {}, {}, {}, {}
function Tags.destroy(uid) Tags.gui[uid] = nil; Tags.anims[uid] = nil end
function Tags.asset(s, _) return assets[s] end
local def = { text = "Pup", sub = "", color = { 255, 255, 255 }, size = 20, offset = 3, font = "GothamBold",
    backdrop = { on = true, color = { 0, 0, 0 }, transparency = 0.3, image = "", imageTransparency = 0.1, round = true },
    pfp = { mode = "custom", image = "https://x/still.png", round = true, anim = good } }
function Tags.defFor() return def end
local benv = setmetatable({
    Tags = Tags, Cfg = { tagsHidden = false, tagClickTp = false }, Hide = { map = {} }, SETTINGS = { TagView = { renderDistance = 500 } },
    plr = {}, make = function(class, props, parent) return inst(class, props, parent) end, parentGui = function() end,
    tagColor = function() return { Lerp = function(s2) return s2 end } end, textWidth = function(t) return #t * 10 end,
    UDim2 = { fromOffset = function(x2, y2) return { x2, y2 } end, fromScale = function(x2, y2) return { x2, y2 } end, new = function() return {} end },
    UDim = { new = function() return {} end }, Vector2 = { new = V2 }, Vector3 = { new = function() return {} end },
    Color3 = { new = function() return {} end },
    Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end }),
    math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
    pcall = pcall, tostring = tostring, tonumber = tonumber, ipairs = ipairs, pairs = pairs, next = next, table = table,
}, { __index = _G })
assert(load(src:sub(bs, be) .. "\n" .. src:sub(ss, se), "tagbuild", "t", benv))()
local head = inst("Part", { Name = "Head" })
local char = inst("Model", {}); table.insert(char.children, head)
local player = { UserId = 7, Parent = true, Character = char }
Tags.build(player, char)
local pfp
for _, o in ipairs(made) do if o.Name == "Pfp" then pfp = o end end
check(pfp ~= nil and pfp.Image == "rbxasset://sheet", "the picture shows the sheet once it is loaded")
check(pfp.ImageRectSize and pfp.ImageRectSize.X == 256 and pfp.ImageRectSize.Y == 200, "one frame of the sheet is shown (ImageRectSize = w x h)")
check(Tags.anims[7] and #Tags.anims[7] == 1, "the picture is registered for the flipbook")
Tags.gui[7].Parent = true
Tags.stepAnim(0.1)
check(pfp.ImageRectOffset.X == 256 and pfp.ImageRectOffset.Y == 0, "0.1 s in: the second frame")
Tags.stepAnim(0.1 + 0.05 + 0.02 + 10 + 0.1)  -- past frames 2-5 (50 + 20 + 10000 + 100 ms)
check(pfp.ImageRectOffset.X == 256 * 1 and pfp.ImageRectOffset.Y == 200, "later: frame 6 on the second row")
Tags.gui[7].Enabled = false
local before = pfp.ImageRectOffset
Tags.stepAnim(0)
check(pfp.ImageRectOffset == before, "a hidden tag is not animated")

assets[good.sheet] = nil
made = {}
Tags.build(player, char)
for _, o in ipairs(made) do if o.Name == "Pfp" then pfp = o end end
check(pfp.Image == "rbxasset://still" and pfp.ImageRectSize == nil and Tags.anims[7] == nil,
    "while the sheet loads (or if it fails) the still image shows, not animated")

def.pfp.image = "https://x/changed.png"; assets["https://x/changed.png"] = "rbxasset://changed"; assets[good.sheet] = "rbxasset://sheet"
made = {}
Tags.build(player, char)
for _, o in ipairs(made) do if o.Name == "Pfp" then pfp = o end end
check(pfp.Image == "rbxasset://changed" and Tags.anims[7] == nil, "a changed image drops the old animation")

def.pfp = { mode = "none", image = "", round = true }
def.backdrop.image = "https://x/still.png"; def.backdrop.anim = good
made = {}
Tags.build(player, char)
local back
for _, o in ipairs(made) do if o.Name == "BackdropImage" then back = o end end
check(back and back.Image == "rbxasset://sheet" and back.ImageRectSize.X == 256 and Tags.anims[7] and #Tags.anims[7] == 1,
    "the backdrop image animates the same way")

print(fails == 0 and "all tag animation checks passed" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
