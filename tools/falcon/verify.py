"""Check the committed GLB against Eclipse without regenerating either file."""
import base64
import hashlib
import json
from pathlib import Path
import struct

root = Path(__file__).resolve().parents[2]
raw = (root / "docs/space/Falcon.glb").read_bytes()
script = (root / "Eclipse.lua").read_text()
encoded = script.split("local FALCON_GLB = [=[", 1)[1].split("]=]", 1)[0]
assert base64.b64decode("".join(encoded.split()), validate=True) == raw
magic, version, length, size, chunk = struct.unpack_from("<4sIII4s", raw)
assert (magic, version, length, chunk) == (b"glTF", 2, len(raw), b"JSON")
doc = json.loads(raw[20:20+size])
binary = raw[28+size:]
assert len(binary) == doc["buffers"][0]["byteLength"]
assert binary[:4] == b"FLC2"
assert all(v["byteOffset"] + v["byteLength"] <= len(binary) for v in doc["bufferViews"])
assert len(doc["images"]) == 7
for image in doc["images"]:
    off = doc["bufferViews"][image["bufferView"]]["byteOffset"]
    assert binary[off:off+8] == b"\x89PNG\r\n\x1a\n"
assert {doc["nodes"][c["target"]["node"]]["name"] for c in doc["animations"][0]["channels"]} == {
    "Hatch port", "Hatch starboard"}
print("Embedded GLB matches raw model", hashlib.sha256(raw).hexdigest())
