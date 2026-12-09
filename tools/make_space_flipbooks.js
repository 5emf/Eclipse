// Space Sun flipbooks for Puppy Admin, from the owner's sprite sheets (assets/space/source/flip_sheet_*.png,
// fire on black; owner: "Incorporate these using vfx skills as the new space sun vfx").
// Writes 1024 x 1024 4 x 4 flipbooks (256 px a frame, 16 frames; the roblox-vfx skill's flipbook rules:
// Grid4x4, a few empty pixels inside every cell so frames do not bleed into each other):
//   sun_corona_flip_v1.png  the corona ring, 16 frames of the ring boiling (Loop). Every frame is centred
//                           on the ring and scaled so its dark hole is the same size (no jitter); the hole
//                           share of the cell is printed (RS.CORONA_FLIP_HOLE).
//   sun_column_flip_v1.png  the twisted column (Loop), base at the bottom of each cell, centred
//   sun_arch_flip_v1.png    an arch erupting: grows, holds, fades (OneShot over a prominence's life), base
//                           at the bottom of each cell; the strip of surface under it fades out (the Sun's
//                           own ball is the surface)
//   reentry_fireball_flip_v1.png  the re-entry fireball from the owner's clips (reentry_fireball_a / _b.gif):
//                           violet streak -> white-hot head in an orange fireball -> dying down (OneShot over
//                           the hot part of the drop), head pinned at x 0.5 and the printed height
// Roblox draws a particle 2 x its Size across (measured in Studio), so Puppy Admin sizes these by width / 2.
// Alpha = brightness above the black level, colour unpremultiplied (brightest channel = 1), so a texture
// drawn with LightEmission 1 adds the picture back as it was. Frames of one set share one scale (taken from
// the largest frame) so nothing pumps in size as the frames play.
// No packages: Node's zlib + the small PNG reader / writer below (8-bit RGB / RGBA, not interlaced).
// Run: node tools/make_space_flipbooks.js
"use strict";
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const ROOT = path.dirname(__dirname);
const SRC = path.join(ROOT, "assets", "space", "source");
const OUT = path.join(ROOT, "assets", "space");
const BLACK = 0.04;
const CELL = 256, GRID = 4, PAD = 6;

// ------------------------------------------------------------------ PNG
function readPng(file) {
  const b = fs.readFileSync(file);
  let o = 8, w = 0, h = 0, ct = 0, idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o), type = b.toString("ascii", o + 4, o + 8), d = b.subarray(o + 8, o + 8 + len);
    if (type === "IHDR") {
      w = d.readUInt32BE(0); h = d.readUInt32BE(4); ct = d[9];
      if (d[8] !== 8 || (ct !== 2 && ct !== 6) || d[12] !== 0) throw new Error(file + ": only 8-bit RGB / RGBA, not interlaced");
    } else if (type === "IDAT") idat.push(d);
    else if (type === "IEND") break;
    o += 12 + len;
  }
  const bpp = ct === 6 ? 4 : 3, stride = w * bpp;
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const px = Buffer.alloc(w * h * bpp);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)], src = y * (stride + 1) + 1, dst = y * stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? px[dst + x - bpp] : 0, up = y > 0 ? px[dst - stride + x] : 0, c = (x >= bpp && y > 0) ? px[dst - stride + x - bpp] : 0;
      let v = raw[src + x];
      if (f === 1) v += a; else if (f === 2) v += up; else if (f === 3) v += (a + up) >> 1;
      else if (f === 4) { const p = a + up - c, pa = Math.abs(p - a), pb = Math.abs(p - up), pc = Math.abs(p - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? up : c); }
      px[dst + x] = v & 255;
    }
  }
  return { w, h, bpp, px };
}
function crc32(buf) {
  let c, crc = 0xffffffff;
  for (let n = 0; n < buf.length; n++) {
    c = (crc ^ buf[n]) & 255;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    crc = (crc >>> 8) ^ c;
  }
  return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, c]);
}
function writePng(file, w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 1; // Sub filter: smaller files for smooth fire
    for (let x = 0; x < w * 4; x++) {
      const v = rgba[y * w * 4 + x], left = x >= 4 ? rgba[y * w * 4 + x - 4] : 0;
      raw[y * (w * 4 + 1) + 1 + x] = (v - left) & 255;
    }
  }
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ih),
    chunk("IDAT", zlib.deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]));
}

