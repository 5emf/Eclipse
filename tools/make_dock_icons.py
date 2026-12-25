"""Draws the dock's icons (UIAPI.Dock) into one sheet: assets/dock/icons_v4.png (v4, build 323: the unused eclipse cell
became the voice chat microphone; v3, build 220: the 16th cell is the command list, used by the Menu / Hub button; v2 (build 201: the die of the old Aura RNG button gave its cell to News) and v1 stay for older builds).

Original line icons, white on transparent so the script tints them with the theme's text colour
(ImageColor3). Drawn at 4x and shrunk. 4 x 4 cells of 128 px, in the order of NAMES (the script's
D.ICON_CELL list must match). Bump the _v name when the sheet changes: the script caches by URL.

    python3 tools/make_dock_icons.py
"""
import math
import os
from PIL import Image, ImageDraw

CELL = 128
COLS = 4
SS = 4
C = CELL * SS
W = int(9 * SS)  # line width at 4x (about 9 px in the final 128 px cell)
WHITE = (255, 255, 255, 255)
CLEAR = (0, 0, 0, 0)

NAMES = ["vcb", "players", "library", "news", "credits", "reanim", "limbs", "ifly",
         "move", "esp", "emotes", "vfx", "tools", "finder", "settings", "hub"]


def P(x, y):
    """Cell coordinates 0..128 -> 4x pixels."""
    return (x * SS, y * SS)


def line(d, pts, w=W):
    pts = [P(*p) for p in pts]
    d.line(pts, fill=WHITE, width=w, joint="curve")
    r = w / 2
    for (x, y) in (pts[0], pts[-1]):
        d.ellipse((x - r, y - r, x + r, y + r), fill=WHITE)


def circle(d, cx, cy, r, w=W, fill=False):
    box = (P(cx - r, cy - r) + P(cx + r, cy + r))
    if fill:
        d.ellipse(box, fill=WHITE)
    else:
        d.ellipse(box, outline=WHITE, width=w)


def rrect(d, x0, y0, x1, y1, r, w=W, fill=False):
    box = P(x0, y0) + P(x1, y1)
    if fill:
        d.rounded_rectangle(box, r * SS, fill=WHITE)
    else:
        d.rounded_rectangle(box, r * SS, outline=WHITE, width=w)


def cut_circle(img, cx, cy, r):
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).ellipse(P(cx - r, cy - r) + P(cx + r, cy + r), fill=255)
    img.paste(CLEAR, (0, 0), m)


# ---------------------------------------------------------------- icons

def hub(img, d):  # the menu: an eclipse, the Moon's disc over the Sun with a bright limb and a diamond-ring flash
    circle(d, 64, 64, 44, fill=True)
    cut_circle(img, 60, 60, 38)
    for i in range(12):  # faint corona
        a = i / 12 * math.tau + 0.13
        line(d, [(64 + math.cos(a) * 52, 64 + math.sin(a) * 52), (64 + math.cos(a) * 60, 64 + math.sin(a) * 60)], w=int(4 * SS))
    sparkle(d, 96, 96, 20)

def players(img, d):  # two people, the front one cut out of the back one
    circle(d, 84, 38, 14, w=int(7 * SS))
    d.arc(P(56, 62) + P(112, 118), 180, 360, fill=WHITE, width=int(7 * SS))
    line(d, [(56, 90), (112, 90)], w=int(7 * SS))
    m = Image.new("L", img.size, 0)
    md = ImageDraw.Draw(m)
    md.ellipse(P(26, 22) + P(70, 66), fill=255)
    md.pieslice(P(4, 62) + P(92, 150), 180, 360, fill=255)
    img.paste(CLEAR, (0, 0), m)
    circle(d, 48, 44, 16)
    d.arc(P(14, 70) + P(82, 138), 180, 360, fill=WHITE, width=W)
    line(d, [(14, 104), (82, 104)])

