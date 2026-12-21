-- Animated tag picture checks: lua5.4 tools/test_tags.lua Eclipse.lua
-- Tags.cleanAnim (the limits the Pupdates apps write with), Tags.animFrame (which frame shows when)
-- and Tags.animRect (where that frame sits on the sheet); then the flipbook in Tags.build /
-- Tags.stepAnim with stand-in Roblox objects.
local path = arg[1] or "Eclipse.lua"
local src = assert(io.open(path)):read("a")
local a = assert(src:find("--// TAGANIM-BEGIN", 1, true))
local b = assert(src:find("--// TAGANIM-END", a, true))
-- Tag sync shares the production decoder with the embedded aura profiles.
local decoder = assert(src:match('(local B64 = "[^"]+"%s+function Aura%.decode64.-)    local profiles ='))
local Aura = {}
assert(load(decoder, "decode64", "t", setmetatable({Aura=Aura}, {__index=_G})))()
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

local Tags = {}
local env = setmetatable({ Tags = Tags }, { __index = _G })
assert(load(src:sub(a, b - 1), "taganim", "t", env))()

local good = { sheet = "https://raw.githubusercontent.com/5emf/Eclipse/main/tags/anim/abc.png", src = "https://x/still.png",
    cols = 4, rows = 3, frames = 10, w = 256, h = 200, delays = { 100, 50, 0, 99999, "x" } }
