"""Turns the owner's purchased VFX packs (Roblox .rbxl / .rbxm files; licences allow reuse) into effect
data Puppy Admin rebuilds in game (UIAPI.Vfx). Nothing from the packs' scripts is run: what their scripts
did (spin a part, re-emit every second) and their EmitCount / EmitDelay / tween attributes become data.

Usage: python3 tools/vfx_import.py <folder with the packs> [out folder, default assets/vfx]
Needs: pip install lz4 zstandard. Writes <out>/<pack>_v1.json (one per pack, downloaded on demand) and
<out>/index_v1.json (every effect: id, name, pack, kind). Bump the _v names when the output changes:
Puppy Admin caches the files on the player's device.

An effect is { name, body, burst, n, parts = [...] }. body = it was built on an R6 dummy: the dummy's
limbs are not drawn, their effects go on the player's own limb (part.limb), every other part is placed
relative to the dummy's HumanoidRootPart. Otherwise parts are relative to the effect's own pivot (its
PrimaryPart, else the part carrying the most effects). A part = { cf (12 numbers: x, y, z, R00..R22),
size, look props, kids }. Kids = attachments (cf), emitters, beams / trails (a0 / a1 = attachment
numbers within the effect), lights, meshes. Enums are stored as numbers (looked up by Value in game).
"""
import hashlib
import json
import math
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rbxbin  # noqa: E402

R6 = ["HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg"]
R15 = ["UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand",
       "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]
BODY = set(R6) | set(R15)
FX = ("ParticleEmitter", "Beam", "Trail")
PARTS = ("Part", "MeshPart", "UnionOperation", "WedgePart")
JOINTS = ("Motor6D", "Weld", "Snap", "WeldConstraint", "ManualWeld", "Motor", "Glue")

PROPS = {
    "ParticleEmitter": ["Acceleration", "Brightness", "Color", "Drag", "EmissionDirection", "Enabled", "FlipbookFramerate",
                        "FlipbookLayout", "FlipbookMode", "FlipbookStartRandom", "Lifetime", "LightEmission", "LightInfluence",
                        "LockedToPart", "Orientation", "Rate", "RotSpeed", "Rotation", "Shape", "ShapeInOut", "ShapePartial",
                        "ShapeStyle", "Size", "Speed", "SpreadAngle", "Squash", "Texture", "TimeScale", "Transparency",
                        "VelocityInheritance", "ZOffset", "WindAffectsDrag"],
    "Beam": ["Brightness", "Color", "CurveSize0", "CurveSize1", "Enabled", "FaceCamera", "LightEmission", "LightInfluence",
             "Segments", "Texture", "TextureLength", "TextureMode", "TextureSpeed", "Transparency", "Width0", "Width1", "ZOffset"],
    "Trail": ["Brightness", "Color", "Enabled", "FaceCamera", "Lifetime", "LightEmission", "LightInfluence", "MaxLength",
              "MinLength", "Texture", "TextureLength", "TextureMode", "Transparency", "WidthScale"],
    "PointLight": ["Brightness", "Color", "Range", "Enabled"],
    "SpotLight": ["Brightness", "Color", "Range", "Enabled", "Angle", "Face"],
    "SurfaceLight": ["Brightness", "Color", "Range", "Enabled", "Angle", "Face"],
    "SpecialMesh": ["MeshType", "MeshId", "TextureId", "Scale", "Offset", "VertexColor"],
    "Decal": ["Texture", "Face", "Transparency"],
    "Texture": ["Texture", "Face", "Transparency", "StudsPerTileU", "StudsPerTileV"],
}
PART_PROPS = ["Transparency", "Material", "Reflectance"]
ATTRS = ("EmitCount", "EmitDelay", "Duration", "Size", "Transparency", "Width0", "Width1", "TimeBeforeReset")


def r4(x):
    if isinstance(x, float):
        if not math.isfinite(x):
            return 0
        return float("%.4g" % x)
    return x


def clean(v):
    if isinstance(v, (list, tuple)):
        return [clean(x) for x in v]
    if isinstance(v, str):
        m = re.match(r"^\s*(?:https?://(?:www\.)?roblox\.com/asset/?\?id=|rbxassetid://)(\d+)\s*$", v, re.I)
        if m:
            return "rbxassetid://" + m.group(1)
        return v
    return r4(v)


# ------------------------------------------------------------------ CFrame maths (x, y, z, R00..R22)
def cf_mul(a, b):
    ra, rb = a[3:], b[3:]
    rot = [sum(ra[i * 3 + k] * rb[k * 3 + j] for k in range(3)) for i in range(3) for j in range(3)]
    pos = [a[i] + sum(ra[i * 3 + k] * b[k] for k in range(3)) for i in range(3)]
    return pos + rot


def cf_inv(a):
    r = a[3:]
    rt = [r[j * 3 + i] for i in range(3) for j in range(3)]
    pos = [-sum(rt[i * 3 + k] * a[k] for k in range(3)) for i in range(3)]
    return pos + rt


IDENT = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]


