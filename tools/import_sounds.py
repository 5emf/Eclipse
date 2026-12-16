#!/usr/bin/env python3
"""Menu sound pack importer (run by .github/workflows/sounds.yml).

Drop audio files into assets/sounds/incoming/ and push. Each file is matched to one of Eclipse's
menu sounds by its name (Menu_Move, Menu_Select, Menu_Denied, Menu_Open, Menu_Close, Menu_Previous,
Menu_Next, Information; upload prefixes and other separators are fine), converted to .ogg with ffmpeg
(metadata dropped, at most MAX_SECONDS long) and written to assets/sounds/pack/<Name>_<sha8>.ogg.
assets/sounds/pack_v1.json lists the current file of every sound; Eclipse downloads it at start-up
and plays these for everyone (every style but Sword Art Online) unless a player has their own file
of that sound in Eclipse/sounds. A sound not in the drop keeps its previous file. The drop folder is
emptied (except .gitkeep) and assets/sounds/pack/import_log.txt says what happened.

Usage: python3 tools/import_sounds.py [--keep] [--root DIR]
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

NAMES = {  # kind -> file name used in Eclipse/sounds and in the pack
    "move": "Menu_Move", "select": "Menu_Select", "denied": "Menu_Denied", "open": "Menu_Open",
    "close": "Menu_Close", "prev": "Menu_Previous", "next": "Menu_Next", "info": "Information",
}
# words that pick a kind when the file name is not exact (checked in this order)
WORDS = [
    ("prev", ("previous", "prev", "back")), ("next", ("next", "forward")), ("denied", ("denied", "deny", "error", "buzz")),
    ("select", ("select", "confirm", "click")), ("move", ("move", "hover", "cursor")), ("open", ("open",)),
    ("close", ("close",)), ("info", ("information", "info", "notice", "notify", "notification")),
]
AUDIO = {".wav", ".mp3", ".ogg", ".flac", ".m4a", ".aac", ".opus", ".webm"}
MAX_INPUT = 20 * 1024 * 1024
MAX_SECONDS = 6
PACK_DIR = "assets/sounds/pack"
MANIFEST = "assets/sounds/pack_v1.json"
INCOMING = "assets/sounds/incoming"


def squash(s):
    return re.sub(r"[^a-z]", "", s.lower())


def kind_of(filename):
    """Which menu sound a dropped file is, from its name; None if it is not one."""
    stem, ext = os.path.splitext(os.path.basename(filename))
    if ext.lower() not in AUDIO:
        return None
    sq = squash(stem)
    for kind, name in NAMES.items():  # exact name, also after an upload prefix ("cdadd2d4-Menu_Move")
        n = squash(name)
        if sq == n or sq.endswith(n):
            return kind
    for kind, words in WORDS:
        if any(w in sq for w in words):
            return kind
    return None


def convert(src, dst):
    """ffmpeg to Ogg Vorbis, no metadata, at most MAX_SECONDS. Returns an error text or None."""
    cmd = ["ffmpeg", "-v", "error", "-y", "-i", src, "-map_metadata", "-1", "-vn", "-t", str(MAX_SECONDS),
           "-ac", "2", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "5", dst]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        return str(e)
    if r.returncode != 0 or not os.path.isfile(dst) or os.path.getsize(dst) < 200:
        return (r.stderr or "ffmpeg failed").strip().splitlines()[-1] if (r.stderr or "").strip() else "ffmpeg failed"
    return None


def load_manifest(root):
    try:
        with open(os.path.join(root, MANIFEST), encoding="utf-8") as f:
            data = json.load(f)
        sounds = data.get("sounds") if isinstance(data, dict) else None
        return {k: v for k, v in (sounds or {}).items() if k in NAMES and isinstance(v, dict) and isinstance(v.get("file"), str)}
    except (OSError, ValueError):
        return {}


def run(root=".", keep=False):
    incoming = os.path.join(root, INCOMING)
    pack = os.path.join(root, PACK_DIR)
    os.makedirs(incoming, exist_ok=True)
    os.makedirs(pack, exist_ok=True)
    sounds = load_manifest(root)
    log = []
    found = {}
    for dirpath, _, files in os.walk(incoming):
        for fn in sorted(files):
            if fn == ".gitkeep":
                continue
            path = os.path.join(dirpath, fn)
            kind = kind_of(fn)
            rel = os.path.relpath(path, incoming)
            if not kind:
                log.append(f"skipped {rel}: not one of {', '.join(NAMES.values())}")
                continue
            if os.path.islink(path) or os.path.getsize(path) > MAX_INPUT:
                log.append(f"skipped {rel}: link or larger than {MAX_INPUT // (1024 * 1024)} MB")
                continue
            if kind in found:
                log.append(f"{rel}: replaces {found[kind]} for {NAMES[kind]} (later name wins)")
            found[kind] = rel
    with tempfile.TemporaryDirectory() as tmp:
        for kind, rel in sorted(found.items()):
            out = os.path.join(tmp, kind + ".ogg")
            err = convert(os.path.join(incoming, rel), out)
            if err:
                log.append(f"failed {rel}: {err}")
                continue
            with open(out, "rb") as f:
                data = f.read()
            sha = hashlib.sha1(data).hexdigest()[:8]
            name = f"{NAMES[kind]}_{sha}.ogg"
            for old in os.listdir(pack):  # the previous file of this sound
                if re.fullmatch(re.escape(NAMES[kind]) + r"_[0-9a-f]{8}\.ogg", old) and old != name:
                    os.remove(os.path.join(pack, old))
            with open(os.path.join(pack, name), "wb") as f:
                f.write(data)
            sounds[kind] = {"file": f"{PACK_DIR}/{name}", "bytes": len(data), "from": os.path.basename(rel)}
            log.append(f"{NAMES[kind]}: {rel} -> {PACK_DIR}/{name} ({len(data)} bytes)")
    manifest = {"version": 1, "sounds": {k: sounds[k] for k in NAMES if k in sounds}}
    with open(os.path.join(root, MANIFEST), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    if not keep:
        for entry in os.listdir(incoming):
            if entry == ".gitkeep":
                continue
            p = os.path.join(incoming, entry)
            if os.path.isdir(p) and not os.path.islink(p):
                shutil.rmtree(p)
            else:
                os.remove(p)
    missing = [NAMES[k] for k in NAMES if k not in manifest["sounds"]]
    log.append("pack: " + ", ".join(NAMES[k] for k in NAMES if k in manifest["sounds"]) + (f"; still missing: {', '.join(missing)}" if missing else ""))
    with open(os.path.join(pack, "import_log.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(log) + "\n")
    return manifest, log


if __name__ == "__main__":
    args = sys.argv[1:]
    root = "."
    if "--root" in args:
        root = args[args.index("--root") + 1]
    _, lines = run(root, keep="--keep" in args)
    print("\n".join(lines))
