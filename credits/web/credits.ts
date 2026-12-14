// Eclipse credits: the shared rules between the credits website and the in-game window.
// This file mirrors the pure part of Eclipse.lua between `--// CREDITS-BEGIN` and `--// CREDITS-END`
// (limits, layout, card parts, animation timing). tools/test_credits.mjs runs both on the same data and
// fails when they disagree, so change them together. No imports: drop it into any TypeScript project.

export type Layout = "list" | "compact" | "grid";
export type Intro = "none" | "fade" | "slide" | "pop" | "rise";
export type RingStyle = "spin" | "pulse" | "solid" | "none";
export type Hover = "none" | "lift" | "glow";
export type AvatarShape = "circle" | "rounded" | "square";

export interface Link { label: string; url: string }
export interface Person {
  kind: "person"; hidden: boolean; userId: string; name: string; role: string; handle: string; note: string;
  color: string; image: string; profile: boolean; links: Link[];
}
export interface Header { kind: "header"; hidden: boolean; text: string; color: string }
export interface TextBlock { kind: "text"; hidden: boolean; text: string }
export interface Divider { kind: "divider"; hidden: boolean }
export type Entry = Person | Header | TextBlock | Divider;

export interface Credits {
  version: 1; title: string; width: number; layout: Layout; columns: number; accent: string;
  intro: Intro; stagger: number; ring: { style: RingStyle; speed: number; width: number };
  hover: Hover; avatar: AvatarShape; titleFont: string; footer: string; entries: Entry[];
}

export const FONTS = ["GothamBlack", "GothamBold", "Gotham", "Code", "Arcade", "SourceSansBold", "FredokaOne", "Bangers", "SciFi", "Fantasy", "Antique"];
export const LAYOUTS: Layout[] = ["list", "compact", "grid"];
export const INTROS: Intro[] = ["none", "fade", "slide", "pop", "rise"];
export const RINGS: RingStyle[] = ["spin", "pulse", "solid", "none"];
export const HOVERS: Hover[] = ["none", "lift", "glow"];
export const AVATARS: AvatarShape[] = ["circle", "rounded", "square"];
export const MAX_ENTRIES = 40, MAX_LINKS = 3;
export const PAD = 12, TOP = 48, GAP = 8, MIN_H = 160, MAX_H = 620;
export const INTRO_TIME = 0.35;

export const DEFAULT: any = {
  version: 1, title: "Credits", width: 420, layout: "list", columns: 2, accent: "#FFCD5A",
  intro: "slide", stagger: 0.06, ring: { style: "spin", speed: 120, width: 3 }, hover: "lift",
  avatar: "circle", titleFont: "GothamBlack",
  footer: "Profile buttons open the in-game profile card and copy the link.",
  entries: [
    { kind: "person", userId: "11506817656", name: "INTERNETPUPPY", role: "Owner", handle: "@InternetPuppyboy", color: "#FFCD5A" },
    { kind: "person", userId: "8108749019", name: "SHARP", role: "Co-owner", handle: "@ByePkSharp", color: "#FF2D6E",
      links: [{ label: "TikTok", url: "http://tiktok.com/qtsharp" }] },
    { kind: "person", userId: "19137174", name: "LuaBlox", role: "Helper", note: "helped with the script", color: "#00A2FF" },
  ],
};