class Pack:
    def __init__(self, path):
        self.inst = rbxbin.load(path)
        self.kids = {}
        for x, d in self.inst.items():
            self.kids.setdefault(d["parent"], []).append(x)
        self.joints = []
        for x, d in self.inst.items():
            if d["ClassName"] in JOINTS:
                a, b = d["props"].get("Part0"), d["props"].get("Part1")
                if a in self.inst and b in self.inst:
                    self.joints.append((a, b))

    def desc(self, x):
        out, st = [], [x]
        while st:
            y = st.pop()
            out.append(y)
            st.extend(self.kids.get(y, []))
        return out

    def cls(self, x): return self.inst[x]["ClassName"]
    def name(self, x): return self.inst[x]["Name"]
    def p(self, x): return self.inst[x]["props"]

    def has_fx(self, x):
        return any(self.cls(y) in FX for y in self.desc(x))

    def count_fx(self, x):
        return sum(1 for y in self.desc(x) if self.cls(y) in FX)

    def script_behaviour(self, x):
        """What a pack script under x did, as data: spin (rad/s about Y) or an emit loop."""
        out = {}
        for y in self.kids.get(x, []):
            if self.cls(y) not in ("Script", "LocalScript"):
                continue
            src = self.p(y).get("Source", "")
            m = re.search(r"fromEulerAnglesXYZ\(\s*0\s*,\s*([\d.]+)\s*,\s*0\s*\)", src)
            if m:
                w = re.search(r"wait\(\s*([\d.]*)\s*\)", src)
                dt = float(w.group(1)) if w and w.group(1) else 1 / 30
                out["spin"] = r4(float(m.group(1)) / max(dt, 1 / 60))
            m = re.search(r":Emit\(\s*(\d+)\s*\)", src)
            if m and "while" in src:
                w = re.search(r"wait\(\s*([\d.]*)\s*\)", src)
                out["loop"] = [int(m.group(1)), float(w.group(1)) if w and w.group(1) else 1.0]
        return out


def node(pk, x, attIndex):
    """An effect child (attachment / emitter / beam / light / mesh) -> dict, or None."""
    c = pk.cls(x)
    pr = pk.p(x)
    if c == "Attachment":
        kids = [n for n in (node(pk, y, attIndex) for y in pk.kids.get(x, [])) if n]
        if not kids and not any(pk.cls(y) in ("Beam", "Trail") for y in pk.desc(x)) and x not in attIndex:
            # an empty attachment still matters when a beam / trail points at it
            pass
        d = {"c": "Attachment", "n": pk.name(x), "cf": clean(pr.get("CFrame", IDENT))}
        if x in attIndex:
            d["id"] = attIndex[x]
        if kids:
            d["k"] = kids
        return d
    if c not in PROPS:
        return None
    d = {"c": c, "n": pk.name(x)}
    p = {}
    for k in PROPS[c]:
        if k in pr:
            p[k] = clean(pr[k])
    if c in ("Beam", "Trail"):
        for k, kk in (("Attachment0", "a0"), ("Attachment1", "a1")):
            ref = pr.get(k)
            if ref in attIndex:
                d[kk] = attIndex[ref]
    attrs = rbxbin.attributes(pr.get("AttributesSerialize", ""))
    a = {k: clean(v) for k, v in attrs.items() if k in ATTRS}
    if a:
        d["at"] = a
    beh = pk.script_behaviour(x)
    if beh:
        d.update(beh)
    d["p"] = p
    return d


