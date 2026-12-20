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
if args.check:
    if packed != old:
        raise SystemExit("Embedded aura data needs regeneration")
else:
    script.write_text(head + begin + packed + end + tail)
