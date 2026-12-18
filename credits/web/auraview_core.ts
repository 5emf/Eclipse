// Eclipse control: the aura previews' maths, with no drawing library (auraview.ts draws it with three.js).
// Every aura Eclipse can wear, rebuilt from the same data the script uses:
//   builtin  - the ten Aura.register recipes at the top of Eclipse.lua (fire, sparkles, ... lightning)
//   rarity   - UIAPI.Rarity.LIST, each layer rebuilt like A.spawn's BUILD (ring, orbit, wings, rune, ...)
//   model    - AURAS.rbxm rigs (tools/make_aura_previews.py): parts, attachments, emitters, beams, trails, lights
//   vfx      - the VFX packs' effects (assets/vfx/*.json, worn as vfx_<id>), same format as model
//   special  - Gothic Tomes and Reaper
// Coordinates are Roblox's: studs, Y up, -Z forward, right-handed (three.js uses the same). A CFrame is 12 numbers
// (x, y, z, R00 .. R22, row major), like the exported data. Angles in radians unless a name says degrees.
// What is approximate is said where it is done; nothing here is checked against a live Roblox client.

export type CF = number[];
export type V3 = [number, number, number];
export type RGB = [number, number, number]; // 0..255
export const ID: CF = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1];

// ------------------------------------------------------------------ CFrame maths
export function cf(x: number, y: number, z: number): CF { return [x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1]; }
export function mul(a: CF, b: CF): CF {
  const o = new Array(12);
  for (let i = 0; i < 3; i++) {
    for (let j = 0; j < 3; j++) o[3 + i * 3 + j] = a[3 + i * 3] * b[3 + j] + a[4 + i * 3] * b[6 + j] + a[5 + i * 3] * b[9 + j];
    o[i] = a[i] + a[3 + i * 3] * b[0] + a[4 + i * 3] * b[1] + a[5 + i * 3] * b[2];
  }
  return o;
}
export function inv(a: CF): CF {
  const r = [a[3], a[6], a[9], a[4], a[7], a[10], a[5], a[8], a[11]];
  return [-(r[0] * a[0] + r[1] * a[1] + r[2] * a[2]), -(r[3] * a[0] + r[4] * a[1] + r[5] * a[2]), -(r[6] * a[0] + r[7] * a[1] + r[8] * a[2]), ...r];
}
export function point(a: CF, p: V3): V3 {
  return [a[0] + a[3] * p[0] + a[4] * p[1] + a[5] * p[2], a[1] + a[6] * p[0] + a[7] * p[1] + a[8] * p[2], a[2] + a[9] * p[0] + a[10] * p[1] + a[11] * p[2]];
}
export function vec(a: CF, v: V3): V3 {
  return [a[3] * v[0] + a[4] * v[1] + a[5] * v[2], a[6] * v[0] + a[7] * v[1] + a[8] * v[2], a[9] * v[0] + a[10] * v[1] + a[11] * v[2]];
}
const rx = (t: number): CF => [0, 0, 0, 1, 0, 0, 0, Math.cos(t), -Math.sin(t), 0, Math.sin(t), Math.cos(t)];
const ry = (t: number): CF => [0, 0, 0, Math.cos(t), 0, Math.sin(t), 0, 1, 0, -Math.sin(t), 0, Math.cos(t)];
const rz = (t: number): CF => [0, 0, 0, Math.cos(t), -Math.sin(t), 0, Math.sin(t), Math.cos(t), 0, 0, 0, 1];
/** CFrame.Angles(x, y, z) = Rx * Ry * Rz */
export function angles(x: number, y: number, z: number): CF { return mul(mul(rx(x), ry(y)), rz(z)); }
export function pos(a: CF): V3 { return [a[0], a[1], a[2]]; }
export function at(a: CF, p: V3): CF { return [p[0], p[1], p[2], ...a.slice(3)]; }
const sub = (a: V3, b: V3): V3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const add = (a: V3, b: V3): V3 => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
const scale = (a: V3, k: number): V3 => [a[0] * k, a[1] * k, a[2] * k];
const len = (a: V3) => Math.hypot(a[0], a[1], a[2]);
const norm = (a: V3): V3 => { const l = len(a) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
const cross = (a: V3, b: V3): V3 => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
/** CFrame.lookAt(from, to): -Z points at the target, world up when possible */
export function lookAt(from: V3, to: V3): CF {
  const look = norm(sub(to, from));
  let right = cross(look, [0, 1, 0]);
  if (len(right) < 1e-6) right = [1, 0, 0];
  right = norm(right);
  const up = cross(right, look);
  return [from[0], from[1], from[2], right[0], up[0], -look[0], right[1], up[1], -look[1], right[2], up[2], -look[2]];
}

// ------------------------------------------------------------------ sequences and randomness
/** a seeded random (mulberry32), so a preview looks the same every time */
export function rng(seed: number) {
  let s = seed >>> 0;
  return () => { s = (s + 0x6d2b79f5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
export type NumSeq = number[][]; // [[time, value, envelope], ...]
export type ColSeq = number[][]; // [[time, r, g, b, envelope], ...] (0..1)
export function numAt(seq: NumSeq | number | undefined, t: number, env = 0): number {
  if (seq === undefined) return 0;
  if (typeof seq === "number") return seq;
  if (seq.length === 0) return 0;
  if (t <= seq[0][0]) return seq[0][1] + (seq[0][2] || 0) * env;
  for (let i = 1; i < seq.length; i++) {
    if (t <= seq[i][0]) {
      const a = seq[i - 1], b = seq[i], k = b[0] > a[0] ? (t - a[0]) / (b[0] - a[0]) : 0;
      return a[1] + (b[1] - a[1]) * k + ((a[2] || 0) + ((b[2] || 0) - (a[2] || 0)) * k) * env;
    }
  }
  const l = seq[seq.length - 1];
  return l[1] + (l[2] || 0) * env;
}
export function colAt(seq: ColSeq | undefined, t: number): [number, number, number] {
  if (!seq || seq.length === 0) return [1, 1, 1];
  if (t <= seq[0][0]) return [seq[0][1], seq[0][2], seq[0][3]];
  for (let i = 1; i < seq.length; i++) {
    if (t <= seq[i][0]) {
      const a = seq[i - 1], b = seq[i], k = b[0] > a[0] ? (t - a[0]) / (b[0] - a[0]) : 0;
      return [a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k];
    }
  }
  const l = seq[seq.length - 1];
  return [l[1], l[2], l[3]];
}
const range = (r: number[] | number | undefined, u: number, d = 0) => r === undefined ? d : typeof r === "number" ? r : r[0] + (r[1] - r[0]) * u;
const rgb01 = (c: RGB): [number, number, number] => [c[0] / 255, c[1] / 255, c[2] / 255];
const col2 = (a: RGB, b: RGB): ColSeq => [[0, ...rgb01(a), 0], [1, ...rgb01(b), 0]];
const one = (c: RGB): ColSeq => col2(c, c);

// ------------------------------------------------------------------ particles
/** Measured in Studio (CLAUDE.md, build 141): a particle's picture is drawn 2 x Size studs across. */
export const SPAN = 2;
// Roblox enums by Value
export const NORMAL: Record<number, V3> = { 0: [1, 0, 0], 1: [0, 1, 0], 2: [0, 0, 1], 3: [-1, 0, 0], 4: [0, -1, 0], 5: [0, 0, -1] };
export const FLIP_GRID: Record<number, number> = { 0: 1, 1: 2, 2: 4, 3: 8 }; // None, Grid2x2, Grid4x4, Grid8x8
export interface EmitterProps {
  Texture?: string; Color?: ColSeq; Transparency?: NumSeq; Size?: NumSeq; Lifetime?: number[]; Rate?: number; Speed?: number[];
  SpreadAngle?: number[]; Acceleration?: V3; Drag?: number; EmissionDirection?: number; LightEmission?: number; Brightness?: number;
  LockedToPart?: boolean; Orientation?: number; Rotation?: number[]; RotSpeed?: number[]; Enabled?: boolean; TimeScale?: number;
  FlipbookLayout?: number; FlipbookMode?: number; FlipbookFramerate?: number[]; FlipbookStartRandom?: boolean; Shape?: number;
  ShapeStyle?: number; ZOffset?: number; Squash?: NumSeq;
}
export interface Particle { p: V3; v: V3; age: number; life: number; rot: number; spin: number; env: number; frame0: number; seed: number }
/** One ParticleEmitter. frame = the emitter's world CFrame (its attachment, or its part); box = the part's size when on a part. */
export class EmitterSim {
  parts: Particle[] = [];
  acc = 0;
  props: EmitterProps;
  box: V3 | null;
  rand: () => number;
  max: number;
  constructor(props: EmitterProps, box: V3 | null, seed: number, max = 400) {
    this.props = props; this.box = box; this.rand = rng(seed); this.max = max;
  }
  get on() { return this.props.Enabled !== false; }
  emit(n: number, frame: CF) {
    const P = this.props, R = this.rand;
    for (let i = 0; i < n && this.parts.length < this.max; i++) {
      let local: V3 = [0, 0, 0];
      if (this.box) local = [(R() - 0.5) * this.box[0], (R() - 0.5) * this.box[1], (R() - 0.5) * this.box[2]];
      const dir0 = NORMAL[P.EmissionDirection ?? 1] || NORMAL[1];
      // spread: a random turn up to SpreadAngle (degrees) about the two axes across the direction
      const sx = ((P.SpreadAngle?.[0] ?? 0) * Math.PI / 180) * (R() * 2 - 1), sy = ((P.SpreadAngle?.[1] ?? 0) * Math.PI / 180) * (R() * 2 - 1);
      let dir = vec(angles(sx, 0, sy), dir0);
      if (Math.abs(dir0[1]) < 0.5) dir = vec(angles(0, sx, sy), dir0);
      const speed = range(P.Speed, R(), 0);
      const locked = P.LockedToPart === true;
      const p = locked ? local : point(frame, local);
      const v = locked ? scale(dir, speed) : scale(vec(frame, dir), speed);
      const grid = FLIP_GRID[P.FlipbookLayout ?? 0] || 1;
      this.parts.push({ p, v, age: 0, life: Math.max(0.01, range(P.Lifetime, R(), 1)), rot: range(P.Rotation, R(), 0),
        spin: range(P.RotSpeed, R(), 0), env: R() * 2 - 1, frame0: P.FlipbookStartRandom ? Math.floor(R() * grid * grid) : 0, seed: R() });
    }
  }
  step(dt: number, frame: CF) {
    const P = this.props, ts = P.TimeScale ?? 1;
    dt *= ts;
    if (this.on && (P.Rate ?? 0) > 0) {
      this.acc += (P.Rate ?? 0) * dt;
      const n = Math.floor(this.acc);
      if (n > 0) { this.acc -= n; this.emit(Math.min(n, 60), frame); }
    }
    const a = P.Acceleration || [0, 0, 0], drag = P.Drag ?? 0;
    const keep = drag > 0 ? Math.pow(0.5, drag * dt) : 1;
    const out: Particle[] = [];
    for (const q of this.parts) {
      q.age += dt;
      if (q.age >= q.life) continue;
      q.v = add(scale(q.v, keep), scale(a, dt));
      q.p = add(q.p, scale(q.v, dt));
      q.rot += q.spin * dt;
      out.push(q);
    }
    this.parts = out;
  }
  /** what to draw for a particle: world position, picture width (studs), rotation (degrees), rgba, flipbook frame */
  look(q: Particle, frame: CF) {
    const P = this.props, k = q.age / q.life;
    const size = Math.max(0, numAt(P.Size, k, q.env)) * SPAN;
    const alpha = 1 - Math.min(1, Math.max(0, numAt(P.Transparency, k, q.env)));
    const c = colAt(P.Color, k), b = P.Brightness ?? 1;
    const grid = FLIP_GRID[P.FlipbookLayout ?? 0] || 1, frames = grid * grid;
    let f = 0;
    if (frames > 1) {
      const mode = P.FlipbookMode ?? 0, fps = range(P.FlipbookFramerate, q.seed, 1);
      if (mode === 1) f = Math.min(frames - 1, Math.floor(k * frames)); // OneShot: the whole sheet over the lifetime
      else if (mode === 2) { const n = Math.floor(q.age * fps) % (frames * 2 - 2 || 1); f = n < frames ? n : frames * 2 - 2 - n; }
      else if (mode === 3) f = Math.floor(q.seed * 997 + Math.floor(q.age * fps) * 13) % frames;
      else f = (q.frame0 + Math.floor(q.age * fps)) % frames;
    }
    const p = P.LockedToPart ? point(frame, q.p) : q.p;
    const v = P.LockedToPart ? vec(frame, q.v) : q.v;
    return { p, v, size, rot: q.rot, rgba: [c[0] * b, c[1] * b, c[2] * b, alpha] as [number, number, number, number], frame: f, grid };
  }
}

// ------------------------------------------------------------------ what a frame draws
export type Shape = "block" | "ball" | "cylinder" | "wedge";
export interface Prim { shape: Shape; size: V3; cf: CF; color: RGB; alpha: number; neon: boolean; forcefield?: boolean; key?: string }
export interface BeamDraw { a: CF; b: CF; props: Record<string, any> }
export interface TrailDraw { key: string; a: V3; b: V3; props: Record<string, any> }
export interface LightDraw { p: V3; color: RGB; range: number; brightness: number }
export interface EmitterDraw { sim: EmitterSim; frame: CF; texture: string }
export interface Frame { reaper?: { cf: CF; size: V3; section: number }[]; prims: Prim[]; emitters: EmitterDraw[]; beams: BeamDraw[]; trails: TrailDraw[]; lights: LightDraw[]; label?: { text: string; sub: string; color: RGB; p: V3 }; highlight?: { color: RGB } }
export interface Body { root: CF; rig: "R6" | "R15"; parts: Record<string, { cf: CF; size: V3 }> }

// built-in picture names for Roblox's own particle textures (rbxasset://, not downloadable): the renderer draws them
export const BUILTIN_TEX: Record<string, string> = {
  "rbxasset://textures/particles/sparkles_main.dds": "spark", "rbxasset://textures/particles/smoke_main.dds": "smoke",
  "rbxasset://textures/particles/fire_main.dds": "fire", "rbxasset://textures/particles/explosion01_implosion_main.dds": "glow",
  "rbxasset://textures/particles/explosion01_shockwave_main.dds": "ring", "rbxasset://textures/particles/explosion01_core_main.dds": "glow",
};
export function textureKey(t: string | undefined): string {
  if (!t) return "glow";
  if (BUILTIN_TEX[t]) return BUILTIN_TEX[t];
  const m = /^\s*rbxassetid:\/\/(\d+)/i.exec(t) || /^\s*https?:\/\/([a-z]+\.)?roblox\.com\/asset\/?\?id=(\d+)/i.exec(t);
  if (m) return "rbx:" + m[m.length - 1];
  if (t.startsWith("/assets/auras/")) return t;
  if (/^https?:\/\//.test(t)) return t;
  if (t.startsWith("rbxasset://")) return "glow";
  return "glow";
}

// ------------------------------------------------------------------ the standard body (a player's body under the aura)
// R6 = Roblox's classic sizes; R15 = the blocky R15 package (sizes from memory: approximate)
export const R6_BODY: Record<string, { p: V3; size: V3 }> = {
  Head: { p: [0, 1.5, 0], size: [2, 1, 1] }, Torso: { p: [0, 0, 0], size: [2, 2, 1] },
  "Left Arm": { p: [-1.5, 0, 0], size: [1, 2, 1] }, "Right Arm": { p: [1.5, 0, 0], size: [1, 2, 1] },
  "Left Leg": { p: [-0.5, -2, 0], size: [1, 2, 1] }, "Right Leg": { p: [0.5, -2, 0], size: [1, 2, 1] },
};
export const R15_BODY: Record<string, { p: V3; size: V3 }> = {
  Head: { p: [0, 1.6, 0], size: [1.2, 1.2, 1.2] }, UpperTorso: { p: [0, 0.4, 0], size: [2, 1.6, 1] }, LowerTorso: { p: [0, -0.6, 0], size: [2, 0.4, 1] },
  LeftUpperArm: { p: [-1.5, 0.6, 0], size: [1, 1.2, 1] }, LeftLowerArm: { p: [-1.5, -0.3, 0], size: [1, 0.7, 1] }, LeftHand: { p: [-1.5, -0.85, 0], size: [1, 0.3, 1] },
  RightUpperArm: { p: [1.5, 0.6, 0], size: [1, 1.2, 1] }, RightLowerArm: { p: [1.5, -0.3, 0], size: [1, 0.7, 1] }, RightHand: { p: [1.5, -0.85, 0], size: [1, 0.3, 1] },
  LeftUpperLeg: { p: [-0.5, -1.3, 0], size: [1, 1.1, 1] }, LeftLowerLeg: { p: [-0.5, -2.2, 0], size: [1, 0.8, 1] }, LeftFoot: { p: [-0.5, -2.8, 0], size: [1, 0.3, 1] },
  RightUpperLeg: { p: [0.5, -1.3, 0], size: [1, 1.1, 1] }, RightLowerLeg: { p: [0.5, -2.2, 0], size: [1, 0.8, 1] }, RightFoot: { p: [0.5, -2.8, 0], size: [1, 0.3, 1] },
};
/** the HumanoidRootPart stands 3 studs over the floor on both (R6 legs 2 + half the 2-stud root; R15 HipHeight 2 + 1) */
export const ROOT_HEIGHT = 3;
export function standardBody(rig: "R6" | "R15", root: CF): Body {
  const src = rig === "R6" ? R6_BODY : R15_BODY, parts: Body["parts"] = {};
  for (const [n, b] of Object.entries(src)) parts[n] = { cf: mul(root, cf(...b.p)), size: b.size };
  return { root, rig, parts };
}
// a limb name in the data -> a part of the body it is drawn on (R6 and R15; Eclipse's BODY table in the Library)
const LIMB: Record<string, string[]> = {
  Head: ["Head"], Torso: ["Torso", "UpperTorso"], UpperTorso: ["UpperTorso", "Torso"], LowerTorso: ["LowerTorso", "Torso"], HumanoidRootPart: [],
  "Left Arm": ["Left Arm", "LeftLowerArm"], "Right Arm": ["Right Arm", "RightLowerArm"], "Left Leg": ["Left Leg", "LeftLowerLeg"], "Right Leg": ["Right Leg", "RightLowerLeg"],
  LeftUpperArm: ["LeftUpperArm", "Left Arm"], LeftLowerArm: ["LeftLowerArm", "Left Arm"], LeftHand: ["LeftHand", "Left Arm"],
  RightUpperArm: ["RightUpperArm", "Right Arm"], RightLowerArm: ["RightLowerArm", "Right Arm"], RightHand: ["RightHand", "Right Arm"],
  LeftUpperLeg: ["LeftUpperLeg", "Left Leg"], LeftLowerLeg: ["LeftLowerLeg", "Left Leg"], LeftFoot: ["LeftFoot", "Left Leg"],
  RightUpperLeg: ["RightUpperLeg", "Right Leg"], RightLowerLeg: ["RightLowerLeg", "Right Leg"], RightFoot: ["RightFoot", "Right Leg"],
};
export function limbOf(body: Body, name: string): CF {
  for (const n of LIMB[name] || []) if (body.parts[n]) return body.parts[n].cf;
  return body.root;
}

// ------------------------------------------------------------------ a running aura
export interface Aura { step(t: number, dt: number, body: Body, camera: V3): Frame; ownColors: boolean }
const blank = (): Frame => ({ prims: [], emitters: [], beams: [], trails: [], lights: [] });
const lerp = (a: RGB, b: RGB, k: number): RGB => [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k];
function hsv(h: number, s: number, v: number): RGB {
  const i = Math.floor(h * 6), f = h * 6 - i, p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s);
  const [r, g, b] = [[v, t, p], [q, v, p], [p, v, t], [p, q, v], [t, p, v], [v, p, q]][((i % 6) + 6) % 6];
  return [r * 255, g * 255, b * 255];
}
const upright = (root: CF): CF => { // CFrame.new(root.Position) * Angles(0, yaw, 0)
  const look: V3 = [-root[5], 0, -root[11]], l = Math.hypot(look[0], look[2]);
  const yaw = l < 1e-6 ? 0 : Math.atan2(-look[0], -look[2]);
  return at(ry(yaw), pos(root));
};

// ---- built-in auras (Eclipse.lua, Aura.register("fire") ... ("lightning"))
// fire / sparkles / smoke are Roblox's own Fire / Sparkles / Smoke objects, drawn as particles that look like them
export function builtin(id: string, color: RGB, assetBase: string): Aura {
  const sims: Record<string, EmitterSim> = {};
  const sim = (k: string, p: EmitterProps, box: V3 | null = null) => (sims[k] ||= new EmitterSim(p, box, k.length * 977));
  const dark = lerp(color, [0, 0, 0], 0.5);
  return {
    ownColors: id === "lightning",
    step(t, _dt, body) {
      const f = blank(), root = body.root, head = body.parts.Head?.cf || root;
      if (id === "fire") f.emitters.push({ sim: sim("fire", { Texture: "fire", Rate: 65, Lifetime: [0.5, 0.9], Speed: [5, 9], SpreadAngle: [25, 25],
        Size: [[0, 1.4, 0.3], [0.5, 2.1, 0.4], [1, 0.4, 0]], Transparency: [[0, 0.2, 0], [0.7, 0.45, 0], [1, 1, 0]], Color: col2(color, dark),
        LightEmission: 0.9, Rotation: [0, 360], RotSpeed: [-40, 40] }, [2, 1, 1]), frame: root, texture: "fire" });
      if (id === "sparkles") f.emitters.push({ sim: sim("sparkles", { Texture: "spark", Rate: 22, Lifetime: [0.8, 1.4], Speed: [1.5, 3], SpreadAngle: [180, 180],
        Size: [[0, 0.35, 0], [1, 0.1, 0]], Transparency: [[0, 0, 0], [1, 1, 0]], Color: one(color), LightEmission: 1 }, [2, 2, 1]), frame: root, texture: "spark" });
      if (id === "smoke") f.emitters.push({ sim: sim("smoke", { Texture: "smoke", Rate: 12, Lifetime: [3, 5], Speed: [3, 4], SpreadAngle: [12, 12],
        Size: [[0, 1.5, 0], [1, 4, 0]], Transparency: [[0, 0.65, 0], [1, 1, 0]], Color: one(color), LightEmission: 0, Rotation: [0, 360], RotSpeed: [-15, 15] }, [2, 1, 1]), frame: root, texture: "smoke" });
      if (id === "glow") { f.highlight = { color }; f.lights.push({ p: pos(root), color, range: 14, brightness: 2 }); }
      if (id === "trail") f.trails.push({ key: "trail", a: point(root, [0, 1.2, 0]), b: point(root, [0, -1.2, 0]),
        props: { Lifetime: 0.7, Color: one(color), Transparency: [[0, 0.2, 0], [1, 1, 0]], LightEmission: 1 } });
      if (id === "orbs") for (let i = 1; i <= 4; i++) {
        const a = t * 2 + (i - 1) * Math.PI / 2;
        f.prims.push({ shape: "ball", size: [0.7, 0.7, 0.7], neon: true, color, alpha: 0, cf: cf(...add(pos(root), [Math.cos(a) * 3.2, Math.sin(t * 3 + i) * 0.9, Math.sin(a) * 3.2])) });
      }
      if (id === "ring") f.prims.push({ shape: "cylinder", size: [0.15, 6, 6], neon: true, color, alpha: 0.35,
        cf: mul(mul(cf(...sub(pos(root), [0, 2.8, 0])), angles(0, t * 2, 0)), angles(0, 0, Math.PI / 2)) });
      if (id === "halo") f.prims.push({ shape: "cylinder", size: [0.12, 2.2, 2.2], neon: true, color, alpha: 0.2,
        cf: mul(cf(...add(pos(head), [0, 1.3 + Math.sin(t * 2) * 0.1, 0])), angles(0, 0, Math.PI / 2)) });
      if (id === "pulse") { const s = 7 + Math.sin(t * 3) * 1.2; f.prims.push({ shape: "ball", size: [s, s, s], neon: false, forcefield: true, color, alpha: 0.4, cf: cf(...pos(root)) }); }
      if (id === "lightning") {
        const size = 9, feet = -(1 + (body.rig === "R15" ? 2 : 2)), loop = 64 / 30;
        const s = sim("lightning", { Texture: assetBase + "assets/auras/lightning_charge_pink.png", Rate: 1 / loop, Lifetime: [loop, loop], Speed: [0, 0],
          Size: [[0, size, 0], [1, size, 0]], Transparency: [[0, 0, 0], [1, 0, 0]], Color: one([255, 255, 255]), LightEmission: 0.6, LockedToPart: true,
          FlipbookLayout: 3, FlipbookMode: 1 });
        if (s.parts.length === 0 && t < 0.05) s.emit(1, mul(root, cf(0, feet + size * 0.28, 0)));
        f.emitters.push({ sim: s, frame: mul(root, cf(0, feet + size * 0.28, 0)), texture: s.props.Texture! });
      }
      for (const e of f.emitters) e.sim.step(_dt, e.frame);
      return f;
    },
  };
}

// ---- rarity auras: UIAPI.Rarity.LIST entries, each layer like BUILD[kind] in A.spawn
export interface RarityEntry { id: string; name: string; odds: number; color: RGB; color2: RGB; rainbow: boolean; layers: Record<string, any>[] }
export function commas(n: number): string { return String(Math.floor(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
export function rarity(a: RarityEntry, seed = 1): Aura {
  const TAU = Math.PI * 2, R = rng(seed);
  const c1 = a.color, c2 = a.color2;
  type Builder = (t: number, base: CF, out: Prim[], emit: EmitterDraw[]) => void;
  const steps: Builder[] = [];
  const neon = (shape: Shape, size: V3, color: RGB, alpha: number, cfr: CF, key?: string): Prim => ({ shape, size, color, alpha, neon: true, cf: cfr, key });
  const seg = (from: V3, to: V3, thick: number, color: RGB, alpha = 0): Prim | null => {
    const d = sub(to, from), l = len(d);
    if (l < 0.01) return null;
    return neon("block", [thick, thick, l], color, alpha, lookAt(add(from, scale(d, 0.5)), to));
  };
  a.layers.forEach((l, li) => {
    const k = l.kind;
    if (k === "ring") steps.push((t, base, out) => {
      const length = TAU * l.r / l.n * 0.65, frame = mul(mul(base, cf(0, l.y, 0)), angles(l.tilt, t * 0.3, 0));
      for (let i = 1; i <= l.n; i++) {
        const ang = i / l.n * TAU + t * l.speed, size: V3 = l.shape === "bar" ? [0.16, 0.16, length] : [0.34, 0.34, 0.34];
        out.push(neon(l.shape === "ball" ? "ball" : "block", size, i % 2 === 0 ? c1 : c2, 0,
          mul(mul(frame, cf(Math.cos(ang) * l.r, Math.sin(t * 2 + i) * 0.1, Math.sin(ang) * l.r)), angles(0, -ang, 0))));
      }
    });
    else if (k === "orbit") steps.push((t, base, out) => {
      for (let i = 1; i <= l.n; i++) {
        const ang = i / l.n * TAU + t * l.speed, r = l.r + Math.sin(t * 1.3 + i * 2) * 0.5;
        const p = point(base, [Math.cos(ang) * r, l.y + Math.sin(t * 2 + i * 1.7) * 1.1, Math.sin(ang) * r]);
        out.push(neon(l.shape === "ball" ? "ball" : "block", [l.size, l.size, l.size], i % 2 === 0 ? c1 : c2, 0, mul(cf(...p), angles(t + i, t * 1.7 + i, 0)), `o${li}_${i}`));
      }
    });
    else if (k === "wings") steps.push((t, base, out) => {
      const flap = Math.sin(t * l.flap) * 0.28;
      for (let i = 1; i <= l.n * 2; i++) {
        const side = i % 2 === 0 ? 1 : -1, kk = Math.ceil(i / 2), f = kk / l.n;
        const ln = l.span * (0.35 + 0.65 * Math.sin(f * Math.PI * 0.8));
        const angle = 72 * Math.PI / 180 - f * 105 * Math.PI / 180 + flap * (1.2 - f * 0.5);
        const root: V3 = [side * 0.45, 0.7 - f * 0.7, 0.75 + f * 0.25];
        const tip = add(root, [side * Math.cos(angle) * ln, Math.sin(angle) * ln, 0.5 + f * 0.6 - flap * 0.8]);
        out.push(neon("block", [0.14, Math.max(0.12, l.span * 0.085 * (1 - f * 0.4)), ln], i % 4 < 2 ? c1 : c2, 0.15,
          lookAt(point(base, add(root, scale(sub(tip, root), 0.5))), point(base, tip))));
      }
    });
    else if (k === "rune") steps.push((t, base, out) => {
      const floor = mul(base, cf(0, -2.85, 0)), turn = t * l.speed;
      for (let i = 1; i <= 36; i++) {
        const ang = i / 36 * TAU + turn;
        out.push(neon("block", [0.14, 0.06, TAU * l.r / 36 * 1.02], c1, 0.1, mul(mul(floor, cf(Math.cos(ang) * l.r, 0, Math.sin(ang) * l.r)), angles(0, -ang, 0))));
      }
      const pt = (i: number, r: number, off: number) => { const ang = i / l.n * TAU + off; return point(floor, [Math.cos(ang) * r, 0, Math.sin(ang) * r]); };
      const skip = Math.max(2, Math.floor(l.n / 2) - (l.n % 2 === 0 ? 1 : 0));
      for (let i = 1; i <= l.n; i++) { const s = seg(pt(i, l.r * 0.92, -turn), pt(i + skip, l.r * 0.92, -turn), 0.09, c2, 0.15); if (s) out.push(s); }
      for (let i = 1; i <= l.n; i++) out.push(neon("block", [0.45, 0.06, 0.45], c2, 0.1, mul(cf(...pt(i, l.r * 1.12, turn * 0.5)), angles(0, turn * 2, 0))));
    });
    else if (k === "pillar") steps.push((t, base, out) => {
      const p = mul(cf(...add(pos(base), [0, l.h / 2 - 3, 0])), angles(0, 0, Math.PI / 2)), pulse = 1 + Math.sin(t * 3) * 0.12;
      out.push({ shape: "cylinder", size: [l.h, l.r * pulse, l.r * pulse], color: c1, alpha: 0.85, neon: true, cf: p });
      out.push({ shape: "cylinder", size: [l.h, l.r * 1.6, l.r * 1.6], color: c2, alpha: 0.93, neon: true, cf: p });
    });
    else if (k === "bolts") {
      let paths: (V3[] | null)[] = [], next = 0;
      steps.push((t, base, out) => {
        if (t >= next) {
          next = t + 0.09;
          paths = [];
          for (let b = 0; b < l.n; b++) {
            const ang = R() * TAU, r = l.r * (0.5 + R() * 0.5), pts: V3[] = [];
            for (let kk = 0; kk <= 4; kk++) pts.push([Math.cos(ang) * r + R() - 0.5, l.h * (1 - kk / 4) - 3, Math.sin(ang) * r + R() - 0.5]);
            paths.push(R() < 0.7 ? pts : null);
          }
        }
        paths.forEach((path, b) => {
          if (!path) return;
          for (let kk = 0; kk < 4; kk++) { const s = seg(point(base, path[kk]), point(base, path[kk + 1]), 0.12, kk % 2 === 0 ? c2 : c1); if (s) out.push(s); }
        });
      });
    } else if (k === "rain") {
      const seeds = Array.from({ length: l.n }, () => [R() * TAU, Math.sqrt(R()) * l.r, R()]);
      steps.push((t, base, out) => {
        seeds.forEach((s, j) => {
          const i = j + 1, ph = (s[2] + t * l.fall / l.h) % 1, sway = Math.sin(t * 1.5 + i) * 0.4;
          const p = add(pos(base), [Math.cos(s[0]) * s[1] + sway, l.h - 3 - ph * l.h, Math.sin(s[0]) * s[1]]);
          const size: V3 = l.shape === "bar" ? [l.size * 0.5, l.size * 7, l.size * 0.5] : [l.size, l.size, l.size];
          out.push(neon(l.shape === "ball" ? "ball" : "block", size, i % 3 === 0 ? c2 : c1, 0.1, l.shape === "cube" ? mul(cf(...p), angles(t + i, t * 0.7, i)) : cf(...p)));
        });
      });
    } else if (k === "halo") steps.push((t, base, out) => {
      const h = mul(mul(base, cf(0, l.y + Math.sin(t * 1.6) * 0.15, 0)), angles(Math.sin(t * 0.8) * 0.12, t * 0.6, 0));
      for (let i = 1; i <= 28; i++) { const ang = i / 28 * TAU; out.push(neon("block", [0.18, 0.12, TAU * l.r / 28 * 1.05], c1, 0, mul(mul(h, cf(Math.cos(ang) * l.r, 0, Math.sin(ang) * l.r)), angles(0, -ang, 0)))); }
    });
    else if (k === "spikes") steps.push((t, base, out) => {
      for (let i = 1; i <= l.n; i++) {
        const ang = i / l.n * TAU + t * 0.25, rise = 0.55 + 0.45 * Math.sin(t * 2 + i * 2.3), h = l.h * rise;
        out.push({ shape: "wedge", size: [0.35, h, 0.8], color: i % 2 === 0 ? c1 : c2, alpha: 0.2, neon: true,
          cf: mul(mul(base, cf(Math.cos(ang) * l.r, -3 + h / 2, Math.sin(ang) * l.r)), angles(0, -ang + Math.PI / 2, 0)) });
      }
    });
    else if (k === "moon") steps.push((t, base, out) => {
      const p = cf(...point(base, [0, l.y + Math.sin(t) * 0.3, 1.5])), s = l.r * (1.3 + Math.sin(t * 2.5) * 0.08);
      out.push({ shape: "ball", size: [l.r, l.r, l.r], color: l.dark ? [0, 0, 0] : c1, alpha: 0, neon: !l.dark, cf: p });
      out.push(neon("ball", [s, s, s], c2, 0.75, p));
    });
    else if (k === "curtain") steps.push((t, base, out) => {
      for (let i = 1; i <= l.n; i++) {
        const ang = i / l.n * TAU + t * 0.12, h = l.h * (0.5 + 0.5 * Math.abs(Math.sin(i * 0.45 + t)));
        out.push(neon("block", [TAU * l.r / l.n * 0.8, h, 0.08], lerp(c1, c2, i / l.n), 0.82,
          lookAt(point(base, [Math.cos(ang) * l.r, -3 + h / 2, Math.sin(ang) * l.r]), point(base, [0, -3 + h / 2, 0]))));
      }
    });
    else if (k === "suck") steps.push((t, base, out) => {
      const centre = point(base, [0, l.y, 1.5]);
      for (let i = 1; i <= l.n; i++) {
        const ph = (i * 0.618 + t * 0.35) % 1, r = l.r * (1 - ph) + 2, ang = i * 2.39996 + ph * 5;
        const p = add(centre, [Math.cos(ang) * r, Math.sin(i) * r * 0.35, Math.sin(ang) * r]);
        out.push(neon("block", [0.12, 0.12, 0.4 + ph * 2.5], i % 2 === 0 ? c1 : c2, 0, lookAt(p, centre)));
      }
    });
    else if (k === "particles") {
      const tex = l.tex as string, smoke = tex === "smoke";
      const sim = new EmitterSim({ Texture: tex, Rate: l.rate, Lifetime: [l.life * 0.7, l.life], Speed: [l.up * 0.6, l.up], EmissionDirection: 1,
        LightEmission: smoke ? 0.3 : 1, Size: [[0, l.size * 0.4, 0], [0.4, l.size, 0], [1, 0, 0]], Transparency: [[0, smoke ? 0.55 : 0.1, 0], [1, 1, 0]],
        Color: col2(c1, c2), Rotation: [0, 360], RotSpeed: [-60, 60], SpreadAngle: [20, 20] }, [l.spread * 2, 0.2, l.spread * 2], seed + li * 31);
      steps.push((_t, base, _out, emit) => emit.push({ sim, frame: cf(...sub(pos(base), [0, 2.6, 0])), texture: tex }));
    }
  });
  return {
    ownColors: true,
    step(t, dt, body) {
      const f = blank(), base = upright(body.root);
      for (const s of steps) s(t, base, f.prims, f.emitters);
      for (const e of f.emitters) e.sim.step(dt, e.frame);
      if (a.rainbow) f.prims.forEach((p, i) => { p.color = hsv((t * 0.15 + i / f.prims.length) % 1, 0.65, 1); });
      // orbit balls trail behind them (Trail on each orb in the script)
      f.prims.forEach((p) => { if (p.key && p.key.startsWith("o")) f.trails.push({ key: p.key, a: point(p.cf, [0, p.size[0] * 0.4, 0]), b: point(p.cf, [0, -p.size[0] * 0.4, 0]),
        props: { Lifetime: 0.45, Color: one(p.color), Transparency: [[0, 0.2, 0], [1, 1, 0]], LightEmission: 1 } }); });
      f.lights.push({ p: pos(base), color: c1, range: Math.min(40, Math.max(8, 8 + Math.log10(a.odds) * 4)), brightness: 2 });
      f.label = { text: a.name, sub: "1 in " + commas(a.odds), color: a.rainbow ? hsv((t * 0.3) % 1, 0.6, 1) : c1, p: add(pos(base), [0, 4.6, 0]) };
      return f;
    },
  };
}

// ---- model and VFX effects (AURAS.rbxm rigs, assets/vfx packs): parts relative to the wearer's root
export interface FxNode { c: string; n?: string; cf?: CF; size?: V3; limb?: string; look?: Record<string, any>; k?: FxNode[]; p?: Record<string, any>;
  id?: number; a0?: number; a1?: number; mesh?: Record<string, any>; at?: Record<string, number>; spin?: number; pivot?: CF; burst?: [number, number]; loop?: [number, number] }
export interface FxData { name: string; body: boolean; parts: FxNode[]; anim?: { joints: any[] } }
const MATERIAL_NEON = 288, MATERIAL_FORCEFIELD = 1584, MATERIAL_GLASS = 1568;
/** Roblox's Part.Shape: Ball 0, Block 1, Cylinder 2, Wedge 3, CornerWedge 4 */
const PART_SHAPE: Record<number, Shape> = { 0: "ball", 1: "block", 2: "cylinder", 3: "wedge", 4: "wedge" };
export const BURST_EVERY = 2.5; // X.BURST_EVERY: worn effects with EmitCount burst every 2.5 s
export function effect(fx: FxData, seed = 1, opts: { onRig?: boolean } = {}): Aura {
  // flatten once: each part with its emitters / beams / trails / lights, attachments numbered by id
  type PartRun = { node: FxNode; emitters: { sim: EmitterSim; att: CF; node: FxNode; next: number }[]; beams: { node: FxNode }[]; trails: { node: FxNode; key: string }[]; lights: { node: FxNode; att: CF }[] };
  const runs: PartRun[] = [];
  const attOf: Record<number, { part: number; cf: CF }> = {};
  let n = 0;
  fx.parts.forEach((part, pi) => {
    const run: PartRun = { node: part, emitters: [], beams: [], trails: [], lights: [] };
    const walk = (kids: FxNode[] | undefined, att: CF) => {
      for (const k of kids || []) {
        if (k.c === "Attachment") {
          const a = mul(att, k.cf || ID);
          if (k.id) attOf[k.id] = { part: pi, cf: a };
          walk(k.k, a);
        } else if (k.c === "ParticleEmitter") {
          n++;
          const p = { ...(k.p || {}) } as EmitterProps;
          const box = att === ID && part.size ? part.size : null;
          const sim = new EmitterSim(p, box, seed * 1000 + n);
          run.emitters.push({ sim, att, node: k, next: 0.2 });
        } else if (k.c === "Beam") run.beams.push({ node: k });
        else if (k.c === "Trail") run.trails.push({ node: k, key: `t${pi}_${run.trails.length}` });
        else if (/Light$/.test(k.c)) run.lights.push({ node: k, att });
      }
    };
    walk(part.k, ID);
    runs.push(run);
  });
  const placeOf = (part: FxNode, body: Body, t: number): CF => {
    let place = part.limb && opts.onRig !== false ? limbOf(body, part.limb) : mul(body.root, part.cf || ID);
    if (part.limb && opts.onRig === false) place = mul(body.root, part.cf || ID);
    if (part.spin && part.pivot) place = mul(mul(mul(body.root, part.pivot), angles(0, (t * part.spin) % (Math.PI * 2), 0)), mul(inv(part.pivot), part.cf || ID));
    return place;
  };
  return {
    ownColors: true,
    step(t, dt, body) {
      const f = blank();
      const places = runs.map((r) => placeOf(r.node, body, t));
      if(fx.anim){
        const joints:CF[]=[];
        for(const j of fx.anim.joints){
          const parent=joints[j.p-1] || (j.limb && body.rig==="R6" && body.parts[j.limb]?.cf) || mul(body.root,j.base||ID);
          const pose=mul(mul(mul(parent,j.c0),jointAt(j.keys,t,j.len,j.loop!==false)),j.c1i);
          joints.push(pose);
          if(j.i) places[j.i-1]=pose;
        }
      }
      runs.forEach((r, pi) => {
        const place = places[pi], node = r.node, look = node.look || {};
        const shape = node.limb ? null : partShape(node);
        if (shape && node.size && (look.Transparency ?? 0) < 0.98) {
          const mat = look.Material ?? 256;
          f.prims.push({ shape: shape.shape, size: shape.size, cf: place, color: (look.Color || [163, 162, 165]) as RGB,
            alpha: mat === MATERIAL_GLASS ? Math.max(0.5, look.Transparency ?? 0) : look.Transparency ?? 0, neon: mat === MATERIAL_NEON, forcefield: mat === MATERIAL_FORCEFIELD });
        }
        for (const e of r.emitters) {
          const frame = mul(place, e.att);
          const burst = e.node.burst || e.node.loop;
          const count = e.node.at?.EmitCount;
          if (burst && t >= e.next) { e.sim.emit(burst[0], frame); e.next = t + burst[1]; }
          else if (!burst && count && count > 0 && t >= e.next) { e.sim.emit(Math.min(count, 200), frame); e.next = t + BURST_EVERY; }
          e.sim.step(dt, frame);
          f.emitters.push({ sim: e.sim, frame, texture: e.sim.props.Texture || "" });
        }
        for (const l of r.lights) {
          const p = l.node.p || {};
          if (p.Enabled === false) continue;
          f.lights.push({ p: pos(mul(place, l.att)), color: rgb255(p.Color), range: Math.min(60, p.Range ?? 8), brightness: p.Brightness ?? 1 });
        }
      });
      const attWorld = (id: number | undefined): CF | null => {
        if (!id || !attOf[id]) return null;
        return mul(places[attOf[id].part], attOf[id].cf);
      };
      runs.forEach((r) => {
        for (const b of r.beams) {
          const a = attWorld(b.node.a0), c = attWorld(b.node.a1);
          if (a && c && b.node.p?.Enabled !== false) f.beams.push({ a, b: c, props: b.node.p || {} });
        }
        for (const tr of r.trails) {
          const a = attWorld(tr.node.a0), c = attWorld(tr.node.a1);
          if (a && c && tr.node.p?.Enabled !== false) f.trails.push({ key: tr.key, a: pos(a), b: pos(c), props: tr.node.p || {} });
        }
      });
      return f;
    },
  };
}
/** Enum.MeshType by Value (from memory): Head 0, Torso 1, Wedge 2, Sphere 3, Cylinder 4, FileMesh 5, Brick 6 */
const MESH_SHAPE: Record<number, Shape> = { 0: "ball", 1: "block", 2: "wedge", 3: "ball", 4: "cylinder", 6: "block" };
/** what to draw for an effect part. Uploaded meshes (MeshPart, SpecialMesh FileMesh) cannot be loaded here: a
 *  roughly cube-sized one is drawn as a ball (most aura meshes are orbs and suns), any other is left out (its
 *  effects still play) and counted by meshesHidden(). */
export function partShape(node: FxNode): { shape: Shape; size: V3 } | null {
  const size = node.size || [1, 1, 1];
  const sm = (node.k || []).find((k) => k.c === "SpecialMesh");
  const roundish = () => Math.max(...size) / Math.max(0.01, Math.min(...size)) < 1.3;
  if (sm) {
    const t = sm.p?.MeshType ?? 6, sc = (sm.p?.Scale as V3) || [1, 1, 1];
    if (t === 5) return roundish() ? { shape: "ball", size } : null;
    return { shape: MESH_SHAPE[t] || "block", size: [size[0] * sc[0], size[1] * sc[1], size[2] * sc[2]] };
  }
  if (node.mesh) return roundish() ? { shape: "ball", size } : null;
  return { shape: PART_SHAPE[node.look?.Shape ?? 1] || "block", size };
}
export function meshesHidden(fx: FxData | undefined): number {
  if (!fx) return 0;
  return fx.parts.filter((p) => !p.limb && p.size && (p.look?.Transparency ?? 0) < 0.98 && partShape(p) === null).length;
}
function rgb255(c: any): RGB {
  if (Array.isArray(c) && c.length >= 3) return c.every((x: number) => x <= 1) ? [c[0] * 255, c[1] * 255, c[2] * 255] : [c[0], c[1], c[2]];
  return [255, 255, 255];
}

// ---- Gothic Tomes: a stand-in (the real one builds the owner's book model and turns its pages; the numbers come
// from GT.CONFIG: 6 books orbiting 6 studs out, the lamp 11 studs up, a visualiser ring of 48 bars, dandelions)
export function gothic(seed = 7): Aura {
  const R = rng(seed), LEATHER: RGB = [70, 30, 34], PARCHMENT: RGB = [236, 222, 190], GLOW: RGB = [210, 220, 255];
  const dandelions = Array.from({ length: 12 }, () => [R() * Math.PI * 2, 2.5 + R() * 4]);
  const seeds = new EmitterSim({ Texture: "spark", Rate: 8, Lifetime: [3, 5], Speed: [0.6, 1.4], SpreadAngle: [60, 60], Acceleration: [1.2, 0.4, 0],
    Size: [[0, 0.12, 0], [1, 0.08, 0]], Transparency: [[0, 0.3, 0], [1, 1, 0]], Color: one([245, 245, 255]), LightEmission: 1 }, [10, 0.2, 10], seed);
  return {
    ownColors: true,
    step(t, dt, body) {
      const f = blank(), root = body.root, base = upright(root);
      const book = mul(base, cf(0, 0.2, -1.4));
      const open = 0.35;
      const turn = open + (Math.PI-2*open)*(.5-.5*Math.cos(2.1*t));
      f.prims.push({shape:"block",size:[1,1.38,.014],cf:mul(mul(book,ry(turn)),cf(.5,0,-.095)),color:PARCHMENT,alpha:0,neon:false});
      f.prims.push({ shape: "block", size: [1.1, 1.5, 0.08], color: LEATHER, alpha: 0, neon: false, cf: mul(mul(book, angles(0, open, 0)), cf(-0.55, 0, 0)) });
      f.prims.push({ shape: "block", size: [1.1, 1.5, 0.08], color: LEATHER, alpha: 0, neon: false, cf: mul(mul(book, angles(0, -open, 0)), cf(0.55, 0, 0)) });
      f.prims.push({ shape: "block", size: [1.0, 1.4, 0.06], color: PARCHMENT, alpha: 0, neon: false, cf: mul(mul(book, angles(0, open, 0)), cf(-0.5, 0, -0.06)) });
      f.prims.push({ shape: "block", size: [1.0, 1.4, 0.06], color: PARCHMENT, alpha: 0, neon: false, cf: mul(mul(book, angles(0, -open, 0)), cf(0.5, 0, -0.06)) });
      for (let i = 1; i <= 6; i++) {
        const ang = t * 0.35 + (i - 1) * Math.PI * 2 / 6, s = 0.6 + 0.08 * (i % 3);
        const p = add(pos(root), [Math.cos(ang) * 6, 1 + Math.sin(t * 1.3 + i * 1.7) * 0.6 + (i % 2) * 0.9, Math.sin(ang) * 6]);
        f.prims.push({ shape: "block", size: [1.2 * s / 0.6, 1.6 * s / 0.6, 0.35], color: LEATHER, alpha: 0, neon: false, cf: mul(cf(...p), angles(0.2, -ang, 0.1 * i)) });
      }
      const lamp = point(base, [0, 11, 0]);
      f.prims.push({ shape: "cylinder", size: [0.12, 1.25, 1.25], color: GLOW, alpha: 0, neon: true, cf: mul(cf(...lamp), angles(0, 0, Math.PI / 2)) });
      f.beams.push({ a: cf(...lamp), b: cf(...sub(pos(root), [0, 3, 0])), props: { Width0: 1.2, Width1: 13, Color: col2([245, 247, 255], GLOW), Transparency: [[0, 0.75, 0], [1, 0.95, 0]], LightEmission: 1, FaceCamera: true } });
      f.lights.push({ p: lamp, color: GLOW, range: 16, brightness: 3 });
      for (let i = 0; i < 48; i++) {
        const ang = i / 48 * Math.PI * 2, h = 0.2 + Math.abs(Math.sin(t * 3 + i * 0.7)) * 0.8 * (0.5 + 0.5 * Math.sin(t * 1.7 + i));
        f.prims.push({ shape: "block", size: [0.18, h, 0.18], color: GLOW, alpha: 0.2, neon: true, cf: mul(mul(base, cf(Math.cos(ang) * 4.2, -3 + h / 2, Math.sin(ang) * 4.2)), angles(0, -ang, 0)) });
      }
      for (const [ang, r] of dandelions) {
        const g = point(base, [Math.cos(ang) * r, -3, Math.sin(ang) * r]);
        f.prims.push({ shape: "block", size: [0.06, 0.9, 0.06], color: [88, 112, 62], alpha: 0, neon: false, cf: cf(...add(g, [0, 0.45, 0])) });
        f.prims.push({ shape: "ball", size: [0.45, 0.45, 0.45], color: [250, 250, 255], alpha: 0.45, neon: true, cf: cf(...add(g, [0, 0.95, 0])) });
      }
      seeds.step(dt, cf(...sub(pos(root), [0, 2.4, 0])));
      f.emitters.push({ sim: seeds, frame: cf(...sub(pos(root), [0, 2.4, 0])), texture: "spark" });
      return f;
    },
  };
}

// The same three wing hinges and cropped fallback art as the Roblox rig.
function reaper(): Aura {
  const flames = new EmitterSim({ Texture: "fire", Rate: 42, Lifetime: [0.46, 0.9], Speed: [1.6, 3.7],
    SpreadAngle: [13, 12], Size: [[0, 0.6, 0], [0.3, 1.95, 0], [1, 0, 0]],
    Transparency: [[0, 0.7, 0], [1, 1, 0]], Color: col2([190, 55, 255], [107, 15, 233]), LightEmission: 0.65 }, [1.8, 1.95, 0.09], 31);
  const cuts = [0, 78, 157, 248];
  return {
    ownColors: true,
    step(t, dt, body) {
      const frame = blank(), back = mul(body.root, cf(0, 0.12, 1.19)), b = t * Math.PI;
      const pulse = (0.5 + 0.5 * Math.sin(b + 0.78)) ** 3, scale = 0.934 + 0.158 * pulse;
      const panels: { cf: CF; size: V3; section: number }[] = [];
      for (const side of [-1, 1]) {
        let hinge = mul(back, mul(cf(side * 1.44, 0, 0), angles(0, side === 1 ? 0 : Math.PI, 0)));
        hinge = mul(hinge, angles(0, 0, 0.249 + 0.157 * Math.sin(b)));
        hinge = mul(hinge, angles(0, side * (-0.235 - 0.29 * Math.cos(b)), 0));
        for (let i = 0; i < 3; i++) {
          if (i) {
            const x = cuts[i] * 0.021;
            const turn = angles(0, -side * 0.26 * Math.cos(b - 0.53 * (i + 1)), 0);
            hinge = mul(hinge, mul(cf(x, 0, 0), mul(turn, cf(-x, 0, 0))));
          }
          panels.push({ section: i, cf: mul(hinge, cf((cuts[i] + cuts[i + 1]) * 0.0105, 0.588, 0)),
            size: [(cuts[i + 1] - cuts[i]) * 0.021, 7.224, 1] });
        }
      }
      panels.push({ section: 3, cf: mul(back, cf(0, 0, 0.45)), size: [3.336 * scale, 3.526 * scale, 1] });
      frame.reaper = panels;
      flames.step(dt, back);
      frame.emitters.push({ sim: flames, frame: back, texture: "fire" });
      frame.lights.push({ p: pos(back), color: [157, 46, 255], range: 6, brightness: 1.3 + 2 * pulse });
      return frame;
    },
  };
}

// ------------------------------------------------------------------ the catalogue
export interface CatalogEntry { clips?: Clip[]; id: string; name: string; kind: "builtin" | "rarity" | "model" | "vfx" | "special"; desc?: string; odds?: number;
  pack?: string; file?: string; r15?: boolean; rig?: { n: string; cf: CF; size: V3; color: RGB }[]; fx?: FxData; ownerOnly?: boolean; data?: any }
export interface Previews { builtin: CatalogEntry[]; special: CatalogEntry[]; rarity: (RarityEntry & { kind: "rarity" })[]; models: CatalogEntry[] }
/** every aura in the order the in-game Library lists them: special, models, rarity, then built-in and VFX */
export function catalog(p: Previews, vfxIndex: { id: string; name: string; pack: string; file: string }[] = []): CatalogEntry[] {
  const out: CatalogEntry[] = [];
  for (const s of p.special) out.push({ ...s, ownerOnly:true, kind: "special" });
  // Older preview manifests predate the procedural Reaper rig.
  if (!out.some((s) => s.id === "reaper")) out.push({ id: "reaper", name: "Reaper", kind: "special", ownerOnly: true,
    desc: "Articulated wings and a pulsing voidfire seal. In game, Reaper also animates idle, walk and jump." });
  for (const m of p.models) out.push({ ...m, kind: "model" });
  for (const r of p.rarity) out.push({ id: r.id, name: r.name, kind: "rarity", ownerOnly:true, odds: r.odds, data: r });
  for (const b of p.builtin) out.push({ ...b, kind: "builtin" });
  for (const v of vfxIndex) out.push({ id: "vfx_" + v.id, name: v.name, kind: "vfx", pack: v.pack, file: v.file });
  return out;
}
export function filterCatalog(list: CatalogEntry[], query: string, kind: string): CatalogEntry[] {
  const q = query.trim().toLowerCase();
  return list.filter((e) => (kind === "all" || e.kind === kind) && (!q || e.name.toLowerCase().includes(q) || e.id.includes(q) || (e.pack || "").toLowerCase().includes(q)));
}
/** an aura ready to run; vfx entries need their pack's effect (fxFromPack) first */
export function auraFor(e: CatalogEntry, color: RGB, assetBase: string): Aura | null {
  if (e.kind === "builtin") return builtin(e.id, color, assetBase);
  if (e.kind === "rarity") return rarity(e.data as RarityEntry);
  if (e.kind === "special") return e.id === "reaper" ? reaper() : gothic();
  if ((e.kind === "model" || e.kind === "vfx") && e.fx) return effect(e.fx);
  return null;
}
export function fxFromPack(pack: { effects: (FxData & { id?: string })[] }, vfxId: string): FxData | null {
  const id = vfxId.replace(/^vfx_/, "");
  return pack.effects.find((e) => e.id === id) || null;
}
/** the rig a preview stands on: a model aura's own dummy from the file, else the standard body */
export function rigFor(e: CatalogEntry, choice: "R6" | "R15", root: CF, original = true): { body: Body; boxes: { n: string; cf: CF; size: V3; color: RGB }[] } {
  if (original && e.kind === "model" && e.rig && e.rig.length >= 4) {
    const parts: Body["parts"] = {};
    const boxes = e.rig.map((p) => { const w = mul(root, p.cf); parts[p.n] = { cf: w, size: p.size }; return { n: p.n, cf: w, size: p.size, color: p.color }; });
    return { body: { root, rig: e.r15 ? "R15" : "R6", parts }, boxes };
  }
  const body = standardBody(choice, root);
  return { body, boxes: Object.entries(body.parts).map(([n, p]) => ({ n, cf: p.cf, size: p.size, color: (n === "Head" ? [245, 205, 48] : /Leg|Foot/.test(n) ? [13, 105, 172] : /Torso/.test(n) ? [40, 127, 71] : [245, 205, 48]) as RGB })) };
}
/** the file's dummy stands with its lowest part on the floor */
export function floorRoot(e: CatalogEntry): CF {
  if (e.kind === "model" && e.rig && e.rig.length) {
    let low = Infinity;
    for (const p of e.rig) low = Math.min(low, p.cf[1] - Math.abs(p.cf[7]) * p.size[1] / 2 - Math.abs(p.cf[6]) * p.size[0] / 2 - Math.abs(p.cf[8]) * p.size[2] / 2);
    if (Number.isFinite(low)) return cf(0, -low, 0);
  }
  return cf(0, ROOT_HEIGHT, 0);
}

// Interpolate translation and shortest-path rotation without shrinking rotating parts.
function quat(m:CF) {
  const trace=m[3]+m[7]+m[11];
  if (trace>0) {
    const s=2*Math.sqrt(trace+1);
    return [(m[10]-m[8])/s,(m[5]-m[9])/s,(m[6]-m[4])/s,s/4];
  }
  const i=m[3]>m[7]?(m[3]>m[11]?0:2):(m[7]>m[11]?1:2);
  const j=(i+1)%3,k=(i+2)%3;
  const a=(r:number,c:number)=>m[3+3*r+c];
  const s=2*Math.sqrt(1+a(i,i)-a(j,j)-a(k,k));
  const q=[0,0,0,(a(k,j)-a(j,k))/s];
  q[i]=s/4; q[j]=(a(j,i)+a(i,j))/s; q[k]=(a(k,i)+a(i,k))/s;
  return q;
}
export function jointAt(keys:[number,CF][], t:number, length:number, loop=true):CF {
  if (!keys.length) return ID;
  if(loop && length>0) t%=length;
  let lo=0,hi=keys.length;
  while(lo<hi){const mid=(lo+hi)>>1;if(keys[mid][0]<=t)lo=mid+1;else hi=mid;}
  if(!lo || lo===keys.length) return keys[Math.max(0,lo-1)][1];
  const [start,a]=keys[lo-1], [end,b]=keys[lo], u=(t-start)/(end-start);
  const A=quat(a), B=quat(b);
  const dot=A.reduce((v,x,i)=>v+x*B[i],0);
  const theta=Math.acos(Math.min(1,Math.abs(dot)));
  const weight=(f:number)=>theta<.001?f:Math.sin(theta*f)/Math.sin(theta);
  const s=weight(1-u),r=weight(u)*(dot<0?-1:1);
  const q=A.map((v,i)=>v*s+B[i]*r), norm=Math.hypot(...q);
  const [x,y,z,w]=q.map(v=>v/norm);
  return [a[0]+(b[0]-a[0])*u,a[1]+(b[1]-a[1])*u,a[2]+(b[2]-a[2])*u,
    1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w),
    2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w),
    2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)];
}
type Clip = { name:string; length:number; joints:{name:string; parent:string; bone?:boolean; c0:CF; c1i:CF; keys:[number,CF][]}[] };
export function poseRig(e:CatalogEntry, rig:ReturnType<typeof rigFor>, t:number, motion:string) {
  const {body,boxes}=rig, root=body.root;
  const bones:Prim[]=[];
  const clip=e.clips?.find(c=>c.name===motion);
  if(clip) {
    const frames=new Map<string,CF>();
    for(const j of clip.joints){
      const parent=frames.get(j.parent) || root;
      const pose=mul(mul(mul(parent,j.c0),jointAt(j.keys,t,clip.length)),j.c1i);
      frames.set(j.name,pose);
      if(j.bone){
        // The file contains bone transforms but references an external skinned mesh.
        const a=pos(parent),b=pos(pose),len=Math.hypot(...sub(a,b));
        if(len<.001)continue;
        const center=add(a,sub(b,a).map(v=>v*.5) as V3);
        const axis=lookAt(center,b);
        bones.push({shape:"ball",cf:axis,size:[.15,.24,len*1.2],color:[255,223,153],neon:true,alpha:0});
        for(let i=0;i<3;i++)bones.push({shape:"wedge",cf:mul(mul(axis,cf(0,-.49,len*(i-1)/3)),angles(.32,0,0)),size:[.07,1.18,len*.48],color:[255,245,222],neon:true,alpha:.18});
      }
    }
    if(!clip.joints[0]?.bone){
      for(const b of boxes)if(frames.has(b.n)) b.cf=body.parts[b.n].cf=frames.get(b.n)!;
      return bones;
    }
  }
  const walking=motion==="walk", leap=motion==="jump", reaper=e.id==="reaper", book=e.id==="gothic_tomes";
  const phase=t*5.6, breath=Math.sin(t*1.6), air=leap?Math.max(0,Math.sin(t*3)):0;
  const sway=walking?Math.sin(phase):.38*breath;
  const turn=walking?.19*Math.cos(phase):.1*breath+.43*air;
  const upper=angles(book?-.12-(walking?.26:0):walking?-.105:.03,reaper?turn:turn*.42,.045*sway);
  const pivot=(x:number,y:number,z:number,a:CF)=>mul(mul(cf(x,y,z),a),cf(-x,-y,-z));
  for(const b of boxes){
    const n=b.n, local=mul(inv(root),b.cf);
    let delta=ID;
    if(n==="Head") delta=mul(upper,pivot(0,1,0,angles(book?-.35:reaper?.11-.14*air:.03*breath,-turn*.5,0)));
    else if(/Torso/.test(n)) delta=upper;
    else if(/^(Left|Right)/.test(n)){
      const s=n.startsWith("Right")?1:-1, ph=phase+(s===1?0:Math.PI);
      const stride=Math.cos(ph), bend=Math.max(0,-Math.sin(ph));
      if(/Leg|Foot/.test(n)){
        const hip=walking?.663*stride+.38*bend:(s===1?1.39:-.23)*air+(reaper&&!leap?(s===1?.16:-.13):0);
        const knee=walking?-1.082*bend*bend:-(s===1?1.35:.635)*air-(reaper&&!leap?.18:0);
        delta=pivot(local[0],-.83,0,angles(hip+(body.rig==="R6"?.42*knee:0),0,s*(.024+.14*air)));
        if(/Lower|Foot/.test(n))delta=mul(delta,pivot(local[0],-1.83,0,rx(knee)));
        if(/Foot/.test(n))delta=mul(delta,pivot(local[0],-2.62,0,rx(-(hip+knee)*(1-.85*air))));
      }else{
        const idle=reaper&&!walking&&!leap;
        const page=(1-Math.cos(t*2.1))*.5;
        const swing=book?(s===1?.42+.75*page:.2):idle?-.78+.04*breath:walking?-.15-.43*stride:(reaper?-.35:.06*breath)+.48*air;
        const r6=body.rig==="R6";
        const shoulder=angles(swing+(r6&&book?.84:0),book?-s*.4:0,idle?-s*(r6?.34:.045):s*(.09+air*.95));
        delta=mul(upper,pivot(local[0],.95,0,shoulder));
        if(/Lower|Hand/.test(n))delta=mul(delta,pivot(local[0],0,0,angles(book?1.26:.25+.25*air+.11*Math.sin(ph)+.26*Number(idle),0,-s*(idle?1.22:.11))));
      }
    }
    b.cf=body.parts[n].cf=mul(root,mul(delta,local));
  }
  return bones;
}
