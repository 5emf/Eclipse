-- Reanim R6 retarget test: lua5.4 tools/test_retarget.lua Eclipse.lua
-- Uses a real rotation-matrix CFrame stand-in, so the joint maths is checked, not just called:
-- for every R6 joint, restRotation * pose6 * restRotation^-1 must equal the R15 motion it came from.
local path = arg[1] or "Eclipse.lua"
local src = assert(io.open(path)):read("a")
local a = assert(src:find("-- Reanim R6 retarget (`UIAPI.Retarget`", 1, true))
local b = assert(src:find("-- Space + Invincible fly (`UIAPI.Space`", a, true))
local block = src:sub(a, b - 1)
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

-- CFrame: rotation matrix r[i][j] + position p
local CF = {}
CF.__index = CF
local function mk(r, p) return setmetatable({ r = r, p = p or { 0, 0, 0 } }, CF) end
local function ident() return { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } } end
local function mmul(A, B)
    local C = {}
    for i = 1, 3 do C[i] = {} for j = 1, 3 do C[i][j] = A[i][1] * B[1][j] + A[i][2] * B[2][j] + A[i][3] * B[3][j] end end
    return C
end
local function mvec(A, v) return { A[1][1] * v[1] + A[1][2] * v[2] + A[1][3] * v[3], A[2][1] * v[1] + A[2][2] * v[2] + A[2][3] * v[3], A[3][1] * v[1] + A[3][2] * v[2] + A[3][3] * v[3] } end
local function tr(A) return { { A[1][1], A[2][1], A[3][1] }, { A[1][2], A[2][2], A[3][2] }, { A[1][3], A[2][3], A[3][3] } } end
CF.__mul = function(x, y)
    local pv = mvec(x.r, y.p)
    return mk(mmul(x.r, y.r), { x.p[1] + pv[1], x.p[2] + pv[2], x.p[3] + pv[3] })
end
function CF:Inverse()
    local rt = tr(self.r)
    local pv = mvec(rt, self.p)
    return mk(rt, { -pv[1], -pv[2], -pv[3] })
end
CF.__index = function(t, k)
    if k == "Rotation" then return mk(t.r) end
    if k == "Position" then return { X = t.p[1], Y = t.p[2], Z = t.p[3], v = t.p } end
    return CF[k]
end
local function axisAngle(R)
    local c = math.max(-1, math.min(1, (R[1][1] + R[2][2] + R[3][3] - 1) / 2))
    local ang = math.acos(c)
    if ang < 1e-9 then return { 1, 0, 0 }, 0 end
    local s = 2 * math.sin(ang)
    return { (R[3][2] - R[2][3]) / s, (R[1][3] - R[3][1]) / s, (R[2][1] - R[1][2]) / s }, ang
end
local function rot(ax, ang)
    local x, y, z = ax[1], ax[2], ax[3]
    local c, s, t = math.cos(ang), math.sin(ang), 1 - math.cos(ang)
    return { { t * x * x + c, t * x * y - s * z, t * x * z + s * y }, { t * x * y + s * z, t * y * y + c, t * y * z - s * x }, { t * x * z - s * y, t * y * z + s * x, t * z * z + c } }
end
function CF:Lerp(goal, alpha) -- only used from identity here
    local rel = mmul(tr(self.r), goal.r)
    local ax, ang = axisAngle(rel)
    return mk(mmul(self.r, rot(ax, ang * alpha)), { self.p[1] + (goal.p[1] - self.p[1]) * alpha, self.p[2] + (goal.p[2] - self.p[2]) * alpha, self.p[3] + (goal.p[3] - self.p[3]) * alpha })
end
local CFrame = {
    identity = mk(ident()),
    new = function(x, y, z, ...)
        if type(x) == "table" then return mk(ident(), { x.v[1], x.v[2], x.v[3] }) end
        local m = { ... }
        if #m == 9 then return mk({ { m[1], m[2], m[3] }, { m[4], m[5], m[6] }, { m[7], m[8], m[9] } }, { x, y, z }) end
        return mk(ident(), { x or 0, y or 0, z or 0 })
    end,
}
local deg = math.rad
local function rx(d) return mk(rot({ 1, 0, 0 }, deg(d))) end
local function ry(d) return mk(rot({ 0, 1, 0 }, deg(d))) end
local function rz(d) return mk(rot({ 0, 0, 1 }, deg(d))) end
local function same(x, y, e)
    e = e or 1e-6
    for i = 1, 3 do for j = 1, 3 do if math.abs(x.r[i][j] - y.r[i][j]) > e then return false end end end
    for i = 1, 3 do if math.abs(x.p[i] - y.p[i]) > e then return false end end
    return true
