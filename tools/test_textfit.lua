-- Text fitting test: lua5.4 tools/test_textfit.lua Eclipse.lua
-- Runs UIFont.fitCheck from Eclipse.lua against fake labels.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("    UIFont.NO_FIT", 1, true))
local b = assert(src:find("    local fitHooked", a, true))
local UIFont = { FIT_TAG = "EclipseFitBase" }
local function udim2(xs, xo, ys, yo) return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } } end
local env = setmetatable({ UIFont = UIFont, Instance = { new = function(c) return { ClassName = c } end },
    UDim2 = { new = udim2, fromOffset = function(x, y) return udim2(0, x, 0, y) end } }, { __index = _G })
assert(load(src:sub(a, b - 1), "fit", "t", env))()
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function newParent()
    local p = { list = {} }
    function p:GetChildren() return self.list end
    return p
end
local function lbl(h, size, fits, parent, pos, sz)
    local kids, attrs = {}, {}
    parent = parent or newParent()
    local o = { Parent = parent, Position = pos or "P0", Size = sz or "S0", AnchorPoint = "A0", Text = "Some long text", TextFits = fits, AbsoluteSize = { Y = h }, TextSize = size,
        TextWrapped = false, TextScaled = false }
    function o:SetAttribute(k, v) attrs[k] = v end
    function o:GetAttribute(k) return attrs[k] end
    function o:FindFirstChild(n) return kids[n] end
    setmetatable(o, { __newindex = function(t, k, v) rawset(t, k, v) end })
    o.kids = kids
    function o:IsA(c) return c == (rawget(o, "Class") or "TextLabel") end
    table.insert(parent.list, o)
    return o
end
local fit = lbl(30, 14, true)
UIFont.fitCheck(fit)
check(not fit.TextWrapped and not fit.TextScaled, "text that fits is left alone")

local tall = lbl(40, 14, false)
UIFont.fitCheck(tall)
check(tall.TextWrapped and not tall.TextScaled, "a box tall enough for two lines wraps first")

tall.TextFits = false -- still too long after wrapping
UIFont.fitCheck(tall)
check(tall.TextScaled and tall:GetAttribute("EclipseFitBase") == 14, "still too long: shrinks to fit, remembering its size")

local short = lbl(18, 14, false)
UIFont.fitCheck(short)
check(short.TextScaled and not short.TextWrapped, "a one-line box shrinks instead of wrapping")

local hidden = lbl(0, 14, false)
UIFont.fitCheck(hidden)
check(not hidden.TextScaled and not hidden.TextWrapped, "boxes with no size yet are skipped")

