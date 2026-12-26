-- Tag near / far blend test: lua5.4 tools/test_tagmorph.lua Eclipse.lua
-- Runs Tags.setCompact / stepMorph / applyMorph from Eclipse.lua on stand-in GUI objects.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("Tags.MORPH_TIME = 0.3", 1, true))
local b = assert(src:find("function Tags.step(t)", a, true))
local function udim2(xs, xo, ys, yo) return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } } end
local Tags = {}
local env = setmetatable({ Tags = Tags, UDim2 = { new = udim2, fromOffset = function(x, y) return udim2(0, x, 0, y) end } }, { __index = _G })
assert(load(src:sub(a, b - 1), "morph", "t", env))()
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function obj(class, props)
    local o = props or {}
    o.ClassName, o.kids = class, o.kids or {}
    function o:IsA(c) return c == class end
    function o:GetChildren() return o.kids end
    function o:GetDescendants() return o.kids end
    return o
end
local function tag()
    local text = obj("TextLabel", { TextTransparency = 0, TextStrokeTransparency = 0.6 })
    local stroke = obj("UIStroke", { Transparency = 0.2 })
    local area = obj("Frame", { Visible = true, kids = { text } })
    local card = obj("Frame", { Visible = true, BackgroundTransparency = 0.35, kids = { stroke } })
    local backdrop = obj("ImageLabel", { ImageTransparency = 0.15, Visible = true })
    local picture = obj("ImageLabel", { Position = udim2(0, 12, 0, 6) })
    local g = obj("BillboardGui", { Parent = true, Size = udim2(0, 220, 0, 60) })
    return { g = g, card = card, area = area, picture = picture, pic = 36, fullSize = g.Size, picPos = picture.Position,
        cardTr = 0.35, backdrop = backdrop, compact = false }, text, stroke
end

check(Tags.morphEase(0) == 0 and Tags.morphEase(1) == 1 and math.abs(Tags.morphEase(0.5) - 0.5) < 1e-9, "the ease runs 0 -> 1 through 0.5")

-- a tag already far when it first shows up starts as the picture, no shrinking in view
local v0 = tag()
Tags.setCompact(v0, true)
check(v0.k == 1 and v0.g.Size.X.Offset == 44 and not v0.area.Visible and next(Tags.morphing) == nil, "a tag that starts far is the picture at once")

-- a near tag going far shrinks over MORPH_TIME
local v, text, stroke = tag()
Tags.setCompact(v, false) -- first view: near (no blend)
check(v.k == 0 and v.g.Size.X.Offset == 220, "a near tag starts full")
Tags.setCompact(v, true)
Tags.stepMorph(Tags.MORPH_TIME / 2)
local w = v.g.Size.X.Offset
check(w < 220 and w > 44, "half way through, the tag is between full and picture size (" .. w .. ")")
check(v.card.BackgroundTransparency > 0.35 and v.card.BackgroundTransparency < 1, "the card background is fading")
check(v.picture.Position.X.Offset < 12 and v.picture.Position.X.Offset > 4, "the picture slides toward its far place")
Tags.stepMorph(Tags.MORPH_TIME)
check(v.k == 1 and v.g.Size.X.Offset == 44 and v.g.Size.Y.Offset == 44, "then it is exactly the picture box")
check(text.TextTransparency == 1 and stroke.Transparency == 1 and not v.area.Visible and not v.backdrop.Visible, "text, border and backdrop are gone")
check(next(Tags.morphing) == nil, "the blend stops when it is done")
-- and back
Tags.setCompact(v, false)
Tags.stepMorph(Tags.MORPH_TIME * 2)
check(v.g.Size.X.Offset == 220 and v.picture.Position.X.Offset == 12 and v.card.BackgroundTransparency == 0.35, "coming near puts the full tag back exactly")
check(text.TextTransparency == 0 and text.TextStrokeTransparency == 0.6 and stroke.Transparency == 0.2 and v.backdrop.ImageTransparency == 0.15 and v.area.Visible,
    "every faded part is back at its own transparency")
-- turning around mid-way reverses from where it is
Tags.setCompact(v, true)
Tags.stepMorph(Tags.MORPH_TIME * 0.4)
local mid = v.k
Tags.setCompact(v, false)
Tags.stepMorph(Tags.MORPH_TIME * 0.1)
check(math.abs(v.k - (mid - 0.1)) < 1e-9, "changing direction half way reverses smoothly, no jump")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
