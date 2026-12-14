// The website's staff, news and tag rules must clean data exactly like the script / Pupdates do:
//  - credits/web/news.ts against the script's News block (tools/test_news.lua --dump)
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
// one tag per wearer
const two = T.sanitizeTags([{ name: "A", members: ["1"] }, { name: "B", members: [] }, { name: "D", isDefault: true, members: ["1"] }]);
const moved = T.giveTag(two, "B", "1");
same([moved[0].members, moved[1].members, moved[2].members], [[], ["1"], ["1"]], "giveTag moves a wearer");
console.log(fails === 0 ? `ALL OK (${checks} values compared)` : `${fails} FAILED`);
process.exit(fails === 0 ? 0 : 1);
