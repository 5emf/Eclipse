-- Model auras (build 193): the aura library's parts are anchored and moved with the limb every frame,
-- never welded into the body (welded parts joined the character's physics assembly, which reanim's
-- per-frame joint writes then rebuilt every frame). Runs the real wearTemplate.
--   lua5.4 tools/test_aurawear.lua Eclipse.lua
local src = io.open(arg[1]):read("a")
local a = assert(src:find("    local BODY = {", 1, true))
local b = assert(src:find("\n    }\n", a, true))
local body = src:sub(a, b + 6)
local w0 = assert(src:find("    local function wearTemplate(template, c)", 1, true))
local w1 = assert(src:find("    -- auras another player was already given before these were registered", w0, true))
local chunk = body .. "\n" .. src:sub(w0, w1 - 1) .. "\nreturn wearTemplate\n"

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- translation-only CFrames are enough here (positions add up), plus Angles for the spin
local CF = {}
CF.__index = CF
local function cf(x, y, z, yaw) return setmetatable({ x = x, y = y, z = z, yaw = yaw or 0 }, CF) end
CF.__mul = function(p, q)
    local c, s = math.cos(p.yaw), math.sin(p.yaw)
    return cf(p.x + c * q.x + s * q.z, p.y + q.y, p.z - s * q.x + c * q.z, p.yaw + q.yaw)
end
function CF:ToObjectSpace(o)
    local c, s = math.cos(-self.yaw), math.sin(-self.yaw)
    local dx, dy, dz = o.x - self.x, o.y - self.y, o.z - self.z
    return cf(c * dx + s * dz, dy, -s * dx + c * dz, o.yaw - self.yaw)
end
local CFrame = { identity = cf(0, 0, 0), Angles = function(_, y) return cf(0, 0, 0, y) end }

local made = {}
local function inst(class, name)
    local o = { ClassName = class, Name = name or class, kids = {}, attrs = {} }
    function o:IsA(c) return c == class or (c == "BasePart" and class == "Part") end
    function o:GetDescendants() local out = {} for _, k in ipairs(self.kids) do out[#out + 1] = k end return out end
    function o:GetAttribute(k) return self.attrs[k] end
    function o:FindFirstChild(n) for _, k in ipairs(self.kids) do if k.Name == n then return k end end end
    return o
end
local template = inst("Model", "Aura")
function template:Clone()
    local copy = inst("Model", "Copy")
    for i, k in ipairs(self.kids) do
        local p = inst(k.ClassName, k.Name)
        for a2, v in pairs(k.attrs) do p.attrs[a2] = v end
        copy.kids[i] = p
    end
    return copy
end
local wing = inst("Part", "Wing"); wing.attrs = { EclipseOn = "Torso", EclipseOffset = cf(0, 1, 2) }
local ring = inst("Part", "Ring"); ring.attrs = { EclipseOn = "Head", EclipseOffset = cf(1, 0, 0), EclipseSpin = 1, EclipsePivot = cf(0, 0, 0) }
template.kids = { wing, ring }
local char = inst("Model", "Body")
local torso = inst("Part", "Torso"); torso.CFrame = cf(0, 3, 0); torso.Parent = char
local head = inst("Part", "Head"); head.CFrame = cf(0, 4.5, 0); head.Parent = char
char.kids = { torso, head }

local welds, moves = 0, 0
local folder = inst("Folder", "EclipseAuras")
local env = setmetatable({
    CFrame = CFrame, table = table, os = { clock = function() return 0 end },
    Instance = { new = function(c) if c == "Weld" then welds = welds + 1 end return inst(c) end },
    Aura = { getFolder = function() return folder end },
    Enum = { BulkMoveMode = { FireCFrameChanged = 1 } },
    workspace = { BulkMoveTo = function(_, parts, cfs) moves = moves + 1 for i, p in ipairs(parts) do p.CFrame = cfs[i] end end },
}, { __index = _G })
local wear = assert(load(chunk, "wearTemplate", "t", env))()
local h = wear(template, { char = char, hrp = torso })
local copy = h.objs[1]
local w, r = copy.kids[1], copy.kids[2]
check(welds == 0, "no welds: the aura never joins the body's physics assembly")
check(w.Anchored == true and r.Anchored == true and w.CanCollide == false, "aura parts are anchored and do not collide")
check(copy.Parent == folder, "the aura lives in the auras folder, not inside the body")
check(math.abs(w.CFrame.y - 4) < 1e-9 and math.abs(w.CFrame.z - 2) < 1e-9, "placed on its limb at once")
torso.CFrame = cf(10, 3, 0)
h.step(env.os.clock())
check(moves == 1 and math.abs(w.CFrame.x - 10) < 1e-9, "each frame one BulkMoveTo follows the limb")
env.os.clock = function() return math.pi / 2 end
h.step(env.os.clock())
check(math.abs(r.CFrame.yaw - math.pi / 2) < 1e-9 and math.abs(r.CFrame.z + 1) < 1e-6, "spinning parts turn around their pivot")
check(not h.stale(), "stable rig keeps its model")
local replacement = inst("Part", "Torso")
replacement.Parent, replacement.CFrame = char, cf(20,3,0)
char.kids[1] = replacement
check(h.stale(), "detect replaced torso even when root is unchanged")
local restored = wear(template, {char=char})
check(not restored.stale() and restored.objs[1].kids[1].CFrame.x == 20, "model rebinds to replacement")
torso.Parent = nil
local before = moves
h.step(env.os.clock())
check(moves == before, "a limb that is gone stops the moves (no error)")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
