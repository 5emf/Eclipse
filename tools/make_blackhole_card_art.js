// Black hole title card art for Puppy Admin (owner: a glint GIF as the idea, "a darker theme" with the text
// "Eclipsed Moments..." / "Will Still Come To Light..." while the black hole pulls you in). Original pictures,
// drawn in code (nothing from the GIF is used):
//   blackhole_star_v1.png      512 x 512 eight-point glint: four long thin rays, four short diagonal ones, a soft
//                              core and halo; white with the shape in alpha, so Puppy Admin tints it (ImageColor3)
//   blackhole_vignette_v1.png  256 x 256 dark vignette: black, see-through in the middle, opaque at the edges
// Run: node tools/make_blackhole_card_art.js
"use strict";
const path = require("path");
const { writePng } = require("./make_space_flipbooks.js");

const OUT = path.join(path.dirname(__dirname), "assets", "space");

function star(S) {
  const px = new Uint8Array(S * S * 4);
  const c = (S - 1) / 2;
  const rays = [];
  for (let k = 0; k < 8; k++) {
    const long = k % 2 === 0;
    rays.push({ a: (k * Math.PI) / 4, len: (long ? 0.49 : 0.27) * S, w: (long ? 0.016 : 0.012) * S });
  }
  for (let y = 0; y < S; y++) {
    for (let x = 0; x < S; x++) {
      const dx = x - c, dy = y - c;
      const r = Math.hypot(dx, dy);
      let v = Math.exp(-((r / (0.035 * S)) ** 2)) + 0.45 * Math.exp(-r / (0.07 * S)) + 0.12 * Math.exp(-r / (0.16 * S));
      for (const ray of rays) {
        const ux = Math.cos(ray.a), uy = Math.sin(ray.a);
        const along = dx * ux + dy * uy;
        if (along <= 0) continue;
        const t = along / ray.len;
        if (t >= 1) continue;
        const perp = Math.abs(-dx * uy + dy * ux);
        const width = ray.w * (1 - t) + 0.6;
        v += Math.exp(-((perp / width) ** 2)) * (1 - t) ** 1.6;
      }
      // fade to nothing before the edge so the square never shows
      const edge = Math.min(1, Math.max(0, (0.5 * S - r) / (0.04 * S)));
      const a = Math.min(1, v) * edge;
      const o = (y * S + x) * 4;
      px[o] = px[o + 1] = px[o + 2] = 255;
      px[o + 3] = Math.round(a * 255);
    }
  }
  return px;
}

function vignette(S) {
  const px = new Uint8Array(S * S * 4);
  const c = (S - 1) / 2;
  for (let y = 0; y < S; y++) {
    for (let x = 0; x < S; x++) {
      const r = Math.hypot((x - c) / c, (y - c) / c) / Math.SQRT2; // 0 centre .. 1 corner
      const t = Math.min(1, Math.max(0, (r - 0.25) / 0.75));
      const a = t * t * (3 - 2 * t);
      const o = (y * S + x) * 4;
      px[o] = px[o + 1] = px[o + 2] = 0;
      px[o + 3] = Math.round(a * 255);
    }
  }
  return px;
}

if (require.main === module) {
  writePng(path.join(OUT, "blackhole_star_v1.png"), 512, 512, star(512));
  writePng(path.join(OUT, "blackhole_vignette_v1.png"), 256, 256, vignette(256));
  console.log("wrote blackhole_star_v1.png, blackhole_vignette_v1.png");
}
module.exports = { star, vignette };
