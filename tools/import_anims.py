"""Turns whatever was dropped into anims/incoming/ into Preloaded-tab animations.

Drop an unzipped folder of animations (any folders inside, any names) or .zip files into
anims/incoming/ and push: the "Import animations" workflow runs this, then commits the result.
Run it by hand the same way:  python3 tools/import_anims.py [--keep]

What it reads (by content, not by name):
  * keyframe tables in Lua: `return { ["Name"] = { {Time = .., Data = { ["Part"] = CFrame.new(..) }}, ... } }`
    (also without the name wrapper), in .lua / .dat / .txt files
  * keyframes in JSON, wherever they sit in the file (a whole file, or lists under keys of a bigger
    JSON, each its own animation named after its key): a list of `{t | Time | time, d | Data | data |
    Poses | poses}` frames whose parts are 12 or 3 numbers, `{"CFrame": {"Orientation": [rx, ry, rz]
    (radians), "Position": [x, y, z]}}` (or Orientation / Position without the CFrame level) or a
    "CFrame.new(...)" string; also in .dat / .txt files whose text is JSON
  * recordings split over several files: a `{"type": "recorded_cache", "stamp", "parts": [...]}`
    manifest's part files (each a frame list) are joined in order into one animation, "Recorded <stamp>"
Anything else (saved settings, caches, pictures, other formats) is skipped and listed in the log.

What it writes:
  * anims/<Name>.lua in one compact form (4 decimals) that the reanim engine plays
  * anims/index_v1.json (via make_anim_index), the list the Preloaded tab loads
  * anims/import_log.txt: what was imported, replaced and skipped, and why
Several files with the same name (Foo.lua, custom_Foo.dat, custom_Foo.json): files with exactly the same
keyframes are imported once; different ones are all kept and numbered: Foo, Foo 2, Foo 3 ... (.lua first,
then .dat, .txt, .json, then by path). An animation with the name of one already in anims/ replaces it.
anims/incoming/ is emptied afterwards unless --keep is given.
"""
import hashlib
import io
import json
import os
import re
import shutil
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ANIMS = os.path.join(ROOT, "anims")
INCOMING = os.path.join(ANIMS, "incoming")
NUM = r"-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?"
PRIORITY = {".lua": 0, ".dat": 1, ".txt": 2, ".json": 3}
MAX_ZIP_TOTAL = 4 * 1024 ** 3  # refuse zips that would unpack past 4 GB


# ------------------------------------------------------------------ pure helpers
def fmt(v):
    v = round(float(v), 4)
    if v == 0:
        return "0"
    s = ("%.4f" % v).rstrip("0").rstrip(".")
    if s.startswith("-0."):
        return "-" + s[2:]
    if s.startswith("0."):
        return s[1:]
    return s


def base_name(path):
    """'Unicorns Workspace/custom_Beat_It.dat' -> 'beat_it' (the key that finds the same animation)."""
    b = os.path.splitext(os.path.basename(path))[0]
    b = re.sub(r"^custom_", "", b, flags=re.I)
    return re.sub(r"[\s_]+", "_", b.strip(" _")).lower()


def pretty(b):
    return " ".join(w[:1].upper() + w[1:] for w in re.split(r"[_\s]+", b.strip("_ ")) if w)


def file_name(label):
    return re.sub(r"[^A-Za-z0-9]+", "_", label).strip("_") + ".lua"


def parse_lua(text):
    """Keyframes from a Lua keyframe table, or None. Returns [(time, [(part, [numbers])])]."""
    if "CFrame.new" not in text or not re.search(r"\bTime\s*=", text):
        return None
    starts = [(m.start(), m.group(1)) for m in re.finditer(r"\bTime\s*=\s*(" + NUM + ")", text)]
    frames = []
    for i, (pos, t) in enumerate(starts):
        end = starts[i + 1][0] if i + 1 < len(starts) else len(text)
        data = []
        for pm in re.finditer(r'\[\s*"((?:[^"\\]|\\.)*)"\s*\]\s*=\s*CFrame\.new\(([^)]*)\)', text[pos:end]):
            nums = re.findall(NUM, pm.group(2))
            if len(nums) in (0, 3, 12):
                data.append((pm.group(1), nums))
        if data:
            frames.append((float(t), data))
    return frames


