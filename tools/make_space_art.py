"""Space art for Puppy Admin: the space-only Sun detail and the re-entry trail, made from the owner's
four pictures (assets/space/source/*.jpg, bright fire on black).

Writes (assets/space/; bump the _v names when they change: Puppy Admin caches images by URL):
  sun_corona_v1.png             the eclipse ring: a camera-facing particle round the Sun's ball. The
                                dark disc is cut out; its share of the width is printed (RS.CORONA_HOLE).
  sun_prominence_column_v1.png  the twisted column for a Beam (builds 138-140 only; since build 141 the
  sun_prominence_arch_v1.png    prominences are flipbooks from tools/make_space_flipbooks.js), start on the left
  reentry_trail_v2.png          the fireball: head at the top (Attachment0, at your feet), smoke below; since
                                build 141 only used when the fireball flipbook (make_space_flipbooks.js) fails
A Beam draws a picture's top row at Attachment0 and its bottom row at Attachment1, left to right across
Width0 / Width1 (checked in Studio with a marked texture, docs/space_vfx_check.txt). The _v1 beam
pictures had the start on the LEFT, so they showed turned 90 degrees and squashed; the _v2 ones are the
same pictures turned a further 90 degrees clockwise when saved (save(..., beam=True); only the trail is
still drawn by a Beam, so only it has a _v2). The printed
"width / length" and "head at" numbers are unchanged by that turn.
Alpha = brightness above the JPEG black level, colour unpremultiplied (brightest channel = 1), so a
texture drawn with LightEmission 1 adds the picture back as it was. Every edge fades to nothing, so no
rectangle shows. The numbers the script prints (hole share, the trail head's place) go into PuppyAdmin.lua.
Run: python3 tools/make_space_art.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "space", "source")
OUT = os.path.join(ROOT, "assets", "space")
BLACK = 0.035  # JPEG noise on the black backgrounds stays under this


def load(name):
    return Image.open(os.path.join(SRC, name)).convert("RGB")


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def beam_turn(img, box):
    """Crops, then turns 90 degrees clockwise: the picture's bottom goes to the left (the beam's start)."""
    return img.crop(box).transpose(Image.Transpose.ROTATE_270)


def fit(img, longest):
    w, h = img.size
    s = longest / max(w, h)
    return img.resize((max(1, round(w * s)), max(1, round(h * s))), Image.LANCZOS)


def to_rgba(img):
    """-> colour (unpremultiplied, brightest channel 1) and alpha, both floats."""
    rgb = np.asarray(img).astype(np.float64) / 255.0
    m = rgb.max(axis=2)
    a = np.clip((m - BLACK) / (1 - BLACK), 0.0, 1.0)
    col = np.clip(rgb / np.maximum(m, 1e-4)[..., None], 0.0, 1.0)
    # faint pixels: their hue is mostly JPEG noise; pull it toward the picture's own average colour
    w = a[..., None]
    ref = (col * w).sum(axis=(0, 1)) / max(1e-9, w.sum())
    ref = ref / max(1e-9, ref.max())
    k = np.clip(a / 0.12, 0.0, 1.0)[..., None]
    col = ref + (col - ref) * k
    return col, a


def gauss1d(sigma):
    r = int(3 * sigma + 0.5)
    x = np.arange(-r, r + 1)
    k = np.exp(-x * x / (2 * sigma * sigma))
    return k / k.sum()


def blur(img, sigma):
    k = gauss1d(sigma)
    out = np.apply_along_axis(lambda m: np.convolve(m, k, mode="same"), 0, img)
    return np.apply_along_axis(lambda m: np.convolve(m, k, mode="same"), 1, out)


def save(name, col, a, beam=False):
    # beam=True: the picture was made with the beam's start on the left; it is turned 90 degrees clockwise
    # here so the start is the top row (Attachment0), the way a Beam draws it
    # the detail is in the alpha (brightness); colour changes slowly, so it is smoothed (weighted by
    # alpha) and kept at 6 bits a channel: about 30 % smaller files, no banding (a 256-colour palette
    # banded the faint glow)
    num = np.dstack([blur(col[..., i] * a, 1.2) for i in range(3)])
    den = blur(a, 1.2)[..., None]
    col = np.where(den > 1e-4, num / np.maximum(den, 1e-4), col)
    col = col / np.maximum(col.max(axis=2, keepdims=True), 1e-4)
    col = np.round(col * 63) / 63
    a8 = np.round(np.clip(a, 0, 1) * 255).astype(np.uint8)
    rgb8 = np.round(np.clip(col, 0, 1) * 255).astype(np.uint8)
    rgb8[a8 == 0] = 0
    out = np.dstack([rgb8, a8])
    if beam:
        out = np.ascontiguousarray(np.rot90(out, k=-1))
    path = os.path.join(OUT, name)
    Image.fromarray(out, "RGBA").save(path, optimize=True)
    h, w = out.shape[:2]
    print("%-30s %4d x %-4d %7d bytes" % (name, w, h, os.path.getsize(path)))
    return path


def edge_fade(h, w, left, right, top, bottom):
    """1 inside, 0 at each border; the numbers are shares of the width / height."""
    x = (np.arange(w) + 0.5) / w
    y = (np.arange(h) + 0.5) / h
    fx = np.ones(w)
    fy = np.ones(h)
    if left > 0:
        fx *= smoothstep(0.0, left, x)
    if right > 0:
        fx *= smoothstep(1.0, 1.0 - right, x)
    if top > 0:
        fy *= smoothstep(0.0, top, y)
    if bottom > 0:
        fy *= smoothstep(1.0, 1.0 - bottom, y)
    return fy[:, None] * fx[None, :]


def limb_radius(a, cx, cy, lo, hi, level):
    """Median distance from (cx, cy) where alpha first passes `level`, over 720 directions."""
    rs = []
    for ang in np.linspace(0, 2 * np.pi, 720, endpoint=False):
        for r in np.arange(lo, hi, 0.25):
            x = int(round(cx + r * np.cos(ang)))
            y = int(round(cy + r * np.sin(ang)))
            if a[y, x] > level:
                rs.append(r)
                break
    return float(np.median(rs))


def corona():
    img = fit(load("eclipse_corona.jpg"), 1024)
    col, a = to_rgba(img)
    h, w = a.shape
    cx, cy = (w - 1) / 2, (h - 1) / 2
    r0 = limb_radius(a, cx, cy, 0.25 * w, 0.48 * w, 0.22)
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.hypot(xx - cx, yy - cy)
    a = a * smoothstep(0.497 * w, 0.44 * w, d)  # no square corners
    a[d < 0.96 * r0] = 0.0  # the disc: the Sun's own ball shows through
    save("sun_corona_v1.png", col, a)
    print("  corona hole (disc diameter / width): %.4f" % (2 * r0 / w))


def column():
    src = load("prominence_column.jpg")
    w, h = src.size
    img = fit(beam_turn(src, (int(w * 0.088), 0, int(w * 0.888), h)), 1024)
    col, a = to_rgba(img)
    hh, ww = a.shape
    # base cut by the picture: a short fade (it sits just inside the Sun's edge); tip and sides fade out
    a = a * edge_fade(hh, ww, 0.05, 0.10, 0.07, 0.07)
    save("sun_prominence_column_v1.png", col, a)
    print("  column width / length: %.3f" % (hh / ww))


def arch():
    src = load("prominence_arch.jpg")
    w, h = src.size
    img = fit(beam_turn(src, (int(w * 0.098), 0, int(w * 0.903), h)), 1024)
    col, a = to_rgba(img)
    hh, ww = a.shape
    # the strip of glowing surface under the arch (the left 12 % after the turn) fades out: the Sun's
    # own ball is the surface; only the arch's feet come up out of it (the beam starts 12 % inside the edge)
    u = (np.arange(ww) + 0.5) / ww
    a = a * edge_fade(hh, ww, 0.0, 0.06, 0.08, 0.08) * smoothstep(0.03, 0.19, u)[None, :]
    save("sun_prominence_arch_v1.png", col, a)
    print("  arch width / length: %.3f" % (hh / ww))


def trail():
    src = load("reentry_fireball.jpg")
    w, h = src.size
    img = fit(beam_turn(src, (int(w * 0.293), int(h * 0.02), int(w * 0.713), int(h * 0.98))), 1024)
    col, a = to_rgba(img)
    hh, ww = a.shape
    a = a * edge_fade(hh, ww, 0.015, 0.08, 0.10, 0.10)
    save("reentry_trail_v2.png", col, a, beam=True)
    # the fireball's head: the centre of the brightest blob, as a share of the length
    bright = a * (col.min(axis=2) > 0.8)
    ys, xs = np.where(bright > 0.9)
    print("  trail width / length: %.3f, head at %.3f of the length (%d px)" % (hh / ww, xs.mean() / ww, xs.mean()))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    corona()
    column()
    arch()
    trail()