def rng(img, d):  # a die, three faces
    top = [(64, 16), (108, 38), (64, 60), (20, 38)]
    left = [(20, 38), (64, 60), (64, 112), (20, 90)]
    right = [(64, 60), (108, 38), (108, 90), (64, 112)]
    for f in (top, left, right):
        line(d, f + [f[0]])
    circle(d, 64, 38, 6, fill=True)  # one on top
    circle(d, 34, 62, 5.5, fill=True); circle(d, 50, 88, 5.5, fill=True)  # two on the left
    circle(d, 78, 92, 5.5, fill=True); circle(d, 86, 75, 5.5, fill=True); circle(d, 94, 58, 5.5, fill=True)  # three on the right

def library(img, d):  # a crystal orb on a stand
    circle(d, 64, 52, 34)
    d.arc(P(42, 30) + P(86, 74), 200, 260, fill=WHITE, width=int(6 * SS))
    circle(d, 76, 40, 4, fill=True)
    d.polygon([P(36, 112), P(92, 112), P(82, 86), P(46, 86)], outline=WHITE, width=W)
    line(d, [(30, 114), (98, 114)])


def commands(img, d):  # a console window: a title strip with three dots, a prompt chevron, a cursor and list lines
    rrect(d, 12, 20, 116, 108, 14)
    line(d, [(14, 40), (114, 40)], w=int(6 * SS))
    for x in (26, 38, 50):
        circle(d, x, 30, 3.4, fill=True)
    line(d, [(28, 56), (44, 68), (28, 80)])
    line(d, [(54, 82), (74, 82)])
    for y, x1 in ((58, 100), (70, 92)):
        line(d, [(60, y), (x1, y)], w=int(6 * SS))
    line(d, [(28, 95), (100, 95)], w=int(6 * SS))


def news(img, d):  # a folded newspaper: headline bar, a picture block and text lines
    rrect(d, 14, 22, 106, 108, 10)
    line(d, [(106, 44), (116, 44), (116, 100)])
    rrect(d, 26, 34, 94, 46, 3, fill=True)
    rrect(d, 26, 56, 56, 84, 3, fill=True)
    for y in (58, 70, 82):
        line(d, [(66, y), (94, y)], w=int(6 * SS))
    line(d, [(26, 96), (94, 96)], w=int(6 * SS))


def credits(img, d):  # heart
    pts = []
    for i in range(200):
        t = i / 200 * math.tau
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append(P(64 + x * 2.9, 60 - y * 2.9))
    d.polygon(pts, fill=WHITE)


def stick(d, head, neck, hip, arms, legs, w=W):
    circle(d, head[0], head[1], 10, fill=True)
    line(d, [neck, hip], w)
    for a in arms:
        line(d, [neck] + a, w)
    for l in legs:
        line(d, [hip] + l, w)


def reanim(img, d):  # a figure in a pose with motion arcs (animation)
    stick(d, (70, 20), (66, 40), (60, 74),
          [[(84, 50), (104, 34)], [(46, 46), (30, 62)]],
          [[(78, 92), (74, 116)], [(44, 94), (30, 112)]])
    d.arc(P(12, 10) + P(60, 58), 200, 290, fill=WHITE, width=int(5 * SS))
    d.arc(P(84, 68) + P(124, 108), 20, 110, fill=WHITE, width=int(5 * SS))


def limbs(img, d):  # two chain links
    for (cx, cy) in ((45, 83), (83, 45)):
        img2 = Image.new("RGBA", img.size, CLEAR)
        d2 = ImageDraw.Draw(img2)
        d2.rounded_rectangle(P(cx - 30, cy - 16) + P(cx + 30, cy + 16), 15 * SS, outline=WHITE, width=W)
        img2 = img2.rotate(45, center=P(cx, cy), resample=Image.BICUBIC)
        img.alpha_composite(img2)