// ------------------------------------------------------------------ frames
const sstep = (e0, e1, x) => { const t = Math.min(1, Math.max(0, (x - e0) / (e1 - e0))); return t * t * (3 - 2 * t); };
function bright(img, x, y) { const o = (y * img.w + x) * img.bpp, p = img.px; return Math.max(p[o], p[o + 1], p[o + 2]) / 255; }
function spans(prof, thr, minGap, minLen) {
  const out = []; let s = -1, gap = 0;
  for (let i = 0; i <= prof.length; i++) {
    const on = i < prof.length && prof[i] > thr;
    if (on) { if (s < 0) s = i; gap = 0; } else if (s >= 0) {
      gap++;
      if (gap >= minGap || i === prof.length) { const e = i - gap; if (e - s + 1 >= minLen) out.push([s, e]); s = -1; gap = 0; }
    }
  }
  return out;
}
// frames inside each column strip [x0, x1]: rows with fire, split at dark gaps
function framesInStrips(img, strips, y0, y1, minGap) {
  const out = [];
  for (const [x0, x1] of strips) {
    const prof = [];
    for (let y = y0; y < y1; y++) { let c = 0; for (let x = x0; x <= x1; x++) if (bright(img, x, y) > 0.16) c++; prof.push(c); }
    for (const [a, b] of spans(prof, 1, minGap, 30)) out.push({ x0, x1, y0: a + y0, y1: b + y0 });
  }
  return out;
}
// frames inside each column strip, n rows a strip: cut at the darkest row near each expected boundary,
// then trim every frame to its fire (for sheets whose frames touch)
function framesGrid(img, strips, y0, y1, n) {
  const out = [];
  strips.forEach(([x0, x1], col) => {
    const prof = [];
    for (let y = y0; y < y1; y++) { let c = 0; for (let x = x0; x <= x1; x++) if (bright(img, x, y) > 0.16) c++; prof.push(c); }
    let a = 0, b = prof.length - 1;
    while (a < b && prof[a] <= 1) a++;
    while (b > a && prof[b] <= 1) b--;
    const len = (b - a) / n, win = Math.max(4, Math.round(len * 0.18)), cuts = [a];
    for (let k = 1; k < n; k++) {
      const e = Math.round(a + k * len);
      let best = e;
      for (let y = e - win; y <= e + win; y++) if (prof[y] < prof[best]) best = y;
      cuts.push(best);
    }
    cuts.push(b + 1);
    for (let k = 0; k < n; k++) {
      let s = cuts[k], e = cuts[k + 1] - 1;
      while (s < e && prof[s] <= 1) s++;
      while (e > s && prof[e] <= 1) e--;
      out.push({ x0, x1, y0: s + y0, y1: e + y0, row: k, col });
    }
  });
  // play order: across each row of the sheet, then down
  return out.sort((p, q) => (p.row - q.row) || (p.col - q.col));
}
// one frame -> float arrays of colour (unpremultiplied) and alpha, with soft edges
function toRgba(img, f, fade) {
  const w = f.x1 - f.x0 + 1, h = f.y1 - f.y0 + 1;
  const col = new Float32Array(w * h * 3), a = new Float32Array(w * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const o = ((f.y0 + y) * img.w + f.x0 + x) * img.bpp, p = img.px;
    const r = p[o] / 255, g = p[o + 1] / 255, bl = p[o + 2] / 255, m = Math.max(r, g, bl);
    const u = (x + 0.5) / w, v = (y + 0.5) / h;
    let al = Math.min(1, Math.max(0, (m - BLACK) / (1 - BLACK)));
    al *= sstep(0, fade.l, u) * sstep(1, 1 - fade.r, u) * sstep(0, fade.t, v) * sstep(1, 1 - fade.b, v);
    a[y * w + x] = al;
    const k = y * w + x;
    col[k * 3] = m > 1e-4 ? r / m : 1; col[k * 3 + 1] = m > 1e-4 ? g / m : 0.5; col[k * 3 + 2] = m > 1e-4 ? bl / m : 0;
  }
  return { w, h, col, a };
}
// box-filtered resample of a frame into the sheet: dest rectangle (dx, dy, dw, dh), premultiplied while averaging
function blit(sheet, fr, dx, dy, dw, dh) {
  for (let y = 0; y < dh; y++) {
    const sy0 = y * fr.h / dh, sy1 = (y + 1) * fr.h / dh;
    for (let x = 0; x < dw; x++) {
      const sx0 = x * fr.w / dw, sx1 = (x + 1) * fr.w / dw;
      let sa = 0, sr = 0, sg = 0, sb = 0, sw = 0;
      for (let yy = Math.floor(sy0); yy < Math.ceil(sy1); yy++) {
        const wy = Math.min(sy1, yy + 1) - Math.max(sy0, yy);
        if (yy < 0 || yy >= fr.h || wy <= 0) continue;
        for (let xx = Math.floor(sx0); xx < Math.ceil(sx1); xx++) {
          const wx = Math.min(sx1, xx + 1) - Math.max(sx0, xx);
          if (xx < 0 || xx >= fr.w || wx <= 0) continue;
          const wgt = wx * wy, k = yy * fr.w + xx, al = fr.a[k];
          sw += wgt; sa += al * wgt; sr += fr.col[k * 3] * al * wgt; sg += fr.col[k * 3 + 1] * al * wgt; sb += fr.col[k * 3 + 2] * al * wgt;
        }
      }
      const X = dx + x, Y = dy + y;
      if (sw <= 0 || X < 0 || Y < 0 || X >= sheet.size || Y >= sheet.size) continue;
      const al = sa / sw;
      let r = sa > 1e-6 ? sr / sa : 0, g = sa > 1e-6 ? sg / sa : 0, b = sa > 1e-6 ? sb / sa : 0;
      const m = Math.max(r, g, b, 1e-4); r /= m; g /= m; b /= m;
      const o = (Y * sheet.size + X) * 4, A = Math.round(al * 255);
      sheet.px[o] = A ? Math.round(r * 255) : 0; sheet.px[o + 1] = A ? Math.round(g * 255) : 0;
      sheet.px[o + 2] = A ? Math.round(b * 255) : 0; sheet.px[o + 3] = A;
    }
  }
}
function newSheet() { return { size: CELL * GRID, px: Buffer.alloc(CELL * GRID * CELL * GRID * 4) }; }
const pick16 = (n) => Array.from({ length: 16 }, (_, i) => Math.round(i * (n - 1) / 15));
function cellOf(i) { return { cx: (i % GRID) * CELL, cy: Math.floor(i / GRID) * CELL }; }