def part_node(pk, x, anchor_inv, attIndex, limb=None):
    pr = pk.p(x)
    cf = list(pr.get("CFrame", IDENT))
    d = {"c": "Part", "n": pk.name(x), "cf": clean(cf_mul(anchor_inv, cf))}
    if limb:
        d["limb"] = limb
    else:
        size = pr.get("size") or pr.get("Size") or (1, 1, 1)
        d["size"] = clean(list(size))
        look = {}
        for k in PART_PROPS:
            if k in pr:
                look[k] = clean(pr[k])
        if "Color3uint8" in pr:
            look["Color"] = list(pr["Color3uint8"])
        if "shape" in pr and pk.cls(x) == "Part":
            look["Shape"] = pr["shape"]
        if pk.cls(x) == "MeshPart" and pr.get("MeshId"):
            init = pr.get("InitialSize") or size
            d["mesh"] = {"MeshId": clean(pr["MeshId"]), "TextureId": clean(pr.get("TextureID", "")),
                         "Scale": clean([size[i] / init[i] if init[i] else 1 for i in range(3)])}
        if pk.cls(x) == "UnionOperation":
            look["Transparency"] = 1  # a union's shape cannot be rebuilt by a script: only its effects are kept
        d["look"] = look
        attrs = rbxbin.attributes(pr.get("AttributesSerialize", ""))
        a = {k: clean(v) for k, v in attrs.items() if k in ATTRS}
        if a:
            d["at"] = a
        d.update(pk.script_behaviour(x))
    kids = []
    for y in pk.kids.get(x, []):
        if limb and pk.cls(y) in ("Decal", "SpecialMesh", "Texture"):
            continue  # the dummy's face / head mesh: the player's own body is used
        if pk.cls(y) in PARTS:
            continue
        n = node(pk, y, attIndex)
        if n:
            kids.append(n)
    if kids:
        d["k"] = kids
    return d


def effect(pk, items, label):
    """items = instance ids that make one effect (a model / part, or limbs joined by joints)."""
    allx = []
    for it in items:
        allx.extend(pk.desc(it))
    parts = [x for x in allx if pk.cls(x) in PARTS]
    if not parts:
        return None
    by_name = {}
    for x in parts:
        by_name.setdefault(pk.name(x), x)
    body = sum(1 for x in parts if pk.name(x) in BODY) >= 4
    if body:
        anchor = by_name.get("HumanoidRootPart") or by_name.get("Torso") or by_name.get("UpperTorso")
    else:
        anchor = None
        for it in items:
            prim = pk.p(it).get("PrimaryPart")
            if prim in pk.inst:
                anchor = prim
        if anchor is None:
            anchor = max(parts, key=lambda x: sum(1 for y in pk.desc(x) if pk.cls(y) in FX))
    acf = list(pk.p(anchor).get("CFrame", IDENT))
    # stand-up anchor: only the anchor's position and its turn about Y count (effects are placed upright)
    ainv = cf_inv(acf)
    attIndex = {}
    for x in allx:
        if pk.cls(x) == "Attachment":
            attIndex[x] = len(attIndex) + 1
    out = []
    out_src = []
    for x in parts:
        if not any(pk.cls(y) in FX or pk.cls(y) in ("PointLight", "SpotLight", "SurfaceLight") for y in pk.kids.get(x, [])) \
                and not any(pk.cls(y) == "Attachment" and pk.kids.get(y) for y in pk.kids.get(x, [])):
            # a part with no effects of its own: kept only when it is visible (a glowing orb, a mesh) and not a limb
            pr = pk.p(x)
            if body and pk.name(x) in BODY:
                continue
            if pr.get("Transparency", 0) >= 0.99:
                continue
        limb = pk.name(x) if body and pk.name(x) in BODY else None
        out.append(part_node(pk, x, ainv, attIndex, limb))
        out_src.append(x)
    used = set()
    for pn in out:
        for kid in pn.get("k", []):
            for k in ("a0", "a1"):
                if k in kid:
                    used.add(kid[k])
    anim = effect_anim(pk, allx, parts, ainv, out_src, body)
    n = sum(1 for x in allx if pk.cls(x) in FX)
    burst = any(rbxbin.attributes(pk.p(x).get("AttributesSerialize", "")).get("EmitCount") for x in allx if pk.cls(x) == "ParticleEmitter")
    e = {"name": label, "body": body, "burst": bool(burst), "n": n, "parts": out}
    if anim:
        e["anim"] = anim
    return e



