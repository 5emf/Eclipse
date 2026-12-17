"""Draws the Aegis Station's surface textures into assets/space/station/<kind>_v1.png.

The same drawings the station module makes at run time with EditableImage (which a live game
usually refuses to an executor): black and white strokes with alpha, laid over each part's own colour,
so every palette colour keeps its tone. "screen" is opaque (one picture per face). The random numbers
differ from Roblox's Random(42), so the details sit in other places; the look is the same.
Bump the _v names (and STATION.TEX_VER in Eclipse.lua) when they change.

    python3 tools/make_station_textures.py
"""
import math
import os
import random
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "space", "station")
VER = "v1"


class Canvas:
    def __init__(self, n):
        self.n = n
        self.px = bytearray(n * n * 4)

    def set(self, x, y, r, g, b, a):
        n = self.n
        o = (((y % n) * n) + (x % n)) * 4
        self.px[o:o + 4] = bytes((r, g, b, max(0, min(255, a))))

    def rect(self, x, y, w, h, r, g, b, a):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.set(xx, yy, r, g, b, a)

    def dark(self, x, y, w, h, a): self.rect(x, y, w, h, 0, 0, 0, a)
    def light(self, x, y, w, h, a): self.rect(x, y, w, h, 255, 255, 255, a)

    def noise(self, rnd, strength):
        for y in range(self.n):
            for x in range(self.n):
                v = rnd.randint(-strength, strength)
                if v < 0: self.set(x, y, 0, 0, 0, -v)
                else: self.set(x, y, 255, 255, 255, v)

    def image(self):
        return Image.frombytes("RGBA", (self.n, self.n), bytes(self.px))


def seam(c, x, y, w, h):  # a recessed panel outline with a lit lower edge
    c.dark(x, y, w, 2, 150)
    c.dark(x, y, 2, h, 150)
    c.light(x + 2, y + 2, w - 3, 1, 70)
    c.light(x + 2, y + 2, 1, h - 3, 55)


def rivets(c, x, y, w, h, gap):
    for i in range(x + 8, x + w - 8 + 1, gap):
        for yy in (y + 6, y + h - 8):
            c.dark(i, yy, 3, 3, 120)
            c.light(i, yy, 2, 1, 110)


def hull(c, rnd):
    c.noise(rnd, 12)
    y = 0
    for row, h in enumerate((128, 96, 160, 128), 1):
        x = (row % 2) * 64
        for w in (192, 128, 192):
            seam(c, x, y, w, h)
            rivets(c, x, y, w, h, 24)
            if rnd.random() < 0.35:  # access hatch
                hx, hy = x + rnd.randint(16, w - 60), y + rnd.randint(16, h - 48)
                seam(c, hx, hy, 44, 30)
                c.dark(hx + 8, hy + 13, 12, 4, 160)
            x += w
        y += h
    for _ in range(40):  # streaks
        x, y0, ln = rnd.randint(0, 511), rnd.randint(0, 511), rnd.randint(20, 120)
        for i in range(ln + 1): c.dark(x, y0 + i, 2, 1, int(50 * (1 - i / ln)))
    for _ in range(90):  # micrometeoroid pits
        x, y0 = rnd.randint(0, 511), rnd.randint(0, 511)
        c.dark(x, y0, 2, 2, 170)
        c.light(x, y0 + 2, 2, 1, 90)


def interior(c, rnd):
    c.noise(rnd, 6)
    for x in range(0, 256, 128):
        seam(c, x, 0, 128, 196)
        seam(c, x, 196, 128, 60)
        for p in ((8, 8), (116, 8), (8, 184), (116, 184)):
            c.dark(x + p[0], p[1], 4, 4, 130)
            c.light(x + p[0], p[1], 3, 1, 120)
        for i in range(6): c.dark(x + 40, 212 + i * 6, 48, 2, 110)  # vent
    c.dark(0, 96, 256, 3, 60)


def floor(c, rnd):
    c.noise(rnd, 16)
    for x in range(0, 256, 128):
        for y in range(0, 256, 128):
            seam(c, x, y, 128, 128)
            for i in range(6):
                for j in range(6):
                    px, py = x + 12 + i * 19, y + 12 + j * 19
                    flat = (i + j) % 2 == 0
                    c.light(px, py, 11 if flat else 3, 3 if flat else 11, 100)
                    c.dark(px + (0 if flat else 3), py + (3 if flat else 0), 11 if flat else 2, 2 if flat else 11, 120)


def metal(c, rnd):
    for y in range(256):
        v = rnd.randint(-28, 28)
        for x in range(256):
            w = v + rnd.randint(-8, 8)
            if w < 0: c.set(x, y, 0, 0, 0, -w)
            else: c.set(x, y, 255, 255, 255, w)
    seam(c, 0, 0, 256, 256)
    rivets(c, 0, 0, 256, 256, 40)


