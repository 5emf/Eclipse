-- lua5.4 tools/test_station.lua Eclipse.lua [optional-geometry.csv]
local src = io.open(arg[1]):read("a")
local fails = 0
local function check(c, m) print((c and "ok   " or "FAIL ") .. m) if not c then fails = fails + 1 end end


------------------------------------------------------------------ maths
local V3 = {}
local function v3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3) end
V3.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
    if type(a) == "number" then a, b = b, a end
    if type(b) == "number" then return v3(a.X * b, a.Y * b, a.Z * b) end
    return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b) return v3(a.X / b, a.Y / b, a.Z / b) end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V3.__index = function(t, k)
    if k == "Magnitude" then return math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z) end
    if k == "Unit" then local m = math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z); return m > 0 and v3(t.X / m, t.Y / m, t.Z / m) or v3() end
    if k == "Cross" then return function(a, b) return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end end
    if k == "Dot" then return function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end end
    if k == "Lerp" then return function(a, b, f) return a + (b - a) * f end end
end
local Vector3 = { new = v3, zero = v3(), one = v3(1, 1, 1) }

-- CFrame: position p and rotation rows r (r[i][j]); columns are the right / up / back vectors
local CF = {}
local function cf(p, r) return setmetatable({ p = p, r = r }, CF) end
local ID = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
local function mm(A, B)
    local C = {}
    for i = 1, 3 do C[i] = {} for j = 1, 3 do C[i][j] = A[i][1] * B[1][j] + A[i][2] * B[2][j] + A[i][3] * B[3][j] end end
    return C
end
local function tr(A) return { { A[1][1], A[2][1], A[3][1] }, { A[1][2], A[2][2], A[3][2] }, { A[1][3], A[2][3], A[3][3] } } end
local function rot(A, v) return v3(A[1][1] * v.X + A[1][2] * v.Y + A[1][3] * v.Z, A[2][1] * v.X + A[2][2] * v.Y + A[2][3] * v.Z, A[3][1] * v.X + A[3][2] * v.Y + A[3][3] * v.Z) end
CF.__mul = function(a, b)
    if getmetatable(b) == V3 then return a.p + rot(a.r, b) end
    return cf(a.p + rot(a.r, b.p), mm(a.r, b.r))
end
CF.__add = function(a, v) return cf(a.p + v, a.r) end
CF.__eq = function(a, b) return a.p == b.p and a.r[1][1] == b.r[1][1] and a.r[2][2] == b.r[2][2] and a.r[1][2] == b.r[1][2] end
local function inverse(a) local it = tr(a.r); return cf(-rot(it, a.p), it) end
CF.__index = function(t, k)
    if k == "Position" then return t.p end
    if k == "X" then return t.p.X elseif k == "Y" then return t.p.Y elseif k == "Z" then return t.p.Z end
    if k == "LookVector" then return v3(-t.r[1][3], -t.r[2][3], -t.r[3][3]) end
    if k == "UpVector" then return v3(t.r[1][2], t.r[2][2], t.r[3][2]) end
    if k == "RightVector" then return v3(t.r[1][1], t.r[2][1], t.r[3][1]) end
    if k == "Inverse" then return inverse end
    if k == "ToObjectSpace" then return function(a, b) return inverse(a) * b end end
    if k == "PointToObjectSpace" then return function(a, v) return inverse(a) * v end end
    if k == "PointToWorldSpace" then return function(a, v) return a * v end end
    if k == "ToOrientation" then return function(a) return math.asin(-a.r[2][3]), math.atan(a.r[1][3], a.r[3][3]), math.atan(a.r[2][1], a.r[2][2]) end end
    if k == "Lerp" then return function(a, b) return b end end
end
local function axisAngle(ax, a)
    local u = ax.Unit
    local c, s, t = math.cos(a), math.sin(a), 1 - math.cos(a)
    local x, y, z = u.X, u.Y, u.Z
    return { { t * x * x + c, t * x * y - s * z, t * x * z + s * y }, { t * x * y + s * z, t * y * y + c, t * y * z - s * x },
        { t * x * z - s * y, t * y * z + s * x, t * z * z + c } }
