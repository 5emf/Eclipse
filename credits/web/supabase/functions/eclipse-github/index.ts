// Supabase Edge Function "eclipse-github": the only place that holds the GitHub token. The Eclipse control
// website calls it to read and save credits.json, tags.json and staff.json on 5emf/Eclipse (branch main),
// news.json, to upload tag pictures, and to turn a Roblox username into a user id. Moderation (after script build 229):
// script bans, kicks and server bans in moderation.json, each one logged in the staff audit log audit.json in
// the SAME commit (the page cannot skip the log), and reading that log for the e-mails in AUDIT_EMAILS only.
//
// Secrets (Supabase > Edge Functions > Secrets; never in the website code):
//   GITHUB_TOKEN   fine-grained token, repository 5emf/Eclipse only, permission Contents: Read and write
//   EDITOR_EMAILS  comma-separated e-mail addresses allowed to save (everyone else is refused)
//   AUDIT_EMAILS   comma-separated e-mail addresses allowed to READ the audit log (must also be editors; unset = nobody)
//   AURA_OWNER_EMAILS  comma-separated e-mail addresses allowed to give / take owner-only auras (Gothic Tomes;
//                  the script's SETTINGS.OwnerOnlyAuras): every other editor's save that changes one is refused
//   EDITOR_NAMES   optional "email=RobloxName,email2=Name2": the name the audit log shows for a site action
//                  (default "Eclipse control"); e-mail addresses never go into the repository
//   ROBLOX_API_KEY optional Open Cloud key (legacy-asset: read): the Aura previews' particle pictures in full,
//                  else Roblox's thumbnails of them (the assetImages action)
//   SUPABASE_URL, SUPABASE_ANON_KEY  set by Supabase itself
//
// Every save is cleaned with the same rules the script uses (../_shared/*.ts, copies of credits/web/*.ts),
// and one save = one commit, even when it changes two files (a staff rank that also gives a tag).
import { sanitize as cleanCredits } from "../_shared/credits.ts";
import { sanitizeTags } from "../_shared/tags.ts";
import { sanitizeStaff } from "../_shared/staff.ts";
import { sanitizeNews } from "../_shared/news.ts";
import { sanitizeAuraLibrary, ownerOnlyChanged, libClean } from "../_shared/auralib.ts";
import { sanitizeModeration, applyOp, auditClean, OPS, JOB_ID, type Op, type AuditTarget } from "../_shared/moderation.ts";

const OWNER = "5emf", REPO = "Eclipse", BRANCH = "main";
const API = `https://api.github.com/repos/${OWNER}/${REPO}`;
const FILES: Record<string, (v: unknown) => unknown> = {
  "credits.json": (v) => cleanCredits(v),
  "tags.json": (v) => sanitizeTags(v),
  "staff.json": (v) => sanitizeStaff(v),
  "news.json": (v) => sanitizeNews(v),
  "aura_library.json": (v) => sanitizeAuraLibrary(v),
};
// read-only here: moderation.json changes only through { action: "moderate" } (so every change is audited)
const READABLE: Record<string, (v: unknown) => unknown> = { ...FILES, "moderation.json": (v) => sanitizeModeration(v), "auras.json": (v) => v };
const PICTURE = /^tags\/img\/[a-f0-9]{16}\.(png|jpg|gif)$/;
const MAX_PICTURE = 2 * 1024 * 1024;
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export interface Env {
  GITHUB_TOKEN?: string; ROBLOX_API_KEY?: string; EDITOR_EMAILS?: string; AUDIT_EMAILS?: string; EDITOR_NAMES?: string; AURA_OWNER_EMAILS?: string;
  SUPABASE_URL?: string; SUPABASE_ANON_KEY?: string;
}
type Fetch = (url: string, init?: RequestInit) => Promise<Response>;

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
const enc = new TextEncoder(), dec = new TextDecoder();
function b64encode(bytes: Uint8Array): string {
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}
function b64decode(text: string): Uint8Array {
  const s = atob(text.replace(/\s+/g, ""));
  const out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
  return out;
}
function pictureKind(b: Uint8Array): string | null {
  if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return "png";
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return "jpg";
  if (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x38) return "gif";
  return null;
}
// the signed-in user's e-mail, checked by Supabase Auth itself
async function editor(req: Request, env: Env, f: Fetch): Promise<string | null> {
  const auth = req.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ") || !env.SUPABASE_URL || !env.SUPABASE_ANON_KEY) return null;
  const res = await f(`${env.SUPABASE_URL}/auth/v1/user`, { headers: { Authorization: auth, apikey: env.SUPABASE_ANON_KEY } });
  if (!res.ok) return null;
  const user = await res.json().catch(() => null);
  const email = typeof user?.email === "string" ? user.email.toLowerCase() : "";
  const allowed = (env.EDITOR_EMAILS || "").split(",").map((s) => s.trim().toLowerCase()).filter(Boolean);
  return email && allowed.includes(email) ? email : null;
}
const listOf = (v?: string) => (v || "").split(",").map((s) => s.trim().toLowerCase()).filter(Boolean);
export function canAudit(email: string, env: Env): boolean { return listOf(env.AUDIT_EMAILS).includes(email.toLowerCase()); }
export function isAuraOwner(email: string, env: Env): boolean { return listOf(env.AURA_OWNER_EMAILS).includes(email.toLowerCase()); }
export function staffName(email: string, env: Env): string {
  for (const pair of (env.EDITOR_NAMES || "").split(",")) {
    const i = pair.indexOf("=");
    if (i > 0 && pair.slice(0, i).trim().toLowerCase() === email.toLowerCase()) {
      const n = pair.slice(i + 1).trim().replace(/[^A-Za-z0-9_ ]/g, "").slice(0, 30);
      if (n) return n;
    }
  }
  return "Eclipse control";
}

