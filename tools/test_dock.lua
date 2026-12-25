-- Dock icons (build 190): the dock's buttons show icons from one sheet (assets/dock/icons_v1.png, drawn by
-- tools/make_dock_icons.py) tinted with the button's text colour; the symbols show until the sheet is in.
-- Runs the real DOCK block against loose Roblox stand-ins.  lua5.4 tools/test_dock.lua Eclipse.lua
local src = io.open(arg[1]):read("a")
local a = assert(src:find("-- DOCK, STATUS BAR and PROFILE flyout", 1, true))
local b = assert(src:find("-- dock [on|off|bottom|top|left|right|free|autohide|reset]", a, true))
local block = src:sub(a, b - 1)

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- a value that accepts anything: indexing, calling, arithmetic
local any
local anyMT = {}
anyMT.__index = function() return any end
anyMT.__call = function() return any end
for _, k in ipairs({ "__add", "__sub", "__mul", "__div", "__unm" }) do anyMT[k] = function() return any end end
anyMT.__lt = function() return false end
anyMT.__le = function() return false end
anyMT.__concat = function() return "" end
any = setmetatable({}, anyMT)

local function signal()
    local s = { fns = {} }
    function s:Connect(f) self.fns[#self.fns + 1] = f return { Disconnect = function() end } end
    function s:fire(...) for _, f in ipairs(self.fns) do f(...) end end
    return s
end

local made = {}
local function inst(class, props, parent)
    -- properties live in `p`, so every assignment goes through __newindex and fires its change signal
    local o, p = {}, { ClassName = class, Name = class }
    local signals, children = {}, {}
    for k, v in pairs(props or {}) do p[k] = v end
    local methods = {}
    function methods:GetPropertyChangedSignal(k) signals[k] = signals[k] or signal() return signals[k] end
    function methods:IsA(c) return c == class or (c == "GuiObject" and class ~= "UIScale") end
    function methods:FindFirstAncestorOfClass() return nil end
    function methods:FindFirstChild(n) for _, c in ipairs(children) do if c.Name == n then return c end end end
    function methods:Destroy() o.Parent = nil end
    setmetatable(o, {
        __index = function(_, k)
            if methods[k] then return methods[k] end
            if k == "children" then return children end
            if p[k] ~= nil then return p[k] end
            if type(k) == "string" and (k:match("^Mouse") or k:match("^Input") or k == "Activated" or k == "Changed") then
                p[k] = signal() return p[k]
            end
            if k == "AbsolutePosition" or k == "AbsoluteSize" then return { X = 0, Y = 0 } end
            return nil
        end,
        __newindex = function(_, k, v)
            p[k] = v
            if signals[k] then signals[k]:fire() end
        end,
    })
    if parent then p.Parent = parent; table.insert(parent.children, o) end
    made[#made + 1] = o
    return o
end

local TEXT = { "TEXT" }
local downloaded = {}
local spawned = {}
local env = setmetatable({
    UIAPI = { Neu = { on = function() return false end, edge = function() end }, panels = {}, sync = function() end },
    Theme = { addBackdrop = function() end },
    Cfg = { dockPos = "bottom" }, H = {}, Pup = {}, cmds = {}, cmdDocs = {}, conns = {}, cleanups = {},
    PAL = { PANEL = "PANEL", CARD = "CARD", TEXT = TEXT, DIM = "DIM", ACCENT = "ACCENT" },
    SETTINGS = { Auras = { assetBase = "https://repo/" } },
    urlImageAsset = function(url, tag) downloaded[#downloaded + 1] = { url, tag } return "rbxasset://dock/" .. url:match("[^/]+$") end,
    make = inst, corner = function() end, stroke = function() end, note = function() end, cfgSave = function() end,
    RED = "RED", LIGHT = "LIGHT", plr = any, Players = any, workspace = { CurrentCamera = nil },
    game = { GetService = function() return any end, PlaceId = 1 },
    TweenService = { Create = function() return { Play = function() end } end },
    UserInputService = { InputChanged = signal(), InputEnded = signal(), InputBegan = signal(), GetMouseLocation = function() return { X = 0, Y = 0 } end },
    RunService = { RenderStepped = signal(), Heartbeat = signal() },
    task = { spawn = function(f, ...) spawned[#spawned + 1] = f end, wait = function() end, delay = function() end, defer = function(f) f() end },
    Vector2 = { new = function(x, y) return { X = x, Y = y } end }, Vector3 = { new = function() return any end },
    UDim2 = { new = function() return {} end, fromOffset = function(x, y) return { x, y } end, fromScale = function(x, y) return { x, y } end },
    UDim = { new = function() return {} end }, Color3 = { new = function() return {} end, fromRGB = function() return {} end },
    ColorSequence = { new = function() return {} end }, ColorSequenceKeypoint = { new = function() return {} end },
    TweenInfo = { new = function() return {} end },
    Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end }),
}, { __index = _G })
env.math = setmetatable({ clamp = function(x, lo, hi) return math.max(lo, math.min(hi, x)) end }, { __index = math })
assert(load(block, "dock", "t", env))()
local D = env.UIAPI.Dock

-- the sheet's order is the drawing tool's order
local tool = io.open((arg[1]:match("^(.*)[/\\]") or ".") .. "/tools/make_dock_icons.py")
if tool then
    local py = tool:read("a"); tool:close()
    local names = {}
    for n in py:match("NAMES = (%b[])"):gmatch('"([%w_]+)"') do names[#names + 1] = n end
    check(table.concat(names, ",") == table.concat(D.ICON_ORDER, ","), "the sheet's order matches tools/make_dock_icons.py")
end
local okAll = true
for _, def in ipairs(D.LIST) do if not D.iconRect(def[1]) then okAll = false; print("     no icon for " .. def[1]) end end
check(okAll, "every dock entry has an icon on the sheet")
-- the voice chat button is 3rd by default, also with an order saved before (moved there once)
local function third() return D.order()[3][1] end
check(third() == "vcb" and #D.order() == #D.LIST, "voice chat is the 3rd dock button")
do
    local whole = src or io.open(arg[1], "rb"):read("a"):gsub("\r\n", "\n")
    local a = whole:find("if (tonumber(Cfg.dockVer) or 0) < 1 then", 1, true)
    local up = assert(load(whole:sub(a, whole:find("\nend\n", a, true) + 4), "upgrade", "t", env))
    for _, saved in ipairs({ "settings,hub,players,esp,vcb", "vcb,settings,hub", "settings,hub,vcb,esp", "settings,hub,esp", "" }) do
        env.Cfg.dockOrder, env.Cfg.dockVer = saved, 0
        up()
        check(third() == "vcb" and #D.order() == #D.LIST, "3rd with the saved order '" .. saved .. "'")
        check(saved == "" or D.order()[1][1] == "settings", "the rest of that order stays")
    end
    env.Cfg.dockOrder = "vcb,settings,hub"; up()
    check(D.order()[1][1] == "vcb", "dragged elsewhere afterwards: it stays there")
    env.Cfg.dockOrder = nil
end
local x, y = D.iconRect("settings")
check(x == 256 and y == 384, "icon cells: settings is the 15th (column 3, row 4)")
check(D.iconRect("nonsense") == nil, "unknown ids have no icon")
check(#D.ICON_ORDER <= 16 and D.ICON_CELL * D.ICON_COLS <= 1024, "the sheet fits in 1024 px (Roblox shrinks bigger images)")
local f = io.open((arg[1]:match("^(.*)[/\\]") or ".") .. "/" .. D.ICON_ART, "rb")
check(f ~= nil, "the sheet is in the repository: " .. D.ICON_ART)
if f then
    local png = f:read("a"); f:close()
    local w = png:byte(17) * 2 ^ 24 + png:byte(18) * 2 ^ 16 + png:byte(19) * 2 ^ 8 + png:byte(20)
    local h = png:byte(21) * 2 ^ 24 + png:byte(22) * 2 ^ 16 + png:byte(23) * 2 ^ 8 + png:byte(24)
    check(png:sub(2, 4) == "PNG" and w == D.ICON_CELL * D.ICON_COLS and h >= math.ceil(#D.ICON_ORDER / D.ICON_COLS) * D.ICON_CELL,
        string.format("the sheet is a %dx%d PNG holding every cell", w, h))
end

-- build: the script waits for the command bar's ScreenGui, then builds the dock
local gui = inst("ScreenGui", {})
env.UIAPI.bar = { FindFirstAncestorOfClass = function() return gui end, IsA = function() return false end }
check(#spawned == 1, "the dock waits for the command bar in its own task")
spawned[1]() -- the build task
local items = D.items
check(items.settings and items.settings.icon ~= nil, "each dock button gets an icon")
check(items.vfx.icon.Visible == false and items.vfx.button.TextTransparency ~= 1 and #downloaded == 0,
    "until the sheet is in, the symbol shows and the icon waits")
check(#spawned >= 2, "the sheet downloads in its own task (the build is not held up)")
for i = 2, #spawned do pcall(spawned[i]) end
check(#downloaded == 1 and downloaded[1][1] == "https://repo/" .. D.ICON_ART and downloaded[1][2] == "dock", "the sheet is fetched from the repository, tag dock")
local n = #spawned
D.loadIcons()
check(#spawned == n and #downloaded == 1, "loaded once")
local it = items.vfx
check(it.icon.Visible == true and it.icon.Image == "rbxasset://dock/" .. D.ICON_ART:match("[^/]+$") and it.button.TextTransparency == 1,
    "the sheet in: the icon shows and the symbol is hidden")
local rx, ry = D.iconRect("vfx")
check(it.icon.ImageRectOffset.X == rx and it.icon.ImageRectOffset.Y == ry and it.icon.ImageRectSize.X == D.ICON_CELL, "the icon shows its own cell")
check(it.icon.ImageColor3 == TEXT, "the icon starts in the theme's text colour")
local NEW = { "NEW" }
it.button.TextColor3 = NEW
local listened = 0
env.H.listen = function() listened = listened + 1 end
items.vcb.button.MouseButton2Click:fire(); check(listened == 1, "right-click on the microphone switches voice commands")
check(it.icon.ImageColor3 == NEW, "a theme / skin change to the button's text colour recolours the icon")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
