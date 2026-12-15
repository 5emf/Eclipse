// Eclipse moderation (moderation.json on main) and the staff audit log (audit.json on main), for the
// Eclipse control website. Mirrors the script's Moderation block in Eclipse.lua: `sanitizeModeration` =
// its sanitize(), `auditClean` / `auditLine` = between `--// AUDIT-BEGIN` and `--// AUDIT-END`,
// `kickApplies` / `sbanApplies` = the same functions, `prune` = what Moderation's write() keeps.
// tools/test_site_rules.mjs compares them with the script (tools/test_moderation.lua --dump).
//
// Kicks and server bans only act in ONE Roblox server (its JobId: `jobid` in game copies it).
// A kick acts once, on players who were in that server when it was sent, within KICK_WINDOW.
// A server ban kicks them from that server whenever they are in it, for SBAN_SECONDS.
// A script ban ("ban") kicks them whenever they run Eclipse, in any server.
export const KICK_WINDOW = 600, SBAN_SECONDS = 24 * 3600, AUDIT_MAX = 500, MAX_ENTRIES = 5000;
// the script's SETTINGS.OwnerIds and TAG_EDITORS: never targeted (the test checks they match Eclipse.lua)
export const OWNER_IDS = ["8108749019", "11506817656"];
export const TAG_EDITORS = ["internetpuppyboy", "toyospuppy", "enterhikari", "laluneestmagnifique", "controlyoururgespup", "warsha5052", "byepksharp"];
export const TYPES = ["ban", "kick", "bring", "sban"] as const;
export const AUDIT_ACTIONS = ["ban", "unban", "kick", "serverban", "unserverban", "bring"] as const;
export type Op = "ban" | "unban" | "kick" | "serverban" | "unserverban";
export const OPS: Op[] = ["ban", "unban", "kick", "serverban", "unserverban"];

export interface ModEntry {
  type: (typeof TYPES)[number]; userId: string; reason: string;
  id?: string; at?: number; name?: string; jobId?: string; to?: string;
}
export interface AuditTarget { userId: string; name: string }
export interface AuditEntry {
  at: number; by: string; byName: string; action: (typeof AUDIT_ACTIONS)[number]; targets: AuditTarget[];
  reason: string; result: string; jobId: string; placeId: string;
}

const enc = new TextEncoder(), dec = new TextDecoder();
// Lua's s:sub(1, n) counts bytes; a cut inside a multi-byte letter drops that letter here
function sub(s: string, n: number): string {
  const b = enc.encode(s);
  if (b.length <= n) return s;
  let end = n;
  while (end > 0 && (b[end] & 0xC0) === 0x80) end--;
  return dec.decode(b.slice(0, end));
}
// Lua tostring() of a JSON value (numbers come in as whole numbers)
function luaStr(v: unknown): string {
  if (typeof v === "number") return Number.isInteger(v) ? v.toFixed(0) : String(v);
  if (typeof v === "string") return v;
  if (typeof v === "boolean") return String(v);
  return "";
}
function num(v: unknown): number | undefined {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string" && /^\s*-?\d+(\.\d+)?\s*$/.test(v)) return Number(v);
  return undefined;
}
const digits = (s: string) => /^\d+$/.test(s);

export function sanitizeModeration(list: unknown): ModEntry[] {
  if (!Array.isArray(list)) return [];
  const out: ModEntry[] = [];
  for (const e of list.slice(0, MAX_ENTRIES) as any[]) {
    const uid = e && typeof e === "object" && !Array.isArray(e) ? luaStr(e.userId ?? "") : "";
    if (!digits(uid) || uid.length > 20 || !(TYPES as readonly string[]).includes(e.type)) continue;
    const x: ModEntry = { type: e.type, userId: uid, reason: typeof e.reason === "string" ? sub(e.reason, 120) : "" };
    if (typeof e.id === "string") x.id = sub(e.id, 40);
    const at = num(e.at);
    if (at !== undefined) x.at = at;
    if (typeof e.name === "string") x.name = sub(e.name, 40);
    if (typeof e.jobId === "string") x.jobId = sub(e.jobId, 64);
    const to = luaStr(e.to ?? "");
    if (digits(to)) x.to = to.slice(0, 20);
    out.push(x);
  }
  return out;
}

export function kickApplies(e: ModEntry, now: number, jobId: string, joinedAt: number, seen: Record<string, boolean>): boolean {
  return e.type === "kick" && !!e.id && !seen[e.id] && e.jobId === jobId && e.at !== undefined
    && now - e.at <= KICK_WINDOW && e.at >= joinedAt - 5;
}
export function sbanApplies(e: ModEntry, now: number, jobId: string): boolean {
  return e.type === "sban" && e.jobId === jobId && e.at !== undefined && now - e.at <= SBAN_SECONDS;
}
// what the script's write() keeps before it changes the file: bans, live server bans, recent kicks / brings
export function prune(list: ModEntry[], now: number): ModEntry[] {
  return list.filter((e) => e.type === "ban"
    || (e.type === "sban" && e.at !== undefined && now - e.at <= SBAN_SECONDS)
    || (e.type !== "sban" && e.at !== undefined && now - e.at <= KICK_WINDOW));
}
export function isProtected(userId: string, name = ""): boolean {
  return OWNER_IDS.includes(userId) || TAG_EDITORS.includes(name.toLowerCase());
}