def pose_tracks(pk, ks):
    """name -> sorted [(time, cf, easing)] of every pose that counts in a KeyframeSequence, and its length."""
    tracks, length = {}, 0.0
    for k in pk.kids.get(ks, []):
        if pk.cls(k) != "Keyframe":
            continue
        t = float(pk.p(k).get("Time", 0) or 0)
        length = max(length, t)
        stack = list(pk.kids.get(k, []))
        while stack:
            x = stack.pop()
            if pk.cls(x) != "Pose":
                continue
            stack.extend(pk.kids.get(x, []))
            pp = pk.p(x)
            cf = list(pp.get("CFrame") or IDENT)
            if float(pp.get("Weight", 1) or 0) > 0 or any(abs(a - b) > 1e-6 for a, b in zip(cf, IDENT)):
                tracks.setdefault(pk.name(x), []).append((t, cf, int(pp.get("EasingStyle", 0) or 0)))
    for tr in tracks.values():
        tr.sort(key=lambda e: e[0])
    return tracks, length


def track_keys(tr):
    """[(time, cf, easing)] -> [[time, cf12]] with a Constant key held by an extra key just before the next."""
    out = []
    for i, (t, cf, ease) in enumerate(tr):
        out.append([r4(t), clean(cf)])
        if ease == 1 and i + 1 < len(tr) and tr[i + 1][0] - t > 0.004:
            out.append([r4(tr[i + 1][0] - 0.002), clean(cf)])
    return out


def effect_anim(pk, allx, parts, ainv, out_src, body):
    """The effect parts' own animations (Mike's "Spiner", "Orbitaround", Cubic2, the extra parts in his body
    animations): each animated part's Motor6D (parent, C0, C1) and pose keys, parents before children. A joint whose
    parent is a body limb names it (limb), so it can follow the wearer's posed limb; base = the parent's rest
    place from the anchor. i = the part's 1-based index in the effect's parts (absent = not drawn, only a parent)."""
    seqs = [x for x in allx if pk.cls(x) == "KeyframeSequence"]
    if not seqs:
        return None
    motor_of = {}
    for x in allx:
        if pk.cls(x) in ("Motor6D", "Motor") and pk.p(x).get("Part1") in pk.inst:
            motor_of[pk.p(x)["Part1"]] = x
    by_name = {}
    for x in parts:
        by_name.setdefault(pk.name(x), x)
    want = {}
    for ks in seqs:
        tracks, length = pose_tracks(pk, ks)
        loop = bool(pk.p(ks).get("Loop", True))
        for nm, tr in tracks.items():
            if nm in BODY or nm == "HumanoidRootPart" or nm not in by_name or nm in want:
                continue
            x = by_name[nm]
            if x not in motor_of:
                continue
            want[nm] = (x, tr, length, loop)
    if not want:
        return None
    joints, order = [], {}

    def add(nm):
        if nm in order:
            return order[nm]
        x, tr, length, loop = want[nm]
        mp = pk.p(motor_of[x])
        p0 = mp.get("Part0")
        pname = pk.name(p0) if p0 in pk.inst else None
        parent = add(pname) if pname in want and pname != nm else None
        j = {"c0": clean(list(mp.get("C0", IDENT))), "c1i": clean(cf_inv(list(mp.get("C1", IDENT)))),
             "keys": track_keys(tr), "len": r4(length), "loop": loop}
        if parent is not None:
            j["p"] = parent + 1
        else:
            j["base"] = clean(cf_mul(ainv, list(pk.p(p0).get("CFrame", IDENT)))) if p0 in pk.inst else clean(IDENT)
            if body and pname in BODY and pname != "HumanoidRootPart":
                j["limb"] = pname
        if x in out_src:
            j["i"] = out_src.index(x) + 1
        joints.append(j)
        order[nm] = len(joints) - 1
        return order[nm]

    for nm in sorted(want):
        add(nm)
    # (the saved part positions are not a check: Mike saved his models part-way through their animations, so a
    # part sits where a frame of its animation put it; in a game the joint decides, which is what is exported)
    return {"joints": joints}


GENERIC = {"", "part", "model", "particle", "particles", "d", "yes", "agagsadg", "meshpart", "r6", "dummy", "ball", "stuff", "hit"}


