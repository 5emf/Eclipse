// Eclipse nametags (tags.json on main): the same cleaning as Pupdates' tags.py / Eclipse's TagSync.sanitize.
// tools/test_site_rules.mjs checks this file against tags.py on credits/tag_fixtures.json.
export const FONTS = ["GothamBold", "Gotham", "GothamSemibold", "Code", "Arcade", "SourceSansBold", "FredokaOne", "Bangers", "SciFi", "Fantasy"];
export const MAX_TAGS = 200, MAX_MEMBERS = 500;
export const ANIM_MAX_FRAMES = 64, ANIM_SHEET_MAX = 1024, ANIM_DELAY: [number, number] = [20, 10000];

export type RGB = [number, number, number];
export interface Anim { sheet: string; src: string; cols: number; rows: number; frames: number; w: number; h: number; delays: number[] }
export interface Tag {
  name: string; text: string; sub: string; color: RGB; rainbow: boolean; glitch: boolean; size: number; offset: number; font: string;
  backdrop: { on: boolean; color: RGB; transparency: number; image: string; imageTransparency: number; round: boolean; anim?: Anim };
  pfp: { mode: "none" | "avatar" | "custom"; image: string; round: boolean; anim?: Anim };
  members: string[]; isDefault?: true;
}

const isObj = (v: unknown): v is Record<string, any> => !!v && typeof v === "object" && !Array.isArray(v);
// Python slices by letters (code points), so this does too
const s = (v: unknown, n: number, def = "") => (typeof v === "string" ? Array.from(v).slice(0, n).join("") : def);
const isNum = (v: unknown): v is number => typeof v === "number" && !Number.isNaN(v);
const num = (v: unknown, lo: number, hi: number, def: number) => (isNum(v) ? Math.max(lo, Math.min(hi, v)) : def);
const rgb = (v: unknown, def: RGB): RGB =>
  Array.isArray(v) && v.length >= 3 && v.slice(0, 3).every(isNum)
    ? (v.slice(0, 3).map((x: number) => Math.trunc(Math.max(0, Math.min(255, x)))) as RGB) : [...def] as RGB;
const int = (v: unknown) => (isNum(v) && Number.isFinite(v) && Number.isInteger(v) ? v : null);

export function cleanAnim(a: unknown, image: string): Anim | null {
  if (!isObj(a) || !image || a.src !== image) return null;
  const sheet = a.sheet;
  if (typeof sheet !== "string" || !sheet.startsWith("https://") || sheet.length > 300) return null;
  const [cols, rows, frames, w, h] = ["cols", "rows", "frames", "w", "h"].map((k) => int(a[k]));
  if ([cols, rows, frames, w, h].some((x) => x === null)) return null;
  if (!(1 <= cols! && cols! <= ANIM_MAX_FRAMES && 1 <= rows! && rows! <= ANIM_MAX_FRAMES)) return null;
  if (!(2 <= frames! && frames! <= Math.min(ANIM_MAX_FRAMES, cols! * rows!)) || w! < 1 || h! < 1) return null;
  if (cols! * w! > ANIM_SHEET_MAX || rows! * h! > ANIM_SHEET_MAX) return null;
  const src = Array.isArray(a.delays) ? a.delays : [];
  const delays: number[] = [];
  for (let i = 0; i < frames!; i++) {
    const d = i < src.length ? int(src[i]) : null;
    delays.push(d === null ? 100 : Math.max(ANIM_DELAY[0], Math.min(ANIM_DELAY[1], d)));
  }
  return { sheet, src: image, cols: cols!, rows: rows!, frames: frames!, w: w!, h: h!, delays };
}

export function cleanTag(d: Record<string, any>, allowDefault = true): Tag {
  const bd = isObj(d.backdrop) ? d.backdrop : {};
  const pf = isObj(d.pfp) ? d.pfp : {};
  const members: string[] = [];
  for (const raw of (Array.isArray(d.members) ? d.members : []).slice(0, MAX_MEMBERS)) {
    const m = typeof raw === "string" ? raw : typeof raw === "number" && Number.isInteger(raw) ? String(raw) : "";
    if (/^\d+$/.test(m) && m.length <= 20 && !members.includes(m)) members.push(m);
  }
  const text = s(d.text, 40);
  const name = s(d.name, 30) || text || "Tag";
  const out: Tag = {
    name, text, sub: s(d.sub, 40), color: rgb(d.color, [255, 255, 255]), rainbow: d.rainbow === true, glitch: d.glitch === true,
    size: num(d.size, 8, 48, 22), offset: num(d.offset, 0, 12, 3), font: s(d.font, 40) || "GothamBold",
    backdrop: { on: bd.on === true, color: rgb(bd.color, [18, 18, 22]), transparency: num(bd.transparency, 0, 1, 0.35),
      image: s(bd.image, 300), imageTransparency: num(bd.imageTransparency, 0, 1, 0.15), round: bd.round !== false },
    pfp: { mode: pf.mode === "avatar" || pf.mode === "custom" ? pf.mode : "none", image: s(pf.image, 300), round: pf.round !== false },
    members,
  };
  for (const part of ["backdrop", "pfp"] as const) {
    const raw = part === "backdrop" ? bd : pf;
    const anim = cleanAnim(raw.anim, out[part].image);
    if (anim) out[part].anim = anim;
  }
  if (allowDefault && d.isDefault === true) out.isDefault = true;
  return out;
}

// the whole list as Eclipse keeps it: at most 200 tags, one default tag; throws on a non-list
export function sanitizeTags(list: unknown): Tag[] {
  if (!Array.isArray(list)) throw new Error("tags.json is not a list");
  const out: Tag[] = [];
  let haveDefault = false;
  for (const d of list.slice(0, MAX_TAGS)) {
    if (!isObj(d) || typeof d.name !== "string") continue;
    if (d.isDefault === true) { if (haveDefault) continue; haveDefault = true; }
    out.push(cleanTag(d));
  }
  return out;
}

// Eclipse shows one tag per player: the (non-default) tag a user id already wears
export function ownerOf(tags: Tag[], userId: string): Tag | undefined {
  return tags.find((t) => !t.isDefault && t.members.includes(String(userId)));
}
// puts a user id on one tag and takes it off every other non-default tag
export function giveTag(tags: Tag[], tagName: string, userId: string): Tag[] {
  return tags.map((t) => {
    if (t.isDefault) return t;
    const members = t.members.filter((m) => m !== userId);
    if (t.name === tagName) members.push(userId);
    return { ...t, members };
  });
}
export function takeTag(tags: Tag[], userId: string): Tag[] {
  return tags.map((t) => (t.isDefault ? t : { ...t, members: t.members.filter((m) => m !== userId) }));
}
