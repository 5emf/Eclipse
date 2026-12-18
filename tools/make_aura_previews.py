"""Every aura Eclipse can wear, as data the Eclipse control site draws on a rig (credits/web/auraview*.ts).

Usage: python3 tools/make_aura_previews.py [AURAS.rbxm] [out, default assets/auras/previews_v2.json]
       (AURAS.rbxm defaults to `git show origin/main:AURAS.rbxm`)
Needs: pip install lz4 zstandard, and lua5.4 (the rarity list is read from Eclipse.lua by Lua itself).

What goes in:
- models: every rig in AURAS.rbxm with the SAME id the script gives it (UIAPI.Library L.load: the walk order,
  the duplicate check, title(), L.clean(), the _2 suffix), its rig (body parts as drawn in the file), and its
  effect parts in the VFX library's format (tools/vfx_import.py: parts, attachments, emitters, beams, trails,
  lights, effect-part animations) plus what the rig's scripts did, read the way the script's behaviour() reads
  them (timed bursts, spinning parts). Nothing in the file is run.
- rarity: UIAPI.Rarity.LIST as written in Eclipse.lua (the site rebuilds each layer like A.spawn's BUILD).
- builtin / special: ids and descriptions; the site draws them from recipes (auraview_core.ts).
Bump the _v name when the output changes (the site caches by URL).
"""
import math
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import rbxbin  # noqa: E402
import vfx_import as vi  # noqa: E402

RIGPARTS = set(vi.BODY)
NAMED = {"s": "Dark Oracle", "Noob": "Chromantic: Remedy", "R6": "Sandevistan Of Santo"}
MARKED = [
    ("Outtake", "Sonar Star"), ("petal1", "Sakura"), ("WaterDrops", "Rainfall"), ("clockdistortion", "Clockwork"),
    ("Galaxy3", "Galaxy"), ("ZEnergy", "Z Energy"), ("Magic Circle", "Magic Circle"), ("blade4", "Whirl Blade"),
    ("raiment1", "Raiment"), ("Five", "Five Stars"), ("CLOUD", "Cloud Hand"), ("DarkAura", "Dark Aura"),
    ("Orb Particles", "Orbs"), ("DarkEmmission", "Dark Slashes"), ("Fire Flames", "Fireworks"),
    ("FlameFrontal", "Frontal Flame"), ("AwakeningD", "Awakening"), ("beem", "Beam"), ("Dots", "Star Burst"),
]
BUILTIN = [  # Aura.register calls at the top of Eclipse.lua, in order
    ("fire", "Flames around the body"), ("sparkles", "Sparkles drifting off the body"), ("smoke", "Slow rising smoke"),
    ("glow", "Outline highlight plus a soft light"), ("trail", "Light trail behind the body"),
    ("orbs", "Four glowing orbs circling you"), ("ring", "Spinning ring at your feet"), ("halo", "Ring floating above the head"),
    ("pulse", "Breathing force-field bubble"), ("lightning", "Pink lightning charge at your feet (animated)"),
]
SPECIAL = [("gothic_tomes", "Gothic Tomes", "A book of prophecies, orbiting tomes, a lamp's light, dandelions and music (owner grants only)"),
           ("reaper", "Reaper", "Articulated wings and a pulsing voidfire seal. In game, Reaper also animates idle, walk and jump.")]


def l_clean(raw):
    """L.clean: "POF:RE AURA: Chain God" -> ("chain_god", "Chain God")."""
    s = re.sub(r"[Pp][Oo][Ff]\s*:\s*[Rr][Ee]", " ", str(raw or ""))
    s = re.sub(r"[Aa][Uu][Rr][Aa]", " ", s)
    s = re.sub(r"[Ss]ubmission", " ", s)
    words = [w[:1].upper() + w[1:].lower() for w in re.findall(r"[A-Za-z0-9]+", s)]
    shown = " ".join(words)
    return re.sub(r"\s+", "_", shown.lower())[:32], shown


def l_odds(text):
    m = re.search(r"1\s*[/i]n?\s*([\d.]+)\s*([kmb]?)", str(text).replace(",", "").lower())
    if not m:
        return None
    try:
        n = float(m.group(1))
    except ValueError:
        return None
    return n * {"k": 1e3, "m": 1e6, "b": 1e9}.get(m.group(2), 1)