def ifly(img, d):  # a rocket going up and to the right
    r = Image.new("RGBA", img.size, CLEAR)
    dr = ImageDraw.Draw(r)
    body = [(64, 10), (80, 30), (80, 80), (48, 80), (48, 30)]
    dr.polygon([P(*p) for p in body], outline=WHITE, width=W)
    dr.ellipse(P(56, 38) + P(72, 54), outline=WHITE, width=int(6 * SS))
    dr.polygon([P(48, 62), P(34, 84), P(48, 80)], fill=WHITE)
    dr.polygon([P(80, 62), P(94, 84), P(80, 80)], fill=WHITE)
    dr.polygon([P(54, 86), P(74, 86), P(64, 116)], fill=WHITE)  # flame
    r = r.rotate(-40, center=P(64, 64), resample=Image.BICUBIC)
    img.alpha_composite(r)


def move(img, d):  # a running figure with speed lines
    stick(d, (78, 20), (72, 40), (62, 70),
          [[(88, 54), (104, 48)], [(56, 50), (44, 64)]],
          [[(82, 86), (80, 112)], [(48, 88), (34, 80)]])
    for y, x0 in ((48, 8), (66, 14), (84, 4)):
        line(d, [(x0, y), (x0 + 22, y)], w=int(6 * SS))


def esp(img, d):  # an eye
    up, lo = [], []
    for i in range(41):
        x = 10 + 108 * i / 40
        h = math.sin(math.pi * i / 40)
        up.append((x, 64 - 40 * h ** 0.8))
        lo.append((x, 64 + 40 * h ** 0.8))
    line(d, up)
    line(d, lo)
    circle(d, 64, 64, 20)
    circle(d, 64, 64, 8, fill=True)

def emotes(img, d):  # a smiling face with a music note
    circle(d, 54, 70, 38)
    circle(d, 42, 62, 5, fill=True)
    circle(d, 66, 62, 5, fill=True)
    d.arc(P(34, 62) + P(74, 96), 20, 160, fill=WHITE, width=W)
    line(d, [(106, 12), (106, 46)], w=int(6 * SS))
    line(d, [(106, 12), (120, 20)], w=int(6 * SS))
    circle(d, 98, 48, 9, fill=True)


def sparkle(d, cx, cy, r):
    k = r * 0.22
    d.polygon([P(cx, cy - r), P(cx + k, cy - k), P(cx + r, cy), P(cx + k, cy + k),
               P(cx, cy + r), P(cx - k, cy + k), P(cx - r, cy), P(cx - k, cy - k)], fill=WHITE)


def vfx(img, d):
    sparkle(d, 56, 68, 44)
    sparkle(d, 100, 26, 18)
    sparkle(d, 104, 100, 12)


def tools(img, d):  # a wrench
    r = Image.new("RGBA", img.size, CLEAR)
    dr = ImageDraw.Draw(r)
    dr.rounded_rectangle(P(56, 40) + P(72, 118), 8 * SS, fill=WHITE)
    dr.ellipse(P(38, 6) + P(90, 58), fill=WHITE)
    r.alpha_composite(Image.new("RGBA", r.size, CLEAR))
    m = Image.new("L", r.size, 0)
    ImageDraw.Draw(m).rectangle(P(56, 0) + P(72, 30), fill=255)  # the jaw opening
    ImageDraw.Draw(m).ellipse(P(57, 96) + P(71, 110), fill=255)  # the hanging hole
    r.paste(CLEAR, (0, 0), m)
    r = r.rotate(-45, center=P(64, 64), resample=Image.BICUBIC)
    img.alpha_composite(r)


def finder(img, d):  # a globe
    circle(d, 64, 64, 48)
    d.ellipse(P(42, 16) + P(86, 112), outline=WHITE, width=int(6 * SS))
    line(d, [(64, 16), (64, 112)], w=int(6 * SS))
    line(d, [(18, 64), (110, 64)], w=int(6 * SS))
    d.arc(P(22, 0) + P(106, 50), 30, 150, fill=WHITE, width=int(6 * SS))
    d.arc(P(22, 78) + P(106, 128), 210, 330, fill=WHITE, width=int(6 * SS))