def nice_name(pk, items, fallback):
    nm = pk.name(items[0]).strip()
    if nm in BODY or nm == "Humanoid" or nm.isdigit():
        return fallback  # an ungrouped dummy (the anime packs): numbered in the pack's order
    if nm.lower() in GENERIC or len(items) > 1:
        names = [pk.name(y) for it in items for y in pk.desc(it) if pk.cls(y) in FX and pk.name(y) not in ("ParticleEmitter", "Beam", "Trail")]
        common = {}
        for s in names:
            common[s] = common.get(s, 0) + 1
        if common and nm.lower() in GENERIC:
            best = max(common, key=common.get)
            if best.lower() not in GENERIC and len(best) <= 24:
                return (nm + " " + best).strip() if nm and nm.lower() not in ("part", "model", "") else best
        return fallback if nm.lower() in ("", "part", "model") else nm
    return nm


def collect(pk, packname):
    roots = []
    ws = [x for x, d in pk.inst.items() if d["ClassName"] == "Workspace"]
    if ws:
        top = [x for x in pk.kids.get(ws[0], [])]
    else:
        top = []
        for x in pk.kids.get(-1, []):
            if pk.cls(x) in ("Model", "Folder") and len([y for y in pk.kids.get(x, []) if pk.has_fx(y)]) > 1 and not any(pk.name(y) in BODY for y in pk.kids.get(x, [])):
                top.extend(pk.kids.get(x, []))  # a pack model holding many effects (Mike's Auras)
            else:
                top.append(x)
    # split big collections into their own effects
    def expand(x):
        if pk.cls(x) in ("Folder", "Model") and pk.count_fx(x) > 30:
            sub = [y for y in pk.kids.get(x, []) if pk.has_fx(y)]
            parts_in = [y for y in pk.desc(x) if pk.cls(y) in PARTS and pk.name(y) in BODY]
            if len(sub) > 1 and len(parts_in) < 4:
                out = []
                for y in sub:
                    out.extend(expand(y))
                return out
        return [x]
    items = []
    for x in top:
        if pk.has_fx(x):
            items.extend(expand(x))
        elif pk.cls(x) in PARTS:
            items.append(x)  # a limb with no effects can still join a dummy through its joints
    # join items connected by joints (the anime packs' ungrouped dummies)
    owner = {}
    for it in items:
        for y in pk.desc(it):
            owner[y] = it
    parent = {it: it for it in items}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for a, b in pk.joints:
        ia, ib = owner.get(a), owner.get(b)
        if ia is not None and ib is not None and ia != ib:
            parent[find(ia)] = find(ib)
    groups = {}
    for it in items:
        groups.setdefault(find(it), []).append(it)
    out = []
    for g in groups.values():
        if not any(pk.has_fx(it) for it in g):
            continue
        g.sort(key=lambda it: (pk.name(it) not in ("HumanoidRootPart", "Torso"), it))
        out.append(g)
    # left to right in the showcase (x of the first part), so numbering follows the place
    def xof(g):
        for it in g:
            for y in pk.desc(it):
                if pk.cls(y) in PARTS:
                    return pk.p(y).get("CFrame", IDENT)[0]
        return 0
    out.sort(key=xof)
    return out


def import_pack(path, key, title):
    pk = Pack(path)
    effects, seen, names, ids = [], set(), {}, set()
    for i, g in enumerate(collect(pk, title)):
        label = nice_name(pk, g, title + " " + str(i + 1))
        if label.strip().isdigit():
            label = title + " " + str(i + 1)
        e = effect(pk, g, label)
        if not e or e["n"] == 0:
            continue
        sig = hashlib.sha1(json.dumps(e["parts"], sort_keys=True).encode()).hexdigest()
        if sig in seen:
            continue  # the packs show most effects twice
        seen.add(sig)
        base = e["name"]
        names[base] = names.get(base, 0) + 1
        if names[base] > 1:
            e["name"] = base + " " + str(names[base])
        eid = key + "_" + re.sub(r"[^a-z0-9]+", "_", e["name"].lower()).strip("_")
        n = 1
        while eid + ("_" + str(n) if n > 1 else "") in ids:  # "Star" and "star" are two effects
            n += 1
        e["id"] = eid + ("_" + str(n) if n > 1 else "")
        ids.add(e["id"])
        effects.append(e)
    return effects


