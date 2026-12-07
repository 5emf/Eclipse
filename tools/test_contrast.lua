-- Readable text (Theme.fixText): text moved off backgrounds it blends into, the code's colour kept.
-- Usage: lua5.4 tools/test_contrast.lua PuppyAdmin.lua
local path = arg[1] or "PuppyAdmin.lua"
local src = assert(io.open(path, "rb")):read("a"):gsub("\r\n", "\n")
local s = src:find("    -- Readable text everywhere", 1, true)
local e = src:find("    UIFont.contrastHook = Theme.watchContrast", 1, true)
assert(s and e, "contrast block not found")
local block = src:sub(s, e - 1)

local fails = 0
local function check(ok, what) print((ok and "ok   " or "FAIL ") .. what); if not ok then fails = fails + 1 end end

-- Color3 with value equality and Lerp
local C3 = {}
C3.__index = C3
C3.__eq = function(a, b) return math.abs(a.R - b.R) < 1e-9 and math.abs(a.G - b.G) < 1e-9 and math.abs(a.B - b.B) < 1e-9 end
local function col(r, g, b) return setmetatable({ R = r, G = g, B = b }, C3) end
function C3:Lerp(o, k) return col(self.R + (o.R - self.R) * k, self.G + (o.G - self.G) * k, self.B + (o.B - self.B) * k) end
local Color3 = { new = col, fromRGB = function(r, g, b) return col(r / 255, g / 255, b / 255) end }

-- tiny instance tree
local function signal() local s = { fns = {} }; function s:Connect(f) table.insert(self.fns, f); return { Disconnect = function() end } end; function s:Fire(...) for _, f in ipairs(self.fns) do f(...) end end; return s end
local function new(class, name, parent, props)
    local o = { ClassName = class, Name = name or class, attrs = {}, kids = {}, sig = {}, Image = "", ImageTransparency = 0,
        BackgroundTransparency = 0, BackgroundColor3 = col(1, 1, 1), TextTransparency = 0, TextColor3 = col(0, 0, 0) }
    for k, v in pairs(props or {}) do o[k] = v end
    o.DescendantAdded = signal()
    o.ChildAdded = signal()
    o.ZIndex = o.ZIndex or 1
    o.ImageColor3 = o.ImageColor3 or col(1, 1, 1)
    function o:GetChildren() return self.kids end
    function o:FindFirstChildOfClass(c) for _, k in ipairs(self.kids) do if k.ClassName == c then return k end end end
    local mt = {}
    function o:IsA(c)
        if c == "GuiObject" then return class ~= "ScreenGui" end
        return c == class
    end
    function o:GetAttribute(k) return self.attrs[k] end
    function o:SetAttribute(k, v) self.attrs[k] = v end
    function o:GetPropertyChangedSignal(p) self.sig[p] = self.sig[p] or signal(); return self.sig[p] end
    function o:FindFirstAncestor(n) local p = rawget(self, "Parent"); while p do if p.Name == n then return p end; p = rawget(p, "Parent") end end
    function o:GetDescendants()
        local out = {}
        local function walk(x) for _, k in ipairs(x.kids) do out[#out + 1] = k; walk(k) end end
        walk(self)
        return out
    end
    if parent then o.Parent = parent; table.insert(parent.kids, o); parent.ChildAdded:Fire(o) end
    return setmetatable(o, mt)
end
local function set(o, k, v) o[k] = v; if o.sig[k] then o.sig[k]:Fire() end end

local deferred = {}
local Theme = {}
local TONES = { ["kh-button"] = 0.772, ["kh-pill"] = 0.827 }
local env = setmetatable({
    UIAPI = { artTone = function(img) return TONES[img.Image] end },
    Theme = Theme, UIFont = {}, Color3 = Color3, conns = {},
    typeof = function(v) return getmetatable(v) == C3 and "Color3" or type(v) end,
    task = { defer = function(f) table.insert(deferred, f) end },
}, { __index = _G })
local function flush() while #deferred > 0 do local f = table.remove(deferred, 1); f() end end
assert(load(block, "contrast", "t", env))()

-- pure
check(math.abs(Theme.contrast(col(1, 1, 1), col(0, 0, 0)) - 21) < 1e-6, "white on black = 21:1")
check(math.abs(Theme.contrast(col(0.5, 0.5, 0.5), col(0.5, 0.5, 0.5)) - 1) < 1e-9, "same colour = 1:1")
local orange, light = Color3.fromRGB(245, 155, 40), Color3.fromRGB(248, 248, 250)
local fixed = Theme.readable(orange, light)
check(Theme.contrast(fixed, light) >= 4.5 and fixed.R > fixed.B, "orange text on the light SAO surface: darkened, still orange")
local white, khBlue = col(1, 1, 1), Color3.fromRGB(12, 24, 96)
check(Theme.readable(white, khBlue) == white, "text that already reads is left alone")

-- in a GUI
local gui = new("ScreenGui", "PuppyAdminGui")
local win = new("Frame", "Window", gui, { BackgroundColor3 = light })
local body = new("Frame", "Body", win, { BackgroundTransparency = 1 })
local lbl = new("TextLabel", "Title", body, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1) })
local ok = new("TextLabel", "Fine", body, { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(62, 64, 72) })
local pic = new("ImageLabel", "Face", body, { Image = "rbxassetid://1", BackgroundTransparency = 1 })
local onPic = new("TextLabel", "PuppyKHText", pic, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1) })
local world = new("ScreenGui", "Hud")
local floating = new("TextLabel", "Float", world, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1) })
local board = new("Frame", "PuppyAdminGameBoard", win, { BackgroundTransparency = 1 })
local cell = new("TextLabel", "Cell", board, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1) })
Theme.watchContrast(gui); Theme.watchContrast(world)
flush()
check(Theme.contrast(lbl.TextColor3, light) >= 4.5, "white text on a light window is made readable")
check(lbl:GetAttribute(Theme.ORIG) == col(1, 1, 1), "the colour the code asked for is kept")
check(ok.TextColor3 == Color3.fromRGB(62, 64, 72) and ok:GetAttribute(Theme.ORIG) == nil, "readable text is untouched")
check(onPic.TextColor3 == col(1, 1, 1), "text on a picture (KH face) is left alone")
check(floating.TextColor3 == col(1, 1, 1), "text with nothing behind it (over the game) is left alone")
check(cell.TextColor3 == col(1, 1, 1), "game boards are left alone")

