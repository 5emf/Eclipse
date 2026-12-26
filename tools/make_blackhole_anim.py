"""Shrink the owner's "Swallowed by a black hole" keyframe file for the black hole cutscene.

python3 tools/make_blackhole_anim.py <BlackHole.lua>  ->  assets/blackhole/Swallowed_v1.lua
Same layout (Eclipse reads it as text with I.parseKeyframes, nothing in it is run): numbers to 5
decimals without trailing zeros, identity poses as CFrame.new(). Prints the size and the frame count."""
import re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
src = Path(sys.argv[1]).read_text()
name = re.search(r'return\s*{\s*\[\s*"([^"]*)"', src).group(1)
IDENT = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]

def num(v):
    s = ("%.5f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s

out = ['return {', '  ["%s"] = {' % name]
frames = re.findall(r'\{Time\s*=\s*([0-9.]+)\s*,\s*Data\s*=\s*(\{.*?\n\s*\})\}', src, re.S)
for t, body in frames:
    parts = []
    for part, args in re.findall(r'\["([^"]+)"\]\s*=\s*CFrame\.new\(([^)]*)\)', body):
        n = [float(x) for x in args.split(",")]
        if len(n) == 12 and all(abs(a - b) < 5e-6 for a, b in zip(n, IDENT)):
            parts.append('["%s"]=CFrame.new()' % part)
        else:
            parts.append('["%s"]=CFrame.new(%s)' % (part, ",".join(num(v) for v in n)))
    out.append('    {Time = %s, Data = {%s}},' % (num(float(t)), ", ".join(parts)))
out += ['  }', '}', '']
dst = ROOT / "assets/blackhole/Swallowed_v1.lua"
dst.write_text("\n".join(out))
print(dst.name, len("\n".join(out)), "bytes,", len(frames), "keyframes, last", frames[-1][0])