# a pack whose output changed gets a new file name (players keep downloaded files by name)
VERSIONS = {"mike": 2}
INDEX_FILE = "index_v2.json"
PACKS = [  # (file name pattern, key, title)
    ("Mikes_Auras", "mike", "Mike's Auras"),
    ("AnimeVFX Pack 1", "anime1", "Anime aura"),
    ("Anime VFX pack two", "anime2", "Anime aura II"),
    ("VFX StartUp", "startup", "StartUp"),
    ("VFX Bundle Pack", "mega", "Mega"),
    ("Naruto VFX pack", "naruto", "Naruto"),
    ("Galaxy BlackWhole", "galaxy", "Galaxy"),
]


def import_luminos(path):
    """Luminos (.rbxmx): every preset ModuleScript's settings table -> one sky preset (data only)."""
    import xml.etree.ElementTree as ET
    root = ET.parse(path).getroot()
    out = []

    def val(v):
        v = v.strip().rstrip(",")
        m = re.match(r"color\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)\s*\)", v)
        if m:
            return [int(float(x)) for x in m.groups()]
        if v in ("true", "false"):
            return v == "true"
        if v.startswith('"') and v.endswith('"'):
            return clean(v[1:-1])
        try:
            return r4(float(v))
        except ValueError:
            return None
    for item in root.iter("Item"):
        if item.get("class") != "ModuleScript":
            continue
        props = item.find("Properties")
        name = props.find("string[@name='Name']").text
        src = props.find("ProtectedString[@name='Source']").text or ""
        if "presentSettings = {" not in src or "LightingBrightness" not in src:
            continue
        d = {}
        for k, v in re.findall(r'\["(\w+)"\]\s*=\s*([^\n]+)', src):
            x = val(v)
            if x is not None:
                d[k] = x
        d["Name"] = name
        out.append(d)
    out.sort(key=lambda d: d["Name"] != "Default")
    return out



# ------------------------------------------------------------------ Mike's poses (KeyframeSequences on his R6 dummies)
POSE_PARTS = ("Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg")


def mat_quat(r):
    m00, m01, m02, m10, m11, m12, m20, m21, m22 = r
    t = m00 + m11 + m22
    if t > 0:
        s = math.sqrt(t + 1) * 2
        return [(m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, s / 4]
    if m00 > m11 and m00 > m22:
        s = math.sqrt(1 + m00 - m11 - m22) * 2
        return [s / 4, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s]
    if m11 > m22:
        s = math.sqrt(1 + m11 - m00 - m22) * 2
        return [(m01 + m10) / s, s / 4, (m12 + m21) / s, (m02 - m20) / s]
    s = math.sqrt(1 + m22 - m00 - m11) * 2
    return [(m02 + m20) / s, (m12 + m21) / s, s / 4, (m10 - m01) / s]


def quat_mat(q):
    x, y, z, w = q
    return [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w),
            2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
            2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]


def cf_lerp(a, b, k):
    qa, qb = mat_quat(a[3:]), mat_quat(b[3:])
    d = sum(x * y for x, y in zip(qa, qb))
    if d < 0:
        qb, d = [-x for x in qb], -d
    if d > 0.9995:
        q = [x + (y - x) * k for x, y in zip(qa, qb)]
    else:
        th = math.acos(min(1, d))
        sa, sb = math.sin((1 - k) * th) / math.sin(th), math.sin(k * th) / math.sin(th)
        q = [x * sa + y * sb for x, y in zip(qa, qb)]
    n = math.sqrt(sum(x * x for x in q)) or 1
    q = [x / n for x in q]
    return [a[i] + (b[i] - a[i]) * k for i in range(3)] + quat_mat(q)


