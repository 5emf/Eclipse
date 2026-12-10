-- Anti-lag test: lua5.4 tools/test_antilag.lua PuppyAdmin.lua
-- Runs the engine's real antilag / unantilag module (the version PuppyAdmin.lua pins) against a fake world.
-- Owner: "anti lag causes eventual disconnection ... no internet connection": `drain` was declared but never defined,
-- so every object added after antilag threw an error and the queue grew for the whole session.
local main = io.open(arg[1]):read("a")
local ver = assert(main:match('local ENGINE_VERSION = "(%x+)"'))
local dir = (arg[1]:match("^(.*)[/\\]") or ".")
local eng = assert(io.open(dir .. "/engine/engine-" .. ver .. ".lua")):read("a")
local a = assert(eng:find("local lighting=game:GetService('Lighting')", eng:find("local BUDGET=0.003", 1, true) - 200, true))
local _, b = assert(eng:find("'Low Graphics','Off')end)", a, true))
local src = eng:sub(a, b)
-- Luau -> Lua 5.4 for this test only: compound assignment and generalized iteration
src = src:gsub("%.%s*\n%s*", ".")
src = src:gsub("([%w_%.]+)%+=(%d+)", "%1=%1+%2")
src = src:gsub("in lighting:GetDescendants%(%)do", "in ipairs(lighting:GetDescendants())do")
src = src:gsub("for d,props in saved do", "for d,props in pairs(saved) do")
src = src:gsub("for prop,value in props do", "for prop,value in pairs(props) do")
assert(src:find("for d in pairs(A.saved)do", 1, true), "prune loop")

local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end