local empty = lbl(18, 14, false)
empty.Text = ""
UIFont.fitCheck(empty)
check(not empty.TextScaled, "empty text is skipped")
-- text stacked on other text (the command bar's suggestion under the typed text, ghost copies)
local bar = newParent()
local ghost = lbl(35, 13, false, bar, "P1", "S1")
local typed = lbl(35, 13, true, bar, "P1", "S1")
typed.Class = "TextBox"
UIFont.fitCheck(ghost)
check(not ghost.TextWrapped and not ghost.TextScaled, "text stacked under a text box in the same place is never wrapped or shrunk")
local beside = lbl(35, 13, false, bar, "P2", "S1")
UIFont.fitCheck(beside)
check(beside.TextWrapped, "text beside it (another place) still wraps")
local opted = lbl(35, 13, false)
opted:SetAttribute("EclipseNoFit", true)
UIFont.fitCheck(opted)
check(not opted.TextWrapped and not opted.TextScaled, "EclipseNoFit keeps a label as it is")
check(src:find('suggestionLabel:SetAttribute("EclipseNoFit", true)', 1, true) and src:find("TextTruncate = Enum.TextTruncate.AtEnd, -- one line under what you type", 1, true),
    "the command bar's suggestion stays on one line under the typed text")
-- buttons never wrap: a row of tabs shares its width by text length, a lone button grows
check(UIFont.shareRow({ { w = 50, need = 40 }, { w = 50, need = 70 }, { w = 50, need = 40 } }, 8, 158) ~= nil, "a row whose texts fit its span is reshared")
local wd = UIFont.shareRow({ { w = 50, need = 40 }, { w = 50, need = 70 }, { w = 50, need = 40 } }, 8, 158)
check(math.abs(wd[1] + wd[2] + wd[3] - 150) < 1e-6 and wd[2] >= 70 and wd[1] >= 40, "the shares fill the span and every text gets its width")
check(UIFont.shareRow({ { w = 50, need = 90 }, { w = 50, need = 90 } }, 4, 104) == nil, "texts wider than the whole row: no reshare (the text shrinks instead)")
check(UIFont.shareRow({ { w = 30 }, { w = 50, need = 60 } }, 4, 84) == nil and UIFont.shareRow({ { w = 20 }, { w = 50, need = 55 } }, 4, 84)[1] == 20,
    "buttons without text keep their width")

local function btn(parent, x, y, w, h, text, need, class)
    local attrs = {}
    local o = { ClassName = class or "TextButton", Parent = parent, Visible = true, Text = text, TextFits = false, TextScaled = false,
        TextWrapped = false, TextSize = 11, AnchorPoint = { X = 0, Y = 0 },
        Size = udim2(0, w, 0, h), Position = udim2(0, x, 0, y),
        AbsolutePosition = { X = x, Y = y }, AbsoluteSize = { X = w, Y = h }, TextBounds = { X = need, Y = 11 } }
    function o:IsA(c) return c == o.ClassName or (c == "GuiButton" and o.ClassName == "TextButton") or c == "GuiObject" or c == "GuiBase2d" end
    function o:SetAttribute(k, v) attrs[k] = v end
    function o:GetAttribute(k) return attrs[k] end
    function o:FindFirstChild() return nil end
    function o:FindFirstChildOfClass() return nil end
    function o:GetChildren() return {} end
    table.insert(parent.list, o)
    return o
end
local function frame(w)
    local p = newParent()
    p.AbsolutePosition, p.AbsoluteSize = { X = 0, Y = 0 }, { X = w, Y = 200 }
    function p:IsA(c) return c == "GuiBase2d" or c == "GuiObject" or c == "Frame" end
    function p:FindFirstChildOfClass() return nil end
    p.Parent = { IsA = function(_, c) return c == "LayerCollector" end }
    return p
end
-- the Reanim window's tab bar: 8 tabs of equal width, "Preloaded" too long for its share
local bar = frame(460)
local names = { "Main", "Preloaded", "Library", "States", "Live", "Tricks", "Copy", "Keys" }
local needs = { 26, 52, 40, 36, 22, 34, 28, 26 }
local tabs = {}
for i, n in ipairs(names) do tabs[i] = btn(bar, 16 + (i - 1) * 50, 86, 46, 26, n, needs[i]) end
tabs[2].TextWrapped = true -- what the old rule did
UIFont.fitCheck(tabs[2])
check(not tabs[2].TextWrapped and not tabs[2].TextScaled, "a tab whose text is too long is never wrapped or shrunk")
check(tabs[2].Size.X.Offset >= 52 + 12, "the long tab gets its text width plus padding")
local total, overlap = 0, false
for i, t in ipairs(tabs) do
    total = total + t.Size.X.Offset
    if i > 1 then
        local prevRight = tabs[i - 1].Position.X.Offset + tabs[i - 1].Size.X.Offset
        if t.Position.X.Offset < prevRight - 0.01 then overlap = true end
    end
end
check(not overlap and math.abs((tabs[8].Position.X.Offset + tabs[8].Size.X.Offset) - (16 + 7 * 50 + 46)) < 0.01,
    "the row keeps its span and its gaps, no tab overlaps the next")

-- a lone button with room beside it grows a little
local solo = frame(300)
local one = btn(solo, 10, 10, 60, 26, "Reanimate", 70)
UIFont.fitCheck(one)
check(one.Size.X.Offset == 82 and not one.TextWrapped and not one.TextScaled, "a lone button grows to fit its text")
-- a lone button squeezed against another one shrinks its text on one line instead
local tight = frame(300)
local a1 = btn(tight, 10, 10, 60, 26, "Reanimate now", 70)
btn(tight, 72, 40, 60, 26, "", 0, "Frame")
local blocker = btn(tight, 75, 10, 60, 26, "", 0, "ImageLabel")
blocker.TextBounds = nil
UIFont.fitCheck(a1)
check(a1.Size.X.Offset == 60 and a1.TextScaled and not a1.TextWrapped, "no room to grow: the text shrinks, still on one line")
-- labels keep the old rule (wrap when two lines tall)
local para = lbl(40, 14, false)
UIFont.fitCheck(para)
check(para.TextWrapped, "labels still wrap when the box has room for two lines")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