export async function handle(req: Request, env: Env, f: Fetch = fetch): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  if (!env.GITHUB_TOKEN) return json({ error: "GITHUB_TOKEN is not set on the function" }, 500);
  const email = await editor(req, env, f);
  if (!email) return json({ error: "Not allowed: sign in with an e-mail listed in EDITOR_EMAILS" }, 403);
  const body = await req.json().catch(() => null);
  if (!body || typeof body !== "object") return json({ error: "Send a JSON body" }, 400);
  const gh = (path: string, init: RequestInit = {}) => f(`${API}${path}`, { ...init, headers: {
    Authorization: `Bearer ${env.GITHUB_TOKEN}`, Accept: "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28",
    "User-Agent": "eclipse-control", ...(init.body ? { "Content-Type": "application/json" } : {}) } });
  const ghError = async (res: Response, what: string) => {
    if (res.status === 401) return json({ error: "GitHub refused the token (401): it expired or was revoked. Make a new one and update GITHUB_TOKEN." }, 502);
    if (res.status === 403) return json({ error: "GitHub refused (403): the token needs Contents: Read and write on 5emf/Eclipse." }, 502);
    return json({ error: `${what}: GitHub said ${res.status}` }, 502);
  };

  // one commit on the branch head; build(head) returns the files (or a Response to stop). 422 = someone committed
  // in between (a tag edit from the game): built again on top of it, once.
  type Change = { path: string; text?: string; base64?: string };
  const commit = async (build: (head: string) => Promise<{ changes: Change[]; message: string } | Response>): Promise<Response> => {
    for (let attempt = 1; attempt <= 2; attempt++) {
      const refRes = await gh(`/git/ref/heads/${BRANCH}`);
      if (!refRes.ok) return ghError(refRes, "Reading the branch");
      const head = (await refRes.json()).object.sha as string;
      const commitRes = await gh(`/git/commits/${head}`);
      if (!commitRes.ok) return ghError(commitRes, "Reading the last commit");
      const baseTree = (await commitRes.json()).tree.sha as string;
      const built = await build(head);
      if (built instanceof Response) return built;
      const { changes } = built;
      const tree = [];
      for (const c of changes) {
        const blobRes = await gh(`/git/blobs`, { method: "POST", body: JSON.stringify(c.text !== undefined
          ? { content: b64encode(enc.encode(c.text)), encoding: "base64" } : { content: c.base64, encoding: "base64" }) });
        if (!blobRes.ok) return ghError(blobRes, `Storing ${c.path}`);
        tree.push({ path: c.path, mode: "100644", type: "blob", sha: (await blobRes.json()).sha });
      }
      const treeRes = await gh(`/git/trees`, { method: "POST", body: JSON.stringify({ base_tree: baseTree, tree }) });
      if (!treeRes.ok) return ghError(treeRes, "Building the commit");
      const message = built.message + " (via Eclipse control)";
      const newCommit = await gh(`/git/commits`, { method: "POST", body: JSON.stringify({ message, tree: (await treeRes.json()).sha, parents: [head] }) });
      if (!newCommit.ok) return ghError(newCommit, "Making the commit");
      const sha = (await newCommit.json()).sha as string;
      const move = await gh(`/git/refs/heads/${BRANCH}`, { method: "PATCH", body: JSON.stringify({ sha, force: false }) });
      if (move.ok) {
        const files: Record<string, string> = {};
        for (const t of tree) files[t.path] = t.sha;
        return json({ ok: true, committed: true, commit: sha, files, raw: changes.map((c) => `https://raw.githubusercontent.com/${OWNER}/${REPO}/${BRANCH}/${c.path}`) });
      }
      if (move.status !== 422 || attempt === 2) return ghError(move, "Moving the branch");
    }
    return json({ error: "Moving the branch failed" }, 502);
  };

  // read: { action: "read", files: ["credits.json", ...] } -> { files: { name: { content, sha } } }
  if (body.action === "read") {
    const names: string[] = Array.isArray(body.files) ? body.files.filter((n: string) => n in READABLE) : Object.keys(READABLE);
    const out: Record<string, { content: unknown; sha: string | null }> = {};
    for (const name of names) {
      const res = await gh(`/contents/${name}?ref=${BRANCH}`);
      if (res.status === 404) { out[name] = { content: null, sha: null }; continue; }
      if (!res.ok) return ghError(res, `Reading ${name}`);
      const meta = await res.json();
      let content: unknown = null;
      try { content = JSON.parse(dec.decode(b64decode(meta.content))); } catch { content = null; }
      out[name] = { content, sha: meta.sha };
    }
    return json({ files: out });
  }

  // save: { action: "save", message, files: [{ name, content, sha }] } -> one commit; sha = what the page loaded
  // (null for a new file). A file changed on GitHub since then answers 409 and nothing is written.
  if (body.action === "save" || body.action === "upload") {
    const changes: { path: string; text?: string; base64?: string }[] = [];
    const expect: Record<string, string | null> = {};
    if (body.action === "save") {
      if (!Array.isArray(body.files) || body.files.length === 0 || body.files.length > 4) return json({ error: "files: 1 to 4 entries" }, 400);
      for (const fl of body.files) {
        if (!fl || !(fl.name in FILES)) return json({ error: `Unknown file ${fl?.name}` }, 400);
        let clean: unknown;
        try { clean = FILES[fl.name](fl.content); } catch (e) { return json({ error: `${fl.name}: ${(e as Error).message}` }, 400); }
        changes.push({ path: fl.name, text: JSON.stringify(clean, null, 1) + "\n" });
        expect[fl.name] = typeof fl.sha === "string" ? fl.sha : null;
      }
    } else {
      if (typeof body.path !== "string" || !PICTURE.test(body.path) || typeof body.base64 !== "string") return json({ error: "path must be tags/img/<16 hex>.png|jpg|gif" }, 400);
      const bytes = b64decode(body.base64);
      const kind = pictureKind(bytes);
      if (bytes.length > MAX_PICTURE) return json({ error: "Pictures up to 2 MB" }, 400);
      if (!kind || !body.path.endsWith("." + kind)) return json({ error: "Not a PNG, JPG or GIF (or the name says another type)" }, 400);
      changes.push({ path: body.path, base64: body.base64 });
    }
    const message = typeof body.message === "string" && body.message.trim() ? body.message.trim().slice(0, 120)
      : `Update ${changes.map((c) => c.path).join(", ")}`;
    return commit(async (head) => {
      // nothing saved over someone else's change: each file must still be what the page loaded
      for (const [name, sha] of Object.entries(expect)) {
        const res = await gh(`/contents/${name}?ref=${head}`);
        const now = res.status === 404 ? null : res.ok ? (await res.json()).sha : undefined;
        if (now === undefined) return ghError(res, `Checking ${name}`);
        if (now !== sha) return json({ error: `${name} changed on GitHub since you loaded it: load again, then redo your change`, conflict: name }, 409);
      }
      // owner-only auras (Gothic Tomes): only AURA_OWNER_EMAILS may give or take them
      const lib = changes.find((c) => c.path === "aura_library.json");
      if (lib && !isAuraOwner(email, env)) {
        const res = await gh(`/contents/aura_library.json?ref=${head}`);
        let before: unknown = null;
        if (res.ok) { try { before = JSON.parse(dec.decode(b64decode((await res.json()).content))); } catch { before = null; } }
        else if (res.status !== 404) return ghError(res, "Reading aura_library.json");
        if (ownerOnlyChanged(libClean(before), libClean(JSON.parse(lib.text as string)))) {
          return json({ error: "Only the owner can give or take Gothic Tomes (AURA_OWNER_EMAILS)" }, 403);
        }
      }
      return { changes, message };
    });
  }

  // me: { action: "me" } -> { canAudit, name }: the page hides the Audit log tab from everyone else
  if (body.action === "me") return json({ canAudit: canAudit(email, env), auraOwner: isAuraOwner(email, env), name: staffName(email, env) });

  // moderate: { action: "moderate", op: ban|unban|kick|serverban|unserverban, targets: [{ userId, name }], reason, jobId }
  // jobId (the Roblox server, `jobid` in game) is needed for kick / serverban. moderation.json and audit.json are
  // read at the branch head and written together in one commit; owners and tag editors are never targeted.
  if (body.action === "moderate") {
    const op = body.op as Op;
    if (!OPS.includes(op)) return json({ error: `op must be one of ${OPS.join(", ")}` }, 400);
    const targets: AuditTarget[] = [];
    for (const t of Array.isArray(body.targets) ? body.targets.slice(0, 20) : []) {
      const id = String(t?.userId ?? "");
      if (/^\d{1,20}$/.test(id) && !targets.some((x) => x.userId === id)) targets.push({ userId: id, name: typeof t.name === "string" ? t.name.slice(0, 40) : "" });
    }
    if (targets.length === 0) return json({ error: "Name at least one player (Roblox user id)" }, 400);
    const jobId = typeof body.jobId === "string" ? body.jobId.trim() : "";
    if ((op === "kick" || op === "serverban") && !JOB_ID.test(jobId)) return json({ error: "Kick and server ban need the server's JobId (`jobid` in game copies it)" }, 400);
    const reason = typeof body.reason === "string" ? body.reason.replace(/[\x00-\x1F\x7F]/g, " ").trim() : "";
    let result: ReturnType<typeof applyOp> | null = null;
    const readJson = async (name: string, head: string): Promise<unknown | Response> => {
      const res = await gh(`/contents/${name}?ref=${head}`);
      if (res.status === 404) return [];
      if (!res.ok) return ghError(res, `Reading ${name}`);
      try { return JSON.parse(dec.decode(b64decode((await res.json()).content))); } catch { return []; }
    };
    const res = await commit(async (head) => {
      const mod = await readJson("moderation.json", head);
      if (mod instanceof Response) return mod;
      const audit = await readJson("audit.json", head);
      if (audit instanceof Response) return audit;
      const now = Math.floor(Date.now() / 1000);
      result = applyOp(sanitizeModeration(mod), op, targets, reason, (op === "kick" || op === "serverban") ? jobId : "", now);
      if (result.changed.length === 0) return json({ ok: true, committed: false, message: result.message, skipped: result.skipped });
      const by = staffName(email, env);
      const log = auditClean([...auditClean(audit), { at: now, by: "", byName: `${by} (site)`, action: op, targets,
        reason: reason.slice(0, 120), result: result.message, jobId: (op === "kick" || op === "serverban") ? jobId : "", placeId: "" }]);
      return { message: `Audit: ${by} ${op}`, changes: [
        { path: "moderation.json", text: JSON.stringify(result.list, null, 1) + "\n" },
        { path: "audit.json", text: JSON.stringify(log, null, 1) + "\n" } ] };
    });
    if (res.status !== 200 || !result) return res;
    const out = await res.json();
    return json({ ...out, message: (result as any).message, changed: (result as any).changed, skipped: (result as any).skipped });
  }

  // audit: { action: "audit" } -> { entries } (oldest first, last 500); only for AUDIT_EMAILS
  if (body.action === "audit") {
    if (!canAudit(email, env)) return json({ error: "The audit log is for whitelisted staff only (AUDIT_EMAILS)" }, 403);
    const res = await gh(`/contents/audit.json?ref=${BRANCH}`);
    if (res.status === 404) return json({ entries: [] });
    if (!res.ok) return ghError(res, "Reading audit.json");
    let entries: unknown = [];
    try { entries = JSON.parse(dec.decode(b64decode((await res.json()).content))); } catch { entries = []; }
    return json({ entries: auditClean(entries) });
  }

  // robloxUser: { action: "robloxUser", username } -> { id, name } (Roblox's public lookup, from the server so the browser needs no CORS)
  if (body.action === "robloxUser") {
    const name = typeof body.username === "string" ? body.username.trim().replace(/^@/, "") : "";
    if (!/^[A-Za-z0-9_]{3,20}$/.test(name)) return json({ error: "Not a Roblox username" }, 400);
    const res = await f("https://users.roblox.com/v1/usernames/users", { method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ usernames: [name], excludeBannedUsers: false }) });
    const data = res.ok ? await res.json().catch(() => null) : null;
    const hit = data?.data?.[0];
    return hit ? json({ id: String(hit.id), name: hit.name }) : json({ error: `No Roblox user called ${name}` }, 404);
  }
  // assetImages: { action: "assetImages", ids: ["123", ...] } (at most 30) -> { images: { id: data URL | null } }
  // The Aura previews tab draws particles with the auras' own uploaded pictures. A browser cannot read them from
  // Roblox (no CORS), so the function fetches them: with ROBLOX_API_KEY (an Open Cloud key with the
  // "legacy-asset: read" permission) the picture itself through the Asset Delivery API, else Roblox's 420 px
  // thumbnail of the asset. Both addresses are from memory and unchecked; a picture Roblox does not give is null
  // and the page draws a faint dot instead. Kept in memory while the function instance lives.
  if (body.action === "assetImages") {
    const ids = Array.isArray(body.ids) ? [...new Set(body.ids.map(String).filter((s: string) => /^\d{1,19}$/.test(s)))].slice(0, 30) as string[] : [];
    if (!ids.length) return json({ error: "Send ids: asset ids (digits)" }, 400);
    const images: Record<string, string | null> = {};
    const want = ids.filter((id) => { if (imageCache.has(id)) { images[id] = imageCache.get(id)!; return false; } return true; });
    const asData = async (url: string): Promise<string | null> => {
      const r = await f(url).catch(() => null);
      if (!r || !r.ok) return null;
      const bytes = new Uint8Array(await r.arrayBuffer());
      if (bytes.length > 4 * 1024 * 1024) return null;
      const kind = pictureKind(bytes);
      return kind ? `data:image/${kind === "jpg" ? "jpeg" : kind};base64,${b64encode(bytes)}` : null;
    };
    if (env.ROBLOX_API_KEY) {
      for (const id of want) {
        const r = await f(`https://apis.roblox.com/asset-delivery-api/v1/assetId/${id}`, { headers: { "x-api-key": env.ROBLOX_API_KEY } }).catch(() => null);
        const loc = r && r.ok ? (await r.json().catch(() => null))?.location : null;
        if (typeof loc === "string" && loc.startsWith("https://")) images[id] = await asData(loc);
      }
    }
    const rest = want.filter((id) => !images[id]);
    if (rest.length) {
      const r = await f(`https://thumbnails.roblox.com/v1/assets?assetIds=${rest.join(",")}&returnPolicy=PlaceHolder&size=420x420&format=Png&isCircular=false`).catch(() => null);
      const list = r && r.ok ? (await r.json().catch(() => null))?.data : null;
      for (const id of rest) {
        const hit = Array.isArray(list) ? list.find((d: any) => String(d.targetId) === id) : null;
        images[id] = hit && hit.state === "Completed" && typeof hit.imageUrl === "string" ? await asData(hit.imageUrl) : null;
      }
    }
    for (const id of want) { if (imageCache.size > 2000) imageCache.clear(); imageCache.set(id, images[id] ?? null); }
    return json({ images });
  }
  return json({ error: "Unknown action" }, 400);
}
const imageCache = new Map<string, string | null>();

declare const Deno: any;
if (typeof Deno !== "undefined" && Deno.serve) {
  Deno.serve((req: Request) => handle(req, Deno.env.toObject()));
}
