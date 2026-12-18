// The Aura previews' maths (credits/web/auraview_core.ts) on the real data: every aura in
// assets/auras/previews_v2.json and every VFX pack effect runs for a few seconds without a bad number.
// usage: node --experimental-strip-types tools/test_auraview.mjs
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const C = await import(join(root, "credits/web/auraview_core.ts"));
let fails = 0;
const check = (ok, what) => { console.log((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; };
const near = (a, b, e = 1e-6) => Math.abs(a - b) < e;
const finite = (a) => a.every((x) => Number.isFinite(x));

// ---- CFrame maths against Roblox's rules
const A = C.angles(0.3, 0.7, -0.2);
const I = C.mul(A, C.inv(A));
check(I.every((x, i) => near(x, C.ID[i])), "a CFrame times its inverse is the identity");
// CFrame.Angles(x, y, z) = Rx * Ry * Rz: turning (1, 0, 0) by Angles(0, pi / 2, 0) gives (0, 0, -1)
const p = C.vec(C.angles(0, Math.PI / 2, 0), [1, 0, 0]);
check(near(p[0], 0) && near(p[1], 0) && near(p[2], -1), "Angles(0, 90 degrees, 0) turns +X to -Z (Roblox's Y turn)");
const L = C.lookAt([0, 0, 0], [5, 0, 0]);
const f = C.vec(L, [0, 0, -1]);
check(near(f[0], 1) && near(f[2], 0), "lookAt points -Z at the target");
check(near(C.numAt([[0, 1, 0], [1, 3, 0]], 0.5), 2) && near(C.numAt([[0, 1, 1], [1, 1, 1]], 0.5, -1), 0), "NumberSequence value and envelope");
check(C.colAt([[0, 0, 0, 0, 0], [1, 1, 1, 1, 0]], 0.25).every((x) => near(x, 0.25)), "ColorSequence blend");
check(C.textureKey("rbxassetid://12345") === "rbx:12345" && C.textureKey("http://www.roblox.com/asset/?id=999") === "rbx:999"
  && C.textureKey("https://assetgame.roblox.com/asset/?id=4242") === "rbx:4242" && C.textureKey("rbxasset://textures/particles/sparkles_main.dds") === "spark" && C.textureKey("https://x.test/a.png") === "https://x.test/a.png"
  && C.textureKey("") === "glow", "texture names: uploaded ids, Roblox's own pictures, links");
check(C.commas(100000000) === "100,000,000", "odds with commas like the script");

// ---- particles
const sim = new C.EmitterSim({ Rate: 20, Lifetime: [1, 1], Speed: [5, 5], EmissionDirection: 1, Size: [[0, 1, 0], [1, 1, 0]] }, null, 3);
for (let i = 0; i < 30; i++) sim.step(1 / 30, C.cf(0, 0, 0));
const up = sim.parts.every((q) => q.v[1] > 4.9 && Math.abs(q.v[0]) < 1e-9);
check(sim.parts.length >= 18 && sim.parts.length <= 21 && up, `Rate 20 for 1 s ~ 20 particles going up (got ${sim.parts.length})`);
for (let i = 0; i < 31; i++) sim.step(1 / 30, C.cf(0, 0, 0));
check(sim.parts.every((q) => q.age < 1), "particles die at the end of their lifetime");
const look = sim.look(sim.parts[0], C.ID);
check(near(look.size, 2 * C.SPAN / 2 * 1), "a particle of Size 1 is drawn SPAN (2) studs across");
const fb = new C.EmitterSim({ Rate: 0, Lifetime: [2, 2], FlipbookLayout: 3, FlipbookMode: 1 }, null, 1);
fb.emit(1, C.ID); fb.parts[0].age = 1;
check(fb.look(fb.parts[0], C.ID).frame === 32 && fb.look(fb.parts[0], C.ID).grid === 8, "OneShot flipbook: half way through an 8x8 sheet = frame 32");
check(C.partShape({ c: "Part", size: [2, 2, 2], k: [{ c: "SpecialMesh", p: { MeshType: 3, Scale: [1, 1, 1] } }] }).shape === "ball"
  && C.partShape({ c: "Part", size: [1, 5, 1], mesh: { MeshId: "x" } }) === null
  && C.partShape({ c: "Part", size: [2, 2.2, 2], mesh: { MeshId: "x" } }).shape === "ball", "meshes: a sphere mesh is a ball, an odd uploaded mesh is left out");

// ---- every aura in the data
const data = JSON.parse(readFileSync(join(root, "assets/auras/previews_v2.json"), "utf8"));
const index = JSON.parse(readFileSync(join(root, "assets/vfx/index_v2.json"), "utf8"));
const list = C.catalog(data, index);
const ids = new Set(list.map((e) => e.id));
check(ids.size === list.length, `every aura id is different (${list.length} auras)`);
check(data.builtin.length === 10 && data.special.length === 2 && data.rarity.length === 36 && data.models.length > 100, "builtin 10, Gothic Tomes, 36 rarity, the AURAS.rbxm models");
const reaper = list.find((e) => e.id === "reaper");
check(reaper?.ownerOnly && reaper.kind === "special" && !reaper.odds, "Reaper is an Owner special outside the roll");
const view = C.auraFor(reaper, [255, 255, 255], "");
const rig = C.rigFor(reaper, "R15", C.ID);
const at = (t) => view.step(t, 1 / 30, rig.body, [0, 3, 14]).reaper;
const rest = at(0), flap = at(0.5);
check(flap.length === 7 && flap.every(p => finite(p.cf) && finite(p.size))
  && flap[2].cf[1] !== rest[2].cf[1] && flap[6].size[0] !== rest[6].size[0], "Reaper hinges move and the seal pulses");
// the rarity list in the data is the one in Eclipse.lua (names + odds)
const src = readFileSync(join(root, "Eclipse.lua"), "utf8");
const luaRarity = [...src.slice(src.indexOf("    A.LIST = {"), src.indexOf("    function A.find(q)")).matchAll(/\{ "([^"]+)", (\d+), rgb/g)].map((m) => m[1] + "|" + m[2]);
check(luaRarity.join(",") === data.rarity.map((r) => r.name + "|" + r.odds).join(","), "rarity names and odds match UIAPI.Rarity.LIST");
const kinds = new Set(data.rarity.flatMap((r) => r.layers.map((l) => l.kind)));
check([...kinds].every((k) => ["ring", "orbit", "wings", "rune", "pillar", "bolts", "rain", "halo", "spikes", "moon", "curtain", "suck", "particles"].includes(k)), "every rarity layer kind has a builder");

function run(entry, seconds = 3) {
  const aura = C.auraFor(entry, [255, 122, 47], "https://x.test/");
  if (!aura) return { bad: "no aura" };
  const rootCF = C.floorRoot(entry);
  const { body } = C.rigFor(entry, "R6", rootCF);
  let prims = 0, parts = 0, bad = null;
  for (let i = 0; i < seconds * 30; i++) {
    const fr = aura.step(i / 30, 1 / 30, body, [10, 5, 10]);
    prims = fr.prims.length;
    parts = fr.emitters.reduce((n, e) => n + e.sim.parts.length, 0);
    for (const pr of fr.prims) if (!finite(pr.cf) || !finite(pr.size)) bad = "prim " + pr.shape;
    for (const e of fr.emitters) for (const q of e.sim.parts) { const l = e.sim.look(q, e.frame); if (!finite(l.p) || !Number.isFinite(l.size)) bad = "particle"; }
    for (const b of fr.beams) if (!finite(b.a) || !finite(b.b)) bad = "beam";
  }
  return { prims, parts, bad };
}
let empty = [], broken = [];
for (const e of list.filter((e) => e.kind !== "vfx")) {
  const r = run(e);
  if (r.bad) broken.push(e.id + ": " + r.bad);
  else if (r.prims + r.parts === 0 && e.id !== "glow" && e.id !== "trail") empty.push(e.id);
}
check(broken.length === 0, "every built-in / rarity / model / Gothic aura runs 3 s with only finite numbers " + broken.slice(0, 5).join("; "));
check(empty.length === 0, `auras that show nothing after 3 s: ${empty.length} (${empty.join(", ")})`);
// the VFX packs (vfx_<id> auras), effect by effect
const packs = {};
let vbroken = [], vrun = 0;
for (const e of list.filter((e) => e.kind === "vfx")) {
  packs[e.file] ||= JSON.parse(readFileSync(join(root, "assets/vfx", e.file), "utf8"));
  e.fx = C.fxFromPack(packs[e.file], e.id);
  if (!e.fx) { vbroken.push(e.id + ": not in its pack"); continue; }
  const r = run(e, 1);
  vrun++;
  if (r.bad) vbroken.push(e.id + ": " + r.bad);
}
check(vbroken.length === 0 && vrun === index.length, `all ${index.length} VFX effects found in their packs and run 1 s ${vbroken.slice(0, 5).join("; ")}`);
for(const e of list.filter(x=>x.clips))for(const clip of e.clips){
  const sample=t=>{
    const rig=C.rigFor(e,"R6",C.floorRoot(e));
    const bones=C.poseRig(e,rig,t,clip.name);
    return [...bones,...rig.boxes].flatMap(b=>b.cf);
  }
  const a=sample(0),b=sample(.61);
  check(finite(a)&&finite(b)&&a.some((x,i)=>Math.abs(x-b[i])>.001),clip.name+" moves");
}
check(list.filter(e=>e.fx?.anim).length===16,"all authored VFX tracks present");
check(near(C.jointAt([[0,C.ID],[2,C.angles(0,Math.PI,0)]],1,2)[5],1),"rotation interpolates through quarter turn");
// the filter
check(C.filterCatalog(list, "eclipse", "rarity").every((e) => e.kind === "rarity" && /eclipse/i.test(e.name)) && C.filterCatalog(list, "", "all").length === list.length, "search + kind filter");
console.log(fails ? fails + " FAILED" : "ALL OK");
process.exit(fails ? 1 : 0);
