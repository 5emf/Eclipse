-- Reanimation window test: lua5.4 tools/test_reanim.lua Eclipse.lua
-- Builds buildReanimPanel with stand-in widgets and a fake engine state (_G._pup_reanimState), then
-- presses the controls and checks they call the engine's functions with the right values.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("local function buildReanimPanel(screenGui)", 1, true))
local b = assert(src:find('\n    showTab("Main")\nend\n', a, true))
local chunk = src:sub(a, b + #'\n    showTab("Main")\nend\n' - 1) .. "\nreturn buildReanimPanel\n"

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- stand-in widgets ---------------------------------------------------------------
local made = {}
local function obj(parent, props)
    local o = props or {}
    o.children = {}
    o.attrs = {}
    function o:SetAttribute(k, v) self.attrs[k] = v end
    function o:GetAttribute(k) return self.attrs[k] end
    function o:IsA(name) return self.ClassName == name or (name == "GuiObject" and self.ClassName == "TextButton") end
    o.Parent = parent
    function o:GetChildren() return { table.unpack(self.children) } end
    function o:Destroy()
        self.dead = true
        if type(self.Parent) == "table" and self.Parent.children then
            for i, c in ipairs(self.Parent.children) do if c == self then table.remove(self.Parent.children, i) break end end
        end
    end
    function o:GetPropertyChangedSignal() return { Connect = function(_, fn) o.onChanged = fn end } end
    o.MouseButton1Click = { Connect = function(_, fn) o.clickHooks = o.clickHooks or {}; table.insert(o.clickHooks, fn) end }
    if type(parent) == "table" and parent.children then
        table.insert(parent.children, o)
        if o.Name then parent[o.Name] = o end
    end
    table.insert(made, o)
    return setmetatable(o, { __index = function(_, k)   -- any Roblox event: Connect works, nothing fires
        if type(k) == "string" and (k:match("Click$") or k:match("Enter$") or k:match("Leave$") or k:match("Began$")
            or k:match("Ended$") or k:match("Changed$") or k:match("Activated$") or k:match("FocusLost$")
            or k:match("Down$") or k:match("Up$") or k:match("Moved$")) then
            return { Connect = function() return { Disconnect = function() end } end }
        end
    end })
end
local function find(pred) for _, o in ipairs(made) do if not o.dead and pred(o) then return o end end end
local function byText(t) return find(function(o) return o.Text == t end) end

-- a fake engine state: every function records its call -----------------------------------------
local calls = {}
local function rec(name) return function(...) calls[#calls + 1] = { name, ... }; return true end end
local function last(name) for i = #calls, 1, -1 do if calls[i][1] == name then return calls[i] end end end
local rs = {
    reanimActive = true, playBinds = { pause = "None", drive = "LeftAlt", fly = "None" }, speedBinds = {},
    flyParts = { head = true }, poleLimbs = { rightArm = true }, attach = {}, livePose = { RightUpperArm = "pose" },
    liveGroup = "rarm", liveSeg = 1, stateAnims = {}, blendStyle = "smooth", torsoStrength = 1,
    animTime = function() return 1.5, 3 end,
}
for _, n in ipairs({ "setBlend", "animSeek", "animHold", "setHeadTrack", "setHeadMode", "setHeadFree", "setTorso",
    "setTorsoStrength", "setTorsoFree", "setFly", "toggleFlyPart", "setFlySpeed", "setLegs", "setLegsLength", "setLegsWobble",
    "setSpider", "setSpiderHeight", "setSpiderSpan", "setStretch", "setStretchReach", "setStretchFree", "setPoint",
    "togglePole", "poleHere", "setPoleLimbs", "setPoleHeight", "movePole", "setAttach", "clearAttach", "setTrickUnlimited",
    "setBlockClicks", "setSyncDelay", "setPairHost", "toggleLive", "setLiveGroup", "setLiveSeg", "setLiveMirror", "setLiveFull",
    "setLiveKeepAnim", "savePlayBinds", "saveSpeedBinds", "stopCurrent", "toggleRecording", "setPause", "setRewind",
    "setReanimSpeedStep", "setNoclip", "saveStateAnims", "startStateLoop", "setSyncTarget", "startSync", "stopSync" }) do
    rs[n] = rec(n)
end

local notes = {}
local captures = {}
local copied = {} -- what the Copy tab asked UIAPI.AnimCopy to do
local Vector3 = { zero = "ZERO" }
local function dim(xs, x, ys, y)
    return { X = { Scale = xs, Offset = x }, Y = { Scale = ys, Offset = y } }
end
local env = setmetatable({
    workspace = { CurrentCamera = { ViewportSize = { Y = tonumber(arg[2]) or 800 } } },
    UDim2 = { fromOffset = function(x, y) return dim(0, x, 0, y) end, new = dim, fromScale = function(x, y) return { x, y } end },
    Color3 = { fromRGB = function(...) return { ... } end, new = function(...) return { ... } end },
    Vector2 = { new = function(x, y) return { X = x, Y = y } end },
    Font = {},
    UDim = { new = function(...) return { ... } end },
    Vector3 = Vector3,
    Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, v) return k .. "." .. v end }) end }),
    Theme = { addBackdrop = function() end },
    Players = { FindFirstChild = function() end },
    PAL = setmetatable({}, { __index = function(_, k) return "PAL." .. k end }),
    RED = "red", LIGHT = "light",
    Cfg = { reanimR6 = true, slowerSteps = 1, fasterSteps = 1 }, cfgSave = function() end,
    make = function(class, props, parent)
        props.ClassName = class
        if class == "ScrollingFrame" then props.CanvasPosition = { X = 0, Y = 0 } end
        return obj(parent, props)
    end,
    corner = function() end,
    stroke = function() return obj(nil, {}) end,
    label = function(parent, props) return obj(parent, props) end,
    uiWindow = function(_, _, _, size) return obj(nil, { Visible = false, Size = size, AnchorPoint = { Y = 0.5 } }) end,
    uiButton = function(parent, text, size, pos, onClick) return obj(parent, { Text = text, Size = size, Position = pos, click = onClick }) end,
    uiSwitch = function(parent, text, _, _, value, onChange)
        local s = obj(parent, { Text = text, value = value, onChange = onChange, isSwitch = true })
        function s.set(v) s.value = v end
        return s
    end,
    uiSlider = function(parent, text, _, _, o)
        local s = obj(parent, { Text = text, o = o, value = o.value, isSlider = true })
        function s.set(v) s.value = v end
        function s.isDragging() return false end
        return s
    end,
    uiDropdown = function(parent, prefix, _, _, options, index, onSelect)
        local d = obj(parent, { prefix = prefix, options = options, index = index, onSelect = onSelect, button = {} })
        function d.set(i) d.index = i end
        function d.get() return d.index end
        function d.refresh() end
        return d
    end,
    uiBox = function(parent, pos, size, ph) return obj(parent, { Text = "", placeholder = ph }) end,
    scrollBody = function(f)
        local body = obj(f, {})
        local y = 0
        return body, function(h) local at = y; y = y + h; return at end
    end,
    sectionTitle = function(parent, add, text) add(28); obj(parent, { Text = text, isTitle = true }) end,
    note = function(t, m, c) notes[#notes + 1] = m end,
    Pup = { pupL = {}, setActive = function() end, reloadCustom = function() return 0, 0 end, ensure = function() return true end },
    Reanim = { active = true },
    pupApi = function() return nil end,
    pupLoadApi = function() end,
    plr = { Name = "me" },
    resolveTargets = function(t) if t == "Bob" then return { { Name = "Bob", DisplayName = "Bobby", Parent = true } } end return {} end,
    UIAPI = {
        syncFns = {}, capturingKey = false,
        AnimCopy = {
            around = function() return {} end, text = function(p) return p.DisplayName .. " @" .. p.Name end,
            find = function(t)
                if t == "Bob" then return { Name = "Bob", DisplayName = "Bobby", Parent = true } end
                if t == "" then return { Name = "Near", DisplayName = "Nearest", Parent = true } end
                return nil, "No player matches " .. t
            end,
            start = function(p, auto) copied[#copied + 1] = { "start", p.Name, auto } end,
            sync = function(p) copied[#copied + 1] = { "sync", p.Name } end, mimic = function(p) copied[#copied + 1] = { "mimic", p.Name } end,
            stop = function() copied[#copied + 1] = { "stop" } end, unsync = function() copied[#copied + 1] = { "unsync" } end,
            unmimic = function() copied[#copied + 1] = { "unmimic" } end,
        },
        keyCapture = function(button, get, onSet, labelFor) captures[#captures + 1] = { button = button, onSet = onSet, get = get, labelFor = labelFor }; return function() button.Text = labelFor(get()) end end,
    },
    genv = { EclipseActive = true },
    conns = {},
    task = { spawn = function(fn, ...) return fn(...) end, wait = function() end, defer = function(fn) fn() end, delay = function() end },
    typeof = function(v) return type(v) end,
    _G = { _pup_reanimState = rs },
}, { __index = function(_, k)
    local v = _G[k]
    if v == nil then error("missing name in the test: " .. tostring(k), 2) end
    return v
end })
math.atan2 = math.atan2 or math.atan
math.clamp = math.clamp or function(v, lo, hi) return math.max(lo, math.min(hi, v)) end
table.find = table.find or function(t, v) for i, x in ipairs(t) do if x == v then return i end end end

local fitStart = assert(src:find("-- Windows taller than WINDOW_MAX_H", 1, true))
local fitEnd = assert(src:find("-- Mobile / touch (`UIAPI.Mobile`", fitStart, true))
assert(load(src:sub(fitStart, fitEnd - 1), "fitWindow", "t", env))()
local build = assert(load(chunk, "buildReanimPanel", "t", env))()
local ok, err = pcall(build, {})
check(ok, "the window builds" .. (ok and "" or (": " .. tostring(err))))
if not ok then os.exit(1) end

-- open it: the sync loop runs once (task.wait turns it off)
local win = made[1]
env.task.wait = function() win.Visible = false end
win.Visible = true
win.onChanged()
check(true, "opened and synced without errors")

-- tabs
local function tabButton(name) return find(function(o) return o.Name == name and o.Parent == win.Tabs and o.click end) end
check(win:GetAttribute("EclipseScrollBody") and not win.EclipseWindowScroll, "window fitting leaves all pages independent")
local rail = win.Tabs
check(rail.ClassName == "ScrollingFrame" and rail.Size.Y.Scale == 1 and rail.ScrollingDirection == "ScrollingDirection.Y", "sidebar scrolls within the fitted height")
for _, t in ipairs({ "Main", "Preloaded", "Favorites", "Custom", "States", "Live", "Tricks", "Copy", "Keys" }) do
    local button = tabButton(t)
    check(button and button.Position.Y.Offset + button.Size.Y.Offset <= rail.CanvasSize.Y.Offset, "reachable tab " .. t)
end

tabButton("Keys").click()
check(rail.CanvasPosition.Y + win.Size.Y.Offset + rail.Size.Y.Offset == rail.CanvasSize.Y.Offset
    and win.Keys.Visible and not win.Main.Visible, "the last tab scrolls fully into view")
tabButton("Main").click()
check(rail.CanvasPosition.Y == 0 and win.Main.Visible, "return to the first tab")

local function switchNamed(text) return find(function(o) return o.isSwitch and o.Text and o.Text:find(text, 1, true) end) end
local function sliderNamed(text) return find(function(o) return o.isSlider and o.Text and o.Text:find(text, 1, true) end) end
local function press(text) local o = byText(text); assert(o and o.click, "no button " .. text); o.click() end

-- Main: blend style, timeline, hold
local blendDd = find(function(o) return o.options and type(o.options) == "table" and tostring(o.options[2]):find("Snappy", 1, true) end)
blendDd.onSelect(2)
check(last("setBlend") and last("setBlend")[3] == "snappy", "blend style Snappy")
local seek = sliderNamed("Position")
check(seek and math.abs(seek.value - 0.5) < 1e-9, "timeline shows 1.5 of 3 s")
seek.o.onChange(0.25)
check(last("animSeek") and math.abs(last("animSeek")[2] - 0.75) < 1e-9, "timeline seeks to 0.75 s")
check(seek.o.format(0.5) == "1.5 / 3.0s", "timeline label")
switchNamed("Hold the last frame").onChange(true)
check(last("animHold") and last("animHold")[2] == true, "hold last frame")

-- Tricks
local function sw(text, fn, val) switchNamed(text).onChange(val ~= false); local c = last(fn); check(c and c[2] == (val ~= false), text .. " -> " .. fn) end
sw("Look around during animations", "setHeadTrack")
press("Follows the mouse"); check(last("setHeadMode")[2] == "mouse", "head follows the mouse")
sw("Unlock head rotation", "setHeadFree")
sw("Lean and turn with the camera", "setTorso")
press("Strong"); check(last("setTorsoStrength")[2] == 1.5, "torso strength Strong")
sw("Unlock torso rotation", "setTorsoFree")
sw("Fly only the parts you pick", "setFly")
press("L leg"); check(last("toggleFlyPart")[2] == "leftLeg", "fly part L leg")
sliderNamed("Speed (studs").o.onChange(80); check(last("setFlySpeed")[2] == 80, "fly speed")
sw("Stand tall on stretched legs", "setLegs")
sliderNamed("Length").o.onChange(4); check(last("setLegsLength")[2] == 4, "legs length")
sw("Wobbly legs", "setLegsWobble")
sw("Crawl on arched legs", "setSpider")
sliderNamed("Height (how high").o.onChange(1); check(last("setSpiderHeight")[2] == 1, "spider height")
sliderNamed("Reach (how far your legs").o.onChange(5); check(last("setSpiderSpan")[2] == 5, "spider reach")
sw("Hold a click on a surface to grab it", "setStretch")
sliderNamed("Reach").o.onChange(90)
sw("Free reach", "setStretchFree")
sw("Hold a click to point at things", "setPoint")
press("Pole on"); check(last("togglePole") ~= nil, "pole on")
press("Pole here"); check(last("poleHere") ~= nil, "pole here")
press("Place the picked limbs with a click"); check(last("movePole") ~= nil, "place poles")
sw("Unlimited range", "setTrickUnlimited")
sw("Block the game's click menus", "setBlockClicks")

-- attach: needs a player name, then grabs; clicking again lets go
local whoBox = find(function(o) return o.placeholder and o.placeholder:find("hold on to", 1, true) end)
local rArm = find(function(o) return o.Text == "R arm" and o.click and o.Parent and o.Parent.children and #calls >= 0 end)
local attachButtons = {}
for _, o in ipairs(made) do if o.Text == "R arm" and o.click then attachButtons[#attachButtons + 1] = o end end
local attachR = attachButtons[#attachButtons]       -- the last "R arm" is the attach row (fly, pole come first)
attachR.click()
check(notes[#notes] and notes[#notes]:find("hold on to", 1, true), "attach asks who first")
whoBox.Text = "Bob"
attachR.click()
check(last("setAttach") and last("setAttach")[2] == "rightArm" and last("setAttach")[3].Name == "Bob", "right arm grabs Bob")
rs.attach.rightArm = { DisplayName = "Bobby", Parent = true }
attachR.click()
check(last("setAttach")[3] == nil, "clicking again lets go")
press("Let go all"); check(last("clearAttach") ~= nil, "let go all")

-- Copy: the buttons go through UIAPI.AnimCopy (tools/test_build318.lua), the box or the nearest player picks who
local who = find(function(o) return o.placeholder == "...or type a name" end)
local function did(what, name) local c = copied[#copied]; return c and c[1] == what and c[2] == name end
who.Text = "  @Bob "
press("Mimic them"); check(did("mimic", "Bob"), "Mimic goes to the typed player")
press("Sync to them"); check(did("sync", "Bob"), "Sync goes to the typed player")
press("Copy animations"); check(did("start", "Bob") and copied[#copied][3] == false, "Copy animations of the typed player")
who.Text = ""
press("Copy animations"); check(did("start", "Near") and copied[#copied][3] == true, "an empty box follows whoever is nearest")
who.Text = "zzz"
local nCopied = #copied
press("Sync to them"); check(#copied == nCopied and notes[#notes]:find("No player matches", 1, true), "an unknown name is refused with a reason")
who.Text = ""
press("Stop copying"); check(did("stop"), "stop copying")
press("Stop sync"); check(did("unsync"), "stop sync")
press("Stop mimic"); check(did("unmimic"), "stop mimic")
-- Copy: sync delay + pair mode
sliderNamed("Sync delay").o.onChange(1.5); check(last("setSyncDelay")[2] == 1.5, "sync delay")
sw("Pair mode", "setPairHost")

-- Live
switchNamed("Live mode (move limbs").onChange(true); check(last("toggleLive") ~= nil, "live mode on")
local groupDd = find(function(o) return o.prefix == "Limb: " end)
groupDd.onSelect(5); check(last("setLiveGroup")[2] == "lleg", "live limb: left leg")
local segDd = find(function(o) return o.prefix == "Part: " end)
local opts = segDd.options()
check(#opts == 3 and opts[3] == "Hand / foot", "R15 arm has three parts")
segDd.onSelect(2); check(last("setLiveSeg")[2] == 2, "live part: lower")
sw("Mirror", "setLiveMirror")
sliderNamed("Follow speed").o.onChange(1.6); check(rs.liveSens == 1.6, "follow speed")
sw("Full rotation", "setLiveFull")
sw("Keep animations", "setLiveKeepAnim")
rs.liveActive = true
press("Reset every limb"); check(rs.livePose.RightUpperArm == "ZERO", "reset every limb")
rs.livePose.LeftUpperLeg = "pose"; rs.liveGroup = "lleg"; rs.liveSeg = 1
press("Reset this limb"); check(rs.livePose.LeftUpperLeg == "ZERO", "reset this limb")

-- Keys: every engine key, keyboard only, saved
local pauseCap
for _, c in ipairs(captures) do
    local lbl = find(function(o) return o.Text == "Pause (tap: toggle, hold: pause)" end)
    if lbl and c.get() == "None" and not pauseCap then pauseCap = c end
end
check(#captures >= 19, "a key button for every engine action (" .. #captures .. ")")
pauseCap.onSet("P")
check(rs.playBinds.pause == "P" and last("savePlayBinds") ~= nil, "Pause key set to P and saved")
pauseCap.onSet("MouseButton2")
check(rs.playBinds.pause == "P" and notes[#notes]:find("keyboard", 1, true), "mouse buttons refused")
pauseCap.onSet("")
check(rs.playBinds.pause == "None", "Backspace clears to None")

-- speed keys: add one, bind it, change its speed, remove it
press("+ Add a speed key")
check(#rs.speedBinds == 1 and rs.speedBinds[1].speed == 20 and last("saveSpeedBinds"), "speed key added (2.0x)")
local spCap = captures[#captures]
spCap.onSet("Z")
check(rs.speedBinds[1].key == "Z", "speed key bound to Z")
local sp = find(function(o) return o.isSlider and o.o and o.o.min == 1 and o.o.max == 30 end)
sp.o.onChange(5)
check(rs.speedBinds[1].speed == 5 and sp.o.format(5) == "0.5x", "speed key speed 0.5x")
press("Remove")
check(#rs.speedBinds == 0, "speed key removed")


-- Preloaded (build 193): second tab, nothing fetched until it is opened
do
    check(src:find('local TABS = { "Main", "Preloaded", "Favorites", "Custom"', 1, true) ~= nil, "Preloaded is the second tab, Favorites the third")
    local gets, files = {}, {}
    local index = '[{"name":"Wave","file":"Wave.lua","bytes":20},{"name":"bad","file":"../x.lua"},{"name":"Dance Fast","file":"Dance Fast.lua"}]'
    env.SETTINGS = { Auras = { assetBase = "https://repo/" } }
    env.HttpService = { JSONDecode = function(_, s2)
        -- the stand-in only needs this one index
        return { { name = "Wave", file = "Wave.lua", bytes = 20 }, { name = "bad", file = "../x.lua" }, { name = "Dance Fast", file = "Dance Fast.lua" } }
    end }
    env.game = { HttpGet = function(_, url)
        gets[#gets + 1] = url
        if url:find("index_v1.json", 1, true) then return index end
        return ("x"):rep(20)
    end }
    env.isfile = function(p2) return files[p2] ~= nil end
    local reads = 0
    env.readfile = function(p2) reads = reads + 1; return files[p2] end
    env.writefile = function(p2, s2) files[p2] = s2 end
    env.isfolder = function() return true end
    env.makefolder = function() end
    check(#gets == 0, "nothing downloaded while the window is built")
    local P = env.UIAPI.Preloaded
    local clean = P.clean({ { name = "b", file = "b.lua" }, { name = "A", file = "A.lua", bytes = 3 }, { name = "x", file = "../evil.lua" }, "junk", { name = "y" } })
    check(#clean == 2 and clean[1].name == "A" and clean[2].name == "b", "the index is cleaned (no paths out of the folder) and sorted")
    check(#P.filter(clean, "a") == 1 and #P.filter(clean, "") == 2 and #P.filter(clean, "zz") == 0, "search keeps names with every word")
    local tab = tabButton("Preloaded")
    tab.click()
    check(#gets == 1 and gets[1] == "https://repo/anims/index_v1.json", "opening the tab loads the list (once)")
    tab.click()
    check(#gets == 1, "opening it again does not load it again")
    local row = find(function(o) return o.Text == "  Wave" end)
    check(row ~= nil and find(function(o) return o.Text == "  bad" end) == nil, "the list shows the clean entries")
    local played
    rs.playAnim = function(n, path) played = { n, path } end
    local path = P.fetch({ name = "Wave", file = "Wave.lua", bytes = 20 })
    check(path == "Eclipse/preloaded/Wave.lua" and files[path] and gets[#gets] == "https://repo/anims/Wave.lua", "a file is downloaded the first time")
    local n = #gets
    P.fetch({ name = "Wave", file = "Wave.lua", bytes = 20 })
    check(#gets == n and reads == 0, "replay checks existence without rereading the entire file")
    files[path] = nil
    P.fetch({ name = "Wave", file = "Wave.lua", bytes = 20 })
    check(#gets == n + 1 and files[path], "recover a missing local copy")
    local oldGet = env.game.HttpGet
    local downloads = 0
    env.game.HttpGet = function()
        downloads = downloads + 1
        coroutine.yield()
        return ("x"):rep(20)
    end
    env.Instance = { new = function(class)
        assert(class == "BindableEvent")
        local waiter
        return { Event = { Wait = function() waiter = coroutine.running(); coroutine.yield() end },
            Fire = function() assert(coroutine.resume(waiter)) end, Destroy = function() end }
    end }
    local entry = { file = "Shared.lua", bytes = 20 }
    local first, second
    local loadOne = coroutine.wrap(function() first = P.fetch(entry) end)
    local loadTwo = coroutine.wrap(function() second = P.fetch(entry) end)
    loadOne(); loadTwo(); loadOne()
    check(first and first == second and downloads == 1, "two simultaneous requests share one download")
    local slow = find(function(o) return o.Text == "  Dance Fast" end)
    local playSlow = coroutine.wrap(slow.clickHooks[1])
    playSlow()
    row.clickHooks[1]()
    playSlow()
    check(played and played[1] == "Wave", "late downloads do not interrupt newer selections")
    env.game.HttpGet = oldGet
    check(P.fetch({ name = "Wave", file = "Wave.lua", bytes = 21 }) == nil, "a download of the wrong size is refused")
end
-- A long page followed by one row used to leave the new page scrolled into blank space.
do
    local items = {}
    for i = 1, 41 do
        local name = string.format("Move%02d", i)
        items[i] = { name = name, file = name .. ".lua", url = name .. ".lua" }
    end
    rs.customItems, rs.favsItems = items, items
    env.HttpService.JSONDecode = function() return items end
    press("Reload")
    env.task.delay = function(_, fn) fn() end
    for _, name in ipairs({ "Preloaded", "Custom", "Favorites" }) do
        tabButton(name).click()
        local page = win[name]
        local list = find(function(o) return o.Parent == page and o.ClassName == "ScrollingFrame" end)
        local search = find(function(o) return o.Parent == page and o.placeholder and o.placeholder:match("^Search") end)
        local function button(text)
            return find(function(o) return o.Parent == page.Pager and o.Text == text end)
        end
        local function rows()
            local n = 0
            for _, child in ipairs(list:GetChildren()) do if child:IsA("TextButton") then n = n + 1 end end
            return n
        end
        local height = win.Size.Y.Offset + page.Size.Y.Offset
        local bottom = list.Position.Y.Offset + height + list.Size.Y.Offset
        check(page.Visible and page.Parent == win and rows() == 40, name .. " opens with 40 rows")
        check(height + list.Size.Y.Offset >= 52 and bottom <= height + page.Pager.Position.Y.Offset
            and page.Pager.Parent == page and search.Parent == page, name .. " search and pager stay outside the list")
        list.CanvasPosition = env.Vector2.new(0, 800)
        button("Next  >").click()
        check(rows() == 1 and list.CanvasPosition.Y == 0, name .. " short last page starts at the top")
        button("<  Prev").click()
        check(rows() == 40 and list.CanvasPosition.Y == 0, name .. " previous page restored")
        list.CanvasPosition = env.Vector2.new(0, 800)
        search.Text = "Move41"
        search.onChanged()
        check(rows() == 1 and list.CanvasPosition.Y == 0, name .. " search resets the offset")
    end
end
do
    local titles, filters = 0, 0
    local items = {}
    for i = 1, 2000 do
        local name = "Anim" .. i
        items[i] = { name = name, file = name .. ".lua", url = name .. ".lua" }
    end
    rs.customItems = items
    env._G._pup_reanimLayout = { title = function(n) titles = titles + 1; return n end }
    local P = env.UIAPI.Preloaded
    local filter = P.filter
    P.filter = function(...) filters = filters + 1; return filter(...) end
    env.HttpService.JSONDecode = function() return items end
    for _, name in ipairs({ "Custom", "Preloaded" }) do
        local page = win[name]
        local search = find(function(o) return o.Parent == page and o.placeholder and o.placeholder:match("^Search") end)
        search.Text = ""
        tabButton(name).click()
        if name == "Custom" then
            check(titles == 40, "only the visible 40 of 2000 titles are resolved")
            local before = #made
            rs.reanimCurrentName = "Anim2"
            win.Visible = true
            env.UIAPI.syncFns.reanim()
            check(before == #made and titles == 40 and byText("Anim2").TextColor3 == "PAL.ACCENT",
                "changing playback updates the highlight without recreating rows")
        else
            press("Reload")
        end
        find(function(o) return o.Parent == page.Pager and o.Text == "Next  >" end).click()
        if name == "Custom" then check(titles == 80, "page two resolves just 40 more titles")
        else check(filters == 1, "page two reuses the filtered preloaded index") end
    end
end
do
    local scans = 0
    env.Pup.customList = rs.customItems
    env.Pup.reloadCustom = function() scans = scans + 1 end
    tabButton("Main").click()
    win.Visible = true
    win.onChanged()
    tabButton("Preloaded").click()
    check(scans == 0, "reopening on Main and browsing Preloaded skips the custom folder scan")
    tabButton("Custom").click()
    tabButton("Main").click()
    tabButton("Custom").click()
    check(scans == 1, "only the first Custom visit per open requests a scan")
end
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
