"""Generate mobile receiver packs from the same model export used for the editor."""
from pathlib import Path
import hashlib
import json
import re

root = Path(__file__).resolve().parents[1]
models = json.loads((root / 'assets/auras/previews_v2.json').read_text())['models']
groups = []
for model in models:
    key = model['id']
    assert re.fullmatch('[a-z0-9_]+', key) and model['fx']['parts']
    if not groups or len(json.dumps(groups[-1])) > 95000:
        groups.append({})
    groups[-1][key] = model['fx']
assert sum(map(len, groups)) == len({m['id'] for m in models}) == len(models)
rows = []
for effects in groups:
    blob = json.dumps(effects, separators=(',', ':'), allow_nan=False).encode()
    name = 'peer_' + hashlib.sha256(blob).hexdigest()[:12] + '.json'
    (root / 'assets/vfx' / name).write_bytes(blob)
    rows.append('        ["' + name + '"] = "' + ' '.join(effects) + '",')
script = root / 'Eclipse.lua'
text = script.read_text()
a = text.index('    -- BEGIN PEER FX\n') + len('    -- BEGIN PEER FX\n')
b = text.index('    -- END PEER FX', a)
script.write_text(text[:a] + '\n'.join(rows) + '\n' + text[b:])
print(f'{len(models)} peer models in {len(groups)} files')
