"""Build the server allowlist and offline value priors from Eclipse's shipped libraries."""
import json, math
from pathlib import Path
here = Path(__file__).resolve().parent
def read(path):
    return json.loads((here.parent / "assets" / path).read_text())
library = read("auras/previews_v2.json")
rows = {}
def add(item, kind, restricted=False):
    key = item["id"]
    odds = int(item.get("odds") or 0)
    base = round(100 * (1 + math.log10(max(1, odds)))**2) if odds else (6000 if restricted else 100)
    rows[key] = dict(name=item["name"], base=base, owner=restricted, odds=odds if kind=="model" and not restricted else 0)
for item in library["builtin"]: add(item, "builtin")
for item in read("auras/rolls.json"): add(item, "model", bool(item.get("ownerOnly")))
for item in library["rarity"] + library["special"] + [{"id":"reaper","name":"Reaper"}]: add(item, "special", True)
for item in read("vfx/index_v2.json"): add(dict(id="vfx_"+item["id"],name=item["name"]), "vfx")
(here / "catalog.json").write_text(json.dumps(rows,indent=2,sort_keys=True)+"\n")
