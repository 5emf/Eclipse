// The website's GitHub function (credits/web/supabase/functions/eclipse-github/index.ts) against a fake
// GitHub, a fake Supabase Auth and a fake Roblox. usage: node --experimental-strip-types tools/test_site_function.mjs
import { mkdtempSync, mkdirSync, copyFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { createHash } from "node:crypto";
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const dir = mkdtempSync(join(tmpdir(), "eclipse-fn-"));
mkdirSync(join(dir, "functions/_shared"), { recursive: true });
mkdirSync(join(dir, "functions/eclipse-github"), { recursive: true });
for (const f of ["credits", "tags", "staff", "news", "moderation", "auralib"]) copyFileSync(join(root, `credits/web/${f}.ts`), join(dir, `functions/_shared/${f}.ts`));
copyFileSync(join(root, "credits/web/supabase/functions/eclipse-github/index.ts"), join(dir, "functions/eclipse-github/index.ts"));
const { handle } = await import(join(dir, "functions/eclipse-github/index.ts"));

const sha = (s) => createHash("sha1").update(s).digest("hex");
const repo = { files: { "tags.json": Buffer.from(JSON.stringify([{ name: "Owner Tag", text: "Eclipsed Moments", members: ["1"] }])) }, commits: [], blobs: {}, trees: {}, head: "c0" };
repo.commitTree = { c0: "t0" };
const calls = [];
async function fake(url, init = {}) {
  calls.push((init.method || "GET") + " " + url);
  const ok = (b, s = 200) => new Response(JSON.stringify(b), { status: s });
  if (url.endsWith("/auth/v1/user")) {
    const a = (init.headers || {}).Authorization;
    return a === "Bearer good" ? ok({ email: "Owner@Example.com" }) : a === "Bearer helper" ? ok({ email: "helper@example.com" })
      : a === "Bearer other" ? ok({ email: "x@y.z" }) : ok({}, 401);
  }
  if (url.startsWith("https://users.roblox.com/")) {
    const n = JSON.parse(init.body).usernames[0];
    return ok({ data: n.toLowerCase() === "internetpuppyboy" ? [{ id: 11506817656, name: "InternetPuppyboy" }] : [] });
  }
  if (url.startsWith("https://thumbnails.roblox.com/v1/assets?")) {
    const ids = new URL(url).searchParams.get("assetIds").split(",");
    return ok({ data: ids.map((id) => id === "111" ? { targetId: 111, state: "Completed", imageUrl: "https://tr.rbxcdn.com/pic111" } : { targetId: Number(id), state: "Blocked", imageUrl: "" }) });
  }
  if (url === "https://tr.rbxcdn.com/pic111") return new Response(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 1, 2, 3]));
  const p = url.replace("https://api.github.com/repos/5emf/Eclipse", "");
  let m;
  if ((m = p.match(/^\/contents\/([^?]+)\?ref=(.+)$/))) {
    const f = repo.files[m[1]];
    return f ? ok({ content: f.toString("base64"), sha: sha(f) }) : ok({ message: "Not Found" }, 404);
  }
  if (p === "/git/ref/heads/main") return ok({ object: { sha: repo.head } });
  if ((m = p.match(/^\/git\/commits\/(.+)$/))) return ok({ tree: { sha: repo.commitTree[m[1]] } });
  if (p === "/git/blobs") { const b = Buffer.from(JSON.parse(init.body).content, "base64"); repo.blobs[sha(b)] = b; return ok({ sha: sha(b) }, 201); }
  if (p === "/git/trees") { const t = JSON.parse(init.body); const id = "t" + Object.keys(repo.trees).length + 1; repo.trees[id] = t.tree; return ok({ sha: id }, 201); }
  if (p === "/git/commits") { const c = JSON.parse(init.body); const id = "c" + (repo.commits.length + 1); repo.commits.push({ id, ...c }); repo.commitTree[id] = c.tree; return ok({ sha: id }, 201); }
  if (p === "/git/refs/heads/main") {
    const want = JSON.parse(init.body).sha, c = repo.commits.find((x) => x.id === want);
    if (repo.raceOnce) { repo.raceOnce = false; repo.head = "cX"; repo.commitTree.cX = "t0"; return ok({ message: "not fast forward" }, 422); }
    if (c.parents[0] !== repo.head) return ok({ message: "not fast forward" }, 422);
    for (const e of repo.trees[c.tree]) repo.files[e.path] = repo.blobs[e.sha];
    repo.head = want;
    return ok({ object: { sha: want } });
  }
  return ok({ message: "unexpected " + p }, 500);
}
const env = { GITHUB_TOKEN: "ghp_test", EDITOR_EMAILS: "owner@example.com, helper@example.com", AUDIT_EMAILS: "owner@example.com",
  EDITOR_NAMES: "owner@example.com=InternetPuppyboy", AURA_OWNER_EMAILS: "owner@example.com", SUPABASE_URL: "https://sb.test", SUPABASE_ANON_KEY: "anon" };
