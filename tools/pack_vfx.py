"""Embed trusted Studio exports from assets/serialized_vfx/<id>.b64 in Eclipse.lua."""
from pathlib import Path
import argparse
import base64
import re

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--check", action="store_true")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
script = root / "Eclipse.lua"
source = script.read_text()
begin = "        -- BEGIN STUDIO VFX\n"
end = "        -- END STUDIO VFX"
head, rest = source.split(begin)
_, tail = rest.split(end)
rows = []
for path in sorted((root / "assets/serialized_vfx").glob("*.b64")):
    encoded = "".join(path.read_text().split())
    if not re.fullmatch("[a-z0-9_]+", path.stem) or not encoded:
        raise ValueError(path)
    data = base64.b64decode(encoded, validate=True)
    if base64.b64encode(data).decode() != encoded:
        raise ValueError(path)
    rows.append(f'        ["{path.stem}"] = "{encoded}",\n')
packed = head + begin + "".join(rows) + end + tail
if args.check:
    if packed != source:
        raise SystemExit("Run tools/pack_vfx.py to sync Studio exports")
else:
    script.write_text(packed)
