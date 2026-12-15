"""Original textures for Gothic Tomes' books (no part of the owner's ripped model is used).

Writes assets/gothic/book_<kind>_v1.png: cover (front, eclipse emblem), back (compass star),
spine, endpaper, page. Drawn at 4x with Pillow and shrunk. Bump _v (and GT.BOOK_ART) on change.
Run: python3 tools/make_gothic_book_art.py [outdir]
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

S = 4
LEATHER = (88, 96, 119)
LEATHER_DARK = (62, 68, 88)
SILVER = (196, 204, 208)
SILVER_DIM = (150, 160, 168)
NAVY = (14, 26, 48)
PARCH = (246, 240, 222)


def leather(w, h, seed):
    rnd = random.Random(seed)
    im = Image.new("RGB", (w, h), LEATHER)
    px = im.load()
    for y in range(h):
        for x in range(w):
            n = rnd.randint(-7, 7)
            r, g, b = LEATHER
            px[x, y] = (r + n, g + n, b + n + 1)
    im = im.filter(ImageFilter.GaussianBlur(S * 0.6))
    # darker edges (worn binding)
    shade = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(shade)
    for i in range(24):
        a = int(70 * (1 - i / 24) ** 2)
        d.rectangle([i * S, i * S, w - 1 - i * S, h - 1 - i * S], outline=a, width=S)
    dark = Image.new("RGB", (w, h), LEATHER_DARK)
    return Image.composite(dark, im, shade)


def frame(d, w, h):
    m = 14 * S
    d.rectangle([m, m, w - m, h - m], outline=SILVER, width=3 * S)
    m2 = 22 * S
    d.rectangle([m2, m2, w - m2, h - m2], outline=SILVER_DIM, width=S)
    # corner blocks
    for cx, cy in ((m, m), (w - m, m), (m, h - m), (w - m, h - m)):
        r = 11 * S
        d.rectangle([cx - r, cy - r, cx + r, cy + r], fill=LEATHER_DARK, outline=SILVER, width=2 * S)
        d.rectangle([cx - r // 2, cy - r // 2, cx + r // 2, cy + r // 2], outline=SILVER, width=S)
    # inner panel with notched (arched) corners
    p = 40 * S
    k = 16 * S
    pts = [(p + k, p), (w - p - k, p), (w - p, p + k), (w - p, h - p - k), (w - p - k, h - p),
           (p + k, h - p), (p, h - p - k), (p, p + k)]
    d.polygon(pts, outline=SILVER, width=2 * S)
    for (x0, y0), sx, sy in (((p, p), 1, 1), ((w - p, p), -1, 1), ((p, h - p), 1, -1), ((w - p, h - p), -1, -1)):
        d.arc([x0 - k + sx * 0, y0 - k, x0 + k, y0 + k], 0, 360, fill=SILVER_DIM, width=S)
    # mid-edge flourishes
    for x, y in ((w // 2, p), (w // 2, h - p)):
        d.ellipse([x - 6 * S, y - 6 * S, x + 6 * S, y + 6 * S], fill=LEATHER, outline=SILVER, width=2 * S)


def star(d, cx, cy, big, small, points, fill, rot=0.0):
    pts = []
    for i in range(points * 2):
        a = rot + math.pi * i / points - math.pi / 2
        r = big if i % 2 == 0 else small
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(pts, fill=fill)


def cover(w, h):
    im = leather(w, h, 1)
    d = ImageDraw.Draw(im)
    frame(d, w, h)
    cx, cy = w // 2, h // 2
    # eclipse: glint behind, dark disc, bright rim
    star(d, cx, cy, 120 * S, 10 * S, 4, SILVER)
    star(d, cx, cy, 78 * S, 8 * S, 4, SILVER_DIM, math.pi / 4)
    R = 44 * S
    d.ellipse([cx - R - 5 * S, cy - R - 5 * S, cx + R + 5 * S, cy + R + 5 * S], fill=SILVER)
    d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=NAVY)
    d.arc([cx - R + 7 * S, cy - R + 7 * S, cx + R - 7 * S, cy + R - 7 * S], 200, 340, fill=SILVER_DIM, width=2 * S)
    return im


def back(w, h):
    im = leather(w, h, 2)
    d = ImageDraw.Draw(im)
    frame(d, w, h)
    cx, cy = w // 2, h // 2
    star(d, cx, cy, 70 * S, 12 * S, 4, SILVER)
    star(d, cx, cy, 44 * S, 9 * S, 4, SILVER_DIM, math.pi / 4)
    d.ellipse([cx - 9 * S, cy - 9 * S, cx + 9 * S, cy + 9 * S], fill=LEATHER_DARK, outline=SILVER, width=2 * S)
    return im


def spine(w, h):
    im = leather(w, h, 3)
    d = ImageDraw.Draw(im)
    for y in (0.08, 0.2, 0.8, 0.92):
        yy = int(h * y)
        d.rectangle([0, yy - 3 * S, w, yy + 3 * S], fill=SILVER_DIM)
        d.rectangle([0, yy - S, w, yy + S], fill=LEATHER_DARK)
    d.rectangle([10 * S, int(h * 0.24), w - 10 * S, int(h * 0.76)], outline=SILVER, width=2 * S)
    star(d, w // 2, h // 2, 20 * S, 4 * S, 4, SILVER)
    return im


def parchment(w, h, seed):
    rnd = random.Random(seed)
    im = Image.new("RGB", (w, h), PARCH)
    px = im.load()
    for y in range(0, h):
        for x in range(0, w):
            n = rnd.randint(-5, 5)
            px[x, y] = (PARCH[0] + n, PARCH[1] + n, PARCH[2] + n - 1)
    im = im.filter(ImageFilter.GaussianBlur(S))
    vig = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(vig)
    for i in range(30):
        d.rectangle([i * S, i * S, w - 1 - i * S, h - 1 - i * S], outline=int(90 * (1 - i / 30) ** 2), width=S)
    return Image.composite(Image.new("RGB", (w, h), (196, 178, 140)), im, vig)


def endpaper(w, h):
    im = parchment(w, h, 4)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w, h], outline=NAVY, width=12 * S)
    d.rectangle([18 * S, 18 * S, w - 18 * S, h - 18 * S], outline=NAVY, width=S)
    return im


def page(w, h):
    im = parchment(w, h, 5)
    d = ImageDraw.Draw(im)
    d.rectangle([12 * S, 12 * S, w - 12 * S, h - 12 * S], outline=(150, 132, 100), width=S)
    for cx, cy in ((12 * S, 12 * S), (w - 12 * S, 12 * S), (12 * S, h - 12 * S), (w - 12 * S, h - 12 * S)):
        star(d, cx, cy, 7 * S, 2 * S, 4, (150, 132, 100))
    return im


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "assets", "gothic")
    os.makedirs(out, exist_ok=True)
    sizes = {"cover": (336, 464, cover), "back": (336, 464, back), "spine": (64, 464, spine),
             "endpaper": (336, 464, endpaper), "page": (304, 432, page)}
    for name, (w, h, fn) in sizes.items():
        im = fn(w * S, h * S).resize((w, h), Image.LANCZOS)
        path = os.path.join(out, "book_%s_v1.png" % name)
        im.save(path, optimize=True)
        print(path, os.path.getsize(path))


if __name__ == "__main__":
    main()
