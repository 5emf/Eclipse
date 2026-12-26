import { DatabaseSync } from "node:sqlite";
import assert from "node:assert/strict";
import { openBook, windows, pick } from "./book.mjs";
const db = new DatabaseSync(":memory:");
const run = openBook((q, ...v) =>
  q.includes(";") ? (db.exec(q), []) : db.prepare(q).all(...v),
);
let now = Date.UTC(2026, 11, 17);
function send(b, extra = {}) {
  db.exec("BEGIN");
  try {
    const out = run(b, {
      proof: b.uid + "session",
      newSession: b.uid + "session",
      actor: "test",
      now,
      random: 0.5,
      rules: {},
      ...extra,
    });
    db.exec("COMMIT");
    return out;
  } catch (e) {
    db.exec("ROLLBACK");
    throw e;
  }
}
const admin = (b) => send(b, { owner: true });
const state = (uid) => send({ op: "state", uid });
const grant = (uid, sku, n) => admin({ op: "grant", uid, sku, n });
const offer = (give, take, giveN = 1, takeN = 1, src = "1", dst = "2") => {
  now += 4000;
  return send({ op: "offer", uid: src, target: dst, give, take, giveN, takeN })
    .id;
};
const accept = (id) => send({ op: "accept", uid: "2", id });
for (const uid of ["1", "2", "3"]) {
  assert.throws(() => send({ op: "issue", uid }));
  send({ op: "issue", uid }, { owner: true, proof: "code" + uid });
  assert.throws(() => send({ op: "pair", uid }));
  send({ op: "pair", uid }, { proof: "code" + uid });
  assert.throws(() => send({ op: "pair", uid }, { proof: "code" + uid }));
}
assert.throws(() => send({ op: "state", uid: "1" }, { proof: "2session" }));
assert.throws(() => send({ op: "admin" }));
assert.throws(() => send({ op: "grant", uid: "2", sku: "fire", n: 999 }));
send({ op: "import", uid: "1", stock: { sonar_star: 5 } });
assert.deepEqual(state("1").stock, {});
admin({ op: "review", uid: "1", approve: true });
assert.throws(() => admin({ op: "review", uid: "1", approve: true }));
assert.throws(() => send({ op: "import", uid: "1", stock: { sonar_star: 5 } }));
grant("2", "glow", 100);
grant("1", "reaper", 1);
grant("1", "fire", 100);
const id = offer("sonar_star", "glow", 2, 1);
assert.throws(() => send({ op: "accept", uid: "1", id }));
assert(accept(id).completed);
assert.throws(() => accept(id));
assert.equal(state("1").stock.sonar_star, 3);
assert.equal(state("2").stock.sonar_star, 2);
assert.equal(send({ op: "values" }).samples.sonar_star, 1);
const locked = offer("reaper", "glow");
assert(accept(locked).pending);
assert.equal(state("1").stock.reaper, 1);
assert.deepEqual(state("1").tradedAway, {});
assert.throws(() => send({ op: "approve", id: locked }, { audit: true }));
assert(admin({ op: "approve", id: locked }).completed);
assert.equal(state("2").stock.reaper, 1);
assert.deepEqual(state("1").tradedAway, { reaper: true });
assert.deepEqual(state("2").tradedAway, {});
grant("1", "reaper", 1);
assert.deepEqual(state("1").tradedAway, {});
assert.throws(() => admin({ op: "approve", id: locked }));
assert.throws(() => offer("fire", "glow", -3));
accept(offer("fire", "glow"));
assert.deepEqual(state("1").remaining, [0, 7, 27]);
assert.throws(() => offer("fire", "glow"));
now += 86400000;
assert.deepEqual(state("2").remaining, [3, 7, 27]);
admin({ op: "limits", daily: 3, weekly: 3, monthly: 4 });
assert.throws(() => offer("fire", "glow"));
now += 4 * 86400000;
assert.deepEqual(state("2").remaining, [3, 3, 1]);
accept(offer("fire", "glow"));
assert.throws(() => offer("fire", "glow"));
now = Date.UTC(2027, 0, 1);
assert.deepEqual(state("1").remaining, [3, 3, 4]);
assert.equal(windows(now)[1], Date.UTC(2026, 11, 28));
grant("3", "smoke", 1);
const a = offer("fire", "smoke", 1, 1, "1", "3");
const b = offer("smoke", "glow", 1, 1, "3", "2");
accept(b);
const before = state("1").stock;
assert.throws(() => send({ op: "accept", uid: "3", id: a }));
assert.deepEqual(state("1").stock, before);
assert.equal(
  admin({ op: "admin" }).history.find((t) => t.id === a).accepted,
  null,
);
const k = send({ op: "roll", uid: "1", sequence: 0 }).sku;
assert(k);
assert.throws(() => send({ op: "roll", uid: "1", sequence: 0 }));
assert.notEqual(
  pick({ [pick({}, false, 0)]: { enabled: false } }, false, 0),
  pick({}, false, 0),
);
const dead = offer("fire", "glow");
now += 86400001;
assert.throws(() => accept(dead));
console.log(
  "PASS pairing, import, protected exchange, roles, replay, atomic rollback, all UTC caps, market, RNG and expiry",
);
const reports = () => admin({ op: "admin" }).reports;
const report = { op: "report", uid: "1", reason: "Review this exchange", id };
assert.throws(() => send({ ...report, uid: "3" }));
assert.throws(() => send({ ...report, id: dead }));
assert.throws(() => send({ ...report, reason: " " }));
assert.throws(() => send({ ...report, id: locked, uid: "3" }));
assert(!send({ op: "history", uid: "3" }).history.some((t) => t.id === id));
assert.equal(
  send({ op: "history", uid: "1", before: id + 1 }).history[0].id,
  id,
);
assert(send(report).ok);
assert.throws(() => send(report));
assert.equal(state("1").history.find((t) => t.id === id).report_status, "open");
assert.equal(state("2").history.find((t) => t.id === id).report_status, null);
const [caseFile] = reports();
assert.equal(caseFile.give_n, 2);
assert.equal(caseFile.reporter, "1");
assert.equal(caseFile.id, id);
const resolve = { op: "resolveReport", reportId: caseFile.report_id };
assert.throws(() => send(resolve, { audit: true }));
admin(resolve);
assert.throws(() => admin(resolve));
assert.equal(reports().length, 0);
assert.equal(
  state("1").history.find((t) => t.id === id).report_status,
  "reviewed",
);
assert(!JSON.stringify(state("2")).includes(report.reason));
assert.equal(send({ op: "history", uid: "1", before: id }).history.length, 0);
for (let i = 0; i < 25; i++)
  db.exec(
    "INSERT INTO offers(src,dst,give_id,give_n,get_id,get_n,status,completed) VALUES('1','2','fire',2,'glow',1,'completed',1)",
  );
