"""Turns whatever was dropped into anims/incoming/ into Preloaded-tab animations.

Drop an unzipped folder of animations (any folders inside, any names) or .zip files into
anims/incoming/ and push: the "Import animations" workflow runs this, then commits the result.
Run it by hand the same way:  python3 tools/import_anims.py [--keep]

What it reads (by content, not by name):
  * keyframe tables in Lua: `return { ["Name"] = { {Time = .., Data = { ["Part"] = CFrame.new(..) }}, ... } }`
    (also without the name wrapper), in .lua / .dat / .txt files
  * recorder JSON: `[{"t": time, "d": {"Part": [12 numbers]}}, ...]`
Anything else (saved settings, caches, pictures, other formats) is skipped and listed in the log.

What it writes:
  * anims/<Name>.lua in one compact form (4 decimals) that the reanim engine plays
  * anims/index_v1.json (via make_anim_index), the list the Preloaded tab loads
  * anims/import_log.txt: what was imported, replaced and skipped, and why
The same animation in several files (Foo.lua, custom_Foo.dat, custom_Foo.json) is imported once
(.lua first, then .dat, then .json). An animation with the name of one already in anims/ replaces it.
anims/incoming/ is emptied afterwards unless --keep is given.
"""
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


def parse_json(text):
    """Keyframes from recorder JSON ([{t, d}]), or None."""
    try:
        d = json.loads(text)
    except ValueError:
        return None
    if not (isinstance(d, list) and d and isinstance(d[0], dict) and "d" in d[0] and "t" in d[0]):
        return None
    frames = []
    for f in d:
        if not isinstance(f, dict) or not isinstance(f.get("d"), dict):
            continue
        data = [(k, v) for k, v in f["d"].items() if isinstance(v, list) and len(v) in (3, 12)]
        try:
            t = float(f["t"])
        except (TypeError, ValueError):
            continue
        if data:
            frames.append((t, data))
    return frames


def lua_name(text):
    m = re.search(r'return\s*\{\s*\[\s*"((?:[^"\\]|\\.)*)"\s*\]\s*=', text)
    return m.group(1) if m else None


def keyframes(path, text):
    """(frames, why_not) for one file."""
    ext = os.path.splitext(path)[1].lower()
    frames = parse_json(text) if ext == ".json" else parse_lua(text)
    if frames is None and ext != ".json":
        frames = parse_json(text)
    if frames is None:
        return None, "not a keyframe animation"
    if len(frames) < 2:
        return None, "fewer than two keyframes"
    return sorted(frames, key=lambda f: f[0]), None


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


def run(incoming=INCOMING, anims=ANIMS, keep=False):
    log = []
    if not os.path.isdir(incoming):
        return 0, ["nothing in anims/incoming"]
    unpack_zips(incoming, log)
    chosen = {}  # base -> (priority, path)
    for dirpath, _, files in os.walk(incoming):
        for f in files:
            path = os.path.join(dirpath, f)
            ext = os.path.splitext(f)[1].lower()
            if f.startswith(".") or ext not in PRIORITY:
                if not f.lower().endswith(".zip") and not f.startswith("."):
                    log.append("skipped " + os.path.relpath(path, incoming) + ": not .lua / .dat / .txt / .json")
                continue
            b = base_name(f)
            if not b:
                continue
            pr = PRIORITY[ext]
            if b not in chosen or pr < chosen[b][0]:
                chosen[b] = (pr, path)
    imported = replaced = 0
    tried = set()
    for b, (_, path) in sorted(chosen.items()):
        rel = os.path.relpath(path, incoming)
        try:
            text = open(path, encoding="utf-8", errors="replace").read()
        except OSError as e:
            log.append("skipped " + rel + ": " + str(e))
            continue
        frames, why = keyframes(path, text)
        if not frames:
            # the preferred file was not an animation (a settings file named like one): try the others
            for dirpath, _, files in os.walk(incoming):
                for f in files:
                    p2 = os.path.join(dirpath, f)
                    if p2 != path and base_name(f) == b and os.path.splitext(f)[1].lower() in PRIORITY:
                        t2 = open(p2, encoding="utf-8", errors="replace").read()
                        frames, why2 = keyframes(p2, t2)
                        if frames:
                            path, rel = p2, os.path.relpath(p2, incoming)
                            break
                if frames:
                    break
        if not frames:
            log.append("skipped " + rel + ": " + why)
            continue
        label = pretty(b)
        name = file_name(label)
        if name in tried:
            log.append("skipped " + rel + ": same name as another file in this drop (" + name + ")")
            continue
        tried.add(name)
        target = os.path.join(anims, name)
        if os.path.exists(target):
            replaced += 1
            log.append("replaced " + name + " <- " + rel)
        else:
            log.append("imported " + name + " <- " + rel + " (" + str(len(frames)) + " keyframes)")
        with open(target, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(render(label, frames))
        imported += 1
    if not keep:
        for entry in os.listdir(incoming):
            p = os.path.join(incoming, entry)
            if entry == ".gitkeep":
                continue
            shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
    log.insert(0, "%d animation(s) written (%d replaced)" % (imported, replaced))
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
