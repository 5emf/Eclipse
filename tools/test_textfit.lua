-- Text fitting test: lua5.4 tools/test_textfit.lua Eclipse.lua
-- Runs UIFont.fitCheck from Eclipse.lua against fake labels.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("    UIFont.NO_FIT", 1, true))
local b = assert(src:find("    local fitHooked", a, true))
local UIFont = { FIT_TAG = "EclipseFitBase" }
local env = setmetatable({ UIFont = UIFont, Instance = { new = function(c) return { ClassName = c } end } }, { __index = _G })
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
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