const page = send({ op: "history", uid: "1" });
assert.equal(page.history.length, 20);
assert(page.more);
assert(
  send({
    op: "history",
    uid: "1",
    before: page.history.at(-1).id,
  }).history.every((t) => t.id < page.history.at(-1).id),
);
console.log(
  "PASS private trade history and pagination, report evidence, review, expiry and privacy",
);
import catalog from "./catalog.json" with {type:"json"};
const off=Object.fromEntries(Object.keys(catalog).map(id=>[id,{enabled:false}]));
for(const id of ["fire","vfx_mike_solar"]) {
  assert.equal(pick({...off,[id]:{enabled:true}},false,.42),id);
}
assert.throws(()=>pick({...off,reaper:{enabled:true}},false,.42),/disabled/);
const boss = {inventoryOwner:true,principal:"owner@test"};
const staff = {principal:"staff@test"};
const perm = level => ({op:"setInventoryAccess",target:staff.principal,editors:[staff.principal],level});
const inspect={op:"inspectStock",uid:"2"};
assert.throws(()=>send(inspect,staff));
assert.throws(()=>send(perm("manage"),staff));
send(perm("view"),boss);
const balance=send(inspect,staff).stock.reaper;
const edit={op:"adjustStock",uid:"2",direction:"remove",sku:"reaper",expected:balance,n:balance,reason:"test"};
assert(balance>0);
assert.throws(()=>send(edit,staff));
send(perm("manage"),boss);
assert.throws(()=>send(edit,staff));
send(edit,boss);
assert(state("2").tradedAway.reaper);
assert.throws(()=>send(edit,boss));
const add={...edit,sku:"sparkles",direction:"add",expected:0,n:2};
assert.equal(send(add,staff).stock.sparkles,2);
assert.throws(()=>send(add,staff));
assert.throws(()=>send({...add,direction:"remove",expected:2,n:3},staff));
assert.equal(send({...add,direction:"remove",expected:2,n:1},staff).stock.sparkles,1);
send(perm("none"),boss);
assert.throws(()=>send(inspect,staff));
assert.throws(()=>send({...add,expected:1},staff));
assert(admin({op:"admin"}).actions.some(a=>a.op==="adjustStock"&&a.detail.includes(staff.principal)));
assert(!send({op:"admin"},{audit:true}).actions.some(a=>a.detail.includes(staff.principal)));
console.log("PASS private inventory permissions, partial and final removal, stale updates, revocation and audit");
