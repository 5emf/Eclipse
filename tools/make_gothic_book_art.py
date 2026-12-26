"""Original textures for Gothic Tomes' books (no part of the owner's ripped model is used).

Writes assets/gothic/book_<kind>_v2.png: cover (front, eclipse emblem), back (black hole with its
accretion ring), spine, endpaper, page. Colours after Eclipse's black hole: near-black leather, the
glow's orange for the tooling, its pale blue for the hot core (v1 was blue-grey leather + silver). Drawn at 4x with Pillow and shrunk. Bump _v (and GT.BOOK_ART) on change.
Run: python3 tools/make_gothic_book_art.py [outdir]
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

S = 4
LEATHER = (24, 20, 30)
LEATHER_DARK = (9, 8, 13)
SILVER = (255, 122, 47)       # the black hole's orange glow (the tooling)
SILVER_DIM = (178, 60, 30)    # its deeper red-orange
PALE = (190, 226, 255)        # the hot pale blue core
NAVY = (6, 6, 10)
PARCH = (240, 232, 214)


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


def glowing(base, draw_fn, radius=6):
    """draw_fn(draw) paints the tooling on black; it is blurred into a glow under a sharp copy"""
    layer = Image.new("RGB", base.size, (0, 0, 0))
    holes = Image.new("L", base.size, 0)  # the dark centres, put back black over the glow at the end
    draw_fn(ImageDraw.Draw(layer), ImageDraw.Draw(holes))
    glow = layer.filter(ImageFilter.GaussianBlur(radius * S))
    from PIL import ImageChops
    out = ImageChops.add(base, glow)
    out = ImageChops.add(out, glow)
    mask = layer.convert("L").point(lambda v: 255 if v > 8 else 0)
    out.paste(layer, (0, 0), mask)
    out.paste(Image.new("RGB", base.size, NAVY), (0, 0), holes.filter(ImageFilter.GaussianBlur(S * 0.5)))
    return out


def eclipse_disc(d, holes, cx, cy, R):
    # corona glint, then the dark disc with its burning rim and a pale-blue diamond flash on the edge
    star(d, cx, cy, 120 * S, 9 * S, 4, SILVER)
    star(d, cx, cy, 80 * S, 6 * S, 4, SILVER_DIM, math.pi / 4)
    d.ellipse([cx - R - 6 * S, cy - R - 6 * S, cx + R + 6 * S, cy + R + 6 * S], fill=SILVER)
    d.ellipse([cx - R - 2 * S, cy - R - 2 * S, cx + R + 2 * S, cy + R + 2 * S], fill=(255, 200, 150))
    holes.ellipse([cx - R, cy - R, cx + R, cy + R], fill=255)
    fx, fy = cx + int(R * 0.72), cy - int(R * 0.72)
    star(d, fx, fy, 22 * S, 3 * S, 4, PALE)


def cover(w, h):
    im = leather(w, h, 1)
    cx, cy = w // 2, h // 2

    def tool(d, holes):
        frame(d, w, h)
        eclipse_disc(d, holes, cx, cy, 42 * S)
    return glowing(im, tool)


def back(w, h):
    im = leather(w, h, 2)
    cx, cy = w // 2, h // 2

    def tool(d, holes):
        frame(d, w, h)
        # black hole: tilted accretion ring behind and in front of the dark centre, a pale-blue hot inner edge
        rx, ry = 96 * S, 26 * S
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=SILVER_DIM, width=9 * S)
        d.ellipse([cx - rx + 10 * S, cy - ry + 4 * S, cx + rx - 10 * S, cy + ry - 4 * S], outline=SILVER, width=4 * S)
        R = 34 * S
        d.ellipse([cx - R - 4 * S, cy - R - 4 * S, cx + R + 4 * S, cy + R + 4 * S], fill=PALE)
        holes.ellipse([cx - R, cy - R, cx + R, cy + R], fill=255)

    def front(d, holes):  # the near side of the ring passes in front of the dark centre
        d.arc([cx - rx, cy - ry, cx + rx, cy + ry], 15, 165, fill=SILVER, width=9 * S)
        d.arc([cx - rx + 10 * S, cy - ry + 4 * S, cx + rx - 10 * S, cy + ry - 4 * S], 15, 165, fill=(255, 190, 120), width=3 * S)
    rx, ry = 96 * S, 26 * S
    return glowing(glowing(im, tool), front, 3)


def spine(w, h):
    im = leather(w, h, 3)

    def tool(d, holes):
        for y in (0.08, 0.2, 0.8, 0.92):
            yy = int(h * y)
            d.rectangle([0, yy - 3 * S, w, yy + 3 * S], fill=SILVER_DIM)
            d.rectangle([0, yy - S, w, yy + S], fill=(0, 0, 0))
        d.rectangle([10 * S, int(h * 0.24), w - 10 * S, int(h * 0.76)], outline=SILVER, width=2 * S)
        R = 11 * S
        d.ellipse([w // 2 - R - 3 * S, h // 2 - R - 3 * S, w // 2 + R + 3 * S, h // 2 + R + 3 * S], fill=SILVER)
        holes.ellipse([w // 2 - R, h // 2 - R, w // 2 + R, h // 2 + R], fill=255)
    return glowing(im, tool, 4)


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
        d.rectangle([i * S, i * S, w - 1 - i * S, h - 1 - i * S], outline=int(110 * (1 - i / 30) ** 2), width=S)
    return Image.composite(Image.new("RGB", (w, h), (205, 150, 110)), im, vig)


def endpaper(w, h):
    im = leather(w, h, 4)

    def tool(d, holes):
        d.rectangle([18 * S, 18 * S, w - 18 * S, h - 18 * S], outline=SILVER_DIM, width=S)
        rnd = random.Random(9)
        for _ in range(140):  # a faint starfield
            x, y, r = rnd.randrange(w), rnd.randrange(h), rnd.choice((S // 2, S, S))
            c = PALE if rnd.random() < 0.3 else (120, 110, 130)
            d.ellipse([x - r, y - r, x + r, y + r], fill=c)
    return glowing(im, tool, 2)


def page(w, h):
    im = parchment(w, h, 5)
    d = ImageDraw.Draw(im)
    ink = (170, 80, 40)
    d.rectangle([12 * S, 12 * S, w - 12 * S, h - 12 * S], outline=ink, width=S)
    for cx, cy in ((12 * S, 12 * S), (w - 12 * S, 12 * S), (12 * S, h - 12 * S), (w - 12 * S, h - 12 * S)):
        d.ellipse([cx - 5 * S, cy - 5 * S, cx + 5 * S, cy + 5 * S], fill=ink)
        d.ellipse([cx - 3 * S, cy - 3 * S, cx + 3 * S, cy + 3 * S], fill=(20, 16, 24))
    return im


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "assets", "gothic")
    os.makedirs(out, exist_ok=True)
    sizes = {"cover": (336, 464, cover), "back": (336, 464, back), "spine": (64, 464, spine),
             "endpaper": (336, 464, endpaper), "page": (304, 432, page)}
    for name, (w, h, fn) in sizes.items():
        im = fn(w * S, h * S).resize((w, h), Image.LANCZOS)
        path = os.path.join(out, "book_%s_v2.png" % name)
        im.save(path, optimize=True)
        print(path, os.path.getsize(path))


if __name__ == "__main__":
    main()