// ring centre (alpha-weighted centroid) and the dark hole's radius (median first hit over 360 directions)
function ringFit(fr) {
  let sx = 0, sy = 0, s = 0;
  for (let y = 0; y < fr.h; y++) for (let x = 0; x < fr.w; x++) { const al = fr.a[y * fr.w + x]; if (al > 0.3) { sx += x * al; sy += y * al; s += al; } }
  const cx = sx / s, cy = sy / s, hits = [], outs = [];
  for (let i = 0; i < 360; i++) {
    const ang = i * Math.PI / 180, dx = Math.cos(ang), dy = Math.sin(ang);
    let first = -1, last = -1;
    for (let r = 2; r < Math.max(fr.w, fr.h); r += 0.5) {
      const x = Math.round(cx + dx * r), y = Math.round(cy + dy * r);
      if (x < 0 || y < 0 || x >= fr.w || y >= fr.h) break;
      const al = fr.a[y * fr.w + x];
      if (first < 0 && al > 0.35) first = r;
      if (al > 0.06) last = r;
    }
    if (first > 0) hits.push(first);
    if (last > 0) outs.push(last);
  }
  hits.sort((p, q) => p - q); outs.sort((p, q) => p - q);
  return { cx, cy, hole: hits[hits.length >> 1], outer: outs[Math.floor(outs.length * 0.97)] };
}

