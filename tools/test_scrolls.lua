-- One scroll per window (build 199): UIAPI.fitWindow + UIAPI.Scrolls on stand-in GUI objects that work
-- out AbsolutePosition / AbsoluteSize like Roblox does for plain frames. usage: lua5.4 tools/test_scrolls.lua Eclipse.lua
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local a = assert(src:find("-- Windows taller than WINDOW_MAX_H", 1, true))
local b = assert(src:find("-- Mobile / touch (`UIAPI.Mobile`", a, true))
local block = src:sub(a, b - 1)

local fails = 0
local function check(ok, what) print((ok and "ok   " or "FAIL ") .. what); if not ok then fails = fails + 1 end end

-- UDim2 / Vector2 stand-ins
local U = {}
U.__index = U
local function udim2(xs, xo, ys, yo) return setmetatable({ X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } }, U) end
U.__add = function(p, q) return udim2(p.X.Scale + q.X.Scale, p.X.Offset + q.X.Offset, p.Y.Scale + q.Y.Scale, p.Y.Offset + q.Y.Offset) end
local function v2(x, y) return { X = x, Y = y } end
local Enum = { ScrollingDirection = { X = "X", Y = "Y", XY = "XY" }, AutomaticSize = { None = "None", X = "AX", Y = "AY", XY = "AXY" } }

-- instances
local Inst = {}
local function signal() local s = { fns = {} }; function s:Connect(fn) table.insert(s.fns, fn); return { Disconnect = function() end } end; function s:Fire(...) for _, f in ipairs(s.fns) do f(...) end end; return s end
local deferred = {}
local function new(class, props, parent)
    local o = setmetatable({ ClassName = class, _kids = {}, _attr = {}, _sig = {}, _asig = {}, Name = class,
        Size = udim2(0, 0, 0, 0), Position = udim2(0, 0, 0, 0), AnchorPoint = v2(0, 0), Visible = true,
        AutomaticSize = "None", DescendantAdded = signal() }, Inst)
    if class == "ScrollingFrame" then
        rawset(o, "ScrollingEnabled", true); rawset(o, "ScrollingDirection", "Y"); rawset(o, "CanvasSize", udim2(0, 0, 0, 0))
        rawset(o, "AutomaticCanvasSize", "None"); rawset(o, "CanvasPosition", v2(0, 0)); rawset(o, "ScrollBarThickness", 3)
    end
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end
local GUI = { GuiObject = true, Frame = true, ScrollingFrame = true, TextButton = true, TextLabel = true, ImageLabel = true }
function Inst.__index(o, k)
    local m = rawget(Inst, k); if m then return m end
    if k == "AbsoluteSize" then return o:_abs().size end
    if k == "AbsolutePosition" then return o:_abs().pos end
    if k == "AbsoluteWindowSize" then return o:_abs().size end
    if k == "AbsoluteCanvasSize" then
        if o.AutomaticCanvasSize == "AY" or o.AutomaticCanvasSize == "AXY" then
            local bottom = 0
            for _, c in ipairs(o._kids) do
                if GUI[c.ClassName] then local r = c:_abs(); bottom = math.max(bottom, r.pos.Y - o:_abs().pos.Y + r.size.Y) end
            end
            return v2(0, math.max(bottom, o:_abs().size.Y))
        end
        return v2(0, math.max(o.CanvasSize.Y.Scale * o:_abs().size.Y + o.CanvasSize.Y.Offset, o:_abs().size.Y))
    end
    if k == "Parent" then return rawget(o, "_parent") end
    return nil
