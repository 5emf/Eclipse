-- Eclipse rebrand: lua5.4 tools/test_eclipse.lua Eclipse.lua
-- The start-up intro's timeline (UIAPI.EclipseIntro.look), the Eclipse theme preset and the one-time
-- switch to it in Theme.load, and that the old name is gone from the script.
local path = arg[1] or "Eclipse.lua"
local src = assert(io.open(path)):read("a")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- intro timeline ----------------------------------------------------------
do
    local a = assert(src:find("UIAPI.EclipseIntro = {", 1, true))
    local b = assert(src:find("\nlocal function showBrandIntro()", a, true))
    local env = setmetatable({ UIAPI = {} }, { __index = _G })
    assert(load(src:sub(a, b), "intro", "t", env))()
    local E = env.UIAPI.EclipseIntro
    local m0, dim0, _, size0, _, star0, title0 = E.look(0)
    check(m0 == 0 and dim0 == 1 and title0 == 1, "t = 0: nothing dimmed yet, no title")
    check(size0 > 0.85 and star0 == 0, "the glint opens big and at full strength (its flash)")
    local _, _, _, sizeA = E.look(0.5)
    check(sizeA > 0.15 and sizeA < 0.22, "after 0.5 s it is a small twinkle (" .. sizeA .. ")")
    local _, _, _, s1 = E.look(1)
    local _, _, _, s4 = E.look(4.6)
    check(s4 > s1, "the twinkle grows")
    local _, _, _, _, _, _, tEarly = E.look(0.6)
    local _, dimMid, vigMid, _, _, _, tMid = E.look(2.5)
    check(tEarly == 1 and tMid == 0, "the title is still: it fades in after 0.7 s and then stays fully shown")
    check(math.abs(dimMid - 0.4) < 1e-9 and math.abs(vigMid - 0.05) < 1e-9, "the screen dims under the vignette")
    local mEnd, dimEnd, _, _, _, starEnd, titleEnd = E.look(E.HOLD + E.FADE)
    check(mEnd < 1e-9 and dimEnd > 1 - 1e-9 and starEnd > 1 - 1e-9 and titleEnd > 1 - 1e-9, "everything has faded out at the end")
    local _, _, _, sizeHold = E.look(E.HOLD)
    local _, _, _, sizeHalf, _, starHalf, titleHalf = E.look(E.HOLD + E.FADE / 2)
    local _, _, _, sizeLate, _, starLate = E.look(E.HOLD + E.FADE * 0.95)
    check(sizeHalf > sizeHold * 2 and sizeLate > 1, "the ending swells the star over the screen instead of shrinking it")
    check(starHalf < 0.05 and titleHalf > 0.4 and titleHalf < 0.6, "halfway through the ending the star is still bright, the title half gone")
    check(starLate > 0.5, "the star fades only at the very end")
    local intro = src:sub(b, assert(src:find("\n-- Desktop companion", b, true)))
    check(intro:find('Text = "Eclipse"', 1, true) and intro:find('UIFont.make("Kingdom Hearts")', 1, true), "the title reads Eclipse in the Kingdom Hearts font")
    check(not intro:find("glitch", 1, true) and not intro:find("Glitch", 1, true), "no glitch in the intro")
    check(intro:find("E.STAR", 1, true) and src:find('STAR = "assets/space/blackhole_star_v1.png"', 1, true), "the black hole card's glint art")
end

