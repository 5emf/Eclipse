# Turns the owner's Station.lua (Aegis Station v7-space; in git history at 36150ba) into Eclipse's station module:
#   git show 36150ba:Station.lua > Station.lua && python3 tools/make_station_module.py Station.lua space
# then put the printed version / size into ST.MODULE in Eclipse.lua.
import hashlib, os, re, sys
SRC = sys.argv[1]
OUTDIR = sys.argv[2]
s = open(SRC, encoding='utf-8').read()

def rep(old, new, count=1):
    global s
    n = s.count(old)
    assert n == count, (n, old[:80])
    s = s.replace(old, new)

# 1. header comment + guard -> module preamble
head_end = s.index('local connections = {}')
s = '''--[[
    AEGIS STATION, as an Eclipse module (space/station-<version>.lua; Eclipse downloads it once, checks its
    size and version, caches it in Eclipse/engine and runs it when you first go up to space).
    The station and its code are the owner's (AegisStation.blend -> the "Aegis Station" script, v7-space);
    Eclipse changes: called with options instead of run on its own, textures from picture files (the
    runtime EditableImage drawing stays as a fallback), the float is optional, the on-screen readout is
    Eclipse's own label, and the api tells Eclipse where the station is.
    Station data: 6714 static parts + 185 moving parts, built in metres
    (Roblox axes: x = Blender x, y = Blender z, z = -Blender y).
]]
local opts = (...) or {}
local genv = opts.genv or (getgenv and getgenv()) or _G
local log = opts.log or function() end
if type(genv.AegisStation) == "table" and genv.AegisStation.destroy then
    pcall(genv.AegisStation.destroy)
end
''' + s[head_end:]

# 2. the float is a choice
rep('local FLOAT = true           -- slow drift and bob', 'local FLOAT = opts.float == true -- slow drift and bob (moves every part 30 times a second)')

# 3. prints -> log
rep('print("Aegis Station", STATION_VERSION, ": spawning"', 'log("Aegis Station", STATION_VERSION, ": spawning"')
rep('print("Aegis Station spawned:"', 'log("Aegis Station spawned:"')
rep('    print("Aegis Station textured:"', '    log("Aegis Station textured:"')
i = s.index('print("Aegis Station", STATION_VERSION, "ready:')
s = s[:i] + 'log("Aegis Station", STATION_VERSION, "ready")\nreturn api\n'

# 4. compound assignment (Luau only) -> plain, so Lua 5.4 tests can load it
rep('                x += w + 6', '                x = x + w + 6')
rep('                x += w\n', '                x = x + w\n')
rep('            y += h\n', '            y = y + h\n')
rep('        count += 1', '        count = count + 1')
rep('                seen += 1', '                seen = seen + 1')

# 5. textures: picture files from Eclipse first, the runtime drawing only as a fallback
rep('''    local images, tiles = {}, {}
    local function image(kind)
        if images[kind] ~= nil then return images[kind] end
        local spec = draw[kind]
        local ok, result = pcall(function()''', '''    local images, tiles = {}, {}
    local function image(kind)
        if images[kind] ~= nil then return images[kind] end
        local spec = draw[kind]
        local file = opts.texture and opts.texture(kind)
        if type(file) == "string" and file ~= "" then
            images[kind], tiles[kind] = file, spec[2]
            return file
        end
        if opts.drawTextures == false then images[kind] = false return false end
        local ok, result = pcall(function()''')
rep('''    local function put(part, face, content, u, v)
        local t = Instance.new("Texture")
        t.Face = face
        t.TextureContent = content''', '''    local function put(part, face, content, u, v)
        local t = Instance.new("Texture")
        t.Name = "AegisTex"
        t.Face = face
        if type(content) == "string" then t.Texture = content else t.TextureContent = content end''')
rep('''    platform:SetAttribute("Tex", "floor")
    for _, part in ipairs(station:GetDescendants()) do''', '''    platform:SetAttribute("Tex", "floor")
    if opts.textures == false then return end
    for _, part in ipairs(station:GetDescendants()) do''')
assert 'end\n\n----------------------------------------------------------------------\n-- placing the whole station' in s
s = s.replace('''    log("Aegis Station textured:", seen, "parts,", count, "faces")
end
''', '''    log("Aegis Station textured:", seen, "parts,", count, "faces")
    texturedFaces = count
end
''')
rep('''----------------------------------------------------------------------
-- surface textures: drawn at run time''', '''local texturedFaces = 0
----------------------------------------------------------------------
-- surface textures: drawn at run time''')
s = s.replace('''-- surface textures: drawn at run time, laid over each part's own colour
-- (black and white with alpha), so every palette colour keeps its tone
----------------------------------------------------------------------
do''', '''-- surface textures: drawn at run time, laid over each part's own colour
-- (black and white with alpha), so every palette colour keeps its tone
----------------------------------------------------------------------
;(function()''')
s = s.replace('''    texturedFaces = count
end
''', '''    texturedFaces = count
end)()
''')
# `return` inside a do-block is only legal as the last statement; the function wrapper makes the early return fine

# 6. the standalone readout panel goes (Eclipse draws the label); keep `box` / `guiLabel` users harmless
a = s.index('''----------------------------------------------------------------------
-- the panel: distance, board button (neumorphic)''')
b = s.index('''----------------------------------------------------------------------
-- when it is there: with Eclipse's space, else high in the sky''')
s = s[:a] + s[b:]
rep('''            gui.Enabled = true
''', '')
rep('''        gui.Enabled = false
''', '')
rep('''            if root then
                local inside = contains(root.Position)
                box.Visible = not inside
                guiLabel.Text = string.format("AEGIS STATION  %d studs", math.floor((root.Position - at(outsidePos)).Magnitude + 0.5))
            end
''', '')
rep('''    gui:Destroy()
''', '')

# 7. no float: place once (moving ~7000 parts 30 times a second for nothing is the heaviest thing it did)
rep('''    floatAcc = floatAcc + dt
    if floatAcc >= 1 / 30 then''', '''    floatAcc = floatAcc + dt
    if floatAcc >= 1 / 30 and (FLOAT or StationCF ~= anchorCF) then''')

# 8. what Eclipse reads
rep('''function api.cframe() return StationCF end''', '''function api.cframe() return StationCF end
api.half = HALF_WORLD
api.parts = nStatic
api.faces = function() return texturedFaces end
-- where its middle is now, and how far a point is from its box (0 inside)
function api.centre() return at(CENTRE_LOCAL) end
function api.distance(worldPos)
    local p = StationCF:PointToObjectSpace(worldPos) - CENTRE_LOCAL
    local dx = math.max(0, math.abs(p.X) - HALF_WORLD.X)
    local dy = math.max(0, math.abs(p.Y) - HALF_WORLD.Y)
    local dz = math.max(0, math.abs(p.Z) - HALF_WORLD.Z)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
function api.airlock() return at(outsidePos) end
function api.setFloat(on) FLOAT = on == true end''')

body = s
assert '+=' not in body
ver = hashlib.sha1(body.encode('utf-8')).hexdigest()[:10]
out = '-- Eclipse station ' + ver + '\n' + body
for f in os.listdir(OUTDIR):
    if f.startswith('station-') and f.endswith('.lua'): os.remove(os.path.join(OUTDIR, f))
path = os.path.join(OUTDIR, 'station-' + ver + '.lua')
open(path, 'w', encoding='utf-8', newline='\n').write(out)
print(path, len(out.encode('utf-8')))