class File(vi.Pack):
    def __init__(self, path):
        super().__init__(path)
        for k in self.kids:
            self.kids[k].sort(key=lambda x: self.inst[x]["order"])

    def child(self, x, name):
        for y in self.kids.get(x, []):
            if self.name(y) == name:
                return y

    def desc_bfs(self, x):  # GetDescendants order: depth first, children in order
        out = []

        def go(y):
            for z in self.kids.get(y, []):
                out.append(z)
                go(z)
        go(x)
        return out


def is_rig(pk, x):
    return any(pk.cls(y) == "Humanoid" for y in pk.kids.get(x, [])) or pk.child(x, "Torso") is not None \
        or pk.child(x, "HumanoidRootPart") is not None


def signature(pk, rig):
    out = []
    for d in pk.desc_bfs(rig):
        c, p = pk.cls(d), pk.p(d)
        if c in ("ParticleEmitter", "Beam", "Trail"):
            out.append(repr((c, p.get("Texture", ""), p.get("Color"))))
        elif c in vi.PARTS or c in ("TrussPart", "CornerWedgePart"):
            out.append(repr((pk.name(d), p.get("Color3uint8"), p.get("size") or p.get("Size"))))
    return ";".join(sorted(out))


def title(pk, rig):
    nm = pk.name(rig)
    if nm in NAMED:
        return NAMED[nm]
    rid, _ = l_clean(nm)
    if len(rid) > 2 and rid not in ("model", "dummy"):
        return nm
    names = {pk.name(d) for d in pk.desc_bfs(rig)}
    for mark, label in MARKED:
        if mark in names:
            return label
    return ""


def behaviour(pk, rig):
    """behaviour() in the script: emitter bursts {count, every} and spinning parts {speed, pivot}."""
    bursts, spins, enable = {}, {}, set()
    for s in pk.desc_bfs(rig):
        if pk.cls(s) not in ("Script", "LocalScript", "ModuleScript"):
            continue
        src = pk.p(s).get("Source", "") or ""
        host = pk.inst[s]["parent"]
        if host not in pk.inst:
            continue
        m = re.search(r"while true do(.*)", src, re.S)
        loop = m.group(1) if m else ""
        every = sum(float(x) for x in re.findall(r"wait\(([\d.]+)\)", loop) if re.match(r"^\d*\.?\d+$", x))
        cm = re.search(r"emitter:Emit\((\d+)\)", src)
        if pk.cls(host) == "ParticleEmitter" and cm and every > 0:
            bursts[host] = [int(cm.group(1)), every]
        for att, name, n in re.findall(r"script\.Parent\.([\w]+)\.([\w]+):Emit\((\d+)\)", src):
            holder = pk.child(host, att)
            em = holder is not None and pk.child(holder, name)
            if em and every > 0:
                prev = bursts.get(em, [0, every])
                bursts[em] = [prev[0] + int(n), every]
        for att, name in re.findall(r"script\.Parent\.([\w]+)\.([\w]+)\.Enabled\s*=\s*true", src):
            holder = pk.child(host, att)
            em = holder is not None and pk.child(holder, name)
            if em:
                enable.add(em)
        step = None
        for pat in (r"Angles\w*\(\s*\.0\s*,\s*(-?[\d.]+)", r"CFrame\.Angles\(0, (-?[\d.]+), 0\)", r"local speed = ([\d.]+)"):
            mm = re.search(pat, src)
            if mm:
                try:
                    step = float(mm.group(1))
                except ValueError:
                    step = None
                break
        if step:
            if pk.cls(host) in vi.PARTS:
                spins[host] = (step * 60, host)
            elif pk.cls(host) == "Model":
                prim = pk.p(host).get("PrimaryPart")
                pivot = prim if prim in pk.inst else pk.child(host, "Part")
                if pivot is not None:
                    for part in pk.desc_bfs(host):
                        if pk.cls(part) in vi.PARTS:
                            spins[part] = (step * 30, pivot)
    return bursts, spins, enable