-- theme preset and the one-time switch --------------------------------------
do
    local s = assert(src:find("\ndo\n    local function clamp8", 1, true))
    local e = assert(src:find("\n    Theme.load()\n    Theme.applyPAL()", s, true))
    local block = src:sub(s, e) .. "\nend\nreturn Theme"
    local function color(r, g, b)
        local c = { R = r, G = g, B = b }
        function c.Lerp(self, o, k) return color(self.R + (o.R - self.R) * k, self.G + (o.G - self.G) * k, self.B + (o.B - self.B) * k) end
        return c
    end
    local function run(cfg)
        local saves = 0
        local env = setmetatable({
            Cfg = cfg, cfgSave = function() saves = saves + 1 end, PAL = {}, UIAPI = {}, conns = {}, UIFont = { roots = {} },
            Color3 = { fromRGB = function(r, g, b) return color(r / 255, g / 255, b / 255) end, new = color },
            typeof = function(v) return type(v) == "table" and v.R and "Color3" or type(v) end,
        }, { __index = _G })
        local Theme = assert(load(block, "theme", "t", env))()
        Theme.load()
        return Theme, saves
    end
    local Theme = run({ theme = {}, uiStyle = "Standard", brandVer = 0 })
    local eclipse
    for _, p in ipairs(Theme.presets) do if p.name == "Eclipse" then eclipse = p end end
    check(eclipse ~= nil and Theme.presets[1].name == "Default", "an Eclipse preset (Default stays first: the old widgets' colours map from it)")
    local cfg = { theme = {}, uiStyle = "Standard", brandVer = 0 }
    local T2, saves = run(cfg)
    check(cfg.theme.preset == "Eclipse" and cfg.brandVer == 1 and saves == 1, "a fresh install switches to Eclipse once and saves")
    check(math.abs(T2.current.accent.R - 1) < 1e-9 and math.abs(T2.current.accent.G - 120 / 255) < 1e-9, "the Eclipse colours are in use")
    cfg = { theme = { preset = "Default", bg = { 23, 23, 23 }, image = { src = "x" } }, uiStyle = "Standard", brandVer = 0 }
    run(cfg)
    check(cfg.theme.preset == "Eclipse" and cfg.theme.image.src == "x", "the old Default look moves to Eclipse (background picture kept)")
    cfg = { theme = { preset = "Forest", bg = { 16, 24, 18 } }, uiStyle = "Standard", brandVer = 0 }
    run(cfg)
    check(cfg.theme.preset == "Forest" and cfg.brandVer == 1, "a preset the player picked stays")
    cfg = { theme = { bg = { 1, 2, 3 } }, uiStyle = "Standard", brandVer = 0 }
    run(cfg)
    check(cfg.theme.preset == nil and cfg.theme.bg[1] == 1, "colours the player set by hand stay")
    cfg = { theme = { preset = "Kingdom Hearts", bg = { 6, 10, 40 } }, uiStyle = "Kingdom Hearts", brandVer = 0 }
    run(cfg)
    check(cfg.theme.preset == "Kingdom Hearts", "the Kingdom Hearts style keeps its look")
    cfg = { theme = { preset = "Default", bg = { 23, 23, 23 } }, uiStyle = "Standard", brandVer = 1 }
    run(cfg)
    check(cfg.theme.preset == "Default", "only once: going back to Default afterwards stays")
end