function corona() {
  const img = readPng(path.join(SRC, "flip_sheet_a.png"));
  const strips = [[640, 815], [820, 992], [998, 1168], [1175, 1345], [1352, 1522]];
  const frames = framesGrid(img, strips, 0, 602, 4);
  const fr = pick16(frames.length).map((i) => toRgba(img, frames[i], { l: 0.02, r: 0.02, t: 0.02, b: 0.02 }));
  const fits = fr.map(ringFit);
  // one hole size for every frame: as big as fits the widest flare inside the cell
  const half = CELL / 2 - PAD;
  const hole = Math.min(...fits.map((f) => half * f.hole / f.outer));
  const sheet = newSheet();
  fr.forEach((f, i) => {
    const s = hole / fits[i].hole, { cx, cy } = cellOf(i);
    const dw = Math.round(f.w * s), dh = Math.round(f.h * s);
    const dx = Math.round(cx + CELL / 2 - fits[i].cx * s), dy = Math.round(cy + CELL / 2 - fits[i].cy * s);
    // clip to the cell (minus the padding) so nothing bleeds into the next frame
    const tmp = newSheet(); blit(tmp, f, dx, dy, dw, dh);
    copyCell(tmp, sheet, cx, cy);
  });
  writePng(path.join(OUT, "sun_corona_flip_v1.png"), sheet.size, sheet.size, sheet.px);
  console.log("sun_corona_flip_v1.png  %d source frames, hole diameter / cell = %s", frames.length, (2 * hole / CELL).toFixed(4));
}
function copyCell(from, to, cx, cy) {
  for (let y = cy + PAD; y < cy + CELL - PAD; y++) for (let x = cx + PAD; x < cx + CELL - PAD; x++) {
    const o = (y * to.size + x) * 4;
    from.px.copy(to.px, o, o, o + 4);
  }
}
// column / arch: one scale for the set (the largest frame fits the cell), base on the cell's bottom, centred
function standing(name, file, strips, y0, y1, rows, fade) {
  const img = readPng(path.join(SRC, file));
  const frames = framesGrid(img, strips, y0, y1, rows);
  const fr = pick16(frames.length).map((i) => toRgba(img, frames[i], fade));
  const inner = CELL - 2 * PAD;
  const s = Math.min(...fr.map((f) => Math.min(inner / f.w, inner / f.h)));
  const sheet = newSheet();
  fr.forEach((f, i) => {
    const { cx, cy } = cellOf(i);
    const dw = Math.round(f.w * s), dh = Math.round(f.h * s);
    const tmp = newSheet(); blit(tmp, f, cx + Math.round((CELL - dw) / 2), cy + CELL - PAD - dh, dw, dh);
    copyCell(tmp, sheet, cx, cy);
  });
  writePng(path.join(OUT, name), sheet.size, sheet.size, sheet.px);
  const hs = fr.map((f) => f.h * s / CELL), ws = fr.map((f) => f.w * s / CELL);
  console.log("%s  %d source frames, frame width %s-%s / height %s-%s of the cell", name, frames.length,
    Math.min(...ws).toFixed(3), Math.max(...ws).toFixed(3), Math.min(...hs).toFixed(3), Math.max(...hs).toFixed(3));
}

