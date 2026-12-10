-- VFX library test: lua5.4 tools/test_vfx.lua PuppyAdmin.lua
-- Builds real effects from assets/vfx (the generated pack data) on stand-in instances: worn on a body, played at a
-- spot, bursts, continuous emitters, beams wired to attachments, limbs, the aura hookup, skies, the filters.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("-- VFX library (`UIAPI.Vfx`", 1, true))
local b = assert(src:find("-- Menu sounds (`UIAPI.MenuSound`", a, true))
local block = src:sub(a, b - 1)
local dir = (arg[1]:match("^(.*)[/\\]") or ".") .. "/assets/vfx/"

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- a small JSON reader (the packs are plain JSON)
local function decode(s)
    local i = 1
    local function ws() i = s:find("[^ \t\r\n]", i) or #s + 1 end
    local val
    local function str()
        local out, j = {}, i + 1
        while true do
            local c = s:sub(j, j)
            if c == '"' then i = j + 1; return table.concat(out) end
            if c == "\\" then
                local n = s:sub(j + 1, j + 1)
                if n == "u" then out[#out + 1] = utf8.char(tonumber(s:sub(j + 2, j + 5), 16)); j = j + 6
                else out[#out + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[n] or n; j = j + 2 end
            else out[#out + 1] = c; j = j + 1 end
        end
    end
    function val()
        ws()
        local c = s:sub(i, i)
        if c == "{" then
            local t = {}; i = i + 1; ws()
            if s:sub(i, i) == "}" then i = i + 1; return t end
            while true do ws(); local k = str(); ws(); i = i + 1; t[k] = val(); ws()
                local d = s:sub(i, i); i = i + 1; if d == "}" then return t end end
        elseif c == "[" then
            local t = {}; i = i + 1; ws()
            if s:sub(i, i) == "]" then i = i + 1; return t end
            while true do t[#t + 1] = val(); ws(); local d = s:sub(i, i); i = i + 1; if d == "]" then return t end end
        elseif c == '"' then return str()
        elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
        elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
        elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
        else local n = s:match("^-?[%d%.eE+-]+", i); i = i + #n; return tonumber(n) end
    end
    return val()
end

-- stand-ins
local all = {}
local function signal() local s = { fns = {} }; function s:Connect(f) self.fns[#self.fns + 1] = f; return { Disconnect = function() end } end; return s end
local Inst = {}
Inst.__index = function(o, k)
    if Inst[k] then return Inst[k] end
    if k == "Position" and o.CFrame then return o.CFrame.Position end
    return nil
end
Inst.__newindex = function(o, k, v)
    if k == "Parent" then
        local old = rawget(o, "_parent")
        if old then for i, c in ipairs(old._kids) do if c == o then table.remove(old._kids, i) break end end end
        rawset(o, "_parent", v)
        if v then table.insert(v._kids, o) end
        return
    end
    rawset(o, k, v)
end
function Inst:GetChildren() return { table.unpack(self._kids) } end
function Inst:GetDescendants()
    local out = {}
    local function walk(o) for _, c in ipairs(o._kids) do out[#out + 1] = c; walk(c) end end
    walk(self)
    return out
end
function Inst:FindFirstChildOfClass(c) for _, k in ipairs(self._kids) do if k.ClassName == c then return k end end end
function Inst:FindFirstChild(n) for _, c in ipairs(self._kids) do if c.Name == n then return c end end end
function Inst:IsA(c) return self.ClassName == c end
function Inst:Destroy() self.Parent = nil; rawset(self, "destroyed", true) end
function Inst:Emit(n) rawset(self, "emitted", (rawget(self, "emitted") or 0) + n) end
function Inst:WaitForChild(n) return self:FindFirstChild(n) end
function Inst:GetPropertyChangedSignal() return signal() end
local function new(c, name) local o = setmetatable({ ClassName = c, Name = name or c, _kids = {} }, Inst); all[#all + 1] = o; return o end
-- Parent reads go through rawget(_parent)
local oldIndex = Inst.__index
Inst.__index = function(o, k) if k == "Parent" then return rawget(o, "_parent") end return oldIndex(o, k) end

local VM = {}
VM.__mul = function(v, k) return setmetatable({ X = v.X * k, Y = v.Y * k, Z = v.Z * k }, VM) end
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, VM) end
local CF = {}
CF.__index = CF
CF.__mul = function(x, y) return setmetatable({ Position = vec(x.Position.X + y.Position.X, x.Position.Y + y.Position.Y, x.Position.Z + y.Position.Z) }, CF) end
CF.__sub = function(x) return setmetatable({ Position = vec() }, CF) end
function CF.ToObjectSpace(a, b) return setmetatable({ Position = vec(b.Position.X - a.Position.X, b.Position.Y - a.Position.Y, b.Position.Z - a.Position.Z) }, CF) end
function CF.Lerp(a, b, k) return setmetatable({ Position = vec(a.Position.X + (b.Position.X - a.Position.X) * k, a.Position.Y + (b.Position.Y - a.Position.Y) * k, a.Position.Z + (b.Position.Z - a.Position.Z) * k) }, CF) end
local function cfAt(x, y, z) return setmetatable({ Position = vec(x, y, z) }, CF) end
local CFrame = { new = function(x, y, z) if type(x) == "table" then return cfAt(x.X, x.Y, x.Z) end return cfAt(x, y, z) end,
    Angles = function() return cfAt() end }
local enumKinds = setmetatable({}, { __index = function(t, kind)
    local items = {}
    for v = 0, 30 do items[#items + 1] = { Value = v, Name = kind .. v, EnumType = kind } end
    local e = setmetatable({ GetEnumItems = function() return items end }, { __index = function(_, n) return kind .. "." .. n end })
    rawset(t, kind, e); return e end })

local workspace = new("Workspace")
local bulk = 0
function workspace.BulkMoveTo(_, parts, cfs) bulk = bulk + 1; for i, p in ipairs(parts) do p.CFrame = cfs[i] end end
local lighting = new("Lighting")
local gameSky = new("Sky", "GameSky"); gameSky.Parent = lighting
lighting.ClockTime, lighting.Brightness = 14, 2
local function body(rig)
    local ch = new("Model", "Char")
    local names = rig == "R15" and { "HumanoidRootPart", "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg" }
        or { "HumanoidRootPart", "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
    for _, n in ipairs(names) do local p = new("Part", n); p.CFrame = cfAt(0, 10, 0); p.Parent = ch end
    local hum = new("Humanoid", "Humanoid"); hum.RigType = rig == "R15" and "R15" or "R6"; hum.Parent = ch
    if rig ~= "R15" then
        local torso = ch:FindFirstChild("Torso")
        for _, n in ipairs({ "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }) do
            local m = new("Motor6D", n .. " joint"); m.Part1 = ch:FindFirstChild(n); m.Parent = torso
        end
        local rj = new("Motor6D", "RootJoint"); rj.Part1 = torso; rj.Parent = ch:FindFirstChild("HumanoidRootPart")
    end
    ch.Parent = workspace
    return ch
end
local me = { UserId = 1, Name = "Me", CharacterAdded = signal(), Character = body("R6") }
local renders = signal()
local presim = signal()
local given = {}
tagManager = true
local AuraSync = { shared = {} }
function AuraSync.give(uids, n) given[#given + 1] = n; for _, u in ipairs(uids) do local k = tostring(u); AuraSync.shared[k] = AuraSync.shared[k] or {}; AuraSync.shared[k][n] = false end end
function AuraSync.take(uids, n) for _, u in ipairs(uids) do local set = AuraSync.shared[tostring(u)]; if set then if n then set[n] = nil else for k in pairs(set) do set[k] = nil end end end end end
local Aura = { defs = {}, order = {}, state = {}, folder = new("Folder", "PuppyAdminAuras") }
Aura.folder.Parent = workspace
function Aura.getFolder() return Aura.folder end
function Aura.register(name, desc, build, opts) Aura.defs[name] = { name = name, desc = desc, build = build, ownColors = opts and opts.ownColors } end
function Aura.build() end
local given = {}
local notes = {}
local Cfg = { vfx = {} }
local H, cmds, cmdDocs, ALIASES = {}, {}, {}, {}
local UIAPI = { togglePanel = function(k) UIAPI_TOGGLED = k end }
local files = {}
local env = setmetatable({
    UIAPI = UIAPI, H = H, cmds = cmds, cmdDocs = cmdDocs, ALIASES = ALIASES, conns = {}, cleanups = {}, Cfg = Cfg, cfgSave = function() end,
    plr = me, Players = { GetPlayerByUserId = function(_, id) return id == 1 and me or nil end },
    SETTINGS = { Auras = { assetBase = "https://example/" } },
    game = { GetService = function(_, n) if n == "Lighting" then return lighting end return { Create = function() return { Play = function() end } end } end,
        HttpGet = function() error("no web in the test") end },
    isfile = function(p) return p:match("^PuppyAdmin/vfx/") ~= nil end,
    readfile = function(p) local f = assert(io.open(dir .. p:match("[^/]+$"))); local s = f:read("a"); f:close(); files[#files + 1] = p; return s end,
    writefile = function() end,
    HttpService = { JSONDecode = function(_, s) return decode(s) end },
    RunService = { RenderStepped = renders, Heartbeat = signal(), PreSimulation = presim }, UserInputService = { InputBegan = signal() },
    workspace = workspace, Aura = Aura, AuraSync = AuraSync, canEditTags = function() return tagManager end,
    genv = { PuppyAdminActive = true }, note = function(t, m) notes[#notes + 1] = m end, RED = 1, LIGHT = 2,
    task = { spawn = function(f, ...) f(...) end, delay = function() end, defer = function(f, ...) f(...) end, wait = function() end },
    Instance = { new = function(c) return new(c) end }, CFrame = CFrame,
    Vector3 = { new = function(x, y, z) return vec(x, y, z) end }, Vector2 = { new = function(x, y) return { X = x, Y = y } end },
    Color3 = { new = function(r, g, b) return { r, g, b } end, fromRGB = function(r, g, b) return { r / 255, g / 255, b / 255 } end },
    NumberSequenceKeypoint = { new = function(t, v, e) return { t, v, e } end }, NumberSequence = { new = function(k) return { kp = k } end },
    ColorSequenceKeypoint = { new = function(t, c) return { t, c } end }, ColorSequence = { new = function(k) return { kp = k } end },
    -- like Roblox: min > max is refused (Mega's fire_12 saves RotSpeed as 1, 0; checked in Studio)
    NumberRange = { new = function(a, b) b = b or a; if a > b then error("NumberRange: invalid range") end return { Min = a, Max = b } end },
    Enum = setmetatable({ BulkMoveMode = { FireCFrameChanged = 1 }, MeshType = { FileMesh = "FileMesh" }, HumanoidRigType = { R15 = "R15", R6 = "R6" } }, { __index = enumKinds }),
    typeof = function(v) return getmetatable(v) == CF and "CFrame" or type(v) end,
}, { __index = _G })
assert(load(block, "vfx", "t", env))()
local X = UIAPI.Vfx
check(X and H.vfx and H.sky and env.ALIASES.effects == "vfx" and cmdDocs.vfx and cmdDocs.sky, "the block loads: UIAPI.Vfx, vfx / sky commands")

-- the list
local idx
X.need(X.INDEX, function(d) idx = d end)
check(type(idx) == "table" and #idx == 507, "index: 507 effects (" .. tostring(idx and #idx) .. ")")
local packs = {}
for _, e in ipairs(idx) do packs[e.pack] = (packs[e.pack] or 0) + 1 end
check(packs["Mike's Auras"] == 26 and packs["Mega"] == 444 and packs["Galaxy"] == 1, "every pack is in the list")
check(X.find(idx, "solar").id == "mike_solar" and X.find(idx, "  SOLAR ").id == "mike_solar" and X.find(idx, "zzzz") == nil, "find: by name, any case, trimmed")
local worn = X.filter(idx, "", "", "worn")
local bursts = X.filter(idx, "", "", "bursts")
check(#worn > 0 and #bursts > 0 and #X.filter(idx, "", "Naruto", "") == packs["Naruto"], "filters: wearable / bursts / pack")

-- pure parts
check(X.due({ next = 5, n = 3 }, 4, false, 9) == false, "a burst waits for its delay")
local f, nx = X.due({ next = 5, n = 3 }, 5, false, 9)
check(f == true and nx == 5 + X.BURST_EVERY, "worn bursts repeat every X.BURST_EVERY s")
f, nx = X.due({ next = 5, n = 3 }, 5, true, 9)
check(f == true and nx == nil, "played bursts fire once")
f, nx = X.due({ next = 1, loop = { 4, 2 } }, 1, true, 2.5)
check(f == true and nx == nil, "a looping emit stops after the hold time when played")
f = X.due({ next = 1, n = 0 }, 1, true, 9)
check(f == "on", "a delayed continuous emitter is switched on")
check(X.value("ParticleEmitter", "Size", { { 0, 1, 0 }, { 1, 2, 0 } }).kp[2][2] == 2, "number sequences")
check(X.value("ParticleEmitter", "Color", { { 0, 1, 0.5, 0, 0 }, { 1, 0, 0, 1, 0 } }).kp[1][2][2] == 0.5, "colour sequences")
check(X.value("Part", "Color", { 255, 0, 0 })[1] == 1, "part colours are 0-255")
check(X.value("ParticleEmitter", "Lifetime", { 1, 2 }).Max == 2, "ranges")
do
    local r = X.value("ParticleEmitter", "RotSpeed", { 1, 0 })
    check(r.Min == 0 and r.Max == 1, "a range saved backwards (Mega fire_12's RotSpeed 1, 0) is put in order instead of failing the whole effect")
    local inst = {}
    X.setProps(inst, "ParticleEmitter", { Color = { "bad", 0, 0 }, Rate = 5 })
    check(inst.Rate == 5 and inst.Color == nil, "a value whose conversion throws loses only that property")
end
check(X.value("ParticleEmitter", "Shape", 1).EnumType == "ParticleEmitterShape" and X.value("Part", "Shape", 0).EnumType == "PartType", "Shape: emitter and part enums")
check(X.value("Beam", "TextureMode", 2).EnumType == "TextureMode", "enums by value")

-- load every pack
for _, e in ipairs(idx) do if X.byId[e.id] == nil then X.effect(e.id, function() end) end end
local n = 0
for _ in pairs(X.byId) do n = n + 1 end
check(n == 507, "every pack loads (" .. n .. " effects)")
-- an effect from a pack's dummy: parts on the limbs
local LIMB
for _, e in ipairs(idx) do
    local eff = X.byId[e.id]
    local torso = false
    for _, p in ipairs(eff.parts) do if p.limb == "Torso" and #(p.k or {}) > 0 then torso = true end end
    if torso then LIMB = e.id break end
end
check(LIMB ~= nil, "some effect sits on a dummy's Torso (" .. tostring(LIMB) .. ")")
X.wear(LIMB, true)
local h = X.worn[LIMB]
check(h ~= nil and Cfg.vfx.worn[1] == LIMB, "worn and remembered")
local onLimb, emitters = 0, 0
for _, o in ipairs(all) do
    if o.ClassName == "ParticleEmitter" and not o.destroyed then emitters = emitters + 1 end
end
for _, n in ipairs({ "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg", "Head", "HumanoidRootPart" }) do
    for _, c in ipairs(me.Character:FindFirstChild(n)._kids) do if c.Name:find("^PuppyVfx") then onLimb = onLimb + 1 end end
end
check(onLimb > 0 and emitters >= 1, "body effects sit on the limbs (" .. onLimb .. " objects, " .. emitters .. " emitters)")
renders.fns[1]()
local enabled = 0
for _, r in ipairs(h.emitters) do if r.e.Enabled then enabled = enabled + 1 end end
check(enabled > 0, "continuous emitters run while worn (" .. enabled .. ")")
-- R15: limbs mapped
me.Character = body("R15")
X.wearAll()
local h15 = X.worn[LIMB]
local mapped = 0
for _, c in ipairs(me.Character:FindFirstChild("UpperTorso")._kids) do if c.Name:find("^PuppyVfx") then mapped = mapped + 1 end end
check(h15 and h15 ~= h and mapped > 0, "R15: Torso effects go on UpperTorso (" .. mapped .. ")")
X.wear(LIMB, false)
check(X.worn[LIMB] == nil and #Cfg.vfx.worn == 0, "taken off and forgotten")
renders.fns[1]()
local left = 0
for _, c in ipairs(me.Character:FindFirstChild("UpperTorso")._kids) do if c.Name:find("^PuppyVfx") then left = left + 1 end end
check(left == 0, "nothing left on the body")

-- play a burst at a spot (a Mega pack effect with EmitCount)
local burstId
for _, e in ipairs(bursts) do if not e.body and e.pack == "Mega" then burstId = e.id break end end
local before = #X.live
X.play(burstId, "front")
local hp = X.live[#X.live]
check(#X.live == before + 1 and hp.once and hp.folder.Parent == Aura.folder, "played in front: " .. tostring(burstId))
local clock = os.clock
local fake = os.clock() + 100
os.clock = function() return fake end
renders.fns[1]()
local fired = 0
for _, r in ipairs(hp.emitters) do if (rawget(r.e, "emitted") or 0) > 0 then fired = fired + 1 end end
check(fired > 0, "its bursts fired (" .. fired .. " emitters)")
fake = fake + 1000
renders.fns[1]()
check(hp.dead and hp.folder.destroyed, "a played effect cleans itself up")
os.clock = clock

-- beams get both attachments; a body effect played at a spot gets stand-in limbs
local beamFx
for _, e in ipairs(idx) do
    local eff = X.byId[e.id]
    local function has(n) if n.c == "Beam" and n.a1 then return true end for _, k in ipairs(n.k or {}) do if has(k) then return true end end end
    for _, p in ipairs(eff.parts or {}) do if has(p) then beamFx = e.id end end
    if beamFx then break end
end
check(beamFx ~= nil, "some pack has beams (" .. tostring(beamFx) .. ")")
if beamFx then
    local hb = X.build(X.byId[beamFx], { cf = cfAt(0, 0, 0) })
    local ok, bad = 0, 0
    for _, o in ipairs(all) do
        if o.ClassName == "Beam" and not o.destroyed then if o.Attachment0 and o.Attachment1 then ok = ok + 1 else bad = bad + 1 end end
    end
    check(ok > 0, "beams wired to their attachments (" .. ok .. " wired)")
    X.destroy(hb)
end
local hs = X.build(X.byId[LIMB], { cf = cfAt(5, 0, 0) })
check(#hs.moved >= 1 and hs.folder.Parent == Aura.folder, "a body effect at a spot gets stand-in limbs (" .. #hs.moved .. ")")
X.destroy(hs)

-- loaded every pack, every effect builds
local built, broken = 0, {}
for id, eff in pairs(X.byId) do
    local ok, hh = pcall(X.build, eff, { cf = cfAt() })
    if ok then built = built + 1; X.start(hh, true); X.destroy(hh) else broken[#broken + 1] = id .. ": " .. tostring(hh) end
end
check(#broken == 0 and built == 507, "all 507 effects build (" .. built .. ")" .. (broken[1] and (" first error " .. broken[1]) or ""))

-- grown / shrunk and locked to a part (the black hole in space uses this)
do
    local holder = new("Part", "Holder"); holder.CFrame = cfAt(100, 0, 0); holder.Parent = workspace
    local hg = X.build(X.byId.galaxy_blackwhole, { cf = holder.CFrame, follow = holder, lock = true, scale = 10 })
    local r1 = hg.emitters[1]
    local base = r1.p.Size[1][2]
    check(hg.scale == 10 and math.abs(r1.e.Size.kp[1][2] - base * 10) < 1e-6 and r1.e.LockedToPart == true, "scale: particle sizes x10, locked to the part")
    local sp = r1.p.Speed and r1.p.Speed[1]
    check(sp == nil or math.abs(r1.e.Speed.Min - sp * 10) < 1e-6, "scale: speeds x10")
    local zr
    for _, r in ipairs(hg.emitters) do if tonumber(r.p.ZOffset) and r.p.ZOffset ~= 0 then zr = r end end
    check(zr and math.abs(zr.e.ZOffset - zr.p.ZOffset * 10) < 1e-6, "scale: depth offsets grow with the effect")
    hg.zoff = 50
    X.setZ(hg)
    check(math.abs(zr.e.ZOffset - (zr.p.ZOffset * 10 + 50)) < 1e-6, "setZ: extra depth toward the camera on every emitter")
    hg.zoff = nil
    X.rescale(hg, 2)
    check(math.abs(r1.e.Size.kp[1][2] - base * 2) < 1e-6 and hg.moved[1].part.Size.X == 10, "rescale: sizes and parts follow (" .. tostring(hg.moved[1].part.Size.X) .. ")")
    holder.CFrame = cfAt(500, 0, 0)
    X.start(hg, false, true)
    local burstOn = 0
    for _, r in ipairs(hg.emitters) do if r.count > 0 and r.on and r.e.Enabled then burstOn = burstOn + 1 end end
    check(burstOn > 0, "always-on start: emitters the pack switched on run even when they also burst (" .. burstOn .. ")")
    renders.fns[1]()
    check(hg.moved[1].part.CFrame.Position.X == 500, "follow: moves with the part")
    holder.Parent = nil
    renders.fns[1]()
    check(hg.dead, "follow: gone with the part")
end

-- the window: no freeze on open (owner: "Game freezes for a long period of time upon opening vfx menu")
do
    local made, delays = 0, {}
    local function widget(c) local o = new(c); o.GetPropertyChangedSignal = function() return { Connect = function(_, f) o.onText = f end } end; return o end
    env.uiWindow = function() return widget("Frame") end
    env.uiBox = function() local b = widget("TextBox"); b.Text = ""; return b end
    env.uiButton = function(parent, text, size, pos, fn) made = made + 1; local b = widget("TextButton"); b.Text = text; b.click = fn; b.Parent = parent; return b end
    env.uiSwitch = function() return widget("Frame") end
    env.uiDropdown = function() return { set = function() end, refresh = function() end } end
    env.label = function() return widget("TextLabel") end
    env.make = function(c, props, parent) local o = widget(c); for k, v in pairs(props or {}) do o[k] = v end; o.Parent = parent; return o end
    env.corner = function() end
    env.PAL = { CARD = {} }
    env.UDim2 = { new = function() return {} end, fromOffset = function() return {} end }
    env.UDim = { new = function() return {} end }
    env.Enum.TextXAlignment = { Left = "Left" }; env.Enum.TextYAlignment = { Top = "Top" }; env.Enum.SortOrder = { LayoutOrder = 1 }; env.Enum.AutomaticSize = { Y = "Y" }
    local oldDelay = env.task.delay
    env.task.delay = function(t, f) delays[#delays + 1] = f end
    X.takeAllOff()
    local okP, errP = pcall(UIAPI.buildVfxPanel, new("ScreenGui"))
    check(okP, "VFX window builds" .. (okP and "" or (": " .. tostring(errP))))
    local opened = made
    check(opened <= X.PAGE + 12, "opening makes at most a page of rows (" .. opened .. " buttons, was 150+)")
    -- typing: nothing until the pause, then the same buttons are reused
    local box
    for _, o in ipairs(all) do if o.ClassName == "TextBox" and o.onText then box = o end end
    box.Text = "s"; box.onText(); box.Text = "so"; box.onText(); box.Text = "sol"; box.onText()
    check(made == opened and #delays >= 3, "typing waits for a pause (no rebuild per key)")
    for i = 1, #delays - 1 do delays[i]() end
    check(made == opened, "only the last key's search runs")
    delays[#delays]()
    check(made == opened, "the search reuses the row buttons (none made)")
    local more
    for _, o in ipairs(all) do if o.ClassName == "TextButton" and type(o.Text) == "string" and o.Text:find("^Show more") then more = o end end
    box.Text = ""; delays[#delays + 1] = nil; box.onText(); delays[#delays]()
    check(more and more.Visible, "more than a page: a Show more button")
    local before = made
    more.click()
    check(made - before == X.PAGE, "Show more adds one page of rows (" .. (made - before) .. ")")
    check(X.rowText({ name = "Solar", pack = "Mike's Auras", body = true }, true, false) == "[worn] Solar   Mike's Auras | body", "row text")
    env.task.delay = oldDelay
end

-- shared auras
local def = X.auraDef("vfx_" .. LIMB)
check(def and def.ownColors and Aura.defs["vfx_" .. LIMB], "vfx_<id> registers as an aura")
check(X.auraDef("vfx_not_a_thing") == nil and X.auraDef("fire") == nil, "unknown ids / other names are not auras")
local r = def.build({ char = me.Character })
check(r and #r.objs > 1, "the aura builds on a character")
for _, o in ipairs(r.objs) do o:Destroy() end
check(src:find("function Aura.lookup", 1, true) and select(2, src:gsub("Aura%.lookup%(name%)", "")) >= 4, "Aura.apply / build / reconcile / the aura command use Aura.lookup")

-- skies
local okSky, msg
X.sky("blue nebula", function(o, m) okSky, msg = o, m end)
check(okSky and lighting:FindFirstChild("PuppyVfxSky") and gameSky.Parent == nil and Cfg.vfx.sky ~= "", "sky preset on: " .. tostring(msg))
X.sky("off", function(o) okSky = o end)
check(okSky and lighting:FindFirstChild("PuppyVfxSky") == nil and gameSky.Parent == lighting and lighting.ClockTime == 14 and Cfg.vfx.sky == "", "sky off: the game's sky and lighting are back")
X.sky("nope", function(o) okSky = o end)
check(okSky == false, "an unknown sky is refused")

-- the effect parts' own animations (Mike's spinners, orbits, the cube, books, the bisento)
do
    local animated = 0
    for id, eff in pairs(X.byId) do if eff.anim then animated = animated + 1 end end
    check(animated == 16, "effect-part animations: 16 of Mike's auras (" .. animated .. ")")
    check(X.jointAt({ { 0, cfAt(0, 0, 0) }, { 2, cfAt(4, 0, 0) } }, 1, 2, true).Position.X == 2, "jointAt: blends between keys")
    check(X.jointAt({ { 0, cfAt(0, 0, 0) }, { 2, cfAt(4, 0, 0) } }, 3, 2, true).Position.X == 2, "jointAt: loops over the length")
    check(X.jointAt({ { 0, cfAt(7, 0, 0) } }, 9, 14, true).Position.X == 7, "jointAt: one key holds")
    -- a joint whose keys move (translation): its part moves over time
    local pickId, pickJ
    for id, eff in pairs(X.byId) do
        for _, j in ipairs(eff.anim and eff.anim.joints or {}) do
            if j.i and #j.keys > 1 then
                local x0 = j.keys[1][2]
                for _, k in ipairs(j.keys) do
                    if math.abs(k[2][1] - x0[1]) + math.abs(k[2][2] - x0[2]) + math.abs(k[2][3] - x0[3]) > 0.5 and not j.limb then pickId, pickJ = id, j end
                end
            end
        end
        if pickId then break end
    end
    check(pickId ~= nil, "some animated part moves (" .. tostring(pickId) .. ")")
    local h = X.build(X.byId[pickId], { cf = cfAt(0, 0, 0) })
    check(h.joints ~= nil and h.partMove[pickJ.i].anim, "built with its joints, the part marked animated")
    local m = h.partMove[pickJ.i]
    local seen = {}
    for _, k in ipairs(pickJ.keys) do
        X.animate(h, k[1])
        seen[#seen + 1] = m.rel.Position.X + m.rel.Position.Y * 100 + m.rel.Position.Z * 10000
    end
    local moved = false
    for i = 2, #seen do if math.abs(seen[i] - seen[1]) > 1e-3 then moved = true end end
    check(moved, "the part follows its keys")
    X.destroy(h)
    -- a joint hung on a limb follows your posed limb (R6)
    me.Character = body("R6")
    local hq = X.build(X.byId.mike_quake, { char = me.Character })
    local J
    for _, j in ipairs(hq.joints or {}) do if j.limb == "Right Arm" and j.m then J = j end end
    check(J ~= nil, "Quake: the bisento hangs on the right arm")
    X.animate(hq, 0)
    local x1 = J.m.rel.Position.X
    me.Character:FindFirstChild("Right Arm").CFrame = cfAt(5, 10, 0)
    X.animate(hq, 0)
    check(math.abs(J.m.rel.Position.X - x1 - 5) < 1e-6, "Quake: the bisento follows the arm")
    X.destroy(hq)
    -- played at a spot: animated parts keep moving
    local hp = X.build(X.byId[pickId], { cf = cfAt(0, 0, 0) })
    X.start(hp, true)
    local before = hp.partMove[pickJ.i].part.CFrame.Position
    local b0 = before.X + before.Y * 100 + before.Z * 10000
    local moved2 = false
    for _, k in ipairs(pickJ.keys) do
        hp.t0 = os.clock() - k[1]
        X.stepOne(hp, os.clock())
        local p = hp.partMove[pickJ.i].part.CFrame.Position
        if math.abs(p.X + p.Y * 100 + p.Z * 10000 - b0) > 1e-3 then moved2 = true end
    end
    check(moved2, "played at a spot: the animated part moves in the world")
    X.destroy(hp)
end

-- Mike's poses
do
    me.Character = body("R6")
    local list
    X.need(X.POSES, function(d) list = d end)
    check(type(list) == "table" and #list == 13, "poses: 13 of Mike's auras have a body pose (" .. tostring(list and #list) .. ")")
    local solar = X.poseFor("mike_solar")
    local fr = X.poseFrames(solar)
    check(#fr == 121 and fr[1].Data.Torso ~= nil and fr[#fr].Time == 2, "poses: Solar has 121 keys over 2 s, every body part")
    local a = X.poseSample(fr, 0.5, true)
    local b = X.poseSample(fr, 2.5, true)
    check(a.Torso.Position.X == b.Torso.Position.X and a.Torso.Position.Y == b.Torso.Position.Y, "poses: loop")
    for _, e in ipairs(idx) do if X.byId[e.id] == nil then X.effect(e.id, function() end) end end
    X.wear("mike_solar", true)
    check(X.pose.id == "mike_solar" and X.pose.auto == true, "poses: wearing Solar plays its pose")
    presim.fns[1](0, 1 / 60)
    local torso = me.Character:FindFirstChild("HumanoidRootPart"):FindFirstChild("RootJoint")
    local la = me.Character:FindFirstChild("Torso"):FindFirstChild("Left Arm joint")
    check(torso.Transform ~= nil and la.Transform ~= nil, "poses: the joints are posed directly (Motor6D.Transform)")
    X.wear("mike_solar", false)
    check(X.pose.id == nil and la.Transform.Position.X == 0, "poses: taking the aura off stops the pose and lets go of the joints")
    H.vfx({ "pose", "sound" })
    check(X.pose.id == "mike_soundninja" and X.pose.auto == false, "poses: vfx pose <name> plays one by hand")
    X.wear("mike_poison", true)
    X.wear("mike_poison", false)
    check(X.pose.id == "mike_soundninja", "poses: a pose picked by hand stays when auras change")
    X.cfg().poses = false
    H.vfx({ "pose", "off" })
    X.wear("mike_solar", true)
    check(X.pose.id == nil, "poses: switch off = auras worn without their pose")
    X.cfg().poses = true
    X.takeAllOff()
end

-- sharing can be undone (owner: "when sharing vfx it makes it unable to be removed")
do
    local uid = tostring(me.UserId)
    X.wear("mike_fire", true)
    local ok = X.share("mike_fire", true)
    check(ok and X.sharedOnMe("mike_fire") and not X.isWorn("mike_fire"), "share: on you through the aura list, the local copy taken off (no double)")
    ok = X.share("mike_fire", false)
    check(ok and not X.sharedOnMe("mike_fire"), "unshare: gone from the shared list")
    X.share("mike_fire", true); X.share("mike_quake", true)
    X.takeAllOff()
    check(#X.sharedIds() == 0, "take all off also unshares every VFX aura on you")
    X.share("mike_fire", true)
    H.vfx({ "unshare", "all" })
    check(#X.sharedIds() == 0, "vfx unshare all")
    X.share("mike_fire", true)
    tagManager = false
    local ok2, why = X.share("mike_fire", false)
    check(not ok2 and why:find("tag managers", 1, true) and X.sharedOnMe("mike_fire"), "only tag managers can unshare, and they are told")
    local n0 = #notes
    X.takeAllOff()
    check(#notes > n0 and notes[#notes]:find("tag manager", 1, true), "take all off tells a non-manager why a shared one stays")
    tagManager = true
    X.takeAllOff()
end

-- a download that fails is tried again later (it used to stay failed until a re-execute)
do
    local delayed = {}
    local d0 = env.task.delay
    env.task.delay = function(t, f) delayed[#delayed + 1] = { t, f } end
    local got = false
    X.need("missing_v1.json", function() got = true end)
    check(X.packs["missing_v1.json"] == false and not got and notes[#notes]:find("tries again", 1, true), "a failed download says it will try again")
    X.need("missing_v1.json", function() got = true end)
    check(not got and X.loading["missing_v1.json"] == nil, "meanwhile it does not try on every use")
    for _, d in ipairs(delayed) do if d[1] == X.RETRY then d[2]() end end
    check(X.packs["missing_v1.json"] == nil, "after X.RETRY seconds the next use downloads again")
    env.task.delay = d0
end

-- commands
H.vfx({})
check(UIAPI_TOGGLED == "vfx", "vfx with nothing opens the window")
H.vfx({ "wear", "solar" })
check(X.worn.mike_solar ~= nil, "vfx wear <name>")
H.vfx({ "off" })
check(next(X.worn) == nil, "vfx off takes everything off")

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