TIME_KEYS = ("t", "Time", "time")
DATA_KEYS = ("d", "Data", "data", "Poses", "poses")


def from_orientation(rx, ry, rz):
    """Roblox CFrame.fromOrientation (= fromEulerAnglesYXZ, radians): the 9 rotation numbers, R = Ry * Rx * Rz."""
    import math
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    return [cy * cz + sy * sx * sz, -cy * sz + sy * sx * cz, sy * cx,
            cx * sz, cx * cz, -sx,
            -sy * cz + cy * sx * sz, sy * sz + cy * sx * cz, cy * cx]


def part_numbers(v):
    """A part's pose in any of the JSON shapes -> 0 / 3 / 12 numbers, or None."""
    if isinstance(v, list) and len(v) in (3, 12) and all(isinstance(x, (int, float)) for x in v):
        return v
    if isinstance(v, str) and "CFrame.new" in v:
        nums = re.findall(NUM, v[v.index("CFrame.new"):])
        return nums if len(nums) in (0, 3, 12) else None
    if isinstance(v, dict):
        c = v.get("CFrame", v)
        if isinstance(c, (list, str)):
            return part_numbers(c)
        if isinstance(c, dict) and ("Orientation" in c or "Position" in c):
            o, pos = c.get("Orientation") or [0, 0, 0], c.get("Position") or [0, 0, 0]
            try:
                return [float(x) for x in pos[:3]] + from_orientation(*(float(x) for x in o[:3]))
            except (TypeError, ValueError):
                return None
    return None


def frame_list(x):
    """A JSON list of frames -> [(time, [(part, numbers)])], or None when it is not one."""
    if not (isinstance(x, list) and x and isinstance(x[0], dict)):
        return None
    tk = next((k for k in TIME_KEYS if k in x[0]), None)
    dk = next((k for k in DATA_KEYS if k in x[0]), None)
    if tk is None or dk is None:
        return None
    frames = []
    for f in x:
        if not isinstance(f, dict) or not isinstance(f.get(dk), dict):
            continue
        try:
            t = float(f[tk])
        except (TypeError, ValueError, KeyError):
            continue
        data = []
        for k, v in f[dk].items():
            n = part_numbers(v)
            if n is not None:
                data.append((k, n))
        if data:
            frames.append((t, data))
    return frames


def json_animations(obj, name=None, depth=0, out=None):
    """Every frame list anywhere in a JSON value -> [(name or None, frames)] (name = the key it sat under)."""
    out = [] if out is None else out
    if depth > 8:
        return out
    fl = frame_list(obj)
    if fl is not None:
        out.append((name, fl))
    elif isinstance(obj, dict):
        for k, v in obj.items():
            json_animations(v, str(k), depth + 1, out)
    elif isinstance(obj, list):
        for i, v in enumerate(obj[:5000]):
            if isinstance(v, (dict, list)):
                json_animations(v, name, depth + 1, out)
    return out


def parse_json(text):
    """Keyframes from a JSON file holding ONE animation (the whole file a frame list), or None."""
    try:
        d = json.loads(text)
    except ValueError:
        return None
    return frame_list(d)


def lua_name(text):
    m = re.search(r'return\s*\{\s*\[\s*"((?:[^"\\]|\\.)*)"\s*\]\s*=', text)
    return m.group(1) if m else None


