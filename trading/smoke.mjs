// Fixture for a disposable local Wrangler database. Never connect to production.
import assert from "node:assert/strict";
async function call(role, op, body = {}, status = 200) {
  const r = await fetch("http://127.0.0.1:8788/", {
    method: "POST",
    headers: {
      authorization: "Bearer fixture-only",
      "content-type": "application/json",
    },
    body: JSON.stringify({ role, actor: "fixture", body: { ...body, op } }),
  });
  const result = await r.json();
  assert.equal(r.status, status, result.error);
  return result;
}
const owner = (op, b) => call("owner", op, b);
async function pair(uid, sku) {
  const { code } = await owner("issue", { uid });
  const { session } = await call("player", "pair", { uid, code });
  assert.equal(session.length, 64);
  await call("player", "pair", { uid, code }, 400);
  await owner("grant", { uid, sku, n: 1 });
  return (op, b, status) => call("player", op, { uid, session, ...b }, status);
}
const uid = String(Date.now()),
  target = String(+uid + 1);
const a = await pair(uid, "reaper"),
  b = await pair(target, "glow");
const { id } = await a("offer", {
  target,
  give: "reaper",
  take: "glow",
  giveN: 1,
  takeN: 1,
});
assert((await b("accept", { id })).pending);
await b("approve", { id }, 400);
assert((await owner("approve", { id })).completed);
assert.equal((await b("state")).stock.reaper, 1);
assert.deepEqual((await a("state")).remaining, [2, 9, 29]);
assert((await owner("admin")).history.find((t) => t.id === id).completed);
console.log(
  "PASS local Worker with SQLite Durable Object, pairing, approvals, ledger and limits",
);
assert.equal((await a("history")).history[0].id, id);
await b("report", { id, reason: "Fixture for review" });
await b("report", { id, reason: "Already filed" }, 400);
assert.equal((await a("history")).history[0].report_status, null);
const report = (await owner("admin")).reports.find((r) => r.id === id);
assert.equal(report.reporter, target);
await owner("resolveReport", { reportId: report.report_id });
assert.equal((await b("history")).history[0].report_status, "reviewed");
console.log("PASS local Worker private history, reports and owner review");