// ------------------------------------------------------------------ GIF (the re-entry fireball clips)
function readGif(file) {
  const b = fs.readFileSync(file);
  if (b.toString("ascii", 0, 3) !== "GIF") throw new Error(file + ": not a GIF");
  const W = b.readUInt16LE(6), H = b.readUInt16LE(8), flags = b[10];
  let o = 13, gct = null;
  if (flags & 0x80) { const n = 3 << ((flags & 7) + 1); gct = b.subarray(o, o + n); o += n; }
  const canvas = Buffer.alloc(W * H * 4), frames = [];
  let trans = -1, disposal = 0;
  while (o < b.length) {
    const t = b[o++];
    if (t === 0x3b) break;
    if (t === 0x21) {
      const label = b[o++];
      if (label === 0xf9) { const pf = b[o + 1]; disposal = (pf >> 2) & 7; trans = (pf & 1) ? b[o + 4] : -1; }
      while (b[o] !== 0) o += b[o] + 1;
      o++;
      continue;
    }
    if (t !== 0x2c) throw new Error(file + ": bad block");
    const fx = b.readUInt16LE(o), fy = b.readUInt16LE(o + 2), fw = b.readUInt16LE(o + 4), fh = b.readUInt16LE(o + 6), lf = b[o + 8];
    o += 9;
    let ct = gct;
    if (lf & 0x80) { const n = 3 << ((lf & 7) + 1); ct = b.subarray(o, o + n); o += n; }
    const interlaced = (lf & 0x40) !== 0, minCode = b[o++], data = [];
    while (b[o] !== 0) { data.push(b.subarray(o + 1, o + 1 + b[o])); o += b[o] + 1; }
    o++;
    const idx = lzw(Buffer.concat(data), minCode, fw * fh);
    const before = disposal === 3 ? Buffer.from(canvas) : null;
    const rows = [];
    if (interlaced) { for (const [s, st] of [[0, 8], [4, 8], [2, 4], [1, 2]]) for (let y = s; y < fh; y += st) rows.push(y); } else for (let y = 0; y < fh; y++) rows.push(y);
    rows.forEach((y, r) => {
      for (let x = 0; x < fw; x++) {
        const ci = idx[r * fw + x];
        if (ci === trans || ci === undefined) continue;
        const X = fx + x, Y = fy + y;
        if (X >= W || Y >= H) continue;
        const p = (Y * W + X) * 4;
        canvas[p] = ct[ci * 3]; canvas[p + 1] = ct[ci * 3 + 1]; canvas[p + 2] = ct[ci * 3 + 2]; canvas[p + 3] = 255;
      }
    });
    frames.push(Buffer.from(canvas));
    if (disposal === 2) for (let y = fy; y < fy + fh && y < H; y++) canvas.fill(0, (y * W + fx) * 4, (y * W + Math.min(W, fx + fw)) * 4);
    else if (disposal === 3 && before) before.copy(canvas);
    trans = -1; disposal = 0;
  }
  return { w: W, h: H, frames: frames.map((px) => ({ w: W, h: H, bpp: 4, px })) };
}
function lzw(data, minCode, count) {
  const out = new Uint8Array(count), clear = 1 << minCode, eoi = clear + 1;
  let size = minCode + 1, next = eoi + 1, prev = -1, n = 0, bits = 0, acc = 0, pos = 0;
  const prefix = new Int32Array(4096), suffix = new Uint8Array(4096), first = new Uint8Array(4096), stack = new Uint8Array(4097);
  for (let i = 0; i < clear; i++) { prefix[i] = -1; suffix[i] = i; first[i] = i; }
  while (n < count) {
    while (bits < size && pos < data.length) { acc |= data[pos++] << bits; bits += 8; }
    if (bits < size) break;
    const code = acc & ((1 << size) - 1); acc >>>= size; bits -= size;
    if (code === clear) { size = minCode + 1; next = eoi + 1; prev = -1; continue; }
    if (code === eoi) break;
    let c = code, sp = 0;
    if (prev >= 0 && code >= next) { stack[sp++] = first[prev]; c = prev; }
    while (c >= clear) { stack[sp++] = suffix[c]; c = prefix[c]; }
    stack[sp++] = c;
    const f = c;
    while (sp > 0 && n < count) out[n++] = stack[--sp];
    if (prev >= 0 && next < 4096) { prefix[next] = prev; suffix[next] = f; first[next] = first[prev]; next++; if (next === (1 << size) && size < 12) size++; }
    prev = code;
  }
  return out;
}
// the re-entry fireball (owner's clips; "Use these for reentry vfx as you deem accurate"). A body falling
// into the air first glows in a thin pink-violet streak of hot gas, then heats to a white-hot head in an
// orange fireball and dies down as it slows. Clip a's first four frames (upright, the violet streak) run
// into clip b's frames 4-9 (upright; flaring to its peak and dying down), one OneShot sheet over the hot
// part of the drop. Clips a / c tilt sideways at their peak, which a straight drop would not do, so their
// later frames are left out. Every frame is moved so its white-hot head sits on one point (the head
// stays put while the flame changes); 10 frames become 16 by mixing neighbours. Prints where the head
// is in the cell (S.FIREBALL.headX / headY) and how big the fire is.
function headOf(f) {
  // the white-hot head: the hottest, whitest pixels in the lower 45 % of the frame (weighted centroid)
  let sx = 0, sy = 0, sw = 0;
  for (let lim = 0.8; lim > 0.3 && sw < 4; lim -= 0.1) {
    sx = sy = sw = 0;
    for (let y = Math.floor(f.h * 0.55); y < f.h; y++) for (let x = 0; x < f.w; x++) {
      const i = y * f.w + x;
      const white = Math.min(f.col[i * 3], f.col[i * 3 + 1], f.col[i * 3 + 2]) * f.a[i];
      if (white > lim) { const w = white * white; sx += x * w; sy += y * w; sw += w; }
    }
  }
  return { x: sx / sw, y: sy / sw };
}
function fireball() {
  const ga = readGif(path.join(SRC, "reentry_fireball_a.gif")), gb = readGif(path.join(SRC, "reentry_fireball_b.gif"));
  const src = ga.frames.slice(0, 4).concat(gb.frames.slice(3, 9));
  const fr = src.map((img) => toRgba(img, { x0: 0, y0: 0, x1: img.w - 1, y1: img.h - 1 }, { l: 0.03, r: 0.03, t: 0.05, b: 0.02 }));
  const heads = fr.map(headOf);
  // one box round the fire of every frame, measured from each frame's head
  let L = 1e9, T = 1e9, R = -1e9, B = -1e9;
  fr.forEach((f, k) => {
    for (let y = 0; y < f.h; y++) for (let x = 0; x < f.w; x++) if (f.a[y * f.w + x] > 0.05) {
      const dx = x - heads[k].x, dy = y - heads[k].y;
      if (dx < L) L = dx; if (dx > R) R = dx; if (dy < T) T = dy; if (dy > B) B = dy;
    }
  });
  const cw = Math.ceil(R - L) + 1, ch = Math.ceil(B - T) + 1;
  const crop = (f, hd) => {
    const out = { w: cw, h: ch, col: new Float32Array(cw * ch * 3), a: new Float32Array(cw * ch) };
    const ox = Math.round(hd.x + L), oy = Math.round(hd.y + T);
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
      const X = x + ox, Y = y + oy;
      if (X < 0 || Y < 0 || X >= f.w || Y >= f.h) continue;
      const s = Y * f.w + X, d = y * cw + x;
      out.a[d] = f.a[s]; out.col[d * 3] = f.col[s * 3]; out.col[d * 3 + 1] = f.col[s * 3 + 1]; out.col[d * 3 + 2] = f.col[s * 3 + 2];
    }
    return out;
  };
  const cr = fr.map((f, k) => crop(f, heads[k]));
  const mix = (p, q, t) => {
    const out = { w: cw, h: ch, col: new Float32Array(cw * ch * 3), a: new Float32Array(cw * ch) };
    for (let i = 0; i < cw * ch; i++) {
      const ap = p.a[i] * (1 - t), aq = q.a[i] * t, al = ap + aq;
      out.a[i] = al;
      for (let c = 0; c < 3; c++) out.col[i * 3 + c] = al > 1e-6 ? (p.col[i * 3 + c] * ap + q.col[i * 3 + c] * aq) / al : 0;
    }
    return out;
  };
  const seq = Array.from({ length: 16 }, (_, i) => {
    const u = i * (cr.length - 1) / 15, k = Math.floor(u), t = u - k;
    return t < 1e-3 || k >= cr.length - 1 ? cr[Math.min(k, cr.length - 1)] : mix(cr[k], cr[k + 1], t);
  });
  // the head on the cell's centre line; the box fills the cell's height
  const inner = CELL - 2 * PAD, half = Math.max(-L, R);
  const s = Math.min(inner / ch, inner / (2 * half));
  const dw = Math.round(cw * s), dh = Math.round(ch * s);
  const sheet = newSheet();
  seq.forEach((f, i) => {
    const { cx, cy } = cellOf(i);
    const tmp = newSheet(); blit(tmp, f, cx + Math.round(CELL / 2 + L * s), cy + CELL - PAD - dh, dw, dh);
    copyCell(tmp, sheet, cx, cy);
  });
  writePng(path.join(OUT, "reentry_fireball_flip_v1.png"), sheet.size, sheet.size, sheet.px);
  const headY = (CELL - PAD - dh - T * s) / CELL;
  console.log("reentry_fireball_flip_v1.png  %d clip frames, fire %sx%s of the cell, head at x 0.5, y %s of the cell from the top",
    fr.length, (dw / CELL).toFixed(3), (dh / CELL).toFixed(3), headY.toFixed(3));
}

if (require.main === module) {
  fireball();
  corona();
  // the twisted column: sheet a's left half, 4 x 4
  standing("sun_column_flip_v1.png", "flip_sheet_a.png", [[18, 155], [158, 292], [294, 430], [432, 566]], 0, 1024, 4,
    { l: 0.06, r: 0.06, t: 0.06, b: 0.03 });
  // the erupting arch: sheet b's lower rows, 8 frames a row, 3 rows
  const archStrips = Array.from({ length: 8 }, (_, i) => [i * 192 + 2, i * 192 + 189]);
  standing("sun_arch_flip_v1.png", "flip_sheet_b.png", archStrips, 575, 1010, 3,
    { l: 0.05, r: 0.05, t: 0.04, b: 0.14 });
}
module.exports = { readPng, writePng, readGif, ringFit, framesInStrips, framesGrid, spans };