def animations(path, text):
    """([(name or None, frames)], why_not) for one file: one animation for Lua / a frame-list JSON, or
    every frame list hidden inside a bigger JSON (each named after its key)."""
    ext = os.path.splitext(path)[1].lower()
    found = []
    if ext != ".json":
        fr = parse_lua(text)
        if fr:
            found = [(None, fr)]
    if not found:
        try:
            found = json_animations(json.loads(text))
        except ValueError:
            found = []
    good = [(n, sorted(f, key=lambda x: x[0])) for n, f in found if len(f) >= 2]
    if not good:
        return None, ("fewer than two keyframes" if found else "not a keyframe animation")
    return good, None


def keyframes(path, text):
    """(frames, why_not) for one file (its first animation)."""
    anims, why = animations(path, text)
    return (anims[0][1], None) if anims else (None, why)


def render(label, frames):
    out = ['return{["' + label.replace('"', "") + '"]={']
    for t, data in frames:
        parts = []
        for p, n in data:
            cf = "CFrame.new(" + ",".join(fmt(x) for x in n) + ")" if n else "CFrame.new()"
            parts.append('["' + p.replace('"', "") + '"]=' + cf)
        out.append("{Time=" + fmt(t) + ",Data={" + ",".join(parts) + "}},")
    out.append("}}")
    return "\n".join(out) + "\n"


# ------------------------------------------------------------------ the import
def unpack_zips(folder, log):
    for dirpath, _, files in os.walk(folder):
        for f in files:
            if not f.lower().endswith(".zip"):
                continue
            path = os.path.join(dirpath, f)
            try:
                with zipfile.ZipFile(path) as z:
                    if sum(i.file_size for i in z.infolist()) > MAX_ZIP_TOTAL:
                        log.append("skipped " + f + ": unpacks past 4 GB")
                        continue
                    dest = os.path.join(dirpath, os.path.splitext(f)[0] + "_unzipped")
                    for info in z.infolist():
                        target = os.path.normpath(os.path.join(dest, info.filename))
                        if not target.startswith(os.path.normpath(dest) + os.sep):
                            continue  # a path that leaves the folder
                        if info.is_dir():
                            os.makedirs(target, exist_ok=True)
                        else:
                            os.makedirs(os.path.dirname(target), exist_ok=True)
                            with z.open(info) as s, open(target, "wb") as d:
                                shutil.copyfileobj(s, d)
                log.append("unpacked " + f)
            except zipfile.BadZipFile:
                log.append("skipped " + f + ": not a readable zip")


def body(frames):
    """The rendered keyframes without the name (two files with the same body are the same animation)."""
    return render("", frames).split("\n", 1)[1]


def recordings(incoming, log):
    """Split recordings: manifest -> (name, frames joined from its parts in order); the part files used."""
    out, used = [], set()
    for dirpath, _, files in os.walk(incoming):
        for f in files:
            if not f.lower().endswith(".json"):
                continue
            path = os.path.join(dirpath, f)
            try:
                m = json.load(open(path, encoding="utf-8", errors="replace"))
            except ValueError:
                continue
            if not (isinstance(m, dict) and isinstance(m.get("parts"), list) and m["parts"]):
                continue
            frames, missing = [], []
            for part in m["parts"]:
                pp = os.path.join(dirpath, os.path.basename(str(part).replace("\\", "/")))
                try:
                    fl = frame_list(json.load(open(pp, encoding="utf-8", errors="replace")))
                except (OSError, ValueError):
                    fl = None
                if fl is None:
                    missing.append(os.path.basename(str(part)))
                    continue
                frames.extend(fl)
                used.add(os.path.normpath(pp))
            used.add(os.path.normpath(path))
            if len(frames) < 2:
                log.append("skipped " + os.path.relpath(path, incoming) + ": recording parts not found " + ", ".join(missing))
                continue
            stamp = str(m.get("stamp") or os.path.splitext(f)[0])
            out.append(("recorded_" + stamp, frames, os.path.relpath(path, incoming), len(m["parts"]) - len(missing)))
            if missing:
                log.append("note " + os.path.relpath(path, incoming) + ": missing parts " + ", ".join(missing))
    return out, used


