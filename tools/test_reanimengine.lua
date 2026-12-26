-- Reanim engine patches of build 320: the "Ball" ragdoll with its retry, animations prepared once and written to
-- Motor6D.Transform before physics, the copier's part list. Runs the real code cut from the pinned engine file.
-- usage: lua5.4 tools/test_reanimengine.lua Eclipse.lua
local path = arg[1] or "Eclipse.lua"
local main = assert(io.open(path, "rb")):read("a")
local ver = assert(main:match('local ENGINE_VERSION = "(%x+)"'))
local f = assert(io.open((path:match("^(.*)[/\\]") or ".") .. "/engine/engine-" .. ver .. ".lua", "rb"))
local eng = f:read("a"); f:close()
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end
check(#eng == tonumber(main:match("local ENGINE_BYTES = (%d+)")), "ENGINE_BYTES matches")

-- poses as plain numbers: Lerp and == are all the player needs
local P = {}; P.__index = P
P.__eq = function(a, b) return a.v == b.v end
local lerps = 0
function P:Lerp(o, k) lerps = lerps + 1; return setmetatable({ v = self.v + (o.v - self.v) * k }, P) end
local function pose(v) return setmetatable({ v = v }, P) end
local IDENT = pose(0)
local reads = 0
local function joint(name, on, class)
    return setmetatable({ Name = name, Parent = true, C0 = "rest" .. name, Transform = IDENT, Enabled = on ~= false },
        { __index = { IsA = function(_, c) return c == (class or "Motor6D") or (c == "Constraint" and class ~= nil and class ~= "Motor6D") end } })
end
local block = eng:sub(assert(eng:find("--// ECLIPSE-POSE-BEGIN", 1, true)), assert(eng:find("--// ECLIPSE-POSE-END", 1, true)) - 1)
local stalkie, API = { animation = { original_motor_c0s = {} } }, {}
local mathx = setmetatable({ clamp = function(v, a, b) return math.max(a, math.min(b, v)) end }, { __index = math })
assert(load(block, "pose", "t", setmetatable({ stalkie = stalkie, API = API, math = mathx, CFrame = { identity = IDENT } }, { __index = _G })))()

local J = { Head = joint("Head"), Arm = joint("Arm"), Leg = joint("Leg") }
local rest = { [J.Head] = "restHead", [J.Arm] = "restArm", [J.Leg] = "restLeg" }
stalkie.animation.original_motor_c0s = rest
local kfs = {
    { Time = 0.2, Data = { Head = pose(10), Arm = pose(1) } },
    { Time = 0.5, Data = { Head = pose(20) } },
    { Time = 0.5, Data = { Head = pose(30), Arm = pose(3), Tail = pose(9) } },
    { Time = 1.0, Data = { Head = pose(40), Arm = pose(5) } },
}
J.Head.C0 = "left over from live mode"
local body = {}
local q = API.pose_begin(kfs, J, rest, body)
check(J.Head.C0 == "restHead", "the joints' base offsets go back to rest first")
check(#q.M == 2 and q.P[2][1] ~= nil, "only joints this body has, once each")
check(API.pose_begin(kfs, J, rest, body) == q, "a second play uses the prepared copy")
check(API.pose_begin(kfs, J, rest, {}) ~= q, "a new body prepares it again")
q = API.pose_begin(kfs, J, rest, body)

-- the same pair of frames and the same share between them as the engine's old search
local function old(t)
    local total = kfs[#kfs].Time
    local lo, hi = 1, #kfs - 1
    while lo < hi do local mid = (lo + hi) // 2; if kfs[mid + 1].Time <= t then lo = mid + 1 else hi = mid end end
    local cf, nf = lo, lo + 1
    if not (t >= kfs[cf].Time and t < kfs[nf].Time) then cf, nf = #kfs, 1 end
    local d = kfs[nf].Time - kfs[cf].Time
    if d <= 0 then return cf, nf, mathx.clamp((total - kfs[cf].Time + t) / ((total - kfs[cf].Time) + kfs[nf].Time), 0, 1) end
    return cf, nf, mathx.clamp((t - kfs[cf].Time) / d, 0, 1)
end
local same = true
local function compare(t)
    local a, b, k = API.pose_span(q, t); local x, y, z = old(t)
    if a ~= x or b ~= y or math.abs(k - z) > 1e-9 then same = false; print("   at", t, a, b, k, "was", x, y, z) end
end
for t = 0, 0.999, 0.013 do compare(t) end
for t = 0.99, 0, -0.017 do compare(t) end
math.randomseed(5); for _ = 1, 500 do compare(math.random() * 0.999) end
check(same, "forwards, backwards and jumping about: the same frames as before")

API.pose_write(q, 0.75, false)
check(J.Head.Transform.v == 35 and J.Arm.Transform.v == 4, "poses are blended between frames into Transform")
check(J.Head.C0 == "restHead" and J.Leg.Transform == IDENT, "C0 and joints the animation leaves out are not touched")
check(API.pose_active(), "marked as posing")
J.Arm.Transform = pose(77); API.pose_write(q, 0.3, false)
check(J.Arm.Transform.v == 1, "a joint missing from the next frame holds its pose")
local rendered = 0
stalkie.trickRender = function() rendered = rendered + 1 end
local blend = { mix = function(n, p) return pose(p.v + 100) end, rest = function(w) w("Leg", pose(-1)); w("Nothing", pose(1)) end }
API.pose_write(q, 0.75, true, blend)
check(J.Head.Transform.v == 135 and J.Leg.Transform.v == -1, "smooth transitions still mix in, also joints only the last animation moved")
check(rendered == 1, "tricks are laid over the fresh pose")
API.pose_clear()
check(J.Head.Transform == IDENT and J.Leg.Transform == IDENT and not API.pose_active(), "stopping puts the joints back")
J.Head.Transform = pose(5); API.pose_clear()
check(J.Head.Transform.v == 5, "a stop with nothing playing leaves Roblox's own animation alone")

-- the copier's list
local function part(n, class) return { Name = n, IsA = function(_, c) return c == (class or "BasePart") end } end
local real = { GetChildren = function() return { part("Head"), part("Humanoid", "Humanoid"), part("Extra") } end }
local head = part("Head")
local list = stalkie.pairList(real, { FindFirstChild = function(_, n) return n == "Head" and head or nil end })
check(#list == 1 and list[1][1].Name == "Head" and list[1][2] == head, "real parts paired with the clone's, others left out")
check(eng:find("local _pairs=stalkie.pairs if not _pairs then", 1, true) and eng:find("ec_ra=real_char.ChildAdded", 1, true), "the copier uses it and renews it when parts change")

-- ragdoll
local function char(...) local t = { ... }; return { GetDescendants = function() return t end } end
local before = stalkie.ragCount(char(J.Head, J.Arm))
check(before.on == 2 and before.off == 0, "joints counted")
check(not stalkie.ragLoose(before, stalkie.ragCount(char(J.Head, J.Arm))), "still jointed = not ragdolled")
check(stalkie.ragLoose(before, stalkie.ragCount(char(J.Head, joint("Arm", false)))), "a joint switched off = ragdolled")
check(stalkie.ragLoose(before, stalkie.ragCount(char(J.Head, J.Arm, joint("Rod", true, "RodConstraint")))), "a constraint added = ragdolled")
check(eng:find("return remote,{'Ball'},false", 1, true) and eng:find("path=='event_rag'and{'Ball'}", 1, true) and not eng:find("'Rod'", 1, true), "event_rag is asked for Ball, never Rod")
do -- the real firing code: asked once, once more only when the body is still jointed
    local a = eng:find("local _before=remote.Name", 1, true); local b = eng:find("else attachPuppet(real_char", a, true)
    local function run(name, loosens)
        local fired, body = {}, { char(J.Head, J.Arm) }
        local st = setmetatable({ flags = { reanimated = true }, real_chars = { p = body } }, { __index = stalkie })
        st.ragCount = function() return stalkie.ragCount(loosens and #fired > 0 and char(J.Head, joint("Arm", false)) or char(J.Head, J.Arm)) end
        local env = setmetatable({ stalkie = st, remote = { Name = name }, args = { "Ball" }, real_char = body, player = "p", is_local_event = false,
            unpack = table.unpack, fire_remote = function(_, _, k) fired[#fired + 1] = k end, task = { spawn = function(f) f() end, wait = function() end } }, { __index = _G })
        assert(load(eng:sub(a, b - 1), "rag", "t", env))()
        return table.concat(fired, " ")
    end
    check(run("event_rag", true) == "Ball", "ragdolled at once: asked once")
    check(run("event_rag", false) == "Ball Ball", "still jointed: asked once more")
    check(run("RagdollToggle", false) == "Ball", "other ragdoll remotes: once, as before")
end

-- nothing writes an animation to C0 any more on Motor6D bodies
for _, w in ipairs({ "if _ecPose then API.pose_write(_ecPose,anim.state.elapsed_time", "if _ecPose then _G._reanimAPI.pose_write(_ecPose,elapsed" }) do
    check(eng:find(w, 1, true), "player uses it: " .. w:sub(24, 60))
end
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