local function signal() local s = { fns = {} }; function s:Connect(f) self.fns[#self.fns + 1] = f; return { Disconnect = function() self.fns = {} end } end; function s:Fire(...) for _, f in ipairs(self.fns) do f(...) end end; return s end
local Enum = { Material = { Plastic = "Plastic", Glass = "Glass", Neon = "Neon", ForceField = "ForceField", SmoothPlastic = "SmoothPlastic", Wood = "Wood" },
    QualityLevel = { Level01 = "Level01", Automatic = "Automatic" } }
local function part(mat, name) return { Name = name or "P", Material = mat, CastShadow = true, Reflectance = 0.5, Parent = true,
    IsA = function(self, c) return c == "BasePart" end } end
local thing = { Name = "Script", Parent = true, IsA = function() return false end }
local world = {}
for i = 1, 500 do world[#world + 1] = part(i % 2 == 0 and Enum.Material.Wood or Enum.Material.Plastic) end
local glass = part(Enum.Material.Glass); world[#world + 1] = glass
world[#world + 1] = thing
local added = signal()
local workspace = { DescendantAdded = added, GetDescendants = function() local t = {} for i, d in ipairs(world) do t[i] = d end return t end,
    FindFirstChildWhichIsA = function() return nil end }
local lighting = { Parent = true, GlobalShadows = true, EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1, FogStart = 0, FogEnd = 500,
    GetDescendants = function() return {} end }
local rendering = { QualityLevel = Enum.QualityLevel.Automatic }
local waits = 0
local pending = {}
local heartbeat = { Wait = function() waits = waits + 1; coroutine.yield() end }
local function spawn(f) local co = coroutine.create(f); local ok, err = coroutine.resume(co); assert(ok, err); if coroutine.status(co) ~= "dead" then pending[#pending + 1] = co end end
local function frame() local now = pending; pending = {}; for _, co in ipairs(now) do local ok, err = coroutine.resume(co); assert(ok, err); if coroutine.status(co) ~= "dead" then pending[#pending + 1] = co end end end
local clock = 0
local regs, notes = {}, {}
local env = setmetatable({
    game = { GetService = function(_, n) if n == "Lighting" then return lighting end return { Heartbeat = heartbeat } end },
    workspace = workspace, settings = function() return { Rendering = rendering } end, Enum = Enum,
    task = { spawn = spawn }, os = { clock = function() clock = clock + 0.0002; return clock end },
    typeof = function(v) return type(v) == "table" and v.IsA and "Instance" or type(v) end,
    reg = function(name, desc, args, aliases, fn) regs[name] = fn or aliases end,
    _pupL = { notify = function(t, m) notes[#notes + 1] = t .. ": " .. m end },
}, { __index = _G })
local fn = assert(load("local reg, _pupL = reg, _pupL\n" .. src, "antilag", "t", env))
fn()
check(regs.antilag and regs.unantilag, "antilag / unantilag registered")
local ok, err = pcall(regs.antilag, {})
check(ok, "antilag runs without an error" .. (ok and "" or (": " .. tostring(err))))
check(rendering.QualityLevel == "Level01" and lighting.GlobalShadows == false, "graphics lowered at once")
for _ = 1, 200 do frame() if #pending == 0 then break end end
local lowered = 0
for _, p in ipairs(world) do if p.Material == "SmoothPlastic" and p.CastShadow == false and p.Reflectance == 0 then lowered = lowered + 1 end end
check(lowered == 500 and glass.Material == "Glass" and glass.CastShadow == false, "every part lowered over a few frames (glass keeps its look): " .. lowered)
check(waits > 0, "spread over frames within the budget (" .. waits .. " frame waits)")
-- objects added later: lowered, and nothing piles up
local errs = 0
for i = 1, 2000 do local p = part(Enum.Material.Wood); world[#world + 1] = p; local okA = pcall(added.Fire, added, p); if not okA then errs = errs + 1 end end
for _ = 1, 200 do frame() if #pending == 0 then break end end
local late = 0
for i = 503, #world do if world[i].Material == "SmoothPlastic" then late = late + 1 end end
check(errs == 0 and late == 2000, "2000 objects added later: no errors, all lowered (" .. late .. ")")
-- the queue is emptied (it used to hold the whole map plus every new object forever)
check(#pending == 0, "the drain finishes (nothing left running)")
local okU = pcall(regs.unantilag, {})
for _ = 1, 200 do frame() if #pending == 0 then break end end
local back = 0
for i = 1, 500 do local p = world[i]; if p.Material ~= "SmoothPlastic" and p.CastShadow == true and p.Reflectance == 0.5 then back = back + 1 end end
check(okU and back == 500 and rendering.QualityLevel == "Automatic" and lighting.GlobalShadows == true, "unantilag puts every part and the graphics back (" .. back .. ", " .. tostring(okU) .. ", " .. tostring(rendering.QualityLevel) .. ", " .. tostring(lighting.GlobalShadows) .. ")")
added:Fire(part(Enum.Material.Wood))
check(#pending == 0, "after unantilag nothing listens to new objects")
-- removed parts' originals are dropped every PRUNE objects added (the table no longer grows for the whole session)
pcall(regs.antilag, {})
for _ = 1, 200 do frame() if #pending == 0 then break end end
for i = 1, #world do world[i].Parent = nil end -- the map is gone (left, reloaded, streamed out)
for i = 1, 5000 do local p = part(Enum.Material.Wood); p.Parent = nil; added:Fire(p) end
for _ = 1, 400 do frame() if #pending == 0 then break end end
local kept = 0
local A
for i = 1, 60 do local n, v = debug.getupvalue(regs.unantilag, i); if not n then break end; if n == "stop" then
    for j = 1, 60 do local n2, v2 = debug.getupvalue(v, j); if not n2 then break end; if n2 == "A" then A = v2 end end end end
for d in pairs(A and A.saved or {}) do if d ~= lighting then kept = kept + 1 end end
check(A ~= nil and kept == 0, "originals of removed parts are dropped, Lighting kept (" .. kept .. " others kept)")
pcall(regs.unantilag, {})
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
