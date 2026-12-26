"""Lists the preloaded reanimation files in anims/ for the Reanimation window's Preloaded tab.

Put the animation files (keyframe .lua files like the recorder saves, or recorder .json) in anims/,
then run:  python3 tools/make_anim_index.py
It writes anims/index_v1.json = [{name, file, bytes}], name = the file name without its extension.
The script downloads a file the first time it is played and keeps it while its size matches.
"""
import json
import os
import re

DIR = os.path.join(os.path.dirname(__file__), "..", "anims")
SAFE = re.compile(r"^[\w\s\-.()]+\.\w+$")


def main():
    out = []
    for f in sorted(os.listdir(DIR), key=str.lower):
        path = os.path.join(DIR, f)
        if f.startswith("index_") or f == "import_log.txt" or not os.path.isfile(path):
            continue
        if not f.lower().endswith((".lua", ".json", ".txt")):
            continue
        if not SAFE.match(f) or ".." in f:
            print("skipped (rename it: letters, digits, spaces, - _ . ( ) only):", f)
            continue
        out.append({"name": os.path.splitext(f)[0].replace("_", " ")[:60], "file": f, "bytes": os.path.getsize(path)})
    with open(os.path.join(DIR, "index_v1.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(out, fh, indent=1, ensure_ascii=False)
        fh.write("\n")
    print(len(out), "animations listed")


if __name__ == "__main__":
    main()
