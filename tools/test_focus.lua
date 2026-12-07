-- Window focus test: lua5.4 tools/test_focus.lua PuppyAdmin.lua
-- Under Global ZIndex order (Puppy Admin's own ScreenGui) a window's ZIndex must never be raised:
-- its panel would be drawn over its own children (every window turned blank, build 120).
local src = assert(io.open(arg[1] or "PuppyAdmin.lua", "rb")):read("a"):gsub("\r\n", "\n")
local a = assert(src:find("-- the window you click (or open) comes to the front", 1, true))
local b = assert(src:find("    local function topWindowAt(pos)", a, true))
local block = src:sub(a, b - 1) .. "\nend\n"
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local Enum = { ZIndexBehavior = { Global = "Global", Sibling = "Sibling" } }
local function gui(order) return { ZIndexBehavior = order } end
local function window(g, z)
    local w = { ZIndex = z or 1, attrs = {}, Parent = g }
    function w:GetAttribute(k) return self.attrs[k] end
    function w:SetAttribute(k, v) self.attrs[k] = v end
    function w:FindFirstAncestorWhichIsA() return g end
    w:SetAttribute("PuppyAdminBaseZ", w.ZIndex)
    return w
end
local UIAPI = {}
assert(load(block, "focus", "t", setmetatable({ UIAPI = UIAPI, Enum = Enum }, { __index = _G })))()
local G = gui(Enum.ZIndexBehavior.Global)
local w1, w2 = window(G), window(G)
UIAPI.focusWindow(w1); UIAPI.focusWindow(w2); UIAPI.focusWindow(w1)
check(w1.ZIndex == 1 and w2.ZIndex == 1, "Global order (Puppy Admin's GUI): clicking windows never raises their ZIndex")
check(UIAPI.windowOrder(w1) == "global", "Puppy Admin's GUI is seen as Global order")
w2.ZIndex = 2 -- left raised by an older build
UIAPI.focusWindow(w2)
check(w2.ZIndex == 1, "a window an older build raised is put back, so its contents show again")
local S = gui(Enum.ZIndexBehavior.Sibling)
local s1, s2 = window(S), window(S)
UIAPI.focusWindow(s1)
check(s1.ZIndex == 2 and s2.ZIndex == 1, "Sibling order: the clicked window comes forward")
UIAPI.focusWindow(s2)
check(s1.ZIndex == 1 and s2.ZIndex == 2, "and the previous one goes back")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