export interface OpResult { list: ModEntry[]; message: string; changed: AuditTarget[]; skipped: AuditTarget[] }
// One staff action, like the script's Moderation.ban / unban / kick / serverBan / unserverBan.
// targets carry the Roblox name (looked up on the site); owners and tag editors are skipped.
export function applyOp(list0: ModEntry[], op: Op, targets: AuditTarget[], reason: string, jobId: string, now: number,
  rand: () => number = Math.random): OpResult {
  const list = prune(sanitizeModeration(list0), now);
  const changed: AuditTarget[] = [], skipped: AuditTarget[] = [];
  reason = sub(reason || "", 120);
  const tag = () => String(1000 + Math.floor(rand() * 9000));
  for (const t of targets) {
    const key = t.userId;
    if (op === "unban" || op === "unserverban") {
      const type = op === "unban" ? "ban" : "sban";
      const before = list.length;
      for (let i = list.length - 1; i >= 0; i--) if (list[i].type === type && list[i].userId === key) list.splice(i, 1);
      (list.length < before ? changed : skipped).push(t);
      continue;
    }
    if (isProtected(key, t.name)) { skipped.push(t); continue; }
    if (op === "ban") {
      if (list.some((e) => e.type === "ban" && e.userId === key)) { skipped.push(t); continue; }
      list.push({ type: "ban", userId: key, name: sub(t.name || "", 40) || undefined, reason });
    } else if (op === "kick") {
      list.push({ type: "kick", userId: key, reason, id: sub(`${key}-${now}-${tag()}`, 40), at: now, jobId });
    } else {
      for (let i = list.length - 1; i >= 0; i--) if (list[i].type === "sban" && list[i].userId === key && list[i].jobId === jobId) list.splice(i, 1);
      list.push({ type: "sban", userId: key, reason, name: sub(t.name || "", 40) || undefined, id: sub(`s${key}-${now}`, 40), at: now, jobId });
    }
    changed.push(t);
  }
  const n = changed.length;
  const message = op === "ban" ? `Banned ${n}` : op === "unban" ? `Unbanned ${n}`
    : op === "kick" ? `Kick sent to ${n} (that server only, within about 20 s, if they run the script)`
    : op === "serverban" ? `Server ban for ${n} (that server, 24 h, if they run the script)` : `Server ban lifted for ${n}`;
  for (const e of list) if (e.name === undefined) delete e.name;
  return { list, message, changed, skipped };
}

//// AUDIT (same rules as the script's --// AUDIT-BEGIN block)
export function auditClean(list: unknown): AuditEntry[] {
  if (!Array.isArray(list)) return [];
  const str = (v: unknown, n: number) => (typeof v === "string" ? sub(v, n) : "");
  const out: AuditEntry[] = [];
  for (const e of list as any[]) {
    if (!e || typeof e !== "object" || !(AUDIT_ACTIONS as readonly string[]).includes(e.action)) continue;
    const at = num(e.at);
    if (at === undefined) continue;
    const targets: AuditTarget[] = [];
    if (e.targets && typeof e.targets === "object") {
      for (const t of Array.isArray(e.targets) ? e.targets : []) {
        const uid = t && typeof t === "object" ? luaStr(t.userId ?? "") : "";
        if (digits(uid) && uid.length <= 20 && targets.length < 50) targets.push({ userId: uid, name: str(t.name, 40) });
      }
    }
    const by = luaStr(e.by ?? ""), place = luaStr(e.placeId ?? "");
    out.push({
      at: Math.floor(at), by: digits(by) ? by.slice(0, 20) : "", byName: str(e.byName, 40), action: e.action, targets,
      reason: str(e.reason, 120), result: str(e.result, 160), jobId: str(e.jobId, 64), placeId: digits(place) ? place.slice(0, 20) : "",
    });
  }
  while (out.length > AUDIT_MAX) out.shift();
  return out;
}
export function auditLine(e: AuditEntry, when?: string, thisJob?: string): string {
  const names: string[] = [];
  e.targets.forEach((t, i) => {
    if (i === 6) names.push("+" + (e.targets.length - 6));
    if (i < 6) names.push(t.name !== "" ? t.name : t.userId);
  });
  let line = `${when ?? String(e.at)}  ${e.byName !== "" ? e.byName : e.by}  ${e.action.toUpperCase()}  ${names.length ? names.join(", ") : "-"}`;
  if (e.reason !== "") line += `  -  ${e.reason}`;
  if (thisJob && e.jobId !== "" && e.jobId === thisJob) line += "  (this server)";
  return line;
}
// newest first, optionally only one action / one player (user id or name, any case)
export function auditView(list: AuditEntry[], filter: { action?: string; who?: string } = {}): AuditEntry[] {
  const who = (filter.who || "").trim().toLowerCase();
  return list.slice().reverse().filter((e) => (!filter.action || e.action === filter.action)
    && (!who || e.byName.toLowerCase().includes(who) || e.by === who
      || e.targets.some((t) => t.userId === who || t.name.toLowerCase().includes(who))));
}
// the servers named in recent moderation / audit entries (newest first), for the site's JobId picker
export function recentServers(audit: AuditEntry[], mod: ModEntry[], max = 10): string[] {
  const out: string[] = [];
  const add = (j?: string) => { if (j && !out.includes(j) && out.length < max) out.push(j); };
  for (const e of audit.slice().reverse()) add(e.jobId);
  for (const e of mod.slice().reverse()) add(e.jobId);
  return out;
}
export const JOB_ID = /^[A-Za-z0-9-]{8,64}$/;
