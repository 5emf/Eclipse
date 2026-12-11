-- Eclipse rebrand: lua5.4 tools/test_eclipse.lua PuppyAdmin.lua
-- The start-up intro's timeline (UIAPI.EclipseIntro.look), the Eclipse theme preset and the one-time
-- switch to it in Theme.load, and that no visible "Puppy Admin" text is left in string literals.
local path = arg[1] or "PuppyAdmin.lua"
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

-- no "Puppy Admin" left in visible text --------------------------------------
do
    local left = {}
    local n = 0
    for line in src:gmatch("[^\n]*") do
        n = n + 1
        if not line:match("^%s*%-%-") then
            for lit in line:gmatch('"[^"]*"') do
                if lit:find("Puppy Admin", 1, true) or lit:find("PUPPYTIME", 1, true) or lit:find("Puppy Finder", 1, true) then
                    left[#left + 1] = n .. ": " .. lit
                end
            end
        end
    end
    -- the one allowed: the reanimation engine's own warnings still say "Puppy Admin" (find in its log)
    local allowed = 0
    for _, l in ipairs(left) do if l:find('"Puppy Admin"', 1, true) then allowed = allowed + 1 end end
    check(#left == allowed and allowed == 1, "no visible Puppy Admin text left (" .. table.concat(left, "; ") .. ")")
    check(src:find('text = "Eclipse", sub = ""', 1, true) ~= nil, "the built-in default tag reads Eclipse")
    check(src:find('"Eclipse ready - "', 1, true) ~= nil, "the ready note says Eclipse")
end

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
