"""Regenerate the embedded Exclusive aura data, or verify with --check."""
import argparse
import base64
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
script = root / "Eclipse.lua"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--check", action="store_true")
args = parser.parse_args()
src = script.read_text()
begin = "    -- BEGIN EXCLUSIVE BASE64\n"
end = "    -- END EXCLUSIVE BASE64"
head, rest = src.split(begin)
old, tail = rest.split(end)
lines = []
for name in ("the_strongest", "rose_inferno"):
    data = json.loads((root / "assets/exclusive" / (name + ".json")).read_text())
    assert data["id"] == name and data["version"] == 1 and data["period"] > 0
    raw = json.dumps(data, separators=(",", ":"), allow_nan=False).encode()
    encoded = base64.b64encode(raw).decode()
    lines.append(f'        {name} = "{encoded}",\n')
packed = "".join(lines)
result = head + begin + packed + end + tail

import hashlib
import struct
begin = "    -- BEGIN EXCLUSIVE PNG\n"
end = "    -- END EXCLUSIVE PNG"
head, rest = result.split(begin)
_, tail = rest.split(end)
lines = []
for name in ("red", "blue", "violet", "rose"):
    png = (root / "assets/exclusive" / (name + ".png")).read_bytes()
    w, h = struct.unpack(">II", png[16:24])
    assert w == h and w <= 1024 and w % 4 == 0
    tag = hashlib.sha256(png).hexdigest()[:12]
    data = base64.b64encode(png).decode()
    lines.append(f'        {name} = {{cell={w//4},bytes={len(png)},file="{name}-{tag}",data="{data}"}},\n')
result = head + begin + "".join(lines) + end + tail
if args.check:
    if result != src:
        raise SystemExit("Embedded aura data needs regeneration")
else:
    script.write_text(result)