// ---------------------------------------------------------------- cleaning (same rules as the script)
const enc = new TextEncoder(), dec = new TextDecoder();
function oneOf<T>(v: unknown, list: readonly T[], def: T): T { return (list as unknown[]).includes(v) ? (v as T) : def; }
// trimmed, control characters dropped (newlines kept when multi), at most max UTF-8 bytes without half a letter
export function str(v: unknown, max: number, multi = false): string {
  if (typeof v === "number") v = luaNumber(v);
  if (typeof v !== "string") return "";
  let s = multi ? v.replace(/[\x00-\x09\x0B-\x1F\x7F]/g, "") : v.replace(/[\x00-\x1F\x7F]/g, " ");
  s = s.replace(/^[ \t\n\v\f\r]+|[ \t\n\v\f\r]+$/g, "");
  let b = enc.encode(s);
  if (b.length > max) {
    b = b.slice(0, max);
    let end = b.length; // drop a trailing lead byte and its partial continuation bytes
    let i = end - 1;
    while (i >= 0 && (b[i] & 0xC0) === 0x80) i--;
    if (i >= 0 && b[i] >= 0xC0) end = i;
    s = dec.decode(b.slice(0, end));
  }
  return s;
}
function luaNumber(n: number): string { return Number.isInteger(n) && Math.abs(n) < 2 ** 53 ? n.toFixed(0) : String(n); }
function num(v: unknown, lo: number, hi: number, def: number, whole = false): number {
  let n = typeof v === "number" ? v : typeof v === "string" && v.trim() !== "" ? Number(v) : NaN;
  if (!Number.isFinite(n)) return def;
  if (whole) n = Math.floor(n + 0.5);
  return Math.max(lo, Math.min(hi, n));
}
function hex(v: unknown, def: string): string {
  const m = typeof v === "string" ? v.match(/^\s*#?([0-9a-fA-F]{6})\s*$/) : null;
  return m ? "#" + m[1].toUpperCase() : def;
}
export function cleanUrl(v: unknown): string | null {
  const u = str(v, 200);
  return /^https?:\/\/[A-Za-z0-9-]+\.[A-Za-z0-9.-]+/.test(u) && !/[\s"'<>]/.test(u) ? u : null;
}
export function cleanEntry(e: any, accent: string): Entry | null {
  if (!e || typeof e !== "object") return null;
  const kind = oneOf(e.kind, ["person", "header", "text", "divider"] as const, null as any);
  if (!kind) return null;
  const hidden = e.hidden === true;
  if (kind === "person") {
    const id = str(e.userId, 20);
    const userId = /^\d+$/.test(id) ? id : "";
    const p: Person = { kind, hidden, userId, name: str(e.name, 40), role: str(e.role, 30), handle: str(e.handle, 40),
      note: str(e.note, 120), color: hex(e.color, accent), image: str(e.image, 300), profile: e.profile !== false && userId !== "", links: [] };
    if (Array.isArray(e.links)) {
      for (const l of e.links) {
        if (p.links.length >= MAX_LINKS) break;
        const url = l && typeof l === "object" ? cleanUrl(l.url) : null;
        const label = l && typeof l === "object" ? str(l.label, 16) : "";
        if (url && label !== "") p.links.push({ label, url });
      }
    }
    if (p.name === "" && p.userId === "") return null;
    return p;
  }
  if (kind === "header") {
    const text = str(e.text, 40);
    return text === "" ? null : { kind, hidden, text, color: hex(e.color, accent) };
  }
  if (kind === "text") {
    const text = str(e.text, 300, true);
    return text === "" ? null : { kind, hidden, text };
  }
  return { kind: "divider", hidden };
}
export function sanitize(t: any): Credits {
  const D = DEFAULT;
  if (!t || typeof t !== "object" || Array.isArray(t)) t = D;
  let title = str(t.title, 30);
  if (title === "") title = D.title;
  const accent = hex(t.accent, D.accent);
  const r = t.ring && typeof t.ring === "object" ? t.ring : D.ring;
  const d: Credits = {
    version: 1, title, width: num(t.width, 320, 720, D.width, true), layout: oneOf(t.layout, LAYOUTS, D.layout),
    columns: num(t.columns, 2, 3, D.columns, true), accent, intro: oneOf(t.intro, INTROS, D.intro),
    stagger: num(t.stagger, 0, 0.3, D.stagger),
    ring: { style: oneOf(r.style, RINGS, D.ring.style), speed: num(r.speed, -720, 720, D.ring.speed), width: num(r.width, 1, 6, D.ring.width) },
    hover: oneOf(t.hover, HOVERS, D.hover), avatar: oneOf(t.avatar, AVATARS, D.avatar), titleFont: oneOf(t.titleFont, FONTS, D.titleFont),
    footer: t.footer === undefined || t.footer === null ? D.footer : str(t.footer, 300, true), entries: [],
  };
  const src = Array.isArray(t.entries) ? t.entries : D.entries;
  for (const e of src) {
    if (d.entries.length >= MAX_ENTRIES) break;
    const c = cleanEntry(e, accent);
    if (c) d.entries.push(c);
  }
  return d;
}

// ---------------------------------------------------------------- layout (same numbers as the window)
export interface Btn { label: string; url?: string }
export function buttonsOf(e: Person): Btn[] {
  const out: Btn[] = [];
  if (e.profile) out.push({ label: "Profile" });
  for (const l of e.links) out.push({ label: l.label, url: l.url });
  return out;
}
export function subText(e: Person): string {
  const first: string[] = [];
  if (e.role !== "") first.push(e.role);
  if (e.handle !== "") first.push(e.handle); else if (e.note !== "") first.push(e.note);
  let s = first.join("  -  ");
  if (e.handle !== "" && e.note !== "") s += "\n" + e.note;
  return s;
}
// the same estimate the script uses (Lua's #s counts bytes, so this does too)
export function textHeight(text: string, w: number, size: number): number {
  const per = Math.max(1, Math.floor(w / (size * 0.55)));
  let lines = 0;
  for (const para of text.split("\n")) lines += Math.max(1, Math.ceil(enc.encode(para).length / per));
  return lines * (size + 3);
}
export function cardHeight(layout: Layout, n: number): number {
  if (layout === "compact") return 56;
  if (layout === "grid") return n === 0 ? 128 : 126 + Math.ceil(n / 2) * 30;
  return Math.max(82, 14 + n * 34);
}
export interface Box { i: number; x: number; y: number; w: number; h: number }
export interface LayoutResult { width: number; height: number; inner: number; body: number; items: Box[]; footer?: { x: number; y: number; w: number; h: number } }
export function layout(d: Credits): LayoutResult {
  const inner = d.width - 2 * PAD;
  const cols = d.layout === "grid" ? d.columns : 1;
  const cellW = Math.floor((inner - (cols - 1) * GAP) / cols);
  const items: Box[] = [];
  let y = 0, col = 0, rowH = 0, rowStart = 0;
  const flush = () => {
    if (col === 0) return;
    for (let j = rowStart; j < items.length; j++) items[j].h = rowH;
    y += rowH + GAP; col = 0; rowH = 0;
  };
  d.entries.forEach((e, idx) => {
    if (e.hidden) return;
    const i = idx + 1; // 1-based like the script
    if (e.kind === "person") {
      if (col === 0) rowStart = items.length;
      const h = cardHeight(d.layout, buttonsOf(e).length);
      items.push({ i, x: col * (cellW + GAP), y, w: cellW, h });
      rowH = Math.max(rowH, h); col++;
      if (col >= cols) flush();
    } else {
      flush();
      const h = e.kind === "header" ? 26 : e.kind === "divider" ? 10 : textHeight(e.text, inner, 12) + 4;
      items.push({ i, x: 0, y, w: inner, h });
      y += h + GAP;
    }
  });
  flush();
  let footer;
  if (d.footer !== "") { footer = { x: 0, y, w: inner, h: textHeight(d.footer, inner, 12) + 4 }; y += footer.h + GAP; }
  const body = Math.max(0, y - GAP);
  const height = Math.min(MAX_H, Math.max(MIN_H, TOP + body + PAD));
  return { width: d.width, height, inner, body, items, footer };
}
export interface Rect { x: number; y: number; w: number; h: number; size: number; align: "left" | "center" }
export interface CardParts { avatar: { x: number; y: number; s: number }; title: Rect; sub: Rect; buttons: { x: number; y: number; w: number; h: number }[] }
export function cardParts(layout: Layout, w: number, h: number, n: number): CardParts {
  const buttons: CardParts["buttons"] = [];
  if (layout === "compact") {
    const bw = n * 70;
    for (let j = 1; j <= n; j++) buttons.push({ x: w - 8 - (n - j + 1) * 70 + 6, y: 16, w: 64, h: 24 });
    return { avatar: { x: 10, y: 8, s: 40 }, buttons,
      title: { x: 60, y: 8, w: Math.max(40, w - 68 - bw), h: 20, size: 14, align: "left" },
      sub: { x: 60, y: 28, w: Math.max(40, w - 68 - bw), h: 20, size: 11, align: "left" } };
  }
  if (layout === "grid") {
    for (let j = 1; j <= n; j++) {
      const row = Math.floor((j - 1) / 2), c = (j - 1) % 2;
      const alone = j === n && c === 0;
      const bw = alone ? w - 16 : Math.floor((w - 24) / 2);
      buttons.push({ x: 8 + c * (bw + 8), y: 122 + row * 30, w: bw, h: 26 });
    }
    return { avatar: { x: Math.floor(w / 2) - 28, y: 12, s: 56 }, buttons,
      title: { x: 8, y: 74, w: w - 16, h: 20, size: 15, align: "center" },
      sub: { x: 8, y: 96, w: w - 16, h: 26, size: 11, align: "center" } };
  }
  for (let j = 1; j <= n; j++) buttons.push({ x: w - 102, y: 10 + (j - 1) * 34, w: 92, h: 28 });
  const tw = w - 86 - (n > 0 ? 110 : 12);
  return { avatar: { x: 12, y: 11, s: 60 }, buttons,
    title: { x: 86, y: 14, w: tw, h: 22, size: 16, align: "left" },
    sub: { x: 86, y: 38, w: tw, h: h - 46, size: 12, align: "left" } };
}
export function avatarRadius(style: AvatarShape, s: number): number {
  if (style === "square") return 0;
  if (style === "rounded") return Math.floor(s / 5);
  return Math.floor(s / 2);
}
// entrance at k (0..1 of INTRO_TIME): [offset x, offset y, scale, see-through 0..1]
export function introAt(style: Intro, k: number): [number, number, number, number] {
  k = Math.max(0, Math.min(1, k));
  const e = 1 - (1 - k) * (1 - k);
  if (style === "fade") return [0, 0, 1, 1 - e];
  if (style === "slide") return [-40 * (1 - e), 0, 1, 1 - e];
  if (style === "rise") return [0, 24 * (1 - e), 1, 1 - e];
  if (style === "pop") {
    const c1 = 1.70158, b = 1 + (c1 + 1) * (k - 1) ** 3 + c1 * (k - 1) ** 2;
    return [0, 0, 0.7 + 0.3 * b, 1 - e];
  }
  return [0, 0, 1, 0];
}
// the avatar ring at time t (s): [gradient turn in degrees, stroke width]
export function ringAt(ring: Credits["ring"], t: number): [number, number] {
  if (ring.style === "none") return [0, 0];
  if (ring.style === "spin") return [(((t * ring.speed) % 360) + 360) % 360, ring.width];
  if (ring.style === "pulse") return [0, ring.width * (1 + 0.45 * Math.sin(t * 2 * Math.PI * Math.abs(ring.speed) / 120))];
  return [0, ring.width];
}
