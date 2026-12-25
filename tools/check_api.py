#!/usr/bin/env python3
"""Checks every property Eclipse.lua sets with make("Class", { ... }) against Roblox's real API.

    python3 tools/check_api.py [Eclipse.lua]
    python3 tools/check_api.py --update <folder of the npm package @rbxts/types>   (rewrites tools/roblox_api.json)

roblox_api.json = { class: { "base": parent class, "props": [...] } } for the classes the script makes, read from
@rbxts/types (MIT), whose typings are generated from Roblox's API dump. Build 326 set BillboardGui.ZIndexOffset, which
does not exist, and the mic icons failed on every frame.
"""
import json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "roblox_api.json")


def makes(src):
    """(line, class, [property names]) of each make("Class", { ... }) with a literal table."""
    for m in re.finditer(r'\bmake\(\s*"(\w+)"\s*,\s*\{', src):
        i, depth, keys, expect = m.end(), 1, [], True
        while depth and i < len(src):
            c = src[i]
            if src.startswith("--", i):
                i = src.find("\n", i); i = len(src) if i < 0 else i; continue
            if c in "\"'":
                j = i + 1
                while src[j] != c: j += 2 if src[j] == "\\" else 1
                i = j + 1; expect = False; continue
            k = re.compile(r"([A-Za-z_]\w*)\s*=(?!=)").match(src, i) if depth == 1 and expect else None
            if k: keys.append(k.group(1)); i = k.end(); expect = False; continue
            if c in "{([": depth += 1
            elif c in "})]": depth -= 1
            elif c in ",;" and depth == 1: expect = True
            elif not c.isspace(): expect = False
            if re.match(r"[A-Za-z_]", c):
                w = re.compile(r"\w+").match(src, i); 
                if w.group() == "function": depth += 1
                elif w.group() == "end": depth -= 1
                elif w.group() in ("if", "do"): depth += 1
                i = w.end(); continue
            i += 1
        yield src.count("\n", 0, m.start()) + 1, m.group(1), keys


def update(folder, src):
    api = {}
    gen = os.path.join(folder, "include", "generated")
    for f in sorted(os.listdir(gen)):
        text = open(os.path.join(gen, f), encoding="utf-8").read()
        for m in re.finditer(r"^interface (\w+)(?: extends ([\w, ]+))? \{\n(.*?)^\}", text, re.S | re.M):
            e = api.setdefault(m.group(1), {"base": None, "props": set()})
            if m.group(2): e["base"] = m.group(2).split(",")[0].strip()
            body = re.sub(r"/\*\*.*?\*/", "", m.group(3), flags=re.S)
            e["props"] |= set(re.findall(r"^\s+(?:set )?(\w+)(?:\(\w+: [^)]*\))?: ", body, re.M))  # not readonly, not getter-only
    want, out = {c for _, c, _ in makes(src)}, {}
    while want:
        c = want.pop()
        if c in api and c not in out:
            out[c] = {"base": api[c]["base"], "props": sorted(p for p in api[c]["props"] if not p.startswith("_"))}
            if api[c]["base"]: want.add(api[c]["base"])
    json.dump(out, open(DATA, "w"), indent=0, sort_keys=True)
    print(len(out), "classes written")


def main():
    args = sys.argv[1:]
    script = os.path.join(HERE, "..", "Eclipse.lua")
    if args[:1] == ["--update"]:
        return update(args[1], open(script, encoding="utf-8").read())
    src, api = open(args[0] if args else script, encoding="utf-8").read(), json.load(open(DATA))
    bad = n = 0
    for line, cls, keys in makes(src):
        if cls not in api:
            print(f"line {line}: unknown class {cls}"); bad += 1; continue
        props, c = {"Parent", "Name", "Archivable"}, cls
        while c in api: props |= set(api[c]["props"]); c = api[c]["base"]
        n += len(keys)
        for k in keys:
            if k not in props: print(f"line {line}: {cls} has no property {k}"); bad += 1
    print(f"{n} properties checked, {bad} problem(s)")
    sys.exit(1 if bad else 0)


main()
