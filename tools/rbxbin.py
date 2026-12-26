"""Minimal reader for Roblox binary models / places (.rbxm / .rbxl): instances, names, parents and
their string / bool / number / enum / reference / sequence / colour / vector / CFrame properties
(unknown property types are skipped), plus `attributes()` for AttributesSerialize blobs.
Needs `pip install lz4 zstandard`. Used by tools/vfx_import.py."""
import struct, sys
import lz4.block, zstandard


# Roblox's 24 axis-aligned rotations by id (row-major R00..R22), from the binary format spec
_ROWS = {
    0x02: (1, 0, 0, 0, 1, 0, 0, 0, 1), 0x03: (1, 0, 0, 0, 0, -1, 0, 1, 0), 0x05: (1, 0, 0, 0, -1, 0, 0, 0, -1),
    0x06: (1, 0, 0, 0, 0, 1, 0, -1, 0), 0x07: (0, 1, 0, 1, 0, 0, 0, 0, -1), 0x09: (0, 0, 1, 1, 0, 0, 0, 1, 0),
    0x0a: (0, -1, 0, 1, 0, 0, 0, 0, 1), 0x0c: (0, 0, -1, 1, 0, 0, 0, -1, 0), 0x0d: (0, 1, 0, 0, 0, 1, 1, 0, 0),
    0x0e: (0, 0, -1, 0, 1, 0, 1, 0, 0), 0x10: (0, -1, 0, 0, 0, -1, 1, 0, 0), 0x11: (0, 0, 1, 0, -1, 0, 1, 0, 0),
    0x14: (-1, 0, 0, 0, 1, 0, 0, 0, -1), 0x15: (-1, 0, 0, 0, 0, 1, 0, 1, 0), 0x17: (-1, 0, 0, 0, -1, 0, 0, 0, 1),
    0x18: (-1, 0, 0, 0, 0, -1, 0, -1, 0), 0x19: (0, 1, 0, -1, 0, 0, 0, 0, 1), 0x1b: (0, 0, -1, -1, 0, 0, 0, 1, 0),
    0x1c: (0, -1, 0, -1, 0, 0, 0, 0, -1), 0x1e: (0, 0, 1, -1, 0, 0, 0, -1, 0), 0x1f: (0, 1, 0, 0, 0, -1, -1, 0, 0),
    0x20: (0, 0, 1, 0, 1, 0, -1, 0, 0), 0x22: (0, -1, 0, 0, 0, 1, -1, 0, 0), 0x23: (0, 0, -1, 0, -1, 0, -1, 0, 0),
}
ROT = {k: tuple(float(x) for x in v) for k, v in _ROWS.items()}


def attributes(blob):
    """AttributesSerialize -> {name: value} for strings, bools and numbers (stops at other types)."""
    out = {}
    if not blob:
        return out
    b = blob.encode("latin-1") if isinstance(blob, str) else blob
    try:
        n = struct.unpack_from("<I", b, 0)[0]; i = 4
        for _ in range(n):
            ln = struct.unpack_from("<I", b, i)[0]; i += 4
            name = b[i:i + ln].decode("utf-8", "replace"); i += ln
            t = b[i]; i += 1
            if t == 0x02:
                ln = struct.unpack_from("<I", b, i)[0]; i += 4; out[name] = b[i:i + ln].decode("utf-8", "replace"); i += ln
            elif t == 0x03:
                out[name] = bool(b[i]); i += 1
            elif t == 0x06:
                out[name] = struct.unpack_from("<d", b, i)[0]; i += 8
            elif t == 0x05:
                out[name] = struct.unpack_from("<f", b, i)[0]; i += 4
            elif t == 0x0F:  # Color3
                out[name] = struct.unpack_from("<3f", b, i); i += 12
            elif t == 0x10:  # Vector2
                out[name] = struct.unpack_from("<2f", b, i); i += 8
            elif t == 0x11:  # Vector3
                out[name] = struct.unpack_from("<3f", b, i); i += 12
            else:
                break
    except Exception:
        pass
    return out


def _decomp(data, clen, ulen):
    if clen == 0:
        return data
    if data[:4] == b"\x28\xb5\x2f\xfd":
        return zstandard.ZstdDecompressor().decompress(data, max_output_size=ulen)
    return lz4.block.decompress(data, uncompressed_size=ulen)


class R:
    def __init__(self, b): self.b, self.i = b, 0
    def u8(self): v = self.b[self.i]; self.i += 1; return v
    def u32(self): v = struct.unpack_from("<I", self.b, self.i)[0]; self.i += 4; return v
    def i32(self): v = struct.unpack_from("<i", self.b, self.i)[0]; self.i += 4; return v
    def f32(self): v = struct.unpack_from("<f", self.b, self.i)[0]; self.i += 4; return v
    def s(self): n = self.u32(); v = self.b[self.i:self.i + n]; self.i += n; return v
    def left(self): return len(self.b) - self.i

    def inter(self, n, size=4):
        raw = self.b[self.i:self.i + n * size]; self.i += n * size
        out = []
        for k in range(n):
            out.append(bytes(raw[j * n + k] for j in range(size)))
        return out

    def ints(self, n):
        out = []
        for x in self.inter(n):
            v = int.from_bytes(x, "big")
            out.append((v >> 1) ^ -(v & 1))
        return out

    def floats(self, n):
        out = []
        for x in self.inter(n):
            v = int.from_bytes(x, "big")
            v = ((v >> 1) | ((v & 1) << 31)) & 0xFFFFFFFF
            out.append(struct.unpack(">f", v.to_bytes(4, "big"))[0])
        return out

    def refs(self, n):
        out, acc = [], 0
        for v in self.ints(n):
            acc += v
            out.append(acc)
        return out


