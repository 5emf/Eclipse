-- Build 259: AK Admin custom animations import, the "User Tag" default. lua5.4 tools/test_build259.lua Eclipse.lua
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a"):gsub("\r\n", "\n")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function slice(from, to)
    local a = assert(src:find(from, 1, true), from)
    local b = assert(src:find(to, a + #from, true), to)
    return src:sub(a, b - 1)
end

-- AK import
do
    local code = slice("-- AK Admin custom animations -> Reanim", "-- Peer auras: every copy of the script")
    local files, written, notes = {}, {}, {}
    -- (no double quotes: the test's small JSON reader does not read its own \u escapes)
    local srcAnim = "return {Wave = {{Time = 0, Data = {Head = CFrame.new(0, 1, 0)}}, {Time = 1, Data = {Head = CFrame.new(0, 2, 0)}}}}"
    local data = { Wave = srcAnim, Twirl = "123456", ["Server one"] = "Floss.lua", Junk = "hello", ["Bad/Name?"] = "999" }
    local content = "{the AK file}"
    files["custom_animations.json"] = content
    local Cfg = { akAnimSig = "" }
    local UIAPI = { IFly = {} }
    local function CF(...) return { ... } end
    function UIAPI.IFly.parseKeyframes(s)
        local n = 0
        for _ in s:gmatch("Time%s*=") do n = n + 1 end
        if n < 2 then return nil end
        return { { Time = 0, Data = {} }, { Time = 1, Data = {} } }
    end
    local reloaded = false
    local env = setmetatable({
        UIAPI = UIAPI, Cfg = Cfg, cfgSave = function() end, H = {}, cmds = {}, cmdDocs = {}, ALIASES = {},
        LIGHT = "l", RED = "r", genv = { EclipseActive = true }, task = { wait = function() end },
        note = function(_, m) notes[#notes + 1] = m end,
        isfile = function(f) return files[f] ~= nil end, readfile = function(f) return files[f] end,
        writefile = function(f, t) written[f] = t end, isfolder = function() return true end, makefolder = function() end,
        HttpService = { JSONDecode = function(_, t) if t == content then return data end error("not JSON") end },
        findKeyframeSequence = function(id) if id == "123456" or id == "999" then return { seq = true } end return nil end,
        sequenceFrames = function() return { { Time = 0, Data = {} }, { Time = 2, Data = {} } }, 0 end,
        encodeFrames = function(name) return "-- " .. name end,
        Pup = { reloadCustom = function() reloaded = true end },
    }, { __index = _G })
    assert(load(code, "ak", "t", env))()
    local AK = UIAPI.AKImport
    check(AK.kind("123") == "id" and AK.kind("rbxassetid://77") == "id" and select(2, AK.kind("rbxassetid://77")) == "77", "asset ids")
    check(AK.kind("Floss.lua") == "server" and AK.kind(srcAnim) == "source" and AK.kind("hello") == "unknown", "server names, pasted sources, junk")
    local used = {}
    check(AK.fileName("Bad/Name?", used) == "BadName" and AK.fileName("BadName", used) == "BadName 2" and AK.fileName("", used) == "AK animation", "safe, unique file names")
    local r = AK.run(false)
    check(#r.done == 3 and written["Eclipse/custom/AK/Wave.lua"] and written["Eclipse/custom/AK/Twirl.lua"] and written["Eclipse/custom/AK/BadName.lua"], "the source and both ids are written into Eclipse/custom/AK")
    check(#r.server == 1 and r.server[1] == "Server one" and #r.failed == 1 and r.failed[1] == "Junk", "AK-server names skipped, junk reported")
    check(reloaded and Cfg.akAnimSig ~= "", "Reanim's custom list reloaded, the file remembered")
    check(AK.run(false).same == true, "unchanged file: not imported again")
    check(#AK.run(true).done == 3, "akimport forces it")
    files["custom_animations.json"] = nil
    files[" custom_animations.json"] = content
    check(#AK.run(true).done == 3, "AK's leading-space file name is read too")
    check(not code:find("loadstring(", 1, true) and not code:find("require(", 1, true), "nothing from the file is ever run")
end

-- default tag by name
do
    local code = slice("SETTINGS.DefaultTagName = SETTINGS.DefaultTagName", "function Tags.defFor(player)")
    local Cfg = { tagDefs = { { name = "Owner Tag", text = "x" }, { name = "User Tag", text = "Eclipse User" } } }
    local Tags = { builtinDefault = { name = "User Tag", text = "User Tag", isDefault = true } }
    local env = setmetatable({ SETTINGS = {}, Cfg = Cfg, Tags = Tags, tostring = tostring, ipairs = ipairs }, { __index = _G })
    assert(load(code, "tags", "t", env))()
    check(Tags.defaultDef() == Cfg.tagDefs[2], "with no flagged default, the tag named User Tag is the default")
    check(Tags.isDefaultTag(Cfg.tagDefs[2]) and Tags.isDefaultTag(Tags.builtinDefault) and not Tags.isDefaultTag(Cfg.tagDefs[1]), "isDefaultTag")
    table.insert(Cfg.tagDefs, { name = "Flagged", isDefault = true })
    check(Tags.defaultDef() == Cfg.tagDefs[3], "a flagged default still wins")
    check(src:find("Tags.isDefaultTag(def) then tag = tostring(def.name or tag) end", 1, true), "the leaderboard shows the default tag's name")
end

-- build 260: everyone without a custom tag wears the default tag
do
    local code = slice("function Tags.defFor(player)", "function Tags.findDef(name)")
    local def = { name = "User Tag" }
    local Tags = { byUser = { ["2"] = { name = "Custom" } }, defaultDef = function() return def end, builtinDefault = { name = "built-in" } }
    local SETTINGS = {}
    local env = setmetatable({ Tags = Tags, SETTINGS = SETTINGS, Presence = { isActive = function() return false end } }, { __index = _G })
    assert(load(code, "defFor", "t", env))()
    check(Tags.defFor({ Name = "a", UserId = 1 }) == nil, "not an Eclipse user: no User Tag (build 262: script users only)")
    check(Tags.defFor({ Name = "b", UserId = 2 }).name == "Custom", "a custom tag still wins")
    env.Presence.isActive = function(uid) return uid == 1 end
    check(Tags.defFor({ Name = "a", UserId = 1 }) == def, "an Eclipse user without a custom tag: User Tag")
    env.Presence.isActive = function() return false end
    SETTINGS.UserTagForAll = true
    check(Tags.defFor({ Name = "a", UserId = 1 }) == def, "UserTagForAll = true: everyone")
    SETTINGS.UserTagForAll = nil
    SETTINGS.UserTagOnly = { "1wos_a" }
    env.Presence.isActive = function() return true end
    check(Tags.defFor({ Name = "a", UserId = 1 }) == nil, "UserTagOnly: an Eclipse user not on the list has no User Tag (build 263)")
    check(Tags.defFor({ Name = "1WOS_A", UserId = 3 }) == def, "UserTagOnly: 1wos_a has it (name in any case)")
    check(Tags.defFor({ Name = "b", UserId = 2 }).name == "Custom", "custom tags are not affected")
    check(src:find('SETTINGS.UserTagOnly = SETTINGS.UserTagOnly or {}', 1, true), "by default every Eclipse user gets it (build 264), non-scripters never")
    check(src:find("RichText = true, Text = '<font color=\"' .. hex .. '\">' .. esc(data.sub) .. '</font>' .. rest", 1, true), "leaderboard: @username under the display name, then the tag")
end

-- build 261: reanim animation keys the game swallowed (ProximityPrompt / ContextActionService)
do
    local code = slice("    function KB.wants(gp, typing, listening, keyName)", "    function KB.press(keyName)")
    local KB = load("local KB = {}\n" .. code .. "\nreturn KB", "kb", "t", setmetatable({}, { __index = _G }))()
    check(KB.wants(true, false, false, "E") == true, "a game-processed key (prompt in range) is handled here")
    check(KB.wants(false, false, false, "E") == false, "a normal press is left to the engine (no double play)")
    check(KB.wants(true, true, false, "E") == false and KB.wants(true, false, true, "E") == false, "never while typing or picking a key")
    check(KB.wants(true, false, false, "MouseButton1") == false and KB.wants(true, false, false, "Unknown") == false, "keyboard keys only")
    local press = slice("    function KB.press(keyName)", "    -- the hold-to-reverse key (playBinds.rewind)")
    local played, stopped = {}, 0
    local rs = { favKeybinds = { E = { name = "Dance", url = "Eclipse/custom/Dance.lua" } }, reanimCurrentName = nil }
    function rs.playAnim(n, u) played[#played + 1] = n .. "|" .. u; rs.reanimCurrentName = n end
    function rs.stopCurrent() stopped = stopped + 1; rs.reanimCurrentName = nil end
    local env = setmetatable({ _G = { _pup_reanimState = rs }, pupApi = function() return { is_reanimated = function() return true end } end }, { __index = _G })
    local KB2 = load("local KB = {}\n" .. press .. "\nreturn KB", "kbp", "t", env)()
    check(KB2.press("E") and played[1] == "Dance|Eclipse/custom/Dance.lua", "the key plays its animation")
    check(KB2.press("E") and stopped == 1, "pressed again while it plays: stops it (like the engine)")
    check(KB2.press("Q") == false, "a key with no animation does nothing")
    -- build 267: hold-to-reverse
    local rk = slice("    function KB.rewindKey()", "    table.insert(conns, UserInputService.InputEnded")
    local rsx = { playBinds = { rewind = "None" } }
    local KB3 = load("local KB = {}\n" .. rk .. "\nreturn KB", "rk", "t", setmetatable({ _G = { _pup_reanimState = rsx } }, { __index = _G }))()
    check(KB3.rewindKey() == nil, "no rewind key set: nil")
    rsx.playBinds.rewind = "Z"
    check(KB3.rewindKey() == "Z", "the engine's rewind key")
    check(src:find('Text = "Hold to reverse (key)"', 1, true) and src:find('"Hold here to play backwards"', 1, true), "Main tab: hold-to-reverse key + hold button")
    check(src:find("rs.playBinds.rewind = name == \"\" and \"None\" or name", 1, true), "the key is the engine's own playBinds.rewind")
end

-- build 265: script users stay on the User Tag after leaving / rejoining, until they get a custom tag
do
    local code = slice("    Presence.SEEN_MAX = 3000", "    -- the peer signal's view of who runs Eclipse here")
    local saves = 0
    local Cfg = { userTagSeen = {} }
    local Presence = { online = {}, peers = {}, running = true }
    local env = setmetatable({ Presence = Presence, Cfg = Cfg, cfgSave = function() saves = saves + 1 end, plr = { UserId = 1 } }, { __index = _G })
    assert(load(code, "presence", "t", env))()
    Presence.remember(42)
    check(Presence.isActive(42) and Cfg.userTagSeen["42"] and saves == 1, "seen once: remembered and saved")
    Presence.peers = {}
    check(Presence.isActive(42), "signal gone / left and rejoined: still a script user")
    Presence.remember(42)
    check(saves == 1, "seeing them again does not save every time")
    Presence.forget(42)
    check(not Presence.isActive(42) and saves == 2, "forget (a custom tag) takes them off")
    local defFor = slice("function Tags.defFor(player)", "function Tags.findDef(name)")
    check(defFor:find("pcall(Presence.forget, player.UserId)", 1, true), "Tags.defFor forgets a player once they have a custom tag")
    check(src:find("for id in pairs(set) do\n            Presence.remember(id)", 1, true), "every peer signal is remembered")
end

-- build 266: reanimated and standing still
do
    local ver = src:match('local ENGINE_VERSION = "(%x+)"')
    local f = io.open((arg[0]:match("^(.*)/tools/") or ".") .. "/engine/engine-" .. ver .. ".lua", "rb")
    local eng = f and f:read("a") or ""
    if f then f:close() end
    check(eng:find("if _eclV.Magnitude<0.5 then _eclV=_eclV+Vector3.new(0,0.5,0)end", 1, true) and eng:find("AssemblyLinearVelocity=_eclV", 1, true),
        "the pinned engine keeps copied parts awake when you stand still")
    check(#eng == tonumber(src:match("local ENGINE_BYTES = (%d+)")), "ENGINE_BYTES matches the engine file")
    check(src:find("(not A.switchAt or math.abs(os.clock() - A.switchAt) >= 0.25)", 1, true), "Evade switches reanim animations at most every 0.25 s")
end

-- build 268: the reanim Library tab is "Custom"; page bars always show
check(src:find('local TABS = { "Main", "Preloaded", "Favorites", "Custom", "States"', 1, true), "the Library tab is now Custom")
check(src:find("row.Visible = true -- (build 268", 1, true), "page bars show even with one page (Preloaded, Favorites, Custom)")

check(not src:find("local srcDd = uiDropdown", 1, true), "the Custom tab has no Your animations / Favorites dropdown any more (build 269)")

-- build 270: the boost's landing ray skips every character, your real body and the reanim clone
do
    local code = slice("    function I.impactAhead(root, ch, v, dt)", "    -- stops the flight and stands you on the spot you hit")
    check(code:find("get_real_character", 1, true) and code:find("get_clone", 1, true), "the real body and the clone are skipped")
    check(code:find("for _, p in ipairs(Players:GetPlayers()) do if p.Character then skip[#skip + 1] = p.Character end end", 1, true), "every player's character is skipped")
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