def run(incoming=INCOMING, anims=ANIMS, keep=False):
    log = []
    if not os.path.isdir(incoming):
        return 0, ["nothing in anims/incoming"]
    unpack_zips(incoming, log)
    recs, used = recordings(incoming, log)
    # every animation found, grouped by name: base -> [(priority, rel, fingerprint, load)]. Only a
    # fingerprint of each is kept (a drop can hold gigabytes of keyframes); load() reads it again to write it.
    groups = {}

    def fingerprint(frames):
        return hashlib.sha1(body(frames).encode("utf-8")).hexdigest()

    for name, frames, rel, n in recs:
        frames = sorted(frames, key=lambda x: x[0])
        groups.setdefault(base_name(name), []).append((-1, rel + " (" + str(n) + " parts joined)", fingerprint(frames), (lambda fr=frames: fr)))
    for dirpath, _, files in os.walk(incoming):
        for f in sorted(files):
            path = os.path.join(dirpath, f)
            rel = os.path.relpath(path, incoming)
            ext = os.path.splitext(f)[1].lower()
            if f.startswith(".") or ext not in PRIORITY:
                if not f.lower().endswith(".zip") and not f.startswith("."):
                    log.append("skipped " + rel + ": not .lua / .dat / .txt / .json")
                continue
            if os.path.normpath(path) in used:
                continue
            try:
                text = open(path, encoding="utf-8", errors="replace").read()
            except OSError as e:
                log.append("skipped " + rel + ": " + str(e))
                continue
            found, why = animations(path, text)
            if not found:
                log.append("skipped " + rel + ": " + why)
                continue
            for i, (inner, frames) in enumerate(found):
                b = base_name(inner if (inner and len(found) > 1) else f)
                if b:
                    def load(p=path, i=i):
                        return animations(p, open(p, encoding="utf-8", errors="replace").read())[0][i][1]
                    groups.setdefault(b, []).append((PRIORITY[ext], rel + (" [" + inner + "]" if inner and len(found) > 1 else ""), fingerprint(frames), load))
            found = text = None
    imported = replaced = same = 0
    tried = set()
    for b in sorted(groups):
        seen = {}
        k = 0
        for _, rel, key, load in sorted(groups[b], key=lambda e: (e[0], e[1].lower())):
            if key in seen:
                same += 1
                log.append("same " + rel + ": same keyframes as " + seen[key])
                continue
            k += 1
            label = pretty(b) + ("" if k == 1 else " " + str(k))
            name = file_name(label)
            while name in tried:  # a numbered name that is also a real name ("Foo 2" next to "Foo_2")
                k += 1
                label = pretty(b) + " " + str(k)
                name = file_name(label)
            tried.add(name)
            seen[key] = name
            target = os.path.join(anims, name)
            frames = load()
            if os.path.exists(target):
                replaced += 1
                log.append("replaced " + name + " <- " + rel)
            else:
                log.append("imported " + name + " <- " + rel + " (" + str(len(frames)) + " keyframes)")
            with open(target, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(render(label, frames))
            frames = None
            imported += 1
    if not keep:
        for entry in os.listdir(incoming):
            p = os.path.join(incoming, entry)
            if entry == ".gitkeep":
                continue
            shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
    log.insert(0, "%d animation(s) written (%d replaced, %d exact copies left out)" % (imported, replaced, same))
    return imported, log


def main():
    keep = "--keep" in sys.argv
    n, log = run(keep=keep)
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import make_anim_index
    make_anim_index.main()
    with open(os.path.join(ANIMS, "import_log.txt"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(log) + "\n")
    print("\n".join(log[:40]))
    if len(log) > 40:
        print("... (%d more lines in anims/import_log.txt)" % (len(log) - 40))


if __name__ == "__main__":
    main()