-- background changes back: the original returns
set(win, "BackgroundColor3", Color3.fromRGB(23, 23, 23))
Theme.fixTree(gui); flush()
check(lbl.TextColor3 == col(1, 1, 1) and lbl:GetAttribute(Theme.ORIG) == nil, "dark window again: the original white comes back")
-- the code sets a new colour: that becomes the wish
set(lbl, "TextColor3", Color3.fromRGB(30, 30, 30)); flush()
check(Theme.contrast(lbl.TextColor3, Color3.fromRGB(23, 23, 23)) >= 4.5 and lbl:GetAttribute(Theme.ORIG) == Color3.fromRGB(30, 30, 30), "a new dark colour on the dark window is lightened, and remembered")
-- a button whose own background changes on hover
local btn = new("TextButton", "Btn", body, { BackgroundColor3 = Color3.fromRGB(40, 40, 40), TextColor3 = Color3.fromRGB(244, 244, 244) })
body.DescendantAdded:Fire(btn); gui.DescendantAdded:Fire(btn); flush()
set(btn, "BackgroundColor3", Color3.fromRGB(235, 235, 235)); flush()
check(Theme.contrast(btn.TextColor3, Color3.fromRGB(235, 235, 235)) >= 4.5, "a button turning light on hover gets dark text")
set(btn, "BackgroundColor3", Color3.fromRGB(40, 40, 40)); flush()
check(btn.TextColor3 == Color3.fromRGB(244, 244, 244), "and its own colour back after")
-- opt out
local raw = new("TextLabel", "Raw", body, { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(25, 25, 25) })
raw:SetAttribute("PuppyNoContrast", true)
gui.DescendantAdded:Fire(raw); flush()
check(raw.TextColor3 == Color3.fromRGB(25, 25, 25), "PuppyNoContrast opts out")

