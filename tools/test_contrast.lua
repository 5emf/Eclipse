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
    if parent then o.Parent = parent; table.insert(parent.kids, o) end
    return setmetatable(o, mt)
end
local function set(o, k, v) o[k] = v; if o.sig[k] then o.sig[k]:Fire() end end

local deferred = {}
local Theme = {}
local env = setmetatable({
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

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