const call = async (body, token = "good") => {
  const res = await handle(new Request("https://fn.test", { method: "POST", headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" }, body: JSON.stringify(body) }), env, fake);
  return [res.status, await res.json()];
};
let fails = 0;
const check = (ok, what) => { console.log((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; };

let [st, r] = await call({ action: "read" }, "other");
check(st === 403, "an e-mail not in EDITOR_EMAILS is refused");
[st, r] = await call({ action: "read" }, "bad");
check(st === 403, "no sign-in is refused");
[st, r] = await call({ action: "read" });
check(st === 200 && r.files["credits.json"].content === null && r.files["credits.json"].sha === null && r.files["tags.json"].content[0].name === "Owner Tag", "read: missing files are null, tags come back");
const tagsSha = r.files["tags.json"].sha;
[st, r] = await call({ action: "save", files: [{ name: "credits.json", sha: null, content: { title: "Team", width: 99999, entries: [{ kind: "person", name: "A", userId: "1", links: [{ label: "x", url: "javascript:1" }] }] } }] });
check(st === 200 && r.ok && repo.head === "c1", "save: one commit");
const saved = JSON.parse(repo.files["credits.json"].toString());
check(saved.width === 720 && saved.entries[0].links.length === 0 && saved.version === 1, "save: the file is cleaned with the script's rules first");
check(repo.commits[0].message === "Update credits.json (via Eclipse control)", "commit message names the file, no e-mail in it");
[st, r] = await call({ action: "save", files: [{ name: "credits.json", sha: null, content: {} }] });
check(st === 409 && r.conflict === "credits.json", "a file changed since it was loaded is not overwritten (409)");
[st, r] = await call({ action: "save", message: "Give Eclipsed Admin", files: [
  { name: "staff.json", sha: null, content: { ranks: [{ id: "admin", label: "ECLIPSED ADMIN", tag: "Eclipsed Admin" }], members: [{ userId: "5", rank: "admin" }] } },
  { name: "tags.json", sha: tagsSha, content: [{ name: "Owner Tag", text: "Eclipsed Moments", members: ["1"] }, { name: "Eclipsed Admin", text: "Eclipsed Admin", members: ["5"] }] }] });
check(st === 200 && repo.commits.length === 2 && JSON.parse(repo.files["tags.json"]).length === 2 && JSON.parse(repo.files["staff.json"]).members[0].userId === "5", "rank + tag saved together in one commit");
[st, r] = await call({ action: "save", files: [{ name: "tags.json", sha: sha(repo.files["tags.json"]), content: "not a list" }] });
check(st === 400 && /not a list/.test(r.error), "a broken tags list is refused, nothing written");
[st, r] = await call({ action: "save", files: [{ name: "../Eclipse.lua", content: "x" }] });
check(st === 400, "only the three data files can be saved");
repo.raceOnce = true;
[st, r] = await call({ action: "save", files: [{ name: "credits.json", sha: sha(repo.files["credits.json"]), content: { title: "Again" } }] });
check(st === 200 && JSON.parse(repo.files["credits.json"]).title === "Again", "someone committing in between: tried again on top (422 -> retry)");
const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10]), Buffer.alloc(40)]);
[st, r] = await call({ action: "upload", path: "tags/img/0123456789abcdef.png", base64: png.toString("base64") });
check(st === 200 && repo.files["tags/img/0123456789abcdef.png"].equals(png), "upload: a PNG goes to tags/img");
[st, r] = await call({ action: "upload", path: "tags/img/0123456789abcdef.gif", base64: png.toString("base64") });
check(st === 400, "upload: the bytes must match the extension");
[st, r] = await call({ action: "upload", path: "Eclipse.lua", base64: png.toString("base64") });
check(st === 400, "upload: only into tags/img");
[st, r] = await call({ action: "save", message: "News: build 201", files: [{ name: "news.json", sha: null, content: { posts: [
  { title: "Build 201", body: "News is here", date: "2026-12-14", link: { url: "javascript:1" } }, { title: "" }] } }] });
const news = repo.files["news.json"] && JSON.parse(repo.files["news.json"]);
check(st === 200 && news.posts.length === 1 && news.posts[0].id === "20261214-1" && !news.posts[0].link, "news.json is saved, cleaned like the script does");
[st, r] = await call({ action: "robloxUser", username: "@InternetPuppyboy" });
check(st === 200 && r.id === "11506817656", "username -> user id");
[st, r] = await call({ action: "robloxUser", username: "nobody_here" });
check(st === 404, "unknown username");
// the Aura previews' particle pictures: Roblox's thumbnails as data URLs, null when Roblox gives none
[st, r] = await call({ action: "assetImages", ids: ["111", "222", "x1", "111"] });
check(st === 200 && r.images["111"] === "data:image/png;base64," + Buffer.from([0x89, 0x50, 0x4e, 0x47, 1, 2, 3]).toString("base64") && r.images["222"] === null && !("x1" in r.images),
  "assetImages: a thumbnail becomes a data URL, a refused one is null, bad ids are dropped");
const before = calls.length;
[st, r] = await call({ action: "assetImages", ids: ["111"] });
check(st === 200 && r.images["111"].startsWith("data:image/png") && !calls.slice(before).some((c) => c.includes("thumbnails")), "assetImages: a second ask is answered from memory");
[st, r] = await call({ action: "assetImages", ids: [] });
check(st === 400, "assetImages: no ids is refused");
// moderation + audit log
[st, r] = await call({ action: "me" });
check(st === 200 && r.canAudit === true && r.name === "InternetPuppyboy", "me: the owner may read the audit log, named from EDITOR_NAMES");
[st, r] = await call({ action: "me" }, "helper");
check(st === 200 && r.canAudit === false && r.name === "Eclipse control", "me: another editor may not");
[st, r] = await call({ action: "moderate", op: "kick", targets: [{ userId: "5", name: "bob" }] });
check(st === 400 && /JobId/.test(r.error), "kick without the server's JobId is refused");
[st, r] = await call({ action: "moderate", op: "nuke", targets: [{ userId: "5" }] });
check(st === 400, "unknown op refused");
const commitsBefore = repo.commits.length;
[st, r] = await call({ action: "moderate", op: "kick", jobId: "0b6d1c7e-aaaa-bbbb-cccc-123456789abc", reason: "spam",
  targets: [{ userId: "5", name: "bob" }, { userId: "11506817656", name: "InternetPuppyboy" }] }, "helper");
let mod = JSON.parse(repo.files["moderation.json"]), audit = JSON.parse(repo.files["audit.json"]);
check(st === 200 && r.committed && repo.commits.length === commitsBefore + 1, "kick: one commit");
check(mod.length === 1 && mod[0].type === "kick" && mod[0].userId === "5" && mod[0].jobId.startsWith("0b6d"), "kick entry written, the owner skipped");
check(audit.length === 1 && audit[0].action === "kick" && audit[0].byName === "Eclipse control (site)" && audit[0].targets.length === 2
  && audit[0].reason === "spam", "the same commit logs it in audit.json");
check(!repo.files["audit.json"].toString().includes("@"), "no e-mail address in the audit log");
check(/^Audit: Eclipse control kick \(via Eclipse control\)$/.test(repo.commits.at(-1).message), "commit message names the action");
[st, r] = await call({ action: "moderate", op: "serverban", jobId: "0b6d1c7e-aaaa-bbbb-cccc-123456789abc", targets: [{ userId: "5", name: "bob" }] });
[st, r] = await call({ action: "moderate", op: "ban", targets: [{ userId: "6", name: "carl" }], reason: "cheats" });
mod = JSON.parse(repo.files["moderation.json"]); audit = JSON.parse(repo.files["audit.json"]);
check(mod.length === 3 && mod.some((e) => e.type === "sban") && mod.some((e) => e.type === "ban" && e.name === "carl")
  && audit.length === 3 && audit[2].byName === "InternetPuppyboy (site)", "server ban + script ban, each logged");
const n0 = repo.commits.length;
[st, r] = await call({ action: "moderate", op: "unban", targets: [{ userId: "999" }] });
check(st === 200 && r.committed === false && repo.commits.length === n0, "nothing to change: no commit, no log line");
[st, r] = await call({ action: "moderate", op: "unserverban", targets: [{ userId: "5" }] });
check(st === 200 && !JSON.parse(repo.files["moderation.json"]).some((e) => e.type === "sban"), "unserverban");
[st, r] = await call({ action: "audit" }, "helper");
check(st === 403, "audit log refused to editors not in AUDIT_EMAILS");
[st, r] = await call({ action: "audit" });
check(st === 200 && r.entries.length === 4 && r.entries[3].action === "unserverban", "audit log for the whitelisted owner");
[st, r] = await call({ action: "save", files: [{ name: "moderation.json", sha: null, content: [] }] });
check(st === 400, "moderation.json cannot be saved directly (only through moderate, so it is always logged)");
[st, r] = await call({ action: "save", files: [{ name: "audit.json", sha: null, content: [] }] });
check(st === 400, "audit.json cannot be rewritten from the site");
[st, r] = await call({ action: "read", files: ["moderation.json", "audit.json"] });
check(st === 200 && r.files["moderation.json"].content.length === 2 && !("audit.json" in r.files), "read: moderation.json yes, audit.json only through audit");
// aura libraries (build 232)
[st, r] = await call({ action: "save", files: [{ name: "aura_library.json", sha: null, content: { owners: { "5": ["Chain_God", "bad id!"] } } }] }, "helper");
let lib = repo.files["aura_library.json"] && JSON.parse(repo.files["aura_library.json"]);
check(st === 200 && lib.version === 1 && lib.owners["5"].length === 1 && lib.owners["5"][0] === "chain_god", "aura_library.json saved, cleaned like the script does");
[st, r] = await call({ action: "save", files: [{ name: "aura_library.json", sha: sha(repo.files["aura_library.json"]), content: { owners: { "5": ["chain_god", "gothic_tomes"] } } }] }, "helper");
check(st === 403 && /owner/.test(r.error) && !JSON.parse(repo.files["aura_library.json"]).owners["5"].includes("gothic_tomes"), "another editor cannot give Gothic Tomes");
[st, r] = await call({ action: "save", files: [{ name: "aura_library.json", sha: sha(repo.files["aura_library.json"]), content: { owners: { "5": ["chain_god", "gothic_tomes"] } } }] });
check(st === 200 && JSON.parse(repo.files["aura_library.json"]).owners["5"].includes("gothic_tomes"), "the owner can");
[st, r] = await call({ action: "save", files: [{ name: "aura_library.json", sha: sha(repo.files["aura_library.json"]), content: { owners: { "5": ["gothic_tomes"] } } }] }, "helper");
check(st === 200, "another editor can still change the normal auras of a player who has Gothic Tomes");
[st, r] = await call({ action: "save", files: [{ name: "aura_library.json", sha: sha(repo.files["aura_library.json"]), content: { owners: {} } }] }, "helper");
check(st === 403, "...but not take Gothic Tomes away");
[st, r] = await call({ action: "me" });
check(r.auraOwner === true, "me says who may give owner-only auras");
console.log(fails === 0 ? "ALL OK" : fails + " FAILED");
process.exit(fails ? 1 : 0);