end

-- R6-like joints: rest rotations read from the body (any values work; these are just test data)
local QS = { Torso = rx(-90) * ry(180), Head = rx(-90) * ry(180), ["Left Arm"] = ry(-90), ["Right Arm"] = ry(90), ["Left Leg"] = ry(-90), ["Right Leg"] = ry(90) }
local function inst(cls, props)
    local o = props or {}
    o.ClassName = cls
    o.IsA = function(self, c) return self.ClassName == c end
    o.kids = o.kids or {}
    o.GetDescendants = function(self) return self.kids end
    o.FindFirstChild = function(self, n) for _, k in ipairs(self.kids) do if k.Name == n then return k end end end
    return o
end
local function body(r6)
    local b = inst("Model", { kids = {} })
    local names = r6 and { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } or { "UpperTorso", "LowerTorso", "Head" }
    for _, n in ipairs(names) do
        table.insert(b.kids, inst("Part", { Name = n }))
        table.insert(b.kids, inst("Motor6D", { Name = n .. "J", Part1 = { Name = n }, C0 = CFrame.new(1, 2, 3) * (QS[n] or CFrame.identity) }))
    end
    return b
end
local R6BODY, R15BODY = body(true), body(false)

local reads = 0
local files, gets, played, links = {}, {}, {}, {}
local cmds, cmdDocs, conns, cleanups, H = {}, {}, {}, {}, {}
local Cfg = { reanimR6 = true }
local hb = { fns = {} }
function hb:Connect(fn) table.insert(self.fns, fn); return { Disconnect = function() end } end
local made = {}
local env = setmetatable({
    UIAPI = {}, Cfg = Cfg, cfgSave = function() end, H = H, cmds = cmds, cmdDocs = cmdDocs, conns = conns, cleanups = cleanups,
    note = function(_, t) NOTED = t end, LIGHT = 1, plr = { Name = "me" },
    RunService = { Heartbeat = hb }, CFrame = CFrame,
    typeof = function(v) return type(v) == "table" and v.ClassName and "Instance" or type(v) end,
    readfile = function(p) reads = reads + 1; return files[p] or error("no file") end,
    game = { HttpGet = function(_, url) gets[#gets + 1] = url; return files[url] end },
    Instance = { new = function(cls) local o = inst(cls, { kids = {} }); made[#made + 1] = o
        return setmetatable(o, { __newindex = function(t, k, v)
            if k == "Parent" and v then table.insert(v.kids, t) end
            rawset(t, k, v)
        end }) end },
}, { __index = _G })
assert(load(block, "retarget", "t", env))()
local R = env.UIAPI.Retarget

-- maths: each R6 joint reproduces the R15 motion in the parent's space
local function qOf(n) return QS[n] end
local Q = R.jointRotations(R6BODY)
check(same(Q["Left Arm"], QS["Left Arm"]) and Q.Torso ~= nil, "rest rotations read from the body's Motor6Ds")
local L, U = CFrame.new(0, -0.3, 0) * rx(10), rz(15)
local LUA, LLA, LUL, LLL, HEAD = rx(40), rx(60), rx(-25), rx(50), ry(20)
local d6 = R.frameToR6({ LowerTorso = L, UpperTorso = U, LeftUpperArm = LUA, LeftLowerArm = LLA, LeftUpperLeg = LUL, LeftLowerLeg = LLL, Head = HEAD }, Q)
local function world(n) return qOf(n) * d6[n] * qOf(n):Inverse() end
check(same(world("Torso"), CFrame.new(0, -0.3, 0) * rx(10) * rz(15)), "Torso = LowerTorso * UpperTorso, hip bob kept")
check(same(world("Head"), HEAD), "Head turns the same")
check(same(world("Left Arm"), LUA * rx(30)), "arm = upper arm + half the elbow bend")
check(same(world("Left Leg"), U:Inverse() * LUL * rx(25)), "leg undoes the waist and takes half the knee")
check(d6["Right Arm"] == nil, "a part the animation does not pose stays untouched")
local z = R.frameToR6({}, Q)
check(same(world("Torso") ~= nil and z.Torso, CFrame.identity) and same(z["Left Leg"], CFrame.identity), "rest pose stays the rest pose")

check(R.isR15({ { Data = { UpperTorso = CFrame.identity } } }) and not R.isR15({ { Data = { Torso = CFrame.identity, UpperTorso = CFrame.identity } } })
    and not R.isR15({ { Data = { Head = CFrame.identity } } }), "R15 keyframes are recognised, R6 ones are not")
check(R.isR6Body(R6BODY) and not R.isR6Body(R15BODY), "R6 body = Torso and no UpperTorso")

local ks = R.buildSequence(R.toR6({ { Time = 0, Data = { UpperTorso = U, LeftUpperArm = LUA } }, { Time = 1, Data = {} } }, Q), "Walk")
local kf = ks.kids[1]
local root = kf.kids[1]
local torso = root.kids[1]
check(#ks.kids == 2 and root.Name == "HumanoidRootPart" and root.Weight == 0 and torso.Name == "Torso", "KeyframeSequence: HumanoidRootPart > Torso")
local names = {}
for _, p in ipairs(torso.kids) do names[p.Name] = p end
check(names["Left Arm"] and names["Left Leg"] and names["Right Leg"] and not names["Right Arm"], "limbs under the Torso, unposed arm left out")

-- engine hooks
local BODY = R6BODY
local api = { get_clone = function() return BODY end, play_animation = function(url) links[#links + 1] = url end }
local rs = { localAnimCache = {}, reanimGeneration = 3,
    loadAnim = function(text) return text == "R15" and { Walk = { { Time = 0, Data = { UpperTorso = U, LeftUpperArm = LUA } }, { Time = 1, Data = {} } } }
        or { Idle = { { Time = 0, Data = { Torso = CFrame.identity } } } } end }
function rs.reanimPlayLocal(p, gen) played[#played + 1] = { p, gen } return true end
_G._reanimAPI, _G._pup_reanimState = api, rs
hb.fns[1](2)
check(rs.reanimPlayLocal == R.playLocal and api.play_animation == R.playLink, "hooks installed once the engine is up")
files["Eclipse/custom/Walk.lua"] = "R15"
files["Eclipse/custom/Idle.lua"] = "R6"
rs.reanimPlayLocal("Eclipse/custom/Walk.lua", 3)
check(played[#played][1] == "Eclipse/custom/Walk.lua#R6" and played[#played][2] == 3, "R15 file on an R6 body: the converted copy plays")
local conv = rs.localAnimCache["Eclipse/custom/Walk.lua#R6"]
check(conv and conv.Walk and conv.Walk[1].Data["Left Arm"] and conv.Walk[1].Data.UpperTorso == nil, "the converted copy poses R6 parts")
rs.reanimPlayLocal("Eclipse/custom/Idle.lua", 4)
check(played[#played][1] == "Eclipse/custom/Idle.lua", "an R6 file plays as it is")
local before = reads
rs.reanimPlayLocal("Eclipse/custom/Idle.lua", 4)
rs.reanimPlayLocal("Eclipse/custom/Walk.lua", 4)
check(reads == before and rs.localAnimCache["Eclipse/custom/Idle.lua"].Idle, "native and converted repeats share the engine parse cache")
rs.localAnimCache["Eclipse/custom/Walk.lua#R6"] = nil
rs.reanimPlayLocal("Eclipse/custom/Walk.lua", 4)
check(reads == before and rs.localAnimCache["Eclipse/custom/Walk.lua#R6"], "rebuild a dropped conversion without rereading")
rs.localAnimCache["Eclipse/custom/Idle.lua"] = nil
rs.reanimPlayLocal("Eclipse/custom/Idle.lua", 4)
check(reads == before + 1, "an invalidated path is read again")
BODY = R15BODY
rs.reanimPlayLocal("Eclipse/custom/Walk.lua", 5)
check(played[#played][1] == "Eclipse/custom/Walk.lua", "R15 body: nothing converted")
BODY = R6BODY; Cfg.reanimR6 = false
rs.reanimPlayLocal("Eclipse/custom/Walk.lua", 6)
check(played[#played][1] == "Eclipse/custom/Walk.lua", "switched off: nothing converted")
Cfg.reanimR6 = true
files["https://x/walk.lua"] = "R15"
api.play_animation("https://x/walk.lua", 1)
check(played[#played][1] == "https://x/walk.lua#R6" and #links == 0, "R15 link on an R6 body: downloaded, converted, played locally")
api.play_animation("https://x/walk.lua", 1)
check(#gets == 1, "a link is downloaded once")
files["https://x/idle.lua"] = "R6"
api.play_animation("https://x/idle.lua", 1)
check(links[#links] == "https://x/idle.lua", "an R6 link goes to the engine as before")
hb.fns[1](2)
check(rs.reanimPlayLocal == R.playLocal, "installing again does not wrap twice")
for _, fn in ipairs(cleanups) do fn() end
check(rs.reanimPlayLocal ~= R.playLocal and api.play_animation ~= R.playLink, "stopping Eclipse puts the engine's functions back")

-- Evade's own rig (docs/evade_rig.txt): root > TorsoRot > { legs, ArmRot > arms, Torso > Head }, plain axes.
-- Converted poses must give every R6 part the same rotation relative to the root as on Evade's rig.
local TR = CFrame.new(0, -0.14, 0) * rx(-28)   -- lean + bob (owner's FLeft / back files)
local AR = rx(26)                            -- the arms' counter-lean
local P_T, P_H, P_LL, P_RL, P_LA = ry(-13), ry(15), CFrame.new(0, 0.03, -0.24) * rx(-71), rx(45), rx(30)
local C0s, C1s = R.r6C0(), R.r6C1()          -- Roblox's standard R6 joints (rotated frames)
check(R.hasExtra({ { Data = { TorsoRot = TR } } }) and not R.hasExtra({ { Data = { Torso = TR } } }), "Evade-rig keyframes recognised")
local f = R.foldExtra({ { Time = 0.5, Data = { TorsoRot = TR, ArmRot = AR, Torso = P_T, Head = P_H, ["Left Leg"] = P_LL, ["Right Leg"] = P_RL, ["Left Arm"] = P_LA } } }, C0s, C1s)[1]
local D = f.Data
check(f.Time == 0.5 and D.TorsoRot == nil and D.ArmRot == nil, "TorsoRot / ArmRot are gone")
local function rot(c) return c.Rotation end
-- R6 world (relative to the root): Torso = C0 * P * C1^-1, children = Torso * C0 * P * C1^-1
local torsoW = C0s.Torso * D.Torso * C1s.Torso:Inverse()
local function childW(n) return rot(torsoW) * rot(C0s[n]) * rot(D[n]) * rot(C1s[n]):Inverse() end
check(same(torsoW, TR * P_T), "Torso: lean, bob and twist from TorsoRot * Torso (position kept)")
check(same(childW("Head"), rot(TR * P_T) * P_H), "Head: follows the Torso and turns against it")
check(same(childW("Left Leg"), rot(TR) * rot(P_LL)) and same(childW("Right Leg"), rot(TR) * P_RL), "legs hang off TorsoRot, not the twisting Torso")
check(same(childW("Left Arm"), rot(TR) * AR * P_LA), "arm: TorsoRot * ArmRot * arm")
check(same(childW("Right Arm"), rot(TR) * AR), "an arm with no pose of its own still takes the lean / counter-lean")
-- a stride about X stays a stride: the leg swings forward / back, it does not split sideways
local legW = childW("Right Leg")
local stride = rot(TR):Inverse() * legW
check(math.abs(stride.r[1][1] - 1) < 1e-6, "a rotation about X on Evade's axes stays about X on the body (stride, not a split)")
-- the body's own C0 / C1 are used when given
local altC0 = { Torso = CFrame.new(0, 0, 0) * rz(90) }
local altC1 = { Torso = CFrame.new(0, 0, 0) * rz(90) }
local g = R.foldExtra({ { Time = 0, Data = { TorsoRot = TR } } }, altC0, altC1)[1]
check(same(altC0.Torso * g.Data.Torso * altC1.Torso:Inverse(), TR), "your body's own joint frames are used when they can be read")
local plain = R.foldExtra({ { Time = 0, Data = { TorsoRot = CFrame.identity } } }, C0s, C1s)[1]
check(same(plain.Data.Torso, CFrame.identity) and same(plain.Data["Left Arm"], CFrame.identity), "rest stays rest")
-- the pack's real "Forward" keyframe 0 (docs/evade_rig.txt / evade_r6_check.txt) on a standard R6 rig, by
-- forward kinematics: a stride front-to-back (not the build 110 split), a forward lean with no side tilt,
-- and arms swinging against the legs
do
    local function Cf(...) return CFrame.new(...) end
    local raw = {
        TorsoRot = Cf(0, 0, 0, 1, 0, 0, 0, 0.882, 0.471, 0, -0.471, 0.882), ArmRot = Cf(0, 0, 0, 1, 0, 0, 0, 0.896, -0.445, 0, 0.445, 0.896),
        Torso = Cf(0, 0, 0, 0.976, 0, -0.220, 0, 1, 0, 0.220, 0, 0.976), Head = Cf(0, 0, 0, 0.966, -0.029, 0.256, 0.069, 0.987, -0.148, -0.248, 0.160, 0.955),
        ["Right Arm"] = Cf(-0.067, 0.171, 0.285, 0.989, 0.031, -0.146, 0.143, 0.070, 0.987, 0.040, -0.997, 0.065),
        ["Left Arm"] = Cf(0.235, -0.594, -0.316, 0.857, -0.507, 0.096, -0.024, -0.226, -0.974, 0.515, 0.832, -0.206),
        ["Right Leg"] = Cf(0, 0.403, -0.585, 1, 0, 0, 0, 0.711, -0.703, 0, 0.703, 0.711),
        ["Left Leg"] = Cf(-0.005, 0.031, -0.244, 1, 0, 0, 0, 0.329, 0.945, 0, -0.945, 0.329),
    }
    local K = R.foldExtra({ { Time = 0, Data = raw } }, C0s, C1s)[1].Data
    local tw = C0s.Torso * K.Torso * C1s.Torso:Inverse()
    local function tip(n) return (tw * C0s[n] * K[n] * C1s[n]:Inverse() * CFrame.new(0, -1, 0)).p end
    local rf, lf, rh, lh = tip("Right Leg"), tip("Left Leg"), tip("Right Arm"), tip("Left Arm")
    check(math.abs(rf[3] - lf[3]) > 2 and math.abs(rf[1] - lf[1]) < 1.1, "Forward on R6: feet apart front-to-back (stride), only hip width side to side")
    local up = { tw.r[1][2], tw.r[2][2], tw.r[3][2] }
    check(math.abs(math.deg(math.asin(-up[3])) - 28.1) < 0.5 and math.abs(up[1]) < 1e-3, "Forward on R6: torso leans 28 deg forward, no side tilt")
    check((rf[3] < lf[3]) == (lh[3] < rh[3]), "Forward on R6: arms swing against the legs")
end
-- through the hook: an R6 file with TorsoRot plays a folded copy, even with the R15 switch off
for _, fn in ipairs(cleanups) do fn() end
hb.fns[1](2)
BODY = R6BODY; Cfg.reanimR6 = false
local loadAnim = rs.loadAnim
rs.loadAnim = function(text) if text == "EVADE" then return { Run = { { Time = 0, Data = { TorsoRot = TR, Torso = P_T } }, { Time = 1, Data = { TorsoRot = TR } } } } end return loadAnim(text) end
files["Eclipse/custom/Evade/forward.lua"] = "EVADE"
rs.reanimPlayLocal("Eclipse/custom/Evade/forward.lua", 7)
local fc = rs.localAnimCache["Eclipse/custom/Evade/forward.lua#R6"]
local bodyC0, bodyC1 = R.c0Map(R6BODY), R.c1Map(R6BODY)
check(played[#played][1] == "Eclipse/custom/Evade/forward.lua#R6" and fc and fc.Run[1].Data.TorsoRot == nil
    and same((bodyC0.Torso * fc.Run[1].Data.Torso * (bodyC1.Torso or R.r6C1().Torso):Inverse()).Rotation, rot(TR * P_T)),
    "Evade-rig file: the converted copy plays (switch off too)")
Cfg.reanimR6 = true

H.reanimr6({ "off" }); check(Cfg.reanimR6 == false, "reanimr6 off")
H.reanimr6({ "on" }); check(Cfg.reanimR6 == true and cmdDocs.reanimr6, "reanimr6 on + docs")

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
