// Eclipse aura libraries (aura_library.json on main): which auras each player has in their Auras
// library. Mirrors AuraSync.libClean / libChange / libHas in Eclipse.lua (between `--// AURALIB-BEGIN`
// and `--// AURALIB-END`); tools/test_site_rules.mjs compares them with `lua5.4 tools/test_auralib.lua
// Eclipse.lua --dump`. Owner-only auras (OWNER_ONLY, the script's SETTINGS.OwnerOnlyAuras) may only be
// given or taken by the owner: the edge function checks AURA_OWNER_EMAILS before saving such a change.
export const LIB_USERS = 1000, LIB_PER = 200;
export const OWNER_ONLY = ["gothic_tomes", "reaper", "accurate_archangel", "apostolos", "incognito", "infinite_reality", "lunar_eclipse", "solar_eclipse", "sun_necromancer", "universal_keys"];
// AuraSync.ownerOnly: the list above and every rarity aura (r_<name>)
export function isOwnerOnly(id: string): boolean { return OWNER_ONLY.includes(id) || id.startsWith("r_"); }
export type Owners = Record<string, string[]>;
export interface AuraLibrary { version: 1; owners: Owners }

const luaStr = (v: unknown) => (typeof v === "number" ? (Number.isInteger(v) ? v.toFixed(0) : String(v)) : typeof v === "string" ? v : "");
const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0); // byte order, like Lua's table.sort on strings

export function libClean(t: unknown): Owners {
  const out: Owners = {};
  const owners = t && typeof t === "object" ? (t as any).owners : null;
  if (!owners || typeof owners !== "object" || Array.isArray(owners)) return out;
  let users = 0;
  for (const uid of Object.keys(owners).sort(cmp)) {
    const list = owners[uid];
    if (!/^\d+$/.test(uid) || uid.length > 20 || !Array.isArray(list) || users >= LIB_USERS) continue;
    const ids: string[] = [], seen = new Set<string>();
    for (const raw of list) {
      const id = typeof raw === "string" ? raw.toLowerCase() : "";
      if (id.length <= 40 && /^[A-Za-z0-9_]+$/.test(id) && !seen.has(id) && ids.length < LIB_PER) { seen.add(id); ids.push(id); }
    }
    if (ids.length > 0) { ids.sort(cmp); out[uid] = ids; users++; }
  }
  return out;
}
export function sanitizeAuraLibrary(t: unknown): AuraLibrary { return { version: 1, owners: libClean(t) }; }
// uids: Roblox user ids; id: one aura, or null with on = false (every aura). Returns the new table and how many changed.
export function libChange(owners: Owners, uids: (string | number)[], id: string | null, on: boolean): [Owners, number] {
  const out: Owners = {};
  for (const [k, v] of Object.entries(owners)) out[k] = [...v];
  let n = 0;
  for (const u of uids) {
    const uid = luaStr(u);
    let ids = out[uid] || [];
    const at = id ? ids.indexOf(id) : -1;
    if (on && id && at < 0) { ids.push(id); ids.sort(cmp); n++; }
    else if (!on && id && at >= 0) { ids.splice(at, 1); n++; }
    else if (!on && !id) { n += ids.length; ids = []; }
    if (ids.length > 0) out[uid] = ids; else delete out[uid];
  }
  return [out, n];
}
export function libHas(owners: Owners, uid: string | number, id: string): boolean { return (owners[luaStr(uid)] || []).includes(id); }
// the owner-only entries of two versions differ (the function then needs an AURA_OWNER_EMAILS sign-in)
export function ownerOnlyChanged(before: Owners, after: Owners): boolean {
  const pick = (o: Owners) => JSON.stringify(Object.keys(o).sort(cmp).map((u) => [u, o[u].filter((i) => isOwnerOnly(i))]).filter(([, l]) => (l as string[]).length > 0));
  return pick(before) !== pick(after);
}
// every aura id named in the libraries file or auras.json, for the site's picker (model auras are named
// by the game file, so the site only knows the ones somebody has; `auraids` in game copies the full list)
export function knownIds(owners: Owners, worn: unknown): string[] {
  const set = new Set<string>(OWNER_ONLY);
  for (const ids of Object.values(owners)) for (const i of ids) set.add(i);
  if (Array.isArray(worn)) for (const e of worn as any[]) if (e && typeof e.aura === "string" && /^[A-Za-z0-9_]+$/.test(e.aura)) set.add(e.aura.toLowerCase());
  return [...set].sort(cmp);
}
