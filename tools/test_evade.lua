-- Evade movement test: lua5.4 tools/test_evade.lua PuppyAdmin.lua
-- Pure maths (speed cap, frame-rate independent friction, jump build, trimps, move direction
-- without NaN), a physics step on a fake character, the pause rules, and that turning it off puts
-- WalkSpeed / gravity / FOV / camera back.
local src = io.open(arg[1]):read("a")
local a = assert(src:find("-- Evade movement (`UIAPI.Evade`", 1, true))
local b = assert(src:find("-- Menu sounds (`UIAPI.MenuSound`", a, true))
local block = src:sub(a, b - 1)

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
local function near(x, y, e) return math.abs(x - y) <= (e or 1e-6) end

local V3mt = {}
local function V3(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V3mt) end
V3mt.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end end
local function signal() local s = { fns = {} }
    function s:Connect(fn) local c = { fn = fn }; table.insert(s.fns, c); function c:Disconnect() c.dead = true end; return c end
    function s:Fire(...) for _, c in ipairs(s.fns) do if not c.dead then c.fn(...) end end end
    return s end

local keys = {}
local hum = { Health = 100, HipHeight = 2, RigType = "HumanoidRigType.R15", WalkSpeed = 16, JumpPower = 50, Sit = false, PlatformStand = false, FloorMaterial = "Plastic",
    CameraOffset = V3(0, 0, 0), MoveDirection = V3(0, 0, 0), Jumping = signal(), ChangeState = function() end }
local root = { Anchored = false, AssemblyLinearVelocity = V3(0, 0, 0), Position = V3(0, 3, 0), Parent = true,
    CFrame = { LookVector = V3(0, 0, -1), RightVector = V3(1, 0, 0) }, GetChildren = function() return {} end }
local char = { FindFirstChildOfClass = function(_, c) if c == "Humanoid" then return hum end end,
    FindFirstChild = function(_, n) if n == "HumanoidRootPart" then return root end end }
local function node(name, kids) local n = { Name = name, kids = kids or {} }
    function n:FindFirstChild(k) return self.kids[k] end; function n:IsA(c) return c == self.cls end; return n end
local boundKeys = node("BoundKeys"); boundKeys.cls = "StringValue"; boundKeys.Value = "LeftShift,RightShift"
local playerScripts = node("PlayerScripts", { PlayerModule = node("PlayerModule", { CameraModule = node("CameraModule",
    { MouseLockController = node("MouseLockController", { BoundKeys = boundKeys }) }) }) })
local plr = { Character = char, CharacterAdded = signal(), FindFirstChild = function(_, n) if n == "PlayerScripts" and HAS_PS ~= false then return playerScripts end end }
local cam = { FieldOfView = 70, CFrame = setmetatable({ LookVector = V3(0, 0, -1), RightVector = V3(1, 0, 0) }, { __mul = function(l) return l end }) }
local hb = signal()
local bound = {}
local workspace = { Gravity = 196.2, CurrentCamera = cam, Raycast = function() return RAYHIT end }
local Cfg = { evade = {} }
local H, cmds, cmdDocs, ALIASES, cleanups, conns = {}, {}, {}, {}, {}, {}
local env = setmetatable({
    UIAPI = { togglePanel = function(k) TOGGLED = k end, Extra = { isOn = function(k) if k == "shiftlock" then return PA_SL == true end return FREECAM and k == "freecam" end,
        shiftlockSet = function(on) PA_SL = on end } },
    H = H, cmds = cmds, cmdDocs = cmdDocs, ALIASES = ALIASES, cleanups = cleanups, conns = conns, Cfg = Cfg, cfgSave = function() end,
    plr = plr, workspace = workspace, note = function() end, LIGHT = 1, RED = 2, pupApi = function() return REANIM end,
    RunService = { Heartbeat = hb, BindToRenderStep = function(_, n, _, fn) bound[n] = fn end, UnbindFromRenderStep = function(_, n) bound[n] = nil end },
    UserInputService = { IsKeyDown = function(_, kc) return keys[kc] == true end, GetFocusedTextBox = function() return nil end,
        InputBegan = signal(), InputEnded = signal() },
    Vector3 = { new = V3, zero = V3(0, 0, 0) },
    CFrame = { Angles = function() return {} end },
    RaycastParams = { new = function() return {} end },
    Enum = setmetatable({ Material = { Air = "Air" }, RenderPriority = { Camera = { Value = 200 } } }, { __index = function(_, k) return setmetatable({}, { __index = function(_, v) return k .. "." .. v end }) end }),
    task = { defer = function(fn) fn() end, spawn = function(fn, ...) fn(...) end, delay = function(_, fn) DELAYED = fn end },
    Instance = { new = function(cl) return { ClassName = cl, Destroy = function(self) self.Parent = nil end } end },
    make = function(cl, props, parent) local o = { ClassName = cl, InputBegan = signal(), InputEnded = signal() }
        for k, v in pairs(props or {}) do o[k] = v end; o.Parent = parent; return o end,
    corner = function() end, CoreGui = { Name = "CoreGui" },
    UDim2 = { fromOffset = function() return {} end, new = function() return {} end, fromScale = function() return {} end },
    Color3 = { new = function() return {} end },
    math = setmetatable({ clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end }, { __index = math }),
}, { __index = _G })
assert(load(block, "evade", "t", env))()
local V = env.UIAPI.Evade
local c = V.cfg()