end
local CFrame = {
    identity = cf(v3(), ID),
    new = function(x, y, z, ...)
        if getmetatable(x) == V3 then return cf(x, ID) end
        local r = { ... }
        if #r == 9 then return cf(v3(x, y, z), { { r[1], r[2], r[3] }, { r[4], r[5], r[6] }, { r[7], r[8], r[9] } }) end
        return cf(v3(x, y, z), ID)
    end,
    Angles = function(rx, ry, rz)
        return cf(v3(), mm(mm(axisAngle(v3(1, 0, 0), rx), axisAngle(v3(0, 1, 0), ry)), axisAngle(v3(0, 0, 1), rz)))
    end,
    fromAxisAngle = function(ax, a) return cf(v3(), axisAngle(ax, a)) end,
    lookAt = function(from, to, up)
        up = up or v3(0, 1, 0)
        local back = (from - to).Unit
        local right = up:Cross(back).Unit
        local u2 = back:Cross(right)
        return cf(from, { { right.X, u2.X, back.X }, { right.Y, u2.Y, back.Y }, { right.Z, u2.Z, back.Z } })
    end,
}
do -- a rotation check: the rows must stay orthonormal
    local a = CFrame.Angles(0.3, 1.1, -0.4) * CFrame.fromAxisAngle(v3(1, 2, 3), 0.7)
    local r = a.r
    local d = r[1][1] * r[1][2] + r[2][1] * r[2][2] + r[3][1] * r[3][2]
    check(math.abs(d) < 1e-9 and math.abs((inverse(a) * a).r[1][1] - 1) < 1e-9, "stand-in rotation maths is sound")
end

