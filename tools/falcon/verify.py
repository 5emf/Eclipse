"""Check the committed GLB against Eclipse without regenerating either file."""
import base64
import hashlib
import json
import re
from pathlib import Path
import struct

root = Path(__file__).resolve().parents[2]
raw = (root / "docs/space/Falcon.glb").read_bytes()
script = (root / "Eclipse.lua").read_text()
encoded = script.split("local FALCON_BLOCKS = {",1)[1].split("} -- end Falcon blocks",1)[0]
blocks = [base64.b64decode("".join(chunk.split()), validate=True)
          for chunk in re.findall(r"\[=\[(.*?)\]=\]",encoded,re.S)]
assert all(len(block)<24576 for block in blocks)
magic, version, length, size, chunk = struct.unpack_from("<4sIII4s", raw)
assert (magic, version, length, chunk) == (b"glTF", 2, len(raw), b"JSON")
doc = json.loads(raw[20:20+size])
binary = raw[28+size:]
assert len(binary) == doc["buffers"][0]["byteLength"]
assert binary[:4] == b"FLC2"
assert all(v["byteOffset"] + v["byteLength"] <= len(binary) for v in doc["bufferViews"])
assert len(doc["images"]) == 7
assert b"".join(blocks[:-7]) == binary[:doc["bufferViews"][0]["byteLength"]]
for block,image in zip(blocks[-7:],doc["images"]):
    view=doc["bufferViews"][image["bufferView"]]
    assert block==binary[view["byteOffset"]:view["byteOffset"]+view["byteLength"]]
    off = doc["bufferViews"][image["bufferView"]]["byteOffset"]
    assert binary[off:off+8] == b"\x89PNG\r\n\x1a\n"
assert {doc["nodes"][c["target"]["node"]]["name"] for c in doc["animations"][0]["channels"]} == {
    "Hatch port", "Hatch starboard"}
print("Assembly and PNG blocks match raw GLB", hashlib.sha256(raw).hexdigest())
