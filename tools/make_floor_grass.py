"""Seamless floor tile from the owner's grass picture (assets/floor/source/grass_source.png).

python3 tools/make_floor_grass.py  ->  assets/floor/grass_v1.png (384 px, opaque)
A centred square is crossed with itself shifted half a tile under a soft mask, so the
edges meet; the mean colour is printed (the floor colour while the picture loads)."""
import numpy as np
from PIL import Image
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
src = np.asarray(Image.open(ROOT / "assets/floor/source/grass_source.png").convert("RGB")).astype(float)
n = min(src.shape[:2])
y0, x0 = (src.shape[0] - n) // 2, (src.shape[1] - n) // 2
a = src[y0:y0 + n, x0:x0 + n]
b = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
t = np.abs(np.linspace(-1, 1, n))            # 1 at the edges, 0 in the middle
w = np.clip(np.maximum.outer(t, t) * 1.6 - 0.6, 0, 1)
w = w * w * (3 - 2 * w)                       # smoothstep
out = a * (1 - w[..., None]) + b * w[..., None]
out = np.clip(out + 0.5, 0, 255).astype(np.uint8)
dst = ROOT / "assets/floor/grass_v1.png"
Image.fromarray(out).save(dst, optimize=True)
e = out.astype(float)
print(dst.name, out.shape, "mean", e.mean((0, 1)).round(1),
      "edge lr", abs(e[:, 0] - e[:, -1]).mean().round(2), "tb", abs(e[0] - e[-1]).mean().round(2),
      "neighbour", abs(e[:, 0] - e[:, 1]).mean().round(2))