def rig_parts(pk, rig, ainv):
    """The file's dummy: its body parts as boxes (name, cf from the anchor, size, colour)."""
    out = []
    for y in pk.kids.get(rig, []):
        if pk.cls(y) in vi.PARTS and pk.name(y) in RIGPARTS and pk.name(y) != "HumanoidRootPart":
            p = pk.p(y)
            out.append({"n": pk.name(y), "cf": vi.clean(vi.cf_mul(ainv, list(p.get("CFrame", vi.IDENT)))),
                        "size": vi.clean(list(p.get("size") or p.get("Size") or (1, 1, 1))),
                        "color": list(p.get("Color3uint8", (163, 162, 165)))})
    return out


def model_entry(pk, rig, rid, shown):
    e = vi.effect(pk, [rig], shown)
    if not e:
        return None
    bursts, spins, enable = behaviour(pk, rig)
    # map instance ids -> exported nodes (parts in order of e["parts"], their emitters by name inside)
    allx = pk.desc(rig)
    body_names = {pk.name(x) for x in allx if pk.cls(x) in vi.PARTS and pk.name(x) in vi.BODY}
    by = {}
    for x in allx:
        if pk.cls(x) in vi.PARTS:
            by.setdefault(pk.name(x), x)
    anchor = by.get("HumanoidRootPart") or by.get("Torso") or by.get("UpperTorso")
    ainv = vi.cf_inv(list(pk.p(anchor).get("CFrame", vi.IDENT))) if anchor else vi.IDENT
    # which exported part node each part instance became (effect() keeps the parts list order)
    kept = []
    for x in [x for x in allx if pk.cls(x) in vi.PARTS]:
        pr = pk.p(x)
        has = any(pk.cls(y) in vi.FX or pk.cls(y) in ("PointLight", "SpotLight", "SurfaceLight") for y in pk.kids.get(x, [])) \
            or any(pk.cls(y) == "Attachment" and pk.kids.get(y) for y in pk.kids.get(x, []))
        if not has and ((e["body"] and pk.name(x) in vi.BODY) or pr.get("Transparency", 0) >= 0.99):
            continue
        kept.append(x)
    for x, node in zip(kept, e["parts"]):
        if x in spins:
            speed, pivot = spins[x]
            node["spin"] = vi.r4(speed)
            node["pivot"] = vi.clean(vi.cf_mul(ainv, list(pk.p(pivot).get("CFrame", vi.IDENT))))
        # bursts: emitters under this part (directly or in its attachments), matched by order
        ems = [y for y in pk.desc_bfs(x) if pk.cls(y) == "ParticleEmitter" and not any(pk.cls(z) in vi.PARTS for z in [pk.inst[y]["parent"]] if z != x)]
        nodes = []

        def walkn(n):
            for k in n.get("k", []):
                if k["c"] == "ParticleEmitter":
                    nodes.append(k)
                walkn(k)
        walkn(node)
        for em, en in zip(ems, nodes):
            if em in bursts:
                en["burst"] = bursts[em]
            if em in enable:
                en.setdefault("p", {})["Enabled"] = True
    odds = None
    for d in pk.desc_bfs(rig):
        if pk.cls(d) == "TextLabel":
            odds = l_odds(pk.p(d).get("Text", ""))
            if odds:
                break
    out = {"id": rid, "name": shown, "kind": "model", "rig": rig_parts(pk, rig, ainv),
           "r15": "UpperTorso" in body_names, "fx": e}
    # Body motors and skinned wing bones are separate from effect-part Motor6Ds.
    motors = {pk.name(pk.p(x)["Part1"]): pk.p(x) for x in allx
              if pk.cls(x) == "Motor6D" and pk.p(x).get("Part1") in pk.inst}
    bones = {pk.name(x): x for x in allx if pk.cls(x) == "Bone"}
    for seq in allx:
        if pk.cls(seq) != "KeyframeSequence":
            continue
        tracks, duration = vi.pose_tracks(pk, seq)
        joints = []
        for name, tr in tracks.items():
            if name in bones:
                b = bones[name]
                parent = pk.inst[b]["parent"]
                c0 = list(pk.p(b).get("CFrame", vi.IDENT))
                if pk.cls(parent) != "Bone":
                    c0 = vi.cf_mul(vi.cf_mul(ainv, list(pk.p(parent).get("CFrame", vi.IDENT))), c0)
                joint = dict(bone=True, parent=pk.name(parent), c0=vi.clean(c0), c1i=vi.IDENT)
            elif name in motors and name in RIGPARTS:
                m = motors[name]
                joint = dict(parent=pk.name(m["Part0"]), c0=vi.clean(list(m["C0"])),
                             c1i=vi.clean(vi.cf_inv(list(m["C1"]))))
            else:
                continue
            joints.append(dict(joint, name=name, keys=vi.track_keys(tr)))
        if joints:
            out.setdefault("clips", []).append(dict(name=pk.name(seq), length=duration, joints=joints))
    if odds:
        out["odds"] = odds
    meshes = sum(1 for x in allx if pk.cls(x) in ("SpecialMesh", "MeshPart") and pk.name(x) not in vi.BODY)
    if meshes:
        out["meshes"] = meshes
    return out


