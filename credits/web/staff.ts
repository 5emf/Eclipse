// Eclipse staff ranks (staff.json on main): the player list shows each member's rank. Mirrors the script's
// UIAPI.Staff (between `--// STAFF-BEGIN` and `--// STAFF-END`); tools/test_site_rules.mjs compares them.
// `perms` is stored for later staff powers; the script does not act on it yet.
export const PERMS = ["kick", "ban", "bring", "tags", "auras", "credits", "staff", "audit"] as const;
export const MAX_RANKS = 12, MAX_MEMBERS = 200;
export interface Rank { id: string; label: string; color: string; order: number; tag: string; perms: string[] }
export interface Member { userId: string; name: string; rank: string }
export interface Staff { version: 1; ranks: Rank[]; members: Member[] }

export const DEFAULT: any = {
  version: 1,
  ranks: [
    { id: "owner", label: "OWNER", color: "#FFCD5A", order: 1, tag: "", perms: [] },
    { id: "coowner", label: "CO-OWNER", color: "#FF2D6E", order: 2, tag: "", perms: [] },
    { id: "admin", label: "ECLIPSED ADMIN", color: "#FF7A2F", order: 3, tag: "Eclipsed Admin", perms: [] },
    { id: "helper", label: "HELPER", color: "#00A2FF", order: 4, tag: "", perms: [] },
  ],
  members: [
    { userId: "11506817656", name: "InternetPuppyboy", rank: "owner" },
    { userId: "8108749019", name: "ByePkSharp", rank: "coowner" },
    { userId: "19137174", name: "", rank: "helper" },
    { userId: "", name: "warsha5052", rank: "helper" },
  ],
};
const enc = new TextEncoder(), dec = new TextDecoder();
function cut(v: unknown, max: number): string {
  if (typeof v === "number") v = Number.isInteger(v) && Math.abs(v) < 2 ** 53 ? v.toFixed(0) : String(v);
  if (typeof v !== "string") return "";
  let s = v.replace(/[\x00-\x1F\x7F]/g, " ").replace(/^[ \t\n\v\f\r]+|[ \t\n\v\f\r]+$/g, "");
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
export function sanitizeStaff(t: any): Staff {
  if (!t || typeof t !== "object" || Array.isArray(t)) t = DEFAULT;
  const out: Staff = { version: 1, ranks: [], members: [] };
  const known = new Set<string>();
  for (const r of Array.isArray(t.ranks) ? t.ranks : DEFAULT.ranks) {
    if (out.ranks.length >= MAX_RANKS) break;
    if (!r || typeof r !== "object") continue;
    const id = cut(r.id, 20).toLowerCase().replace(/[^A-Za-z0-9_-]/g, "");
    const label = cut(r.label, 24);
    if (id === "" || label === "" || known.has(id)) continue;
    const m = typeof r.color === "string" ? r.color.match(/^\s*#?([0-9a-fA-F]{6})\s*$/) : null;
    const perms: string[] = [];
    if (Array.isArray(r.perms)) for (const p of r.perms) if ((PERMS as readonly string[]).includes(p) && !perms.includes(p)) perms.push(p);
    let order = typeof r.order === "number" ? r.order : typeof r.order === "string" && r.order.trim() !== "" ? Number(r.order) : NaN;
    order = Number.isFinite(order) ? Math.max(1, Math.min(99, Math.floor(order + 0.5))) : out.ranks.length + 1;
    out.ranks.push({ id, label, color: m ? "#" + m[1].toUpperCase() : "#FFFFFF", order, tag: cut(r.tag, 30), perms });
    known.add(id);
  }
  const seen = new Set<string>();
  for (const m of Array.isArray(t.members) ? t.members : DEFAULT.members) {
    if (out.members.length >= MAX_MEMBERS) break;
    if (!m || typeof m !== "object") continue;
    let uid = cut(m.userId, 20);
    if (!/^\d+$/.test(uid)) uid = "";
    const name = cut(m.name, 20);
    const rank = cut(m.rank, 20).toLowerCase();
    const key = uid !== "" ? uid : "@" + name.toLowerCase();
    if (known.has(rank) && (uid !== "" || name !== "") && !seen.has(key)) {
      seen.add(key);
      out.members.push({ userId: uid, name, rank });
    }
  }
  return out;
}
export function rankFor(d: Staff, userId: string | number, name?: string): Rank | undefined {
  const uid = String(userId ?? "");
  const lname = (name || "").toLowerCase();
  let rank = d.members.find((m) => m.userId !== "" && m.userId === uid)?.rank;
  if (!rank && lname !== "") rank = d.members.find((m) => m.userId === "" && m.name.toLowerCase() === lname)?.rank;
  return rank ? d.ranks.find((r) => r.id === rank) : undefined;
}