end
function Inst.__newindex(o, k, v)
    if k == "Parent" then
        local old = rawget(o, "_parent")
        if old then for i, c in ipairs(old._kids) do if c == o then table.remove(old._kids, i) break end end end
        rawset(o, "_parent", v)
        if v then
            table.insert(v._kids, o)
            local p = v
            while p do
                p.DescendantAdded:Fire(o)
                if p.ClassName == "ScrollingFrame" and p._sig.AbsoluteCanvasSize then p._sig.AbsoluteCanvasSize:Fire() end
                p = rawget(p, "_parent")
            end
        end
        return
    end
    local before = o.ClassName == "ScrollingFrame" and o.AbsoluteCanvasSize and o.AbsoluteCanvasSize.Y
    rawset(o, k, v)
    -- a change below a scrolling area with an automatic canvas changes its canvas
    local p = rawget(o, "_parent")
    while p do
        if p.ClassName == "ScrollingFrame" and p._sig.AbsoluteCanvasSize then p._sig.AbsoluteCanvasSize:Fire() end
        p = rawget(p, "_parent")
    end
    if o._sig[k] then o._sig[k]:Fire() end
end
function Inst:_abs()
    local p = rawget(self, "_parent")
    if not p or p.ClassName == "ScreenGui" then
        local W, H = p and 1000 or 0, p and 800 or 0
        local sx, sy = self.Size.X.Scale * W + self.Size.X.Offset, self.Size.Y.Scale * H + self.Size.Y.Offset
        return { pos = v2(self.Position.X.Scale * W + self.Position.X.Offset - self.AnchorPoint.X * sx, self.Position.Y.Scale * H + self.Position.Y.Offset - self.AnchorPoint.Y * sy), size = v2(sx, sy) }
    end
    local pr = p:_abs()
    local W, H = pr.size.X, pr.size.Y
    local base = pr.pos
    if p.ClassName == "ScrollingFrame" then
        -- children of a scrolling area are placed on its canvas
        local cs = p.CanvasSize
        if p.AutomaticCanvasSize == "None" then H = cs.Y.Scale * H + cs.Y.Offset > 0 and (cs.Y.Scale * H + cs.Y.Offset) or H end
        base = v2(base.X, base.Y - p.CanvasPosition.Y)
    end
    -- a UIListLayout stacks children
    local list
    for _, c in ipairs(p._kids) do if c.ClassName == "UIListLayout" then list = c end end
    local sx, sy = self.Size.X.Scale * W + self.Size.X.Offset, self.Size.Y.Scale * H + self.Size.Y.Offset
    if list then
        local y = 0
        for _, c in ipairs(p._kids) do
            if GUI[c.ClassName] then
                if c == self then return { pos = v2(base.X, base.Y + y), size = v2(sx, sy) } end
                y = y + (c.Size.Y.Scale * H + c.Size.Y.Offset) + 4
            end
        end
    end
    return { pos = v2(base.X + self.Position.X.Scale * W + self.Position.X.Offset - self.AnchorPoint.X * sx,
        base.Y + self.Position.Y.Scale * H + self.Position.Y.Offset - self.AnchorPoint.Y * sy), size = v2(sx, sy) }