def rarity_list():
    src = open(os.path.join(ROOT, "Eclipse.lua"), encoding="utf-8").read()
    a = src.index("    A.LIST = {")
    b = src.index("\n    function A.find(q)", a)
    lua = r"""
local V = function(x, y, z) return {x, y, z} end
local function rgb(r, g, b) return {r, g, b} end
local SPARK, SMOKE, FIRE = "spark", "smoke", "fire"
local function P(tex, rate, size, up, life, spread) return { "particles", tex = tex, rate = rate, size = size, up = up, life = life, spread = spread or 2.5 } end
local function RING(r, y, n, speed, tilt, shape) return { "ring", r = r, y = y, n = n, speed = speed, tilt = tilt or 0, shape = shape or "bar" } end
local function ORB(n, r, y, speed, size, shape) return { "orbit", n = n, r = r, y = y, speed = speed, size = size, shape = shape or "ball" } end
local function WINGS(span, n, flap) return { "wings", span = span, n = n, flap = flap } end
local function RUNE(r, spokes, speed) return { "rune", r = r, n = spokes, speed = speed } end
local function PILLAR(r, h) return { "pillar", r = r, h = h } end
local function BOLTS(n, r, h) return { "bolts", n = n, r = r, h = h } end
local function RAIN(n, r, h, fall, size, shape) return { "rain", n = n, r = r, h = h, fall = fall, size = size, shape = shape or "ball" } end
local function HALO(r, y) return { "halo", r = r, y = y } end
local function SPIKES(n, r, h) return { "spikes", n = n, r = r, h = h } end
local A = {}
""" + src[a:b] + r"""
local function enc(v)
  local t = type(v)
  if t == "number" then return (v == math.floor(v) and math.abs(v) < 1e15) and string.format("%d", v) or string.format("%.6g", v) end
  if t == "string" then return string.format("%q", v) end
  if t == "boolean" then return tostring(v) end
  local n, keys = #v, {}
  for k in pairs(v) do if type(k) ~= "number" or k > n or k < 1 then keys[#keys + 1] = k end end
  if #keys == 0 then local o = {} for i = 1, n do o[i] = enc(v[i]) end return "[" .. table.concat(o, ",") .. "]" end
  table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
  local o = {}
  for i = 1, n do o[#o + 1] = string.format("%q", tostring(i - 1)) .. ":" .. enc(v[i]) end
  for _, k in ipairs(keys) do o[#o + 1] = string.format("%q", tostring(k)) .. ":" .. enc(v[k]) end
  return "{" .. table.concat(o, ",") .. "}"
end
io.write(enc(A.LIST))
"""
    raw = subprocess.run(["lua5.4", "-"], input=lua, capture_output=True, text=True, check=True).stdout
    data = json.loads(raw)
    out = []
    for a in data:
        layers = []
        rainbow = False
        lay = a[4] if isinstance(a, list) else a["4"]
        if isinstance(lay, dict):
            rainbow = bool(lay.get("rainbow"))
            items = [lay[k] for k in sorted((k for k in lay if k.isdigit()), key=int)]
        else:
            items = lay
        for l in items:
            if isinstance(l, dict):
                kind = l.pop("0")
                l = dict(l, kind=kind)
            else:
                l = {"kind": l[0]}
            layers.append(l)
        name = a[0]
        out.append({"id": "r_" + re.sub(r"\s+", "_", name.lower()), "name": name, "kind": "rarity", "odds": a[1],
                    "color": a[2], "color2": a[3], "rainbow": rainbow, "layers": layers})
    return out


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else None
    out_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets", "auras", "previews_v2.json")
    if not src:
        import tempfile
        blob = subprocess.run(["git", "-C", ROOT, "show", "origin/main:AURAS.rbxm"], capture_output=True, check=True).stdout
        fd, src = tempfile.mkstemp(suffix=".rbxm")
        os.write(fd, blob)
        os.close(fd)
    pk = File(src)
    rarity = rarity_list()
    taken = {b[0] for b in BUILTIN} | {r["id"] for r in rarity} | {s[0] for s in SPECIAL}
    models, seen, unnamed, skipped = [], set(), 0, 0

    # Mirror Eclipse's model score and automatic odds before applying panel overrides.
    owner_list = re.search(r"SETTINGS.OwnerOnlyAuras = \{([^}]+)", open(os.path.join(ROOT, "Eclipse.lua")).read())[1]
    locked = set(re.findall(r"(\w+) = true", owner_list))
    scores = {}

    def add(rig):
        nonlocal unnamed, skipped
        sig = signature(pk, rig)
        if sig in seen:
            return
        seen.add(sig)
        label = title(pk, rig)
        if not any(pk.cls(y) in vi.PARTS for y in pk.desc(rig)):
            skipped += 1
            return
        rid, shown = l_clean(label)
        if rid == "":
            unnamed += 1
            rid, shown = "unnamed_%d" % unnamed, "Unnamed %d" % unnamed
        base, n = rid, 1
        while rid in taken:
            n += 1
            rid = "%s_%d" % (base, n)
        if n > 1:
            shown = "%s %d" % (shown, n)
        taken.add(rid)
        m = model_entry(pk, rig, rid, shown)
        if m:
            weights = {"ParticleEmitter": 1, "Beam": 1, "Trail": 1, "PointLight": 3, "BillboardGui": 3}
            scores[rid] = sum(weights.get(pk.cls(x), 0.25 if pk.cls(x) in vi.PARTS else 0) for x in pk.desc(rig))
            models.append(m)
        else:
            skipped += 1

    def walk(x):
        if pk.cls(x) in ("Model", "Folder") and is_rig(pk, x):
            add(x)
            return
        for c in pk.kids.get(x, []):
            if pk.cls(c) in ("Model", "Folder"):
                walk(c)
    for top in pk.kids.get(-1, []):
        walk(top)
    ranked = sorted((scores[m["id"]], m["id"]) for m in models if "odds" not in m and m["id"] not in locked)
    defaults = {}
    for i, (_, rid) in enumerate(ranked):
        raw = 2 * 500000 ** (i / max(1, len(ranked) - 1))
        step = 10 ** max(0, math.floor(math.log10(raw)) - 1)
        defaults[rid] = math.floor(raw / step + 0.5) * step
    for m in models:
        if m["id"] in locked:
            m["ownerOnly"] = True
        else:
            m.setdefault("odds", defaults.get(m["id"]))
    data = {
        "version": 2,
        "note": "Made by tools/make_aura_previews.py from AURAS.rbxm and Eclipse.lua. Ids match the script's.",
        "builtin": [{"id": i, "name": i.capitalize(), "kind": "builtin", "desc": d} for i, d in BUILTIN],
        "special": [{"id": i, "name": n, "kind": "special", "desc": d, "ownerOnly": True} for i, n, d in SPECIAL],
        "rarity": rarity,
        "models": models,
    }
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(data, f, separators=(",", ":"))
    with open(os.path.join(os.path.dirname(out_path), "rolls.json"), "w", encoding="utf-8") as f:
        json.dump([{k: m[k] for k in ("id", "name", "odds", "ownerOnly") if k in m} for m in models], f, indent=2)
        f.write("\n")
    print("%d models (%d skipped), %d rarity, %d built-in, %d special -> %s (%d bytes)" % (
        len(models), skipped, len(rarity), len(BUILTIN), len(SPECIAL), out_path, os.path.getsize(out_path)))


if __name__ == "__main__":
    main()