def fabric(c, rnd):
    for y in range(256):
        for x in range(256):
            over = (x // 4 + y // 4) % 2 == 0
            v = (24 if over else -24) + rnd.randint(-14, 14)
            if v < 0: c.set(x, y, 0, 0, 0, -v)
            else: c.set(x, y, 255, 255, 255, v)


def wood(c, rnd):
    for y in range(256):
        ring = math.floor(34 * math.sin(y * 0.19) + 22 * math.sin(y * 0.053))
        for x in range(256):
            drift = math.floor(6 * math.sin(x * 0.031 + y * 0.02))
            v = ring + drift + rnd.randint(-9, 9)
            if v < 0: c.set(x, y, 40, 20, 5, min(150, -v * 2))
            else: c.set(x, y, 255, 230, 190, min(90, v))
    for y in range(0, 256, 64): c.dark(0, y, 256, 2, 170)


def solar(c, rnd):
    c.noise(rnd, 10)
    for x in range(0, 256, 32):
        for y in range(0, 256, 32):
            c.rect(x + 2, y + 2, 28, 28, 20, 40, 120, rnd.randint(40, 110))
            c.light(x + 2, y + 2, 28, 1, 70)
            c.rect(x + 10, y + 2, 1, 28, 215, 220, 235, 150)
            c.rect(x + 21, y + 2, 1, 28, 215, 220, 235, 150)
    for i in range(0, 256, 32):
        c.rect(i, 0, 2, 256, 205, 180, 110, 220)
        c.rect(0, i, 256, 2, 205, 180, 110, 220)


def radiator(c, rnd):
    c.noise(rnd, 7)
    for y in range(0, 256, 12):
        c.dark(0, y, 256, 3, 90)
        c.light(0, y + 3, 256, 2, 110)
    seam(c, 0, 0, 256, 256)


def hazard(c, rnd):
    for y in range(128):
        for x in range(128):
            if (x + y) % 64 < 32: c.set(x, y, 15, 15, 18, 215)


def leaf(c, rnd):
    c.noise(rnd, 30)
    for _ in range(150):
        x, y, ln = rnd.randint(0, 127), rnd.randint(0, 127), rnd.randint(6, 14)
        lit = rnd.random() < 0.5
        for i in range(ln + 1):
            w = max(1, math.floor(5 * math.sin(math.pi * i / ln)))
            c.rect(x + i, y + i // 2, 1, w, 190 if lit else 5, 255 if lit else 45, 140 if lit else 10, 150)


def screen(c, rnd):  # one picture per face, opaque
    c.rect(0, 0, 256, 256, 3, 14, 24, 255)
    for i in range(0, 256, 32):
        c.rect(i, 0, 1, 256, 20, 90, 120, 130)
        c.rect(0, i, 256, 1, 20, 90, 120, 130)
    c.rect(10, 10, 236, 14, 40, 190, 230, 255)
    for row in range(8):
        x = 14
        while x < 110:
            w = rnd.randint(6, 24)
            c.rect(x, 40 + row * 14, w, 6, 110, 235, 255, 230)
            x += w + 6
    y = 200
    for x in range(130, 243):
        y = max(160, min(236, y + rnd.randint(-6, 6)))
        c.rect(x, y, 2, 3, 90, 255, 150, 255)
    for deg in range(0, 360, 2):
        a = math.radians(deg)
        for r in (46, 28):
            c.rect(186 + math.floor(math.cos(a) * r), 92 + math.floor(math.sin(a) * r), 2, 2, 90, 220, 255, 255)
    for i in range(45): c.rect(186 + i, 92 - i // 2, 2, 2, 255, 190, 60, 255)
    for i in range(6): c.rect(14 + i * 18, 170, 12, 60 - rnd.randint(0, 44), 255, 170, 60, 230)


# kind -> (size, drawing); the module's `draw` table holds the same sizes and tile lengths
KINDS = {"hull": (512, hull), "interior": (256, interior), "floor": (256, floor), "metal": (256, metal),
         "fabric": (256, fabric), "wood": (256, wood), "solar": (256, solar), "radiator": (256, radiator),
         "hazard": (128, hazard), "leaf": (128, leaf), "screen": (256, screen)}


def main():
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for kind, (n, fn) in KINDS.items():
        c = Canvas(n)
        fn(c, random.Random(42))
        path = os.path.join(OUT, f"{kind}_{VER}.png")
        c.image().save(path, optimize=True)
        total += os.path.getsize(path)
        print(kind, n, os.path.getsize(path))
    print("total", total)


if __name__ == "__main__":
    main()