local c = Tags.cleanAnim(good, "https://x/still.png")
check(c ~= nil and c.frames == 10 and #c.delays == 10, "a valid animation is kept with one delay per frame")
check(c.delays[1] == 100 and c.delays[2] == 50 and c.delays[3] == 20 and c.delays[4] == 10000 and c.delays[5] == 100 and c.delays[10] == 100,
    "delays are clamped to 20-10000 ms and missing ones are 100 ms")
check(Tags.cleanAnim(good, "https://x/other.png") == nil, "an animation for another image (the field changed) is dropped")
check(Tags.cleanAnim(good, "") == nil, "no image, no animation")
local function with(k, v) local t = {} for kk, vv in pairs(good) do t[kk] = vv end t[k] = v return Tags.cleanAnim(t, good.src) end
check(with("sheet", "http://x/a.png") == nil, "the sheet must be an https link")
check(with("sheet", "https://" .. string.rep("a", 300)) == nil, "sheet links over 300 characters are dropped")
check(with("frames", 1) == nil and with("frames", 13) == nil and with("frames", 65) == nil, "2 to cols x rows (at most 64) frames")
check(with("w", 300) == nil, "the sheet is at most 1024 px wide (cols x w)")
check(with("h", 400) == nil, "the sheet is at most 1024 px tall (rows x h)")
check(with("cols", 2.5) == nil and with("w", "256") ~= nil, "whole numbers only (numbers in strings are read like JSON numbers)")
check(Tags.cleanAnim("x", good.src) == nil and Tags.cleanAnim(nil, good.src) == nil, "anything but a table is no animation")

local delays, total = { 100, 50, 200 }, 350
check(Tags.animFrame(delays, total, 0) == 1, "t = 0: the first frame")
check(Tags.animFrame(delays, total, 0.099) == 1 and Tags.animFrame(delays, total, 0.1) == 2, "the second frame starts after the first's delay")
check(Tags.animFrame(delays, total, 0.149) == 2 and Tags.animFrame(delays, total, 0.15) == 3, "then the third")
check(Tags.animFrame(delays, total, 0.35) == 1 and Tags.animFrame(delays, total, 3.6) == 2, "the loop repeats (3.6 s = 10 loops + 0.1 s)")
check(Tags.animFrame(delays, 0, 5) == 1, "a zero-length loop stays on the first frame")

local x, y = Tags.animRect(c, 1); check(x == 0 and y == 0, "frame 1 at the top left")
x, y = Tags.animRect(c, 4); check(x == 768 and y == 0, "frame 4 at the end of the first row")
x, y = Tags.animRect(c, 5); check(x == 0 and y == 200, "frame 5 starts the second row")
x, y = Tags.animRect(c, 10); check(x == 256 and y == 400, "frame 10 in the third row")

-- the flipbook in Tags.build / Tags.stepAnim, with stand-ins
local bs = assert(src:find("function Tags.build(player, char)", 1, true))
local be = assert(src:find("\nfunction Tags.refresh(userId)", bs, true))
local ss = assert(src:find("function Tags.stepAnim(t)", 1, true))
local se = assert(src:find("\nfunction Tags.stepView()", ss, true))
check(src:find("Tags.stepAnim(t)\n    Tags.stepGlitch(t)\nend", 1, true) ~= nil, "Tags.step runs the flipbook every frame (and the glitch step)")
check(src:find("anim = Tags.cleanAnim(pf.anim", 1, true) ~= nil and src:find("anim = Tags.cleanAnim(bd.anim", 1, true) ~= nil,
    "TagSync.sanitize keeps a valid animation for both pictures")
check(src:find("anim = Tags.cleanAnim(oldPf.anim, pfImage)", 1, true) ~= nil, "the in-game editor keeps the animation while the image is unchanged")

local function V2(x2, y2) return { X = x2, Y = y2 } end
local made = {}
local function inst(class, props, parent)
    local o = { ClassName = class, Visible = true, Enabled = true, children = {} }
    for k, v in pairs(props or {}) do o[k] = v end
    o.Parent = parent
    function o:FindFirstChild(n) for _, ch in ipairs(self.children) do if ch.Name == n then return ch end end end
    function o:FindFirstChildOfClass() return nil end
    function o:IsDescendantOf() return true end
    function o:Destroy() self.Parent = nil end
    function o:SetAttribute(k, v) self[k] = v end
    o.AncestryChanged = { Connect = function() return { Disconnect = function() end } end }
    o.MouseButton1Click = o.AncestryChanged
    if parent then table.insert(parent.children, o) end
    made[#made + 1] = o
    return o
end
local assets = { ["https://x/still.png"] = "rbxasset://still", [good.sheet] = "rbxasset://sheet" }
Tags.gui, Tags.view, Tags.rainbow, Tags.anims, Tags.watch, Tags.assets, Tags.pending = {}, {}, {}, {}, {}, {}, {}
function Tags.destroy(uid) Tags.gui[uid] = nil; Tags.anims[uid] = nil end
function Tags.asset(s, _) return assets[s] end
local def = { text = "Pup", sub = "", color = { 255, 255, 255 }, size = 20, offset = 3, font = "GothamBold",
    backdrop = { on = true, color = { 0, 0, 0 }, transparency = 0.3, image = "", imageTransparency = 0.1, round = true },
    pfp = { mode = "custom", image = "https://x/still.png", round = true, anim = good } }
function Tags.defFor() return def end
function Tags.isDefaultTag() return false end
local benv = setmetatable({
    Tags = Tags, Cfg = { tagsHidden = false, tagClickTp = false }, Hide = { map = {} }, SETTINGS = { TagView = { renderDistance = 500, fullDistance = 300 } },
    UIAPI = {}, -- build 189: Tags.build asks UIAPI.visibleChar for the body you see
    plr = {}, make = function(class, props, parent) return inst(class, props, parent) end, parentGui = function() end,
    tagColor = function() return { Lerp = function(s2) return s2 end } end, textWidth = function(t) return #t * 10 end,
    UDim2 = { fromOffset = function(x2, y2) return { x2, y2 } end, fromScale = function(x2, y2) return { x2, y2 } end, new = function() return {} end },
    UDim = { new = function() return {} end }, Vector2 = { new = V2 }, Vector3 = { new = function() return {} end },
    Color3 = { new = function() return {} end },
    Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end }),
    math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
    pcall = pcall, tostring = tostring, tonumber = tonumber, ipairs = ipairs, pairs = pairs, next = next, table = table,
}, { __index = _G })
assert(load(src:sub(bs, be) .. "\n" .. src:sub(ss, se), "tagbuild", "t", benv))()
local head = inst("Part", { Name = "Head" })
local char = inst("Model", {}); table.insert(char.children, head)
local player = { UserId = 7, Parent = true, Character = char }
Tags.build(player, char)
local pfp
for _, o in ipairs(made) do if o.Name == "Pfp" then pfp = o end end
check(pfp ~= nil and pfp.Image == "rbxasset://sheet", "the picture shows the sheet once it is loaded")
check(pfp.ImageRectSize and pfp.ImageRectSize.X == 256 and pfp.ImageRectSize.Y == 200, "one frame of the sheet is shown (ImageRectSize = w x h)")
check(Tags.anims[7] and #Tags.anims[7] == 1, "the picture is registered for the flipbook")
Tags.gui[7].Parent = true
Tags.stepAnim(0.1)
check(pfp.ImageRectOffset.X == 256 and pfp.ImageRectOffset.Y == 0, "0.1 s in: the second frame")
Tags.stepAnim(0.1 + 0.05 + 0.02 + 10 + 0.1)  -- past frames 2-5 (50 + 20 + 10000 + 100 ms)
check(pfp.ImageRectOffset.X == 256 * 1 and pfp.ImageRectOffset.Y == 200, "later: frame 6 on the second row")
Tags.gui[7].Enabled = false
local before = pfp.ImageRectOffset
Tags.stepAnim(0)
check(pfp.ImageRectOffset == before, "a hidden tag is not animated")

assets[good.sheet] = nil
made = {}
Tags.build(player, char)
for _, o in ipairs(made) do if o.Name == "Pfp" then pfp = o end end
check(pfp.Image == "rbxasset://still" and pfp.ImageRectSize == nil and #Tags.anims[7] == 0,
    "while the sheet loads (or if it fails) the still image shows, not animated")

def.pfp.image = "https://x/changed.png"; assets["https://x/changed.png"] = "rbxasset://changed"; assets[good.sheet] = "rbxasset://sheet"
made = {}
Tags.build(player, char)
for _, o in ipairs(made) do if o.Name == "Pfp" then pfp = o end end
check(pfp.Image == "rbxasset://changed" and #Tags.anims[7] == 0, "a changed image drops the old animation")

def.pfp = { mode = "none", image = "", round = true }
def.backdrop.image = "https://x/still.png"; def.backdrop.anim = good
made = {}
Tags.build(player, char)
local back
for _, o in ipairs(made) do if o.Name == "BackdropImage" then back = o end end
check(back and back.Image == "rbxasset://sheet" and back.ImageRectSize.X == 256 and Tags.anims[7] and #Tags.anims[7] == 1,
    "the backdrop image animates the same way")

-- Glitch text (`glitch = true`): the black hole label's look on a tag
do
    local ga = assert(src:find("--// TAGGLITCH-BEGIN", 1, true))
    local gb = assert(src:find("--// TAGGLITCH-END", ga, true))
    assert(load(src:sub(ga, gb - 1), "tagglitch", "t", env))()
    local seq, i = { 0.01, 0.5, 0.99 }, 0
    local function rnd() i = i % #seq + 1; return seq[i] end
    local out = Tags.glitchText("Ab c", 1, rnd)
    local n = 0
    for _ in out:gmatch(utf8.charpattern) do n = n + 1 end
    check(n == 4 and out:sub(3, 3) == " ", "every letter can glitch, spaces never, the letter count stays")
    check(Tags.glitchText("Eclipse", 0, math.random) == "Eclipse", "amount 0 leaves the text alone")
    local all1 = true
    for _, g in ipairs(Tags.GLITCH_GLYPHS) do if #g ~= 1 then all1 = false end end
    check(all1, "only one-byte glyphs (scaled text does not jump in size)")
    local a1, j1, _, s1 = Tags.glitchTick(function() return 0.05 end)
    local a2, j2, _, s2 = Tags.glitchTick(function() return 0.5 end)
    check(a1 == 0.3 and j1 == 8 and s1 and a2 == 0.03 and j2 == 2 and not s2, "like the card: 3 % calm, 30 % on a spike (8 % of ticks), copies jump apart")
    check(Tags.GLITCH_RED[1] == 255 and Tags.GLITCH_BLUE[3] == 255 and Tags.GLITCH.hz == 20, "the card's red / blue copies, 20 times a second")
    check(src:find("glitch = d.glitch == true", 1, true) ~= nil, "TagSync.sanitize keeps the glitch switch")
    check(src:find("def.glitch = glitchSw.get()", 1, true) ~= nil, "the in-game editor saves the glitch switch")

    local gs = assert(src:find("function Tags.stepGlitch(t)", 1, true))
    local ge = assert(src:find("\nfunction Tags.stepAnim(t)", gs, true))
    benv.Color3.fromRGB = function(r, g, b) return { r, g, b } end
    benv.math.random = function(a2b, b2) if a2b then return a2b end return 0.05 end
    assert(load(src:sub(gs, ge), "stepglitch", "t", benv))()
    Tags.glitchy = {}
    def.glitch, def.text, def.sub = true, "Eclipse", "sub"
    def.backdrop.anim, def.backdrop.image = nil, ""
    made = {}
    Tags.build(player, char)
    local ghosts, main = {}, nil
    for _, o in ipairs(made) do
        if o.Name == "GlitchGhost1" or o.Name == "GlitchGhost2" then ghosts[#ghosts + 1] = o end
        if o.ClassName == "TextLabel" and o.Text == "Eclipse" and o.ZIndex == 3 then main = o end
    end
    check(#ghosts == 2 and main ~= nil, "a glitch tag gets a red and a blue copy behind the main line")
    check(Tags.glitchy[7] ~= nil, "it is registered for the glitch step")
    Tags.gui[7].Parent, Tags.gui[7].Enabled = true, true
    Tags.glitchAt = nil
    Tags.stepGlitch(1)
    check(main.Text ~= "Eclipse" and ghosts[1].Position ~= nil, "a spike swaps letters and moves the copies")
    local slice
    for _, o in ipairs(made) do if o.Name == "GlitchSlice1" then slice = o end end
    check(slice ~= nil and slice.Visible == true, "a spike cuts a slice across the tag, like the card")
    check(ghosts[1].Text ~= "Eclipse", "on a spike the copies break up too")
    benv.math.random = function(a2b, b2) if a2b then return a2b end return 0.5 end
    Tags.glitchAt = nil
    Tags.stepGlitch(2)
    check(main.Text == "Eclipse" and ghosts[1].Text == "Eclipse" and slice.Visible == false, "calm ticks read clean with no slice")
    benv.math.random = function(a2b, b2) if a2b then return a2b end return 0.05 end
    def.glitch = false
    made = {}
    Tags.glitchy = {}
    Tags.build(player, char)
    local any = false
    for _, o in ipairs(made) do if o.Name == "GlitchGhost1" then any = true end end
    check(not any and Tags.glitchy[7] == nil, "without the switch there is no glitch")
end

-- Tag sync with a token GitHub refuses (401: expired / revoked): reads go on without it
do
    local ts = assert(src:find("local TagSync = {", 1, true))
    local te = assert(src:find("\nTags.onChange = TagSync.changed", ts, true))
    local tokenFile, calls, notes = "ghp_expired", {}, {}
    local list = '[{"name":"A","text":"Pup","members":["1"]}]'
    local function b64(data)
        local B = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        return ((data:gsub(".", function(x) local r, bb = "", x:byte() for i = 8, 1, -1 do r = r .. (bb % 2 ^ i - bb % 2 ^ (i - 1) > 0 and "1" or "0") end return r end) .. "0000")
            :gsub("%d%d%d?%d?%d?%d?", function(x) if #x < 6 then return "" end local c = 0 for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end return B:sub(c + 1, c + 1) end)
            .. ({ "", "==", "=" })[#data % 3 + 1])
    end
    local tenv = setmetatable({ Aura = Aura,
        SETTINGS = { TagSync = { owner = "o", repo = "r", branch = "main", path = "tags.json", tokenFile = "tok", pushDelay = 0, pollSeconds = 30 } },
        isfile = function() return tokenFile ~= nil end, readfile = function() return tokenFile end,
        note = function(_, text) notes[#notes + 1] = text end, RED = "red", GREY = "grey", LIGHT = "light",
        request = function(o)
            calls[#calls + 1] = o
            local auth = o.Headers and o.Headers.Authorization
            if auth and auth ~= "Bearer ghp_good" then return { StatusCode = 401, Body = '{"message":"Bad credentials"}', Headers = {} } end
            if o.Method == "PUT" then return { StatusCode = 201, Body = "{}", Headers = {} } end
            if o.Url:find("/contents/%?") then return { StatusCode = 200, Body = "LIST", Headers = {} } end
            return { StatusCode = 200, Body = "META", Headers = { ETag = "e1" } }
        end,
        HttpService = { JSONDecode = function(_, b)
            if b == "META" then return { content = b64(list), sha = "s1" } end
            if b == "LIST" then return { { name = "tags.json", sha = "s1" } } end
            error("json")
        end, JSONEncode = function() return "{}" end },
        Tags = { normalize = function(d) return d end, refreshAll = function() end, defFor = function() end }, Cfg = { tagDefs = {} },
        canEditTags = function() return true end, genv = { EclipseActive = true }, Perf = { since = function() end },
        game = { HttpGet = function() return list end }, task = { spawn = function() end, delay = function() end },
        math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
    }, { __index = _G })
    local TagSync = assert(load(src:sub(ts, te) .. "\nreturn TagSync", "tagsync", "t", tenv))()
    local ok, text, sha = TagSync.readPath("tags.json", {}, true)
    check(ok and text == list and sha == "s1", "a refused token (401): the public tags file is read without it")
    check(#calls == 2 and calls[1].Headers.Authorization ~= nil and calls[2].Headers.Authorization == nil, "one try with the token, then one without")
    check(TagSync.tokenRefused() and #notes == 1 and notes[1]:find("401", 1, true), "the player is told once that the token was refused")
    calls = {}
    TagSync.readPath("tags.json", {}, true)
    check(#calls == 1 and calls[1].Headers.Authorization == nil and #notes == 1, "later reads skip the refused token (no second note)")
    local okL, shas = TagSync.listRoot({})
    check(okL and type(shas) == "table" and shas["tags.json"] == "s1", "the repository listing works without the token too")
    calls = {}
    local okW, msg = TagSync.writePath("tags.json", "x", "m", {})
    check(not okW and msg:find("401", 1, true) and #calls == 0, "writes say the token was refused instead of trying it again")
    tokenFile = "ghp_good"
    check(not TagSync.tokenRefused() and TagSync.readToken() == "ghp_good", "a newly saved token is used again")
    okW = TagSync.writePath("tags.json", "x", "m", {})
    check(okW, "and writes work with it")
end

-- Fresh reads (the News window's Reload): never an old copy
do
    local ts = assert(src:find("local TagSync = {", 1, true))
    local te = assert(src:find("\nTags.onChange = TagSync.changed", ts, true))
    local calls, newsV2 = {}, '{"posts":[{"id":"b","title":"New"}]}'
    local SHA = "abcdef1234567890abcdef1234567890abcdef12"
    local tenv = setmetatable({ Aura = Aura,
        SETTINGS = { TagSync = { owner = "o", repo = "r", branch = "main", path = "tags.json", tokenFile = "tok", pushDelay = 0, pollSeconds = 30 } },
        isfile = function() return false end, readfile = function() return nil end,
        note = function() end, RED = "red", GREY = "grey", LIGHT = "light",
        request = function(o)
            calls[#calls + 1] = o.Url
            if o.Url:find("^https://github%.com/o/r/commits/main%.atom") then
                return { StatusCode = 200, Body = '<feed><entry><id>tag:github.com,2008:Grit::Commit/' .. SHA .. '</id></entry>'
                    .. '<entry><id>tag:github.com,2008:Grit::Commit/1111111111111111111111111111111111111111</id></entry></feed>', Headers = {} }
            end
            if o.Url == "https://raw.githubusercontent.com/o/r/" .. SHA .. "/news.json" then return { StatusCode = 200, Body = newsV2, Headers = {} } end
            if o.Url:find("api.github.com", 1, true) then return { StatusCode = 200, Body = "META", Headers = {} } end
            return { StatusCode = 200, Body = '{"posts":[]}', Headers = {} } -- the branch's raw file: a stale cached copy
        end,
        HttpService = { JSONDecode = function(_, b) if b == "META" then return { content = "eyJwb3N0cyI6W119" } end error("json") end, JSONEncode = function() return "{}" end },
        Tags = { normalize = function(d) return d end, refreshAll = function() end, defFor = function() end }, Cfg = { tagDefs = {} },
        canEditTags = function() return true end, genv = { EclipseActive = true }, Perf = { since = function() end },
        game = { HttpGet = function() return "" end }, task = { spawn = function() end, delay = function() end },
        math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
    }, { __index = _G })
    local TagSync = assert(load(src:sub(ts, te) .. "\nreturn TagSync", "tagsync", "t", tenv))()
    check(TagSync.headSha('<id>tag:github.com,2008:Grit::Commit/' .. SHA .. '</id>') == SHA, "the newest commit is read from the commit feed")
    -- the API's free reads are used up: the file is read at the newest commit, not from the stale branch copy
    TagSync.apiBlockedUntil = os.time() + 600
    local ok, text, how = TagSync.readFresh("news.json")
    check(ok and text == newsV2 and how == "commit abcdef1", "API used up: news.json is read at the branch's newest commit (" .. tostring(how) .. ")")
    check(calls[1]:find("commits/main.atom", 1, true) and not calls[1]:find("api.github.com", 1, true), "no API read while it is used up")
    -- the API may be used: one no-cache API read
    calls = {}
    TagSync.apiBlockedUntil = 0
    ok, text, how = TagSync.readFresh("news.json")
    check(ok and text == '{"posts":[]}' and how == "api" and #calls == 1 and calls[1]:find("api.github.com", 1, true), "with API reads left, one fresh API read")
end


-- build 247: a picture still downloading keeps its room and is filled in place (no rebuild)
do
    local waiting = {}
    function Tags.asset(s2, cb) if assets[s2] then return assets[s2] end; if cb then waiting[#waiting + 1] = cb end end
    def.pfp = { mode = "custom", image = "https://x/late.png", round = true }
    made = {}
    Tags.build(player, char)
    local g0 = Tags.gui[7]
    for _, o in ipairs(made) do if o.Name == "Pfp" then pfp = o end end
    check(pfp ~= nil and pfp.Image == "", "a picture that is still loading keeps its place in the tag")
    assets["https://x/late.png"] = "rbxasset://late"
    for _, cb in ipairs(waiting) do cb() end
    check(pfp.Image == "rbxasset://late" and Tags.gui[7] == g0, "the picture is set in place when it arrives, the tag is not rebuilt")
    local z = Tags.depthOrder({ { key = "near", depth = 5 }, { key = "far", depth = 80 }, { key = "mid", depth = 20 } })
    check(z.near == 3 and z.mid == 2 and z.far == 1, "the tag nearer the camera draws on top")
end
-- An unavailable default picture must still leave a visible compact tag.
do
    Tags.isDefaultTag = function(d) return d == def end
    def.pfp = {mode="custom",image="https://x/missing.png"}
    Tags.assets[def.pfp.image]=false
    made={}
    Tags.build(player,char)
    local image
    for _,o in ipairs(made) do if o.Name=="Pfp" then image=o end end
    check(image and image.Image:find("AvatarHeadShot&id=7",1,true), "uncached User Tag falls back to the user's avatar")
end
print(fails == 0 and "all tag animation checks passed" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
