// The website's staff, news and tag rules must clean data exactly like the script / Pupdates do:
//  - credits/web/news.ts against the script's News block (tools/test_news.lua --dump)
//  - credits/web/auralib.ts against the script's aura libraries (tools/test_auralib.lua --dump)
//  - credits/web/moderation.ts against the script's Moderation block + audit log (tools/test_moderation.lua --dump)
//  - credits/web/staff.ts against the script's Staff block (tools/test_staff.lua --dump)
//  - credits/web/tags.ts against Pupdates' tags.py (the reference port of Eclipse's TagSync.sanitize),
//    on credits/tag_fixtures.json and on a real tags.json when one is given as the second argument.
// usage: node --experimental-strip-types tools/test_site_rules.mjs [Eclipse.lua] [tags.json]
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const S = await import(join(root, "credits/web/staff.ts"));
const T = await import(join(root, "credits/web/tags.ts"));
const Nw = await import(join(root, "credits/web/news.ts"));
const Md = await import(join(root, "credits/web/moderation.ts"));
const Al = await import(join(root, "credits/web/auralib.ts"));
let fails = 0, checks = 0;
function same(a, b, path) {
  checks++;
  if (typeof a === "number" && typeof b === "number") { if (Math.abs(a - b) > 1e-9) { console.log(`FAIL ${path}: ${a} vs ${b}`); fails++; } return; }
  const ea = a && typeof a === "object" && Object.keys(a).length === 0, eb = b && typeof b === "object" && Object.keys(b).length === 0;
  if (ea && eb) return;
  if (a === null || b === null || typeof a !== "object" || typeof b !== "object") {
    if (a !== b && !(a == null && b == null)) { console.log(`FAIL ${path}: ${JSON.stringify(a)} vs ${JSON.stringify(b)}`); fails++; }
    return;
  }
  for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) same(a[k], b[k], `${path}.${k}`);
}
// staff
const lua = JSON.parse(execFileSync("lua5.4", [join(root, "tools/test_staff.lua"), process.argv[2] || join(root, "Eclipse.lua"), "--dump"], { encoding: "utf8" }));
lua.fixtures.forEach((fx, n) => {
  const d = S.sanitizeStaff(fx === false ? null : fx);
  const lookups = [["11506817656", "x"], ["999", "Someone"], ["7", ""], ["19137174", ""], ["1", "Warsha5052"], ["2", "nobody"]].map(([id, nm]) => S.rankFor(d, id, nm)?.id ?? "-");
  same(lua.results[n], { data: d, lookups }, `staff fixture ${n + 1}`);
});
// tags
const sets = [JSON.parse(readFileSync(join(root, "credits/tag_fixtures.json"), "utf8"))];
if (process.argv[3]) sets.push(JSON.parse(readFileSync(process.argv[3], "utf8")));
for (const [n, list] of sets.entries()) {
  const py = JSON.parse(execFileSync("python3", ["-I", "-c",
    "import sys, json; sys.path.insert(0, sys.argv[1]); from pupdates_app import tags; print(json.dumps(tags.sanitize(json.load(sys.stdin))))",
    join(root, "pupdates")], { input: JSON.stringify(list), encoding: "utf8" }));
  same(py, T.sanitizeTags(list), `tag set ${n + 1}`);
}
// news
const luaNews = JSON.parse(execFileSync("lua5.4", [join(root, "tools/test_news.lua"), process.argv[2] || join(root, "Eclipse.lua"), "--dump"], { encoding: "utf8" }));
JSON.parse(readFileSync(join(root, "credits/news_fixtures.json"), "utf8")).forEach((fx, n) => {
  const d = Nw.sanitizeNews(fx);
  const order = Nw.sorted(d).map((p) => p.id);
  const seen = ",launch,nothing,";
  const unseen = Nw.sorted(d).filter((p) => !seen.includes("," + p.id + ",")).map((p) => p.id);
  same(luaNews[n], { data: d, order, unseen, all: d.posts.map((p) => p.id).join(",") }, `news fixture ${n + 1}`);
});
// aura libraries
const luaLib = JSON.parse(execFileSync("lua5.4", [join(root, "tools/test_auralib.lua"), process.argv[2] || join(root, "Eclipse.lua"), "--dump"], { encoding: "utf8" }));
JSON.parse(readFileSync(join(root, "credits/auralib_fixtures.json"), "utf8")).forEach((fx, n) => {
  const clean = Al.libClean(fx.data);
  const [nw, count] = Al.libChange(clean, fx.change[0], fx.change[1], fx.change[2]);
  same(luaLib[n], { clean, new: nw, n: count }, `aura library fixture ${n + 1}`);
});
{
  const src = readFileSync(process.argv[2] || join(root, "Eclipse.lua"), "utf8");
  const ids = [...src.match(/SETTINGS\.OwnerOnlyAuras = \{([^}]*)\}/)[1].matchAll(/(\w+) = true/g)].map((m) => m[1]);
  same(Al.OWNER_ONLY, ids, "OWNER_ONLY matches the script's SETTINGS.OwnerOnlyAuras");
  same(Al.ownerOnlyChanged({ "1": ["a"] }, { "1": ["a", "b"] }), false, "giving a normal aura is not an owner-only change");
  same(Al.ownerOnlyChanged({ "1": ["a"] }, { "1": ["a", "gothic_tomes"] }), true, "giving Gothic Tomes is");
  same(Al.ownerOnlyChanged({ "1": ["a"] }, { "1": ["a", "r_voltage"] }), true, "giving a rarity aura is too");
}
// moderation + audit log
const luaMod = JSON.parse(execFileSync("lua5.4", [join(root, "tools/test_moderation.lua"), process.argv[2] || join(root, "Eclipse.lua"), "--dump"], { encoding: "utf8" }));
JSON.parse(readFileSync(join(root, "credits/moderation_fixtures.json"), "utf8")).forEach((fx, n) => {
  if (fx.kind === "mod") same(luaMod[n], Md.sanitizeModeration(fx.data), `moderation fixture ${n + 1}`);
  else { const d = Md.auditClean(fx.data); same(luaMod[n], { data: d, lines: d.map((e) => Md.auditLine(e, "T", "abc")) }, `audit fixture ${n + 1}`); }
});
{ // the protected accounts must be the script's
  const src = readFileSync(process.argv[2] || join(root, "Eclipse.lua"), "utf8");
  const eds = [...src.match(/local TAG_EDITORS = \{([^}]*)\}/)[1].matchAll(/"([^"]+)"/g)].map((m) => m[1]);
  const ids = [...src.match(/SETTINGS\.OwnerIds = \{([^}]*)\}/)[1].matchAll(/\[(\d+)\]/g)].map((m) => m[1]);
  same(Md.TAG_EDITORS, eds, "TAG_EDITORS match the script");
  same(Md.OWNER_IDS, ids, "OWNER_IDS match the script");
  same([Md.KICK_WINDOW, Md.SBAN_SECONDS, Md.AUDIT_MAX], [600, 86400, 500], "windows match the script");
}
{ // a website action is what the script's own write() would make
  const now = 10000, job = "job-1";
  let r = Md.applyOp([{ type: "kick", userId: "9", id: "old", at: 100, jobId: job, reason: "" }, { type: "ban", userId: "8", reason: "" }],
    "kick", [{ userId: "5", name: "bob" }, { userId: "11506817656", name: "InternetPuppyboy" }, { userId: "77", name: "Warsha5052" }], "spam", job, now, () => 0);
  same([r.list.length, r.list[1].type, r.list[1].id, r.changed.length, r.skipped.length], [2, "kick", "5-10000-1000", 1, 2], "kick: old kicks pruned, owners / tag editors skipped");
  same(Md.kickApplies(r.list[1], now + 5, job, now - 100, {}), true, "the site's kick acts on someone already in that server");
  r = Md.applyOp(r.list, "serverban", [{ userId: "5", name: "bob" }], "", job, now);
  r = Md.applyOp(r.list, "serverban", [{ userId: "5", name: "bob" }], "", job, now + 1);
  same(r.list.filter((e) => e.type === "sban").length, 1, "a second server ban in the same server replaces the first");
  same(Md.sbanApplies(r.list.find((e) => e.type === "sban"), now + 3600, job), true, "the site's server ban applies in that server");
  r = Md.applyOp(r.list, "unserverban", [{ userId: "5", name: "" }], "", "", now);
  same([r.list.some((e) => e.type === "sban"), r.message], [false, "Server ban lifted for 1"], "unserverban lifts it");
  r = Md.applyOp(r.list, "ban", [{ userId: "8", name: "x" }], "", "", now);
  same([r.changed.length, r.skipped.length], [0, 1], "banning a banned player changes nothing");
}
// one tag per wearer
const two = T.sanitizeTags([{ name: "A", members: ["1"] }, { name: "B", members: [] }, { name: "D", isDefault: true, members: ["1"] }]);
const moved = T.giveTag(two, "B", "1");
same([moved[0].members, moved[1].members, moved[2].members], [[], ["1"], ["1"]], "giveTag moves a wearer");
console.log(fails === 0 ? `ALL OK (${checks} values compared)` : `${fails} FAILED`);
process.exit(fails === 0 ? 0 : 1);
