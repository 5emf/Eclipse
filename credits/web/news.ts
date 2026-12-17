// Eclipse news (news.json on main): the posts the script's News window shows. Mirrors UIAPI.News in
// Eclipse.lua (between `--// NEWS-BEGIN` and `--// NEWS-END`); tools/test_site_rules.mjs compares them.
export const MAX_POSTS = 30, ACCENT = "#FF7A2F";
export interface Post {
  id: string; title: string; body: string; date: string; tag: string; color: string; pinned: boolean; image: string;
  link?: { label: string; url: string };
}
export interface News { version: 1; posts: Post[] }

const enc = new TextEncoder(), dec = new TextDecoder();
function cut(v: unknown, max: number, multi = false): string {
  if (typeof v === "number") v = Number.isInteger(v) && Math.abs(v) < 2 ** 53 ? v.toFixed(0) : String(v);
  if (typeof v !== "string") return "";
  let s = multi ? v.replace(/[\x00-\x09\x0B-\x1F\x7F]/g, "") : v.replace(/[\x00-\x1F\x7F]/g, " ");
  s = s.replace(/^[ \t\n\v\f\r]+|[ \t\n\v\f\r]+$/g, "");
  let b = enc.encode(s);
  if (b.length > max) {
    b = b.slice(0, max);
    let i = b.length - 1, end = b.length;
    while (i >= 0 && (b[i] & 0xC0) === 0x80) i--;
    if (i >= 0 && b[i] >= 0xC0) end = i;
    s = dec.decode(b.slice(0, end));
  }
  return s;
}
export function cleanUrl(v: unknown): string | null {
  const u = cut(v, 200);
  return /^https?:\/\/[A-Za-z0-9-]+\.[A-Za-z0-9.-]+/.test(u) && !/[\s"'<>]/.test(u) ? u : null;
}
// YYYY-MM-DD with a real month / day, else ""
export function cleanDate(v: unknown): string {
  const m = cut(v, 10).match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!m) return "";
  const mo = Number(m[2]), d = Number(m[3]);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return "";
  return `${m[1]}-${String(mo).padStart(2, "0")}-${String(d).padStart(2, "0")}`;
}
export function sanitizeNews(t: any): News {
  const out: News = { version: 1, posts: [] };
  if (!t || typeof t !== "object" || !Array.isArray(t.posts)) return out;
  const seen = new Set<string>();
  t.posts.forEach((p: any, idx: number) => {
    const i = idx + 1;
    if (out.posts.length >= MAX_POSTS || !p || typeof p !== "object" || Array.isArray(p)) return;
    const title = cut(p.title, 60), body = cut(p.body, 1500, true);
    if (title === "" && body === "") return;
    const date = cleanDate(p.date);
    let id = cut(p.id, 24).replace(/[^A-Za-z0-9_-]/g, "");
    if (id === "") id = (date !== "" ? date.replace(/-/g, "") : "post") + "-" + i;
    if (seen.has(id)) id = id + "-" + i;
    seen.add(id);
    const h = typeof p.color === "string" ? p.color.match(/^\s*#?([0-9a-fA-F]{6})\s*$/) : null;
    const post: Post = { id, title, body, date, tag: cut(p.tag, 16), color: h ? "#" + h[1].toUpperCase() : ACCENT, pinned: p.pinned === true, image: cut(p.image, 300) };
    if (p.link && typeof p.link === "object") {
      const url = cleanUrl(p.link.url), label = cut(p.link.label, 20);
      if (url) post.link = { label: label !== "" ? label : "Open link", url };
    }
    out.posts.push(post);
  });
  return out;
}
// pinned first, then newest date, then file order
export function sorted(d: News): Post[] {
  return d.posts.map((p, i) => ({ p, i })).sort((a, b) =>
    a.p.pinned !== b.p.pinned ? (a.p.pinned ? -1 : 1) : a.p.date !== b.p.date ? (a.p.date > b.p.date ? -1 : 1) : a.i - b.i).map((e) => e.p);
}
// a new post for the editor: today's date, an id nobody else uses
export function newPost(d: News, today: string): Post {
  let n = 1, id = "";
  do { id = today.replace(/-/g, "") + "-" + n++; } while (d.posts.some((p) => p.id === id));
  return { id, title: "New post", body: "", date: today, tag: "Update", color: ACCENT, pinned: false, image: "" };
}