------------------------------------------------------------------ instances
local function signal()
    local s = { fns = {} }
    function s:Connect(f) self.fns[#self.fns + 1] = f return { Disconnect = function() for i, g in ipairs(self.fns) do if g == f then table.remove(self.fns, i) break end end end } end
    function s:Fire(...) for _, f in ipairs(self.fns) do f(...) end end
    return s
end
local Inst = {}

local function new(class)
    local o = { ClassName = class, Name = class, _kids = {}, _attr = {}, Parent = nil }
    if class=="ProximityPrompt" then o.Triggered = signal() end
    if class == "Part" then o.Size, o.CFrame, o.Transparency, o.Anchored = v3(4, 1, 2), CFrame.identity, 0, false end
    return setmetatable(o, Inst)
end
local methods = {}
function methods:IsA(c)
    if c == self.ClassName then return true end
    if c == "BasePart" then return self.ClassName == "Part" end
    return false
end
function methods:GetChildren() local out = {} for _, k in ipairs(self._kids) do out[#out + 1] = k end return out end
function methods:GetDescendants()
    local out = {}
    local function walk(o) for _, k in ipairs(o._kids) do out[#out + 1] = k; walk(k) end end
    walk(self)
    return out
end
function methods:FindFirstChild(n) for _, k in ipairs(self._kids) do if k.Name == n then return k end end end
function methods:FindFirstChildOfClass(c) for _, k in ipairs(self._kids) do if k.ClassName == c then return k end end end
function methods:SetAttribute(k, v) self._attr[k] = v end
function methods:GetAttribute(k) return self._attr[k] end
function methods:Destroy() self.Parent = nil; self.destroyed = true end
function methods:GetPivot()
    if self.ClassName == "Model" then return rawget(self, "_pivot") or CFrame.identity end
    return self.CFrame
end
function methods:PivotTo(c)
    if self.ClassName ~= "Model" then self.CFrame = c return end
    local old = rawget(self, "_pivot") or self.WorldPivot or CFrame.identity
    local delta = c * inverse(old)
    for _, d in ipairs(self:GetDescendants()) do if d.ClassName == "Part" then d.CFrame = delta * d.CFrame end end
    rawset(self, "_pivot", c)
end
Inst.__index = function(t, k) return methods[k] end
Inst.__newindex = function(t, k, v)
    if k == "Parent" then
        local old = rawget(t, "_parent")
        if old then for i, x in ipairs(old._kids) do if x == t then table.remove(old._kids, i) break end end end
        rawset(t, "_parent", v)
        if v then table.insert(v._kids, t) end
        return
    end
    rawset(t, k, v)
end
-- `Parent` reads through _parent
local idx = Inst.__index
Inst.__index = function(t, k)
    if k == "Parent" then return rawget(t, "_parent") end
    if k == "Position" then local c = rawget(t, "CFrame") return c and c.p end
    return idx(t, k)
end

local workspace = new("Workspace")
local root = new("Part"); root.Name = "HumanoidRootPart"; root.CFrame = CFrame.new(0, 0, 0)
local char = new("Model"); root.Parent = char
local LocalPlayer = { Character = char, Name = "me" }
local enumMT = { __index = function(t, k) local v = setmetatable({ Name = k }, { __index = function(_, kk) return kk end }); rawset(t, k, v) return v end }
local Enum = setmetatable({}, { __index = function(t, k) local e = setmetatable({}, enumMT); rawset(t, k, e) return e end })
local function color(r, g, b) return setmetatable({ R = r, G = g, B = b }, { __index = { Lerp = function(a, c, f) return color(a.R + (c.R - a.R) * f, a.G + (c.G - a.G) * f, a.B + (c.B - a.B) * f) end } }) end
local Color3 = { new = color, fromRGB = function(r, g, b) return color(r / 255, g / 255, b / 255) end }
local a = assert(src:find("-- Millennium Falcon in space (`UIAPI.Station`", 1, true))
local b = assert(src:find("-- Menu sounds (`UIAPI.MenuSound`", a, true))
local block = src:sub(a, b - 1)
local notes = {}
local S = { DEFAULTS = {}, cfgv = { station = true, stationTextures = true, stationFloat = false }, inSpace = false }
function S.cfg() return S.cfgv end
function S.setKey(k, v) S.cfgv[k] = v end
function S.commas(n2) local s2 = tostring(n2):reverse():gsub("(%d%d%d)", "%1,"):reverse() return (s2:gsub("^,", "")) end
function S.keepRoots() return {} end
local beat = signal()
function S.sceneReady() return S.inSpace end
function S.myRoot() return LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") end
local genv = {EclipseBuild="test"}
local sun = v3(0,53100,0)
local earth = sun + v3(math.cos(1.9),0,math.sin(1.9))*3100
local mars = sun + v3(math.cos(2.7),math.sin(math.rad(1.85))*math.sin(2.7-math.rad(49.56)),math.sin(2.7))*3800
S.viewOf = {Earth={body={center=earth}}, Sun={body={center=sun}}, Mars={body={center=mars}}}
local mathMock = setmetatable({clamp=function(x,a,b) return math.min(b,math.max(x,a)) end},{__index=math})
local images = {}
local env2 = setmetatable({
    writefile=function(path,data)
        assert(data:sub(2,4)=="PNG")
        images[path]=data
    end,
    getcustomasset=function(path) return images[path] and "asset://"..path end,
    UIAPI = { Space = S, IFly = { flying = false } }, Cfg = {}, H = {}, cmds = {}, cmdDocs = {}, ALIASES = {}, conns = {}, cleanups = {},
    math = mathMock, genv = genv, note = function(_, m) notes[#notes + 1] = m end, RED = 1, LIGHT = 2,
    RunService = { Heartbeat = beat }, workspace = workspace, plr = LocalPlayer,
    Instance = { new = new }, Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum,
    UDim2 = { fromOffset = function() return {} end, fromScale = function() return {} end },
    task = { spawn = function(f) f() end, wait = function() end },
}, { __index = _G })
assert(load(block, "stationblock", "t", env2))()
local ST = env2.UIAPI.Station
beat:Fire(0.25)
check(not ST.api, "ship stays off the ground")
S.inSpace = true
beat:Fire(0.25)
local api = assert(ST.api,notes[1])
local base = CFrame.new(api.centre())
check((api.centre()-(earth+mars)*0.5).Magnitude<0.01,"Falcon sits midway between Earth and Mars")
check((api.centre()-earth).Magnitude>280+api.half.Magnitude+2 and (api.centre()-mars).Magnitude>225+api.half.Magnitude+2,"hull clears both planets throughout idle bob")
LocalPlayer.Character=nil
beat:Fire(0.25)
check(not api.dock() and ST.api==api,"no character during respawn leaves the ship intact")
LocalPlayer.Character=char
beat:Fire(0.25)
check(ST.status()=="ready","station recovers after character replacement")
check(ST.mark.Parent == workspace and ST.markText.Text:find("Millennium Falcon",1,true),"Falcon marker appears in space")
local solids, buttons, doors, textures, parts = {}, {}, {}, {}, 0
local function name(key) return type(key) == "table" and key.Name or "Block" end
local function geometry(path)
    local f = assert(io.open(path,"w"))
    for _, p in ipairs(api.root:GetDescendants()) do
        if p:IsA("Part") then
            local c = base:ToObjectSpace(p.CFrame)
            local row = {p.Parent.Name,p.Name,name(p.Shape),name(p.Material),p.Color.R,p.Color.G,p.Color.B,p.Transparency,
                p.Size.X,p.Size.Y,p.Size.Z,c.X,c.Y,c.Z}
            for i=1,3 do for j=1,3 do row[#row+1] = c.r[i][j] end end
            f:write(table.concat(row,","),"\n")
        end
    end
    f:close()
end
for _, p in ipairs(api.root:GetDescendants()) do
    if p:IsA("Part") then
        parts=parts+1
    elseif p.ClassName=="Texture" then textures[#textures+1]=p end
    if p.Name=="Blast door" then doors[#doors+1] = p end
    if p.ClassName=="ProximityPrompt" then buttons[#buttons+1] = p end
end
local imageCount=0
for _ in pairs(images) do imageCount=imageCount+1 end
check(imageCount==7 and #textures>1000,"embedded PNG tiles registered and applied to ship surfaces")
check(parts==3354 and api.root:FindFirstChild("Galley") and api.root:FindFirstChild("Crew quarters"),
    "complete model and cabin groups decoded from Base64")
local function opened() return math.abs(doors[1].Position.Z-base.Z)>12 end
check(#doors==2 and not opened() and #buttons==1,"two closed leaves and one prompt")
buttons[1].Triggered:Fire(LocalPlayer)
beat:Fire(0.6)
check(opened(),"E opens the pressure doors")
beat:Fire(5)
check(not opened(),"empty hatch closes")
env2.H.station({"go"})
check((root.Position-api.airlock()).Magnitude<0.1 and api.contains(root.Position),"station go puts feet over the boarding pad")
beat:Fire(0.65)
check(opened(),"ramp approach opens both leaves")
if arg[2] then geometry(arg[2]) end
root.CFrame=base*CFrame.new(95,3,0)
for _=1,12 do beat:Fire(0.5) end
check(opened(),"hatch stays open while occupied")
-- Sample the route, checking a three-stud avatar width at shin, waist and head level.
-- Re-sample transforms after the doors move.
solids={}
for _,p in ipairs(api.root:GetDescendants()) do
    if p:IsA("Part") and p.CanCollide then
        solids[#solids+1]={inv=inverse(p.CFrame),r=p.Size/2,Name=p.Name,cylinder=p.Shape==Enum.PartType.Cylinder}
    end
end
local function walk(x,y,z)
    assert(api.contains(base*v3(x,y+3,z)), "gravity gap at "..x..","..z)
    local support = false
    for _,dy in ipairs({-0.45,0.6,3,6.3}) do
        local point=base*v3(x,y+dy,z)
        for _,part in ipairs(solids) do
            local q = part.inv*point
            local r = part.r
            if math.abs(q.X)<r.X and math.abs(q.Y)<r.Y and math.abs(q.Z)<r.Z and
                (not part.cylinder or q.Y*q.Y+q.Z*q.Z<r.Y*r.Y) then
                if dy<0 then support=true; break end
                error("path blocked by "..part.Name.." at "..x..","..y+dy..","..z)
            end
        end
    end
    assert(support,"missing deck at "..x..","..z)
end
for _,side in ipairs({-2,0,2}) do
    for x=140,27,-1 do walk(x,math.max(-8,math.min(0,(100-x)*.25)),side) end
    for i=0,359,3 do walk((27+side)*math.cos(math.rad(i)),0,(27+side)*math.sin(math.rad(i))) end
    for i=19,86 do walk(i+side,0,-i) end
    for z=-86,-124,-1 do walk(86+side,0,z) end
    for i,dist in ipairs({79,53,65,65,80,65,68,69}) do
        for r=27,dist,2 do
            local a=math.rad(45*(i-1))
            walk(side*math.cos(a)-r*math.sin(a),0,-side*math.sin(a)-r*math.cos(a))
        end
    end
end
print("ok   clear route from pad through corridor to pilot controls")
root.CFrame=base*CFrame.new(65,3,0)
beat:Fire(5)
check(not opened(),"hatch closes behind the player")
root.CFrame=base*CFrame.new(75,3,0)
beat:Fire(0.6)
check(opened(),"approaching from inside reopens the doors")
local panels = api.root:FindFirstChild("Panel details"):GetChildren()
env2.H.station({"textures"})
check(ST.api==api and panels[1].Transparency==1 and textures[1].Transparency==1 and opened(),"changing details does not remove the floor or reset the door")
env2.H.station({"textures"})
check(textures[1].Transparency==0 and panels[1].Transparency==0,"details can be restored")
env2.H.station({"off"})
check(not api.alive and not ST.api and not ST.mark,"off removes model and marker")
env2.getcustomasset=nil
env2.H.station({"on"})
beat:Fire(0.25)
check(ST.api and ST.api~=api and #ST.api.maps==0,"rebuild with material fallback without file assets")
root.CFrame=CFrame.identity
ST.setKey("stationFloat",true)
beat:Fire(0.5)
local delta=ST.api.centre()-base.Position
check(delta.X==0 and delta.Z==0 and delta.Y>0 and delta.Y<=2,"idle bob stays over the midpoint")
ST.dock()
beat:Fire(0.5)
check((ST.api.airlock()-root.Position).Magnitude<0.01,"floating pauses while boarding")
S.inSpace = false
beat:Fire(0.25)
check(not ST.api and not ST.mark,"leaving space tears down Falcon")
local pending
env2.task.spawn=function(fn) pending=coroutine.create(fn); assert(coroutine.resume(pending)) end
env2.task.wait=coroutine.yield
S.inSpace = true
beat:Fire(0.25)
check(ST.pending and not ST.api,"construction yields between batches")
ST.stop()
assert(coroutine.resume(pending))
check(not ST.api and not ST.pending and coroutine.status(pending)=="dead","cancelled build cannot respawn on exit")
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