-- the one-time move of saved files -----------------------------------------------
do
    local a = assert(src:find("-- One-time move to the Eclipse names", 1, true))
    local b = assert(src:find("\nlocal S = {", a, true))
    local OLD = "Pup" .. "pyAdmin"
    local files, dirs = {}, {}
    local function fs()
        files = { [OLD:lower() .. ".json"] = '{"theme":{"preset":"Forest"},"' .. ("pup" .. "pyTime") .. '":120}',
            [OLD .. "/custom/Dance.lua"] = "return {}", [OLD .. "/roms/game.gb"] = "\0\1binary", [OLD .. "/tagsync_token.txt"] = "tok",
            ["Eclipse/custom/Dance.lua"] = "newer" }
        dirs = { [OLD] = true, [OLD .. "/custom"] = true, [OLD .. "/roms"] = true, ["Eclipse"] = true, ["Eclipse/custom"] = true }
    end
    local function json(t) -- tiny encoder for the test
        local out = {}
        for k, v in pairs(t) do
            local val = type(v) == "table" and json(v) or (type(v) == "string" and ('"' .. v .. '"') or tostring(v))
            out[#out + 1] = '"' .. k .. '":' .. val
        end
        return "{" .. table.concat(out, ",") .. "}"
    end
    local env = setmetatable({
        SETTINGS = { ConfigFile = "eclipse.json", LegacyDir = OLD, LegacyConfig = OLD:lower() .. ".json" },
        HttpService = {
            JSONDecode = function(_, t)
                local tbl = {}
                for k, v in t:gmatch('"([%w]+)":(%d+)') do tbl[k] = tonumber(v) end
                tbl.theme = { preset = t:match('"preset":"(%w+)"') }
                return tbl
            end,
            JSONEncode = function(_, t) return json(t) end },
        isfile = function(f) return files[f] ~= nil end, isfolder = function(f) return dirs[f] == true end,
        readfile = function(f) return files[f] end, writefile = function(f, d) files[f] = d end,
        makefolder = function(f) dirs[f] = true end,
        listfiles = function(d)
            local out = {}
            for f in pairs(files) do if f:sub(1, #d + 1) == d .. "/" and not f:sub(#d + 2):find("/") then out[#out + 1] = f:gsub("/", "\\") end end
            for f in pairs(dirs) do if f:sub(1, #d + 1) == d .. "/" and not f:sub(#d + 2):find("/") then out[#out + 1] = f end end
            return out
        end,
        pcall = pcall, os = os,
    }, { __index = _G })
    fs()
    local block = assert(load(src:sub(a, b), "move", "t", env))
    block()
    check(files["eclipse.json"] and files["eclipse.json"]:find('"eclipseTime":120', 1, true)
        and not files["eclipse.json"]:lower():find("p" .. "uppytime", 1, true), "settings move to eclipse.json, play time kept as eclipseTime")
    check(files["Eclipse/roms/game.gb"] == "\0\1binary" and files["Eclipse/tagsync_token.txt"] == "tok", "every saved file is copied into Eclipse/ (folders too)")
    check(files["Eclipse/custom/Dance.lua"] == "newer", "a file already in Eclipse/ is kept")
    check(files[OLD .. "/custom/Dance.lua"] == "return {}" and files["Eclipse/.moved"], "the old folder is left alone and the move is marked done")
    files["Eclipse/roms/game.gb"] = nil
    block()
    check(files["Eclipse/roms/game.gb"] == nil, "it runs only once")
end

-- the old name is gone ---------------------------------------------------------
-- Every line of the script is checked for the old name (any case). Allowed: the repository's own name in
-- its GitHub links (until the repository is renamed), the one-time move of saved files, two players' Roblox
-- usernames, the mini games (Puppy Fighter, Treat Chase's puppy) and the separate Puppy Companion app.
do
    local needle = "p" .. "uppy" -- split so this check does not find itself
    local OLD = "Pup" .. "py" .. "Admin"
    local ALLOW = { "5emf/" .. OLD, 'repo = "' .. OLD .. '"', 'LegacyDir = "' .. OLD .. '"', 'LegacyConfig = "' .. needle .. 'admin.json"',
        '"' .. needle .. 'time"', needle .. "boy", "toyos" .. needle, "Puppy Fighter", needle .. "_fighter",
        "Puppy Companion", '"' .. needle .. '"', "InternetPuppyboy", "INTERNETPUPPY" } -- the owner's Roblox account (build 189's owner list and credits)
    local inGames = false
    local left = {}
    local n = 0
    for line in src:gmatch("[^\n]*") do
        n = n + 1
        if line:find("local MiniGames = (function()", 1, true) then inGames = true end
        local l = line
        for _, a in ipairs(ALLOW) do
            local s1, e1 = l:find(a, 1, true)
            while s1 do l = l:sub(1, s1 - 1) .. l:sub(e1 + 1); s1, e1 = l:find(a, 1, true) end
        end
        if l:lower():find(needle, 1, true) and not (inGames and not l:find("P" .. "uppy", 1, true)) then
            left[#left + 1] = n .. ": " .. line:sub(1, 80)
        end
        if inGames and line:find("return MiniGames", 1, true) then inGames = false end
    end
    check(#left == 0, "the old name is gone from the script (" .. #left .. " left: " .. table.concat(left, " | "):sub(1, 1500) .. ")")
    check(src:find('name = "User Tag", text = "User Tag", sub = ""', 1, true) ~= nil, "the built-in default tag reads User Tag")
    check(src:find('"Eclipse ready - "', 1, true) ~= nil, "the ready note says Eclipse")
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