-- what the first guard could not see ---------------------------------------------------------
-- blending semi-transparent layers (pure)
local mid = Theme.blend({ { col(1, 1, 1), 0.5 }, { col(0, 0, 0), 1 } })
check(mid and math.abs(mid.R - 0.5) < 1e-9, "a 50 % white card over a black window reads as grey, not white")
check(Theme.blend({ { col(1, 1, 1), 0.3 } }) == nil, "too little cover (the game world behind) = unknown")
-- KH faces: the button is see-through, its face is a tinted image BESIDE a copy of its text
local gui2 = new("ScreenGui", "PuppyAdminGui")
local dark = Color3.fromRGB(23, 23, 23)
local win2 = new("Frame", "Window", gui2, { BackgroundColor3 = dark })
local khBtn = new("TextButton", "Btn", win2, { BackgroundTransparency = 1, TextTransparency = 1 })
local face = new("ImageLabel", "PuppyKHFace", khBtn, { Image = "kh-button", ImageColor3 = col(0.9, 0.9, 1), BackgroundTransparency = 1, ZIndex = 1 })
local rimImg = new("ImageLabel", "PuppyKHButtonRim", khBtn, { Image = "kh-rim", BackgroundTransparency = 1, ZIndex = 1 })
local khText = new("TextLabel", "PuppyKHText", khBtn, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1), ZIndex = 2 })
Theme.watchContrast(gui2); flush()
local faceShows = col(0.9 * 0.772, 0.9 * 0.772, 0.772)
check(Theme.backOf(khText) == faceShows, "the text's background is the tinted face (tint x the art's brightness), not the dark window")
check(Theme.contrast(khText.TextColor3, faceShows) >= 4.5, "white text on a light KH face is made readable (it used to be judged against the window and kept)")
set(face, "ImageColor3", Color3.fromRGB(150, 18, 28)); flush()
check(khText.TextColor3 == col(1, 1, 1), "the face turns deep red on hover: the white comes back")
-- an untinted picture beside the text is still unknown
local photo = new("ImageLabel", "Photo", win2, { Image = "rbxassetid://9", BackgroundTransparency = 1, ZIndex = 1 })
local overPhoto = new("TextLabel", "Caption", win2, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1), ZIndex = 2 })
check(Theme.backOf(overPhoto) == dark, "an untinted picture is not taken as the background (falls through to the window)")
-- the KH shading: a UIGradient multiplies what its object draws
local shaded = new("TextButton", "Shaded", win2, { BackgroundColor3 = col(1, 1, 1), TextColor3 = col(0.5, 0.5, 0.5) })
new("UIGradient", "UIGradient", shaded, { Enabled = true, Color = { Keypoints = { { Value = col(1, 1, 1) }, { Value = Color3.fromRGB(160, 175, 225) } } } })
local g = Theme.backOf(shaded)
check(g and g.R < 0.9 and g.B > g.R, "a gradient-shaded button counts as its shaded colour")
-- a title over a capsule that only covers part of the window
local title = new("TextLabel", "Title", win2, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1), ZIndex = 3,
    AbsolutePosition = { X = 20, Y = 10 }, AbsoluteSize = { X = 100, Y = 20 } })
local pill = new("ImageLabel", "PuppyKHPill", win2, { Image = "kh-pill", ImageColor3 = col(0.95, 0.95, 0.95), BackgroundTransparency = 1, ZIndex = 2,
    AbsolutePosition = { X = 10, Y = 5 }, AbsoluteSize = { X = 140, Y = 30 } })
check(Theme.backOf(title).R > 0.7, "a title over the capsule is judged against the capsule")
local aside = new("TextLabel", "Aside", win2, { BackgroundTransparency = 1, TextColor3 = col(1, 1, 1), ZIndex = 3,
    AbsolutePosition = { X = 300, Y = 200 }, AbsoluteSize = { X = 50, Y = 20 } })
check(Theme.backOf(aside) == dark, "text elsewhere in the window is not")
-- placeholder (hint) text in a text box
local box = new("TextBox", "Box", win, { BackgroundColor3 = light, TextColor3 = Color3.fromRGB(30, 30, 30), PlaceholderColor3 = Color3.fromRGB(225, 225, 228) })
gui.DescendantAdded:Fire(box); flush()
check(Theme.contrast(box.PlaceholderColor3, light) >= 3.2 and box:GetAttribute(Theme.ORIG_PH) == Color3.fromRGB(225, 225, 228),
    "a near-invisible placeholder on a light box is made readable, its colour remembered")

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