def export_poses(path, key):
    """Body poses of every KeyframeSequence in a pack, as frames [[time, {part: cf12}]] with every body part
    filled in at every key (per-part tracks, slerped; Constant easing held; Cubic and the rest linear)."""
    inst = rbxbin.load(path)
    kids = {}
    for r, i in inst.items():
        kids.setdefault(i["parent"], []).append(r)
    out = []
    for r, i in inst.items():
        if i["ClassName"] != "KeyframeSequence":
            continue
        tracks = {}
        length = 0.0
        for k in kids.get(r, []):
            if inst[k]["ClassName"] != "Keyframe":
                continue
            t = float(inst[k]["props"].get("Time", 0) or 0)
            length = max(length, t)
            stack = list(kids.get(k, []))
            while stack:
                x = stack.pop()
                if inst[x]["ClassName"] != "Pose":
                    continue
                stack.extend(kids.get(x, []))
                pp = inst[x]["props"]
                n = inst[x]["Name"]
                cf = list(pp.get("CFrame") or IDENT)
                if n in POSE_PARTS and (float(pp.get("Weight", 1) or 0) > 0 or any(abs(a - b) > 1e-6 for a, b in zip(cf, IDENT))):
                    tracks.setdefault(n, []).append((t, cf, int(pp.get("EasingStyle", 0) or 0)))
        if not tracks:
            continue
        for n in tracks:
            tracks[n].sort(key=lambda e: e[0])
        times = sorted({e[0] for tr in tracks.values() for e in tr} | {0.0, length})
        # a Constant key holds its value until the next key of that part
        extra = set()
        for tr in tracks.values():
            for a, b in zip(tr, tr[1:]):
                if a[2] == 1 and b[0] - a[0] > 0.004:
                    extra.add(round(b[0] - 0.002, 4))
        times = sorted(set(times) | extra)

        def at(tr, t):
            if t <= tr[0][0]:
                return tr[0][1]
            for a, b in zip(tr, tr[1:]):
                if t <= b[0]:
                    if a[2] == 1 or b[0] <= a[0]:
                        return a[1] if t < b[0] else b[1]
                    return cf_lerp(a[1], b[1], (t - a[0]) / (b[0] - a[0]))
            return tr[-1][1]

        frames = [[r4(t), {n: [r4(v) for v in at(tr, t)] for n, tr in sorted(tracks.items())}] for t in times]
        parts = rbxbin.path(inst, r).split(".")
        model = parts[1] if len(parts) > 2 else parts[-1]
        out.append({"id": key + "_" + re.sub(r"[^a-z0-9]+", "_", model.lower()).strip("_"), "name": model, "anim": i["Name"],
                    "loop": bool(i["props"].get("Loop", True)), "length": r4(length), "frames": frames})
    out.sort(key=lambda e: e["name"])
    return out

def main():
    src = sys.argv[1]
    outdir = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "vfx")
    os.makedirs(outdir, exist_ok=True)
    files = []
    for root, _, fs in os.walk(src):
        for f in fs:
            if f.endswith((".rbxm", ".rbxl")):
                files.append(os.path.join(root, f))
    index = []
    for pat, key, title in PACKS:
        hit = [f for f in files if pat.lower() in os.path.basename(f).lower()]
        if not hit:
            print("missing pack:", pat)
            continue
        effects = import_pack(hit[0], key, title)
        fname = key + "_v" + str(VERSIONS.get(key, 1)) + ".json"
        with open(os.path.join(outdir, fname), "w") as fh:
            json.dump({"pack": title, "effects": effects}, fh, separators=(",", ":"))
        size = os.path.getsize(os.path.join(outdir, fname))
        print("%-14s %3d effects  %8d bytes" % (key, len(effects), size))
        for e in effects:
            index.append({"id": e["id"], "name": e["name"], "pack": title, "file": fname, "body": e["body"], "burst": e["burst"], "n": e["n"]})
    mike = [f for f in files if "mikes_auras" in os.path.basename(f).lower()]
    if mike:
        poses = export_poses(mike[0], "mike")
        with open(os.path.join(outdir, "mike_poses_v1.json"), "w") as fh:
            json.dump(poses, fh, separators=(",", ":"))
        print("poses         ", len(poses), ":", ", ".join(p["name"] for p in poses))
    lum = [f for f in [os.path.join(r, f) for r, _, fs in os.walk(src) for f in fs] if f.endswith(".rbxmx") and "luminos" in f.lower()]
    if lum:
        skies = import_luminos(lum[0])
        with open(os.path.join(outdir, "skies_v1.json"), "w") as fh:
            json.dump(skies, fh, separators=(",", ":"))
        print("skies         ", len(skies), "presets:", ", ".join(d["Name"] for d in skies))
    with open(os.path.join(outdir, INDEX_FILE), "w") as fh:
        json.dump(index, fh, separators=(",", ":"))
    print("index:", len(index), "effects")


if __name__ == "__main__":
    main()