-- pure maths
check(c.cap == 120 and c.groundFriction == 0.94 and c.trimpPower == 2.2, "defaults from the original script (cap lowered to 120)")
check(V.maxSpeed(c, false, false, 0) == 72 and V.maxSpeed(c, true, false, 0) == 120 and V.maxSpeed(c, false, true, 0) == 36, "speed caps: walk 72, sprint capped 120, crouch 36")
check(V.maxSpeed(c, false, false, 30) == 102, "jump build raises the cap")
check(near(V.friction(c, true, false, 1 / 60), 0.94) and near(V.friction(c, true, false, 1 / 30), 0.94 ^ 2), "friction per 60 fps frame, scaled by dt")
local vx60 = 50
for _ = 1, 60 do vx60 = vx60 * V.friction(c, true, false, 1 / 60) end
local vx30 = 50
for _ = 1, 30 do vx30 = vx30 * V.friction(c, true, false, 1 / 30) end
check(near(vx60, vx30, 1e-9), "same slowdown per second at 60 and 30 fps (the original lost more at high fps)")
local nx, nz = V.integrate(c, 0, 0, 0, -1, true, false, false, 0, 1 / 60)
check(nz < 0 and near(nx, 0), "accelerates along the move direction")
local fx, fz = V.integrate(c, 0, -500, 0, 0, true, false, false, 0, 1 / 60)
check(near(math.sqrt(fx * fx + fz * fz), 72, 1e-6), "never faster than the cap")
check(V.onJump(c, 0) == 6 and V.onJump(c, 118) == 120 and V.drain(c, 10, 1) == 0 and near(V.drain(c, 30, 0.5), 21), "jump build: +6, capped, drains 18/s")
check(near(V.jumpBoost(c, 0), 1.18) and near(V.jumpBoost(c, 120), 1.22), "jump boost 1.18 to 1.22 with the build")
local vy, tx, tz, hit = V.trimp(c, 0, -60, 0, 0, 0.5, 0.5)
check(hit and near(vy, 60 * 0.5 * 2.2), "slope trimp launches up by speed")
vy, tx, tz, hit = V.trimp(c, 0, -10, 0, 0, 0.5, 0.5)
check(not hit and vy == 0, "too slow: no trimp")
vy, tx, tz, hit = V.trimp(c, 0, -60, 0, 0, 0, 1)
check(hit and vy > 0 and tz > -60, "wall ahead: kick up and away")
local mx, mz = V.moveDir(0, 0, 1, 0, 1, 0)
check(mx == 0 and mz == 0, "looking straight down: no NaN, no movement")
mx, mz = V.moveDir(0, -1, 1, 0, 1, 1)
check(near(math.sqrt(mx * mx + mz * mz), 1), "diagonal input is normalised")
check(not V.finite(0 / 0) and not V.finite(math.huge) and V.finite(1, 2), "NaN / inf are refused")

-- slide maths
check(V.canSlide(c, 50, true, 10, 0) and not V.canSlide(c, 30, true, 10, 0) and not V.canSlide(c, 50, false, 10, 0)
    and not V.canSlide(c, 50, true, 10, 11), "slide needs speed, ground and the cooldown over")
check(near(V.slideCapFor(c, 60), 75) and V.slideCapFor(c, 200) == 200, "slide raises the cap by the boost, never over the cap")
check(V.slideCapStep(80, 0.9, 50) == 72 and V.slideCapStep(52, 0.9, 50) == nil and V.slideCapStep(nil, 0.9, 50) == nil, "the slide cap fades back to normal")
check(V.hipFor(c, 2, true, false) == 2 - 1.2 and near(V.hipFor(c, 2, false, true), 0.2) and V.hipFor(c, 2, false, false) == 2
    and V.hipFor(c, 1, false, true) == 0.1, "body drop: crouch 1.2, slide 1.8, never below 0.1")
local sx, sz = V.integrate(c, 0, -70, 0, 0, true, false, true, 0, 1 / 60, 80, 0.995)
check(near(math.sqrt(sx * sx + sz * sz), 70 * 0.995, 1e-6), "while sliding: the crouch cap is lifted, slide friction used")

