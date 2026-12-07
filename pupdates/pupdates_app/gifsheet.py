"""Animated tag pictures: Roblox shows only a GIF's first frame, so a GIF becomes one sprite sheet
(every frame in a grid on one PNG) plus the frame info Puppy Admin needs to play it as a flipbook
(ImageRectOffset / ImageRectSize, Tags.stepAnim). A still PNG of the first frame goes in the tag's
normal image field, so older Puppy Admin builds show a picture instead of the whole sheet.

Limits (the same in Tags.cleanAnim, tags.clean_anim and Tags.kt): at most 64 frames (longer GIFs
keep 64 evenly spread frames, each lasting as long as the frames it stands for), a sheet of at
most 1024 x 1024 (Roblox shrinks bigger images, which would break the frame rectangles), frames
of at most 256 px, delays 20-10000 ms (0 or 10 ms count as 100 ms, as browsers do).
The maths is pure (checked in tests); `make` needs Pillow.
"""
import hashlib
import io
import math

from . import tags

MAX_FRAMES = tags.ANIM_MAX_FRAMES
SHEET_MAX = tags.ANIM_SHEET_MAX
CELL_MAX = 256
STILL_MAX = 420
MAX_GIF = 15 * 1024 * 1024
MAX_SOURCE_FRAMES = 2000
TARGET_BYTES = 1024 * 1024   # sheets above this are redrawn smaller (every viewer downloads it)

try:
    from PIL import Image
except ImportError:
    Image = None


def is_gif(data):
    return data[:6] in (b"GIF87a", b"GIF89a")


def fix_delay(ms):
    """GIF frame time in ms as browsers play it."""
    if ms is None or not isinstance(ms, (int, float)) or ms != ms or ms <= 10:
        return 100
    return int(max(tags.ANIM_DELAY[0], min(tags.ANIM_DELAY[1], round(ms))))


def pick_frames(delays, limit=MAX_FRAMES):
    """(kept frame indices, their delays). Over the limit, evenly spread frames are kept and each
    lasts as long as the frames it stands for, so the loop keeps its length."""
    n = len(delays)
    if n <= limit:
        return list(range(n)), [fix_delay(d) for d in delays]
    idx = [k * n // limit for k in range(limit)]
    out = []
    for k, i in enumerate(idx):
        j = idx[k + 1] if k + 1 < limit else n
        out.append(fix_delay(sum(fix_delay(d) for d in delays[i:j])))
    return idx, out


def grid(n, width, height, sheet=SHEET_MAX, cell=CELL_MAX, scale_cap=1.0):
    """(cols, rows, w, h): the frame size on the sheet as large as it can be (never above the
    original or `cell`) with every frame on one sheet of at most sheet x sheet."""
    best = None
    for cols in range(1, n + 1):
        rows = -(-n // cols)
        s = min(scale_cap, sheet / (cols * width), sheet / (rows * height), cell / max(width, height))
        key = (s, -(cols * rows - n), -abs(cols - rows))
        if best is None or key > best[0]:
            best = (key, cols, rows, s)
    _, cols, rows, s = best
    w, h = max(1, int(width * s)), max(1, int(height * s))
    return cols, rows, w, h


def frame_at(delays, t_ms):
    """Which frame shows t_ms into a loop (Tags.animFrame in Puppy Admin)."""
    total = sum(delays)
    if total <= 0:
        return 0
    t = t_ms % total
    for i, d in enumerate(delays):
        if t < d:
            return i
        t -= d
    return len(delays) - 1


def frame_box(anim, i):
    """(x, y, w, h) of frame i on the sheet."""
    c = anim["cols"]
    return (i % c) * anim["w"], (i // c) * anim["h"], anim["w"], anim["h"]


# ------------------------------------------------------------------ Pillow
class Sheet:
    def __init__(self, png, still, info, source_frames):
        self.png, self.still, self.info, self.source_frames = png, still, info, source_frames

    def names(self):
        """Content-hash file names in the repository (a changed picture is a new file: Puppy Admin caches by link)."""
        return (tags.ANIM_DIR + hashlib.sha1(self.png).hexdigest()[:16] + ".png",
                tags.ANIM_DIR + hashlib.sha1(self.still).hexdigest()[:16] + "_still.png")


def _png(img, small):
    buf = io.BytesIO()
    if small:
        img = img.quantize(256, method=Image.Quantize.FASTOCTREE)
    img.save(buf, "PNG", optimize=True)
    return buf.getvalue()


def make(data):
    """A Sheet from GIF bytes. Raises ValueError with a readable reason."""
    if Image is None:
        raise ValueError("Turning a GIF into an animated tag needs Pillow (pip install pillow); Pupdates.exe has it built in")
    if len(data) > MAX_GIF:
        raise ValueError("That GIF is bigger than %d MB" % (MAX_GIF // (1024 * 1024)))
    if not is_gif(data):
        raise ValueError("That file is not a GIF")
    try:
        im = Image.open(io.BytesIO(data))
        n = getattr(im, "n_frames", 1)
        width, height = im.size
    except Exception as e:
        raise ValueError("Could not read the GIF (%s)" % e)
    if n < 2:
        raise ValueError("That GIF has one frame: use it as a normal picture (PNG is safest)")
    if n > MAX_SOURCE_FRAMES or width > 4096 or height > 4096 or width < 1 or height < 1:
        raise ValueError("That GIF is too large (at most %d frames and 4096 x 4096)" % MAX_SOURCE_FRAMES)
    delays = []
    for i in range(n):
        im.seek(i)
        delays.append(im.info.get("duration"))
    keep, kept_delays = pick_frames(delays)
    frames = []
    for i in keep:              # Pillow puts each frame together with the ones before it (disposal)
        im.seek(i)
        frames.append(im.convert("RGBA"))
    still = frames[0].copy()
    still.thumbnail((STILL_MAX, STILL_MAX), Image.LANCZOS)
    still_png = _png(still, False)
    cap = 1.0
    for _ in range(6):
        cols, rows, w, h = grid(len(frames), width, height, scale_cap=cap)
        sheet = Image.new("RGBA", (cols * w, rows * h), (0, 0, 0, 0))
        for k, f in enumerate(frames):
            cell = f if f.size == (w, h) else f.resize((w, h), Image.LANCZOS)
            sheet.paste(cell, ((k % cols) * w, (k // cols) * h))
        png = _png(sheet, True)
        if len(png) <= TARGET_BYTES or w <= 16:
            break
        cap = min(cap, w / width) * 0.8
    info = {"cols": cols, "rows": rows, "frames": len(frames), "w": w, "h": h, "delays": kept_delays}
    return Sheet(png, still_png, info, n)


def upload(sheet, token, opener=None):
    """Puts the sheet and the still on the repository; returns (image link, anim) for the tag."""
    sheet_path, still_path = sheet.names()
    sheet_url = tags.put_file(sheet_path, sheet.png, token, "Pupdates: animated tag picture", opener)
    still_url = tags.put_file(still_path, sheet.still, token, "Pupdates: animated tag picture (still)", opener)
    anim = dict(sheet.info, sheet=sheet_url, src=still_url)
    return still_url, tags.clean_anim(anim, still_url)