end
function Inst:GetChildren() local t = {}; for i, c in ipairs(self._kids) do t[i] = c end; return t end
function Inst:GetDescendants() local t = {}; local function w(o) for _, c in ipairs(o._kids) do t[#t + 1] = c; w(c) end end; w(self); return t end
function Inst:IsA(c)
    if c == "GuiObject" then return GUI[self.ClassName] == true end
    if c == "LayerCollector" then return self.ClassName == "ScreenGui" end
    if c == "UIGridStyleLayout" then return self.ClassName == "UIListLayout" or self.ClassName == "UIGridLayout" end
    if c == "UIComponent" then return self.ClassName:sub(1, 2) == "UI" end
    return self.ClassName == c
end
function Inst:FindFirstChildWhichIsA(c) for _, k in ipairs(self._kids) do if k:IsA(c) then return k end end end
function Inst:FindFirstAncestor(name) local p = rawget(self, "_parent"); while p do if p.Name == name then return p end; p = rawget(p, "_parent") end end
function Inst:GetAttribute(k) return self._attr[k] end
function Inst:SetAttribute(k, v) self._attr[k] = v; if self._asig[k] then self._asig[k]:Fire() end end
function Inst:GetPropertyChangedSignal(k) self._sig[k] = self._sig[k] or signal(); return self._sig[k] end
function Inst:GetAttributeChangedSignal(k) self._asig[k] = self._asig[k] or signal(); return self._asig[k] end

local UIAPI = {}
local env = setmetatable({
    UIAPI = UIAPI, Enum = Enum, PAL = { DIM = "dim" },
    UDim2 = { new = udim2, fromOffset = function(x, y) return udim2(0, x, 0, y) end, fromScale = function(x, y) return udim2(x, 0, y, 0) end },
    Vector2 = { new = v2 },
    make = function(class, props, parent) return new(class, props, parent) end,
    workspace = { CurrentCamera = { ViewportSize = v2(1000, 800) } },
    task = { defer = function(fn) deferred[#deferred + 1] = fn end },
}, { __index = _G })
assert(load(block, "=fitWindow", "t", env))()
local Sc = UIAPI.Scrolls
local function run() while #deferred > 0 do local fn = table.remove(deferred, 1); fn() end end
local sg = new("ScreenGui")
local function window(h) return new("Frame", { Name = "w", Size = udim2(0, 400, 0, h), Position = udim2(0, 100, 0, 20) }, sg) end
local function rows(list, n) for i = 1, n do new("TextButton", { Size = udim2(1, 0, 0, 26) }, list) end end

-- 1. a list inside a scrollBody window: it stops scrolling and grows; what is below it moves down
do
    local f = window(400)
    local body = new("ScrollingFrame", { Size = udim2(1, -8, 1, -50), Position = udim2(0, 4, 0, 42), CanvasSize = udim2(0, 0, 0, 380) }, f)
    f:SetAttribute("EclipseScrollBody", true)
    new("TextLabel", { Size = udim2(1, 0, 0, 20), Position = udim2(0, 0, 0, 10) }, body)
    local list = new("ScrollingFrame", { Size = udim2(1, -24, 0, 120), Position = udim2(0, 12, 0, 40), AutomaticCanvasSize = "AY" }, body)
    new("UIListLayout", {}, list)
    rows(list, 10) -- 10 x 30 = 300 px of rows
    local below = new("TextButton", { Size = udim2(0, 100, 0, 30), Position = udim2(0, 12, 0, 170) }, body)
    local above = body._kids[1]
    Sc.watch(f); run()
    check(list.ScrollingEnabled == false and list:GetAttribute("EclipseFlat"), "a list inside the scrolling body stops scrolling")
    check(math.abs(list.AbsoluteSize.Y - list.AbsoluteCanvasSize.Y) < 1 and list.AbsoluteSize.Y > 290, "it is as tall as all its rows (" .. list.AbsoluteSize.Y .. " px)")
    check(below.Position.Y.Offset == 170 + (list.AbsoluteSize.Y - 120), "the button under it moved down by the same amount")
    check(above.Position.Y.Offset == 10, "what is above it stays")
    check(body.CanvasSize.Y.Offset == 380 + (list.AbsoluteSize.Y - 120), "the window's one scroll grew to hold it")
    check(body.ScrollingEnabled == true, "the body is the one scroll")
    -- rows added later (a refresh): the list grows again
    local before = list.AbsoluteSize.Y
    rows(list, 3); run()
    check(list.AbsoluteSize.Y > before + 80 and below.Position.Y.Offset == 170 + (list.AbsoluteSize.Y - 120), "more rows later: it grows and pushes again")
    -- a list made later inside the body is handled too
    local late = new("ScrollingFrame", { Size = udim2(1, 0, 0, 60), Position = udim2(0, 0, 0, 900), AutomaticCanvasSize = "AY" }, body)
    new("UIListLayout", {}, late); rows(late, 5); run()
    check(late:GetAttribute("EclipseFlat") and late.AbsoluteSize.Y > 140, "a list added later is flattened too")
end

-- 2. a too-tall window whose list is sized with the window: it just shrinks, no window scroll
do
    local f = window(700)
    new("TextLabel", { Size = udim2(1, 0, 0, 40) }, f)
    local list = new("ScrollingFrame", { Size = udim2(1, -32, 1, -140), Position = udim2(0, 16, 0, 88), AutomaticCanvasSize = "AY" }, f)
    new("UIListLayout", {}, list); rows(list, 40)
    new("TextButton", { Size = udim2(0, 100, 0, 28), Position = udim2(0, 16, 1, -44) }, f)
    UIAPI.fitWindow(f, 40); Sc.watch(f); run()
    local wrapped = false
    for _, c in ipairs(f._kids) do if c.Name == "EclipseWindowScroll" then wrapped = true end end
    check(f.Size.Y.Offset == 480 and not wrapped, "shrunk to 480 without a window scroll")
    check(list.ScrollingEnabled == true and not list:GetAttribute("EclipseFlat"), "its list is the one scroll")
end

-- 3. a too-tall window with controls at fixed pixels low down: wrapped, and the list inside stops scrolling
do
    local f = window(700)
    new("TextLabel", { Size = udim2(1, 0, 0, 40) }, f)
    UIAPI.markChrome(f)
    local list = new("ScrollingFrame", { Size = udim2(0, 368, 0, 200), Position = udim2(0, 16, 0, 60), AutomaticCanvasSize = "AY" }, f)
    new("UIListLayout", {}, list); rows(list, 20)
    local low = new("TextButton", { Size = udim2(0, 100, 0, 28), Position = udim2(0, 16, 0, 640) }, f)
    UIAPI.fitWindow(f, 40); Sc.watch(f); run()
    local scroll
    for _, c in ipairs(f._kids) do if c.Name == "EclipseWindowScroll" then scroll = c end end
    check(scroll ~= nil, "controls below the new bottom: the window scrolls as a whole")
    check(list:GetAttribute("EclipseFlat") and list.ScrollingEnabled == false, "and the list inside stops scrolling")
    local grow = list.AbsoluteSize.Y - 200
    check(grow > 300 and low.Position.Y.Offset == 640 + grow, "the low button moved down under the whole list")
    check(scroll.CanvasSize.Y.Offset == 700 - 40 + 6 + grow, "the window scroll's canvas grew by the list's growth")
    check(f._kids[1].Name == "TextLabel" and f._kids[1].Parent == f, "the title bar stays fixed")
end

-- 4. left alone: sideways tab bars, kept lists, a window's only list
do
    local f = window(400)
    local body = new("ScrollingFrame", { Size = udim2(1, 0, 1, -40), Position = udim2(0, 0, 0, 40), CanvasSize = udim2(0, 0, 0, 600) }, f)
    local tabs = new("ScrollingFrame", { Size = udim2(1, 0, 0, 28), ScrollingDirection = "X" }, body)
    local kept = new("ScrollingFrame", { Size = udim2(1, 0, 0, 100), Position = udim2(0, 0, 0, 40) }, body)
    kept:SetAttribute("EclipseKeepScroll", true)
    Sc.watch(f); run()
    check(tabs.ScrollingEnabled == true and kept.ScrollingEnabled == true and body.ScrollingEnabled == true, "tab bars and kept lists stay scrollable; the only scroll stays")
    local g = window(300)
    local only = new("ScrollingFrame", { Size = udim2(1, 0, 1, -40), Position = udim2(0, 0, 0, 40) }, g)
    Sc.watch(g); run()
    check(only.ScrollingEnabled == true, "a window's only scroll is untouched")
end

-- 5. endless lists follow the window's scroll once flattened
do
    local f = window(400)
    local body = new("ScrollingFrame", { Size = udim2(1, 0, 1, -40), Position = udim2(0, 0, 0, 40), CanvasSize = udim2(0, 0, 0, 380) }, f)
    local grid = new("ScrollingFrame", { Size = udim2(1, 0, 0, 120), Position = udim2(0, 0, 0, 20), AutomaticCanvasSize = "AY" }, body)
    new("UIListLayout", {}, grid); rows(grid, 20)
    Sc.watch(f); run()
    check(Sc.scroller(grid) == body, "the end of a flattened list is watched on the window's scroll")
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
