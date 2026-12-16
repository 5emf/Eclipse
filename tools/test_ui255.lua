-- Build 255 UI changes: lua5.4 tools/test_ui255.lua Eclipse.lua
-- notes scale with their text, several windows (one layer each), confirm dialogs on moderation buttons,
-- the per-player voice slider, the script volume.
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a"):gsub("\r\n", "\n")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function slice(from, to)
    local a = assert(src:find(from, 1, true), from)
    local b = assert(src:find(to, a, true), to)
    return src:sub(a, b - 1)
end
local mathx = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math })

-- notes
do
    local env = setmetatable({ UIAPI = {}, math = mathx }, { __index = _G })
    assert(load(slice("function UIAPI.noteTime", "UIAPI.NOTE_MAX"), "noteTime", "t", env))()
    local T = env.UIAPI.noteTime
    check(T("Fly", "On") == 2.5, "a short note stays 2.5 s")
    check(T("Players", string.rep("x", 60)) > 3.5 and T("Players", string.rep("x", 60)) < 6, "a longer note stays longer")
    check(T("x", string.rep("y", 500)) == 6, "never more than 6 s")
    local fn = slice("local function sendFlatNotification", "task.spawn(function()")
    check(fn:find('MS.play, "info"', 1, true) and fn:find('MS.play, "denied"', 1, true), "notes play Information, errors Menu_Denied")
    check(fn:find("GetTextSize", 1, true) and fn:find("TextWrapped = true", 1, true), "the note grows with its text")
    check(src:find("notifGui.DisplayOrder = 45", 1, true), "notes draw over the window layers")
end

-- window layers
do
    local env = setmetatable({}, { __index = _G })
    local code = slice("    function UIAPI.layerOrders", "    local function raiseLayer")
    assert(load("local UIAPI = {}\n" .. code .. "\nreturn UIAPI", "layers", "t", env))
    local U = load("local UIAPI = {}\n" .. code .. "\nreturn UIAPI", "layers", "t", env)()
    local new = U.layerOrders({ 30, 12, 35, 20 }, 6)
    check(new[2] == 6 and new[4] == 7 and new[1] == 8 and new[3] == 9, "squeezing the layers keeps their order")
    local w = slice("local function uiWindow(", "local function uiButton(")
    check(w:find("UIAPI.windowLayer(screenGui, key)", 1, true), "every window gets its own layer")
    check(not w:find("one window at a time", 1, true) and not w:find("other.Visible = false", 1, true), "opening a window no longer closes the others")
    check(w:find("MenuSound.window", 1, true), "windows make the open / close sound")
    check(src:find('local layer = UIAPI.windowLayer(screenGui, (title:match("^%S+")', 1, true), "Settings / Output get a layer too")
    check(src:find("for _, l in ipairs(genv.EclipseLayers or {}) do pcall(function() l:Destroy() end) end", 1, true), "layers are removed on re-execute / shutdown")
end

-- confirm dialogs
do
    local owner = slice("local function buildOwnerPanel", "    uiButton(body, \"Refresh\"")
    for _, name in ipairs({ "Kick", "Ban from script", "Server ban", "Lift server ban", "Unban" }) do
        check(owner:find('uiButton(body, "' .. name .. '", UDim2.fromOffset(half, 30), UDim2.fromOffset(12' , 1, true)
            and owner:find('"' .. name .. '"', 1, true), "Owner window " .. name .. " button exists")
    end
    local n = 0
    for _ in owner:gmatch("UIAPI%.confirmed%(") do n = n + 1 end
    check(n == 5, "all five Owner moderation buttons ask first")
    check(src:find('if b[3] then act = UIAPI.confirmed(', 1, true), "Hub players: Kick / Server ban ask first")
    check(src:find('{ "Kick", UIAPI.confirmed("Kick "', 1, true), "player list: Kick asks first")
    check(src:find("function UIAPI.confirm(title, message, onYes, onNo, yesText)", 1, true), "the confirm dialog exists")
end

-- voice volume
do
    local env = setmetatable({ math = mathx }, { __index = _G })
    local code = slice("    function VV.clean(v)", "    function VV.get(uid)")
    local VV = load("local VV = {}\n" .. code .. "\nreturn VV", "vv", "t", env)()
    check(VV.clean(nil) == 100 and VV.clean("abc") == 100 and VV.clean(0 / 0) == 100, "unset / bad = 100 %")
    check(VV.clean(-5) == 0 and VV.clean(999) == 200 and VV.clean(37.6) == 38, "clamped 0-200, rounded")
    check(src:find('uiSlider(row, "Voice volume (only you hear the change)"', 1, true), "the player list row has the voice slider")
    check(src:find("if UIAPI.VoiceVol then pcall(UIAPI.VoiceVol.apply, p) end", 1, true), "un-hiding / un-muting puts the chosen level back")
end

-- script volume
do
    check(src:find("scriptVolume = 100,", 1, true) and not src:find("menuSounds = true,", 1, true), "Cfg.scriptVolume replaces Cfg.menuSounds")
    check(src:find('uiSlider(gen, "Script volume', 1, true), "Settings > General has the Script volume slider")
    check(not src:find('"Menu sounds: "', 1, true), "the Menu sounds button is gone")
    local n = 0
    for _ in src:gmatch("UIAPI%.groupSound,") do n = n + 1 end
    check(n >= 10, "Eclipse's sounds join the script volume group (" .. n .. ")")
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
