// The website's credits rules (credits/web/credits.ts) must give exactly what the script gives
// (Eclipse.lua, the CREDITS block) on credits/fixtures.json. Runs the Lua side through lua5.4.
// usage: node --experimental-strip-types tools/test_credits.mjs [Eclipse.lua]
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const C = await import(join(root, "credits/web/credits.ts"));
const lua = JSON.parse(execFileSync("lua5.4", [join(root, "tools/test_credits.lua"), process.argv[2] || join(root, "Eclipse.lua"), "--dump"], { encoding: "utf8", maxBuffer: 1 << 26 }));
const fixtures = JSON.parse(readFileSync(join(root, "credits/fixtures.json"), "utf8"));

let fails = 0;
function same(a, b, path) {
  if (typeof a === "number" && typeof b === "number") {
    if (Math.abs(a - b) > 1e-9) { console.log(`FAIL ${path}: lua ${a} vs ts ${b}`); fails++; }
    return;
  }
  const emptyA = a && typeof a === "object" && Object.keys(a).length === 0;
  const emptyB = b && typeof b === "object" && Object.keys(b).length === 0;
  if (emptyA && emptyB) return;
  if (a === null || b === null || typeof a !== "object" || typeof b !== "object") {
    if (a !== b && !(a == null && b == null)) { console.log(`FAIL ${path}: lua ${JSON.stringify(a)} vs ts ${JSON.stringify(b)}`); fails++; }
    return;
  }
  const keys = new Set([...Object.keys(a), ...Object.keys(b)]);
  for (const k of keys) same(a[k], b[k], `${path}.${k}`);
}
fixtures.forEach((fx, n) => {
  const d = C.sanitize(fx);
  const lay = C.layout(d);
  const parts = [];
  for (const it of lay.items) {
    const e = d.entries[it.i - 1];
    if (e.kind === "person") parts.push(C.cardParts(d.layout, it.w, it.h, C.buttonsOf(e).length));
  }
  const subs = d.entries.filter((e) => e.kind === "person").map(C.subText);
  same(lua.results[n], { data: d, layout: lay, parts, subs }, `fixture ${n + 1}`);
});
const timing = [];
for (const style of C.INTROS) for (const k of [-0.5, 0, 0.3, 0.7, 1, 2]) timing.push([style, k, ...C.introAt(style, k)]);
same(lua.timing, timing, "introAt");
const rings = [];
for (const style of C.RINGS) for (const t of [0, 0.5, 1.7, 13.25]) for (const sp of [120, -300]) rings.push([style, t, sp, ...C.ringAt({ style, speed: sp, width: 3 }, t)]);
same(lua.rings, rings, "ringAt");
console.log(fails === 0 ? `ALL OK (${fixtures.length} fixtures, ${timing.length} entrance samples, ${rings.length} ring samples match the script)` : `${fails} FAILED`);
process.exit(fails === 0 ? 0 : 1);