-- turning it on saves and changes, physics moves the root, off restores
V.set(true)
check(V.on and hum.WalkSpeed == 90 and bound.PuppyEvadeCam ~= nil and #hb.fns > 0, "on: walk speed 90, camera hook, heartbeat")
keys["KeyCode.W"] = true
hb:Fire(1 / 60)
check(root.AssemblyLinearVelocity.Z < 0 and V.status == nil, "W drives the root forward (others see your root)")
check(workspace.Gravity <= 196.2 and workspace.Gravity >= 190, "gravity eases to 190")
hum.Jumping:Fire(true)
check(V.built == 6, "a jump builds speed")
RAYHIT = { Normal = V3(0, 0.5, 0.5) }
root.AssemblyLinearVelocity = V3(0, 0, -80)
hb:Fire(1 / 60)
check(root.AssemblyLinearVelocity.Y > 5 and V.trimping and workspace.Gravity == 130, "slope ahead at speed: trimp, low gravity")
RAYHIT = nil
bound.PuppyEvadeCam(1 / 60)
check(cam.FieldOfView > 70, "FOV widens with speed")
-- pauses
FREECAM = true; hb:Fire(1 / 60); check(V.status == "freecam", "pauses during freecam"); FREECAM = false
REANIM = { is_reanimated = function() return true end }; hb:Fire(1 / 60); check(V.status == "reanimated", "pauses while reanimated"); REANIM = nil
hum.PlatformStand = true; hb:Fire(1 / 60); check(V.status ~= nil, "pauses while fly / platform stand"); hum.PlatformStand = false
local nanV = V3(0 / 0, 0, 0)
root.AssemblyLinearVelocity = nanV
hb:Fire(1 / 60)
check(root.AssemblyLinearVelocity == nanV, "a NaN result is never written to the root")
root.AssemblyLinearVelocity = V3(0, 0, 0)
-- slide: crouch while running fast on the ground
root.AssemblyLinearVelocity = V3(0, 0, -60)
hum.FloorMaterial = "Plastic"
V.crouchDown()
check(V.slideUntil ~= nil and near(root.AssemblyLinearVelocity.Z, -75), "crouch at speed starts a slide with a boost")
hb:Fire(1 / 60)
check(V.sliding and math.abs(root.AssemblyLinearVelocity.Z) > 60, "the slide keeps you faster than the crouch cap")
check(hum.HipHeight < 2, "R15: the body drops while sliding (others see it)")
local again = V.slideReady
V.crouchUp(); V.crouchDown()
check(V.slideReady == again, "no second slide during the cooldown")
V.crouchUp()
V.slideUntil = 0 -- slide over
for _ = 1, 120 do hb:Fire(1 / 60) end
check(near(hum.HipHeight, 2, 1e-3) and not V.sliding, "standing again: hip height back")
hum.HipHeight = 5 -- the hipheight command while standing
hb:Fire(1 / 60)
check(hum.HipHeight == 5, "standing: never overrides the hipheight command")
hum.HipHeight = 2
V.crouchDown(); hb:Fire(1 / 60)
V.set(false)
check(hum.HipHeight == 2, "off while crouched: hip height put back")
V.set(true); V.set(false)
check(not V.on and hum.WalkSpeed == 16 and workspace.Gravity == 196.2 and cam.FieldOfView == 70 and bound.PuppyEvadeCam == nil, "off: walk speed, gravity, FOV, camera hook put back")
check(Cfg.evade.on == false, "the choice is saved")
-- shift lock moves to Left Ctrl while on (Roblox's BoundKeys), back when off
V.set(true)
check(boundKeys.Value == "LeftControl" and V.slMode == "roblox", "on: Roblox's shift lock key becomes LeftControl")
V.set(false)
check(boundKeys.Value == "LeftShift,RightShift" and V.slMode == nil, "off: Roblox's shift lock keys put back")
-- a game with its own camera: Left Ctrl toggles Puppy Admin's shift lock instead
HAS_PS = false
V.set(true)
check(V.slMode == "puppy", "no BoundKeys: falls back to Puppy Admin's shift lock")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "LeftControl" } }, false)
check(PA_SL == true, "Left Ctrl turns Puppy Admin's shift lock on")
env.UserInputService.InputBegan:Fire({ KeyCode = { Name = "LeftControl" } }, false)
check(PA_SL == false, "and off again")
V.set(false); HAS_PS = nil
-- stopping Puppy Admin turns it off
V.set(true); for _, fn in ipairs(cleanups) do fn() end
check(not V.on and hum.WalkSpeed == 16, "Puppy Admin stopping turns it off")
-- commands
H.evade({}); check(TOGGLED == "evade", "evade opens the window")
H.evade({ "on" }); check(V.on, "evade on"); H.unevade(); check(not V.on, "unevade")
check(ALIASES.momentum == "evade" and cmdDocs.evade and cmdDocs.unevade, "commands + aliases")

print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