CONTENT_ALIAS = {"TextureContent": ("Texture", "TextureID"), "MeshContent": ("MeshId",)}


def load(path):
    b = open(path, "rb").read()
    assert b[:8] == b"<roblox!", "not a binary Roblox file"
    i = 32
    classes, inst, parent, order = {}, {}, {}, {}
    while i < len(b):
        name = b[i:i + 4]; clen, ulen = struct.unpack_from("<II", b, i + 4); i += 16
        size = clen if clen else ulen
        data = _decomp(b[i:i + size], clen, ulen); i += size
        r = R(data)
        if name == b"INST":
            cid = r.i32(); cname = r.s().decode("utf-8", "replace"); r.u8(); n = r.u32()
            ids = r.refs(n)
            classes[cid] = (cname, ids)
            for x in ids: inst[x] = {"ClassName": cname, "props": {}}
        elif name == b"PROP":
            cid = r.i32(); pname = r.s().decode("utf-8", "replace"); t = r.u8()
            ids = classes[cid][1]; n = len(ids)
            vals = None
            try:
                if t == 0x01:
                    vals = [r.s() for _ in range(n)]
                    vals = [v.decode("latin-1") if pname == "AttributesSerialize" else v.decode("utf-8", "replace") for v in vals]
                elif t == 0x02:
                    vals = [bool(r.u8()) for _ in range(n)]
                elif t == 0x03:
                    vals = r.ints(n)
                elif t == 0x04:
                    vals = r.floats(n)
                elif t == 0x12:
                    vals = [int.from_bytes(x, "big") for x in r.inter(n)]
                elif t == 0x13:
                    vals = r.refs(n)
                elif t == 0x15:  # NumberSequence
                    vals = []
                    for _ in range(n):
                        k = r.u32(); vals.append([(r.f32(), r.f32(), r.f32()) for _ in range(k)])
                elif t == 0x16:  # ColorSequence: time, r, g, b, envelope
                    vals = []
                    for _ in range(n):
                        k = r.u32(); vals.append([(r.f32(), r.f32(), r.f32(), r.f32(), r.f32()) for _ in range(k)])
                elif t == 0x10:  # CFrame: rotations first (id or 9 floats), then the positions interleaved
                    rots = []
                    for _ in range(n):
                        rid = r.u8()
                        if rid == 0:
                            rots.append(tuple(struct.unpack_from("<9f", r.b, r.i))); r.i += 36
                        else:
                            rots.append(ROT[rid])
                    xs, ys, zs = r.floats(n), r.floats(n), r.floats(n)
                    vals = [(x, y, z) + rot for x, y, z, rot in zip(xs, ys, zs, rots)]
                elif t == 0x17:  # NumberRange
                    vals = [(r.f32(), r.f32()) for _ in range(n)]
                elif t == 0x0C:  # Color3
                    rr, gg, bb = r.floats(n), r.floats(n), r.floats(n)
                    vals = list(zip(rr, gg, bb))
                elif t == 0x1A:  # Color3uint8
                    raw = r.b[r.i:r.i + 3 * n]
                    vals = [(raw[k], raw[n + k], raw[2 * n + k]) for k in range(n)]
                elif t == 0x05:
                    vals = list(struct.unpack_from("<%dd" % n, r.b, r.i)); r.i += 8 * n  # not interleaved
                elif t == 0x0E:  # Vector3
                    xs, ys, zs = r.floats(n), r.floats(n), r.floats(n)
                    vals = list(zip(xs, ys, zs))
                elif t == 0x22:  # Content (2024+ files: TextureContent / MeshContent): source types, then the uris in order
                    kinds = r.ints(n)
                    uris = [r.s().decode("utf-8", "replace") for _ in range(r.u32())]
                    it = iter(uris)
                    vals = [next(it, "") if k == 1 else "" for k in kinds]
                elif t == 0x0D:
                    xs, ys = r.floats(n), r.floats(n)
                    vals = list(zip(xs, ys))
            except Exception:
                vals = None
            if vals is not None:
                for x, v in zip(ids, vals): inst[x]["props"][pname] = v
                # the old names the readers use: TextureContent -> Texture / TextureID, MeshContent -> MeshId
                for alias in CONTENT_ALIAS.get(pname, ()):
                    for x, v in zip(ids, vals):
                        if v or alias not in inst[x]["props"]:
                            inst[x]["props"][alias] = v
        elif name == b"PRNT":
            r.u8(); n = r.u32()
            kids = r.refs(n); pars = r.refs(n)
            for c, p in zip(kids, pars):
                parent[c] = p
                order.setdefault(c, len(order))  # GetChildren order follows the PRNT chunk
        elif name == b"END\x00":
            break
    for x, d in inst.items():
        d["parent"] = parent.get(x, -1)
        d["order"] = order.get(x, len(order) + x)
        d["Name"] = d["props"].get("Name", d["ClassName"])
    return inst


def path(inst, x):
    parts = []
    while x in inst:
        parts.append(inst[x]["Name"]); x = inst[x]["parent"]
    return ".".join(reversed(parts))


if __name__ == "__main__":
    inst = load(sys.argv[1])
    for x, d in inst.items():
        print(d["ClassName"], path(inst, x))