def settings(img, d):  # a gear
    pts = []
    teeth = 8
    for i in range(teeth * 4):
        a = i / (teeth * 4) * math.tau - math.pi / 2
        r = 50 if (i % 4) in (1, 2) else 38
        pts.append(P(64 + math.cos(a) * r, 64 + math.sin(a) * r))
    d.polygon(pts, fill=WHITE)
    cut_circle(img, 64, 64, 16)


def mic(img, d):  # a microphone on its stand, with sound waves either side
    rrect(d, 46, 10, 82, 72, 18, fill=True)
    for y in (30, 43, 56):  # grille slots cut into the capsule
        m = Image.new("L", img.size, 0)
        ImageDraw.Draw(m).rounded_rectangle(P(56, y - 2.5) + P(82.5, y + 2.5), 2 * SS, fill=255)
        img.paste(CLEAR, (0, 0), m)
    d.arc(P(32, 28) + P(96, 92), 0, 180, fill=WHITE, width=W)
    line(d, [(36.5, 52), (36.5, 60)])
    line(d, [(91.5, 52), (91.5, 60)])
    line(d, [(64, 90), (64, 112)])
    line(d, [(44, 114), (84, 114)])
    d.arc(P(4, 24) + P(44, 72), 125, 235, fill=WHITE, width=int(6 * SS))
    d.arc(P(84, 24) + P(124, 72), -55, 55, fill=WHITE, width=int(6 * SS))


DRAW = {"vcb": mic, "eclipse": hub, "players": players, "rng": rng, "library": library, "news": news, "credits": credits, "reanim": reanim,
        "limbs": limbs, "ifly": ifly, "move": move, "esp": esp, "emotes": emotes, "vfx": vfx, "tools": tools,
        "finder": finder, "settings": settings, "hub": commands}


def voice_icons():
    """assets/voice/mic_v1.png and mic_off_v1.png: the mic button and the icons above heads (no waves; off = a slash)."""
    out = os.path.join(os.path.dirname(__file__), "..", "assets", "voice")
    os.makedirs(out, exist_ok=True)
    for name, off in (("mic_v1.png", False), ("mic_off_v1.png", True)):
        img = Image.new("RGBA", (C, C), CLEAR)
        d = ImageDraw.Draw(img)
        w = int(11 * SS)
        rrect(d, 44, 8, 84, 74, 20, fill=True)
        d.arc(P(26, 24) + P(102, 94), 0, 180, fill=WHITE, width=w)
        line(d, [(31.5, 50), (31.5, 60)], w)
        line(d, [(96.5, 50), (96.5, 60)], w)
        line(d, [(64, 92), (64, 114)], w)
        line(d, [(42, 116), (86, 116)], w)
        if off:
            m = Image.new("L", img.size, 0)
            ImageDraw.Draw(m).line([P(18, 14), P(110, 114)], fill=255, width=int(26 * SS))
            img.paste(CLEAR, (0, 0), m)
            line(ImageDraw.Draw(img), [(18, 14), (110, 114)], w)
        img.resize((CELL, CELL), Image.LANCZOS).save(os.path.join(out, name), optimize=True)


def main():
    voice_icons()
    rows = math.ceil(len(NAMES) / COLS)
    sheet = Image.new("RGBA", (CELL * COLS, CELL * rows), CLEAR)
    for i, name in enumerate(NAMES):
        img = Image.new("RGBA", (C, C), CLEAR)
        DRAW[name](img, ImageDraw.Draw(img))
        small = img.resize((CELL, CELL), Image.LANCZOS)
        sheet.alpha_composite(small, ((i % COLS) * CELL, (i // COLS) * CELL))
    out = os.path.join(os.path.dirname(__file__), "..", "assets", "dock", "icons_v4.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out, optimize=True)
    print("wrote", os.path.normpath(out), sheet.size)


if __name__ == "__main__":
    main()
