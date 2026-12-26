// A single SQLite transaction covers the inventory, quotas, status and market update.
import catalog from "./catalog.json" with { type: "json" };
export class Invalid extends Error {}
const requireThat = (ok, message) => {
  if (!ok) throw new Invalid(message);
};
const qty = (n, max = 100) => Number.isInteger(n) && n > 0 && n <= max;
const user = (u) =>
  typeof u === "string" && /^[1-9]\d{0,15}$/.test(u) && Number.isSafeInteger(Number(u));
const known = (id) => typeof id === "string" && Object.hasOwn(catalog, id);
const DAY = 86400000;
export function windows(now) {
  const d = new Date(now),
    day = Math.floor(now / DAY) * DAY;
  return [
    day,
    day - ((d.getUTCDay() + 6) % 7) * DAY,
    Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), 1),
  ];
}
export function pick(rules, bonus, u) {
  let total = 0;
  const list = [];
  for (const [id, a] of Object.entries(catalog)) {
    if (a.owner || !(rules[id]?.enabled ?? Boolean(a.odds))) continue;
    const odds = rules[id]?.odds ?? (a.odds || 1000);
    requireThat(qty(odds, Number.MAX_SAFE_INTEGER), "Invalid roll odds");
    total += Math.pow(odds, bonus ? -1 / 3 : -1);
    list.push([id, total]);
  }
  requireThat(list.length, "Rolling is disabled");
  return list.find(([, weight]) => weight > total * u)[0];
}
export function openBook(exec) {
  const rows = (q, ...v) => [...exec(q, ...v)];
  const one = (q, ...v) => rows(q, ...v)[0];
  exec(`CREATE TABLE IF NOT EXISTS players(uid TEXT PRIMARY KEY,code TEXT,until_ms INTEGER,session TEXT,expires INTEGER,rolls INTEGER DEFAULT 0,last_roll INTEGER DEFAULT 0,legacy TEXT,review TEXT);
  CREATE TABLE IF NOT EXISTS stock(uid TEXT,sku TEXT,n INTEGER CHECK(n>=0),PRIMARY KEY(uid,sku));
  CREATE TABLE IF NOT EXISTS offers(id INTEGER PRIMARY KEY,src TEXT,dst TEXT,give_id TEXT,give_n INTEGER,get_id TEXT,get_n INTEGER,status TEXT,created INTEGER,completed INTEGER,accepted INTEGER,reviewer TEXT);
  CREATE INDEX IF NOT EXISTS src_log ON offers(src,completed);
  CREATE INDEX IF NOT EXISTS dst_log ON offers(dst,completed);
  CREATE TABLE IF NOT EXISTS prefs(id INTEGER PRIMARY KEY,daily INTEGER,weekly INTEGER,monthly INTEGER);
  INSERT OR IGNORE INTO prefs VALUES(1,3,10,30);
  CREATE TABLE IF NOT EXISTS market(sku TEXT PRIMARY KEY,delta REAL,samples INTEGER);
  CREATE TABLE IF NOT EXISTS samples(pair TEXT PRIMARY KEY,ts INTEGER);
  CREATE TABLE IF NOT EXISTS reports(report_id INTEGER PRIMARY KEY,trade_id INTEGER,reporter TEXT,reason TEXT,reported INTEGER,reviewed INTEGER,resolved_by TEXT,UNIQUE(trade_id,reporter));
  CREATE INDEX IF NOT EXISTS report_queue ON reports(reviewed,reported);
  CREATE TABLE IF NOT EXISTS inventory_access(editor TEXT PRIMARY KEY,level TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS actions(id INTEGER PRIMARY KEY,actor TEXT,op TEXT,ts INTEGER,detail TEXT);`);
  const stock = (uid, sku) => one("SELECT n FROM stock WHERE uid=? AND sku=?", uid, sku)?.n || 0;
  function change(uid, sku, k) {
    const n = stock(uid, sku) + k;
    requireThat(n >= 0, "Inventory changed. Review the offer again.");
    exec("INSERT OR REPLACE INTO stock VALUES(?,?,?)", uid, sku, n);
  }
  const inventory = (uid) =>
    Object.fromEntries(
      rows("SELECT sku,n FROM stock WHERE uid=? AND n>0", uid).map((r) => [r.sku, r.n]),
    );
  const limits = () => one("SELECT daily,weekly,monthly FROM prefs WHERE id=1");
  function remaining(uid, now) {
    const cap = limits();
    return windows(now).map((start, i) =>
      Math.max(
        0,
        [cap.daily, cap.weekly, cap.monthly][i] -
          one(
            "SELECT COUNT(*) AS n FROM offers WHERE (src=? OR dst=?) AND completed>=?",
            uid,
            uid,
            start,
          ).n,
      ),
    );
  }
  // Online log-linear regression. A completed exchange is evidence that the two
  // quantities have equal total value. Clip residuals and regularize toward rarity.
  function learn(t, now) {
    const pair = [t.src, t.dst].sort().join("/");
    if (one("SELECT ts FROM samples WHERE pair=?", pair)?.ts > now - DAY) return;
    exec("INSERT OR REPLACE INTO samples VALUES(?,?)", pair, now);
    const state = (id) =>
      one("SELECT delta,samples FROM market WHERE sku=?", id) || {
        delta: 0,
        samples: 0,
      };
    const a = state(t.give_id),
      b = state(t.get_id);
    const gap =
      Math.log((catalog[t.give_id].base * t.give_n) / (catalog[t.get_id].base * t.get_n)) +
      a.delta -
      b.delta;
    const error = Math.max(-1, Math.min(1, gap));
    for (const [id, m, sign] of [
      [t.give_id, a, -1],
      [t.get_id, b, 1],
    ]) {
      const rate = 0.08 / Math.sqrt(1 + m.samples / 20);
      const d = Math.max(-1.4, Math.min(1.4, m.delta + rate * (sign * error - 0.2 * m.delta)));
      exec("INSERT OR REPLACE INTO market VALUES(?,?,?)", id, d, m.samples + 1);
    }
  }
  function values() {
    const learned = Object.fromEntries(rows("SELECT * FROM market").map((r) => [r.sku, r]));
    const estimates = {};
    for (const [id, a] of Object.entries(catalog))
      estimates[id] = Math.round(a.base * Math.exp(learned[id]?.delta || 0));
    return {
      values: estimates,
      samples: Object.fromEntries(Object.entries(learned).map(([k, v]) => [k, v.samples])),
    };
  }
  // Cursor is the last offer ID on the previous page. Expose only the caller's own report status.
  function history(uid, cursor) {
    const before = qty(cursor, Number.MAX_SAFE_INTEGER) ? cursor : Number.MAX_SAFE_INTEGER;
    const trades = rows(
      `SELECT o.id,o.src,o.dst,o.give_id,o.give_n,o.get_id,o.get_n,o.status,o.created,o.accepted,o.completed,
      CASE WHEN r.report_id IS NULL THEN NULL WHEN r.reviewed IS NULL THEN 'open' ELSE 'reviewed' END AS report_status
      FROM offers o LEFT JOIN reports r ON r.trade_id=o.id AND r.reporter=?
      WHERE (o.src=? OR o.dst=?) AND o.completed IS NOT NULL AND o.id<? ORDER BY o.id DESC LIMIT 21`,
      uid,
      uid,
      uid,
      before,
    );
    return { history: trades.slice(0, 20), more: trades.length > 20 };
  }
  return function execute(b, ctx) {
    const { now, owner, audit, actor, proof, newSession, rules, random } = ctx;
    const { op, uid } = b;
    if (["inventoryAccess", "setInventoryAccess", "inspectStock", "adjustStock"].includes(op)) {
      const { principal, inventoryOwner } = ctx;
      requireThat(typeof principal === "string" && principal.length > 0, "Editor required");
      const level = inventoryOwner
        ? "owner"
        : one("SELECT level FROM inventory_access WHERE editor=?", principal)?.level || "none";
      const log = (detail) =>
        exec(
          "INSERT INTO actions(actor,op,ts,detail) VALUES(?,?,?,?)",
          actor,
          op,
          now,
          JSON.stringify({ editor: principal, ...detail }),
        );
      if (op === "setInventoryAccess") {
        requireThat(
          inventoryOwner &&
            typeof b.target === "string" &&
            b.target !== principal &&
            b.editors.includes(b.target) &&
            ["none", "view", "manage"].includes(b.level),
          "Owner access required",
        );
        if (b.level === "none") exec("DELETE FROM inventory_access WHERE editor=?", b.target);
        else exec("INSERT OR REPLACE INTO inventory_access VALUES(?,?)", b.target, b.level);
        log({ target: b.target, level: b.level });
      }
      if (op === "inventoryAccess" || op === "setInventoryAccess") {
        if (!inventoryOwner) return { level };
        const levels = new Map(
          rows("SELECT editor,level FROM inventory_access").map((r) => [r.editor, r.level]),
        );
        return {
          level,
          editors: b.editors.map((email) => ({ email, level: levels.get(email) || "none" })),
        };
      }
      requireThat(level !== "none", "Inventory permission required");
      requireThat(
        user(uid) && one("SELECT uid FROM players WHERE uid=?", uid),
        "No server inventory for this Roblox ID",
      );
      if (op === "adjustStock") {
        requireThat(inventoryOwner || level === "manage", "Manage permission required");
        requireThat(
          known(b.sku) && (inventoryOwner || !catalog[b.sku].owner),
          "Owner required for restricted auras",
        );
        const before = stock(uid, b.sku);
        requireThat(before === b.expected, "Inventory changed. Reload the player.");
        requireThat(
          ["add", "remove"].includes(b.direction) && qty(b.n, b.direction === "add" ? 100 : before),
          "Invalid quantity",
        );
        requireThat(
          typeof b.reason === "string" && b.reason.trim() && b.reason.length <= 160,
          "Give a short reason",
        );
        change(uid, b.sku, b.direction === "add" ? b.n : -b.n);
        log({ uid, sku: b.sku, before, after: stock(uid, b.sku), reason: b.reason.trim() });
      }
      return { level, uid, stock: inventory(uid) };
    }
    if (op === "values") return values();
    if (op === "admin") {
      requireThat(owner || audit, "Audit access required");
      const before = qty(b.before, Number.MAX_SAFE_INTEGER) ? b.before : Number.MAX_SAFE_INTEGER;
      return {
        limits: limits(),
        history: rows("SELECT * FROM offers WHERE id<? ORDER BY id DESC LIMIT 50", before),
        approvals: rows(
          "SELECT * FROM offers WHERE status='approval' AND created>? ORDER BY id",
          now - DAY,
        ),
        reports: rows(`SELECT o.*,r.report_id,r.reporter,r.reason,r.reported FROM reports r
          JOIN offers o ON o.id=r.trade_id WHERE r.reviewed IS NULL ORDER BY r.reported`),
        reviews: owner ? rows("SELECT uid,legacy FROM players WHERE review='pending'") : [],
        actions: owner
          ? rows("SELECT * FROM actions ORDER BY id DESC LIMIT 30")
          : rows(
              "SELECT * FROM actions WHERE op NOT IN ('adjustStock','setInventoryAccess') ORDER BY id DESC LIMIT 30",
            ),
        ...values(),
      };
    }
    if (op === "resolveReport") {
      requireThat(owner, "Aura owner required");
      requireThat(
        qty(b.reportId, Number.MAX_SAFE_INTEGER) &&
          one("SELECT report_id FROM reports WHERE report_id=? AND reviewed IS NULL", b.reportId),
        "Report already reviewed or unavailable",
      );
      exec("UPDATE reports SET reviewed=?,resolved_by=? WHERE report_id=?", now, actor, b.reportId);
      exec(
        "INSERT INTO actions(actor,op,ts,detail) VALUES(?,?,?,?)",
        actor,
        op,
        now,
        JSON.stringify({ reportId: b.reportId }),
      );
      return { ok: true };
    }
    if (["issue", "limits", "grant", "review"].includes(op)) {
      requireThat(owner, "Aura owner required");
      if (op === "limits") {
        requireThat(
          [b.daily, b.weekly, b.monthly].every((v) => qty(v, 10000)) &&
            b.daily <= b.weekly &&
            b.weekly <= b.monthly,
          "Invalid limits",
        );
        exec("UPDATE prefs SET daily=?,weekly=?,monthly=?", b.daily, b.weekly, b.monthly);
      } else {
        requireThat(user(uid), "Enter a Roblox user ID");
        exec("INSERT OR IGNORE INTO players(uid) VALUES(?)", uid);
        if (op === "issue") {
          exec(
            "UPDATE players SET code=?,until_ms=?,session=NULL WHERE uid=?",
            proof,
            now + 600000,
            uid,
          );
        }
        if (op === "grant") {
          requireThat(known(b.sku) && qty(b.n), "Invalid aura or quantity");
          change(uid, b.sku, b.n);
        }
        if (op === "review") {
          const p = one("SELECT * FROM players WHERE uid=?", uid);
          requireThat(
            p.review === "pending" && typeof b.approve === "boolean",
            "No pending import",
          );
          if (b.approve)
            for (const [id, n] of Object.entries(JSON.parse(p.legacy))) change(uid, id, n);
          exec("UPDATE players SET review=? WHERE uid=?", b.approve ? "approved" : "rejected", uid);
        }
      }
      exec(
        "INSERT INTO actions(actor,op,ts,detail) VALUES(?,?,?,?)",
        actor,
        op,
        now,
        JSON.stringify(
          op === "limits" ? limits() : { uid, sku: b.sku, n: b.n, approve: b.approve },
        ),
      );
      return { ok: true };
    }
    const review = op === "approve" || op === "reject";
    if (review) requireThat(owner, "Owner approval required");
    else {
      requireThat(user(uid), "Invalid account");
      const p = one("SELECT * FROM players WHERE uid=?", uid);
      if (op === "pair") {
        requireThat(
          p?.code && p.code === proof && p.until_ms > now && newSession,
          "Invalid or expired pairing code",
        );
        exec(
          "UPDATE players SET code=NULL,session=?,expires=? WHERE uid=?",
          newSession,
          now + 30 * DAY,
          uid,
        );
        return { ok: true };
      }
      requireThat(p?.session && p.session === proof && p.expires > now, "Pair this account again");
      if (op === "history") return history(uid, b.before);
      if (op === "report") {
        const reason = typeof b.reason === "string" ? b.reason.trim() : "";
        requireThat(
          reason.length >= 5 && reason.length <= 500,
          "Describe what happened in 5 to 500 characters",
        );
        requireThat(
          qty(b.id, Number.MAX_SAFE_INTEGER) &&
            one(
              "SELECT id FROM offers WHERE id=? AND (src=? OR dst=?) AND status='completed'",
              b.id,
              uid,
              uid,
            ),
          "Choose one of your completed trades",
        );
        requireThat(
          !one("SELECT report_id FROM reports WHERE trade_id=? AND reporter=?", b.id, uid),
          "You already reported this trade",
        );
        exec(
          "INSERT INTO reports(trade_id,reporter,reason,reported) VALUES(?,?,?,?)",
          b.id,
          uid,
          reason,
          now,
        );
        return { ok: true };
      }
      if (op === "state") {
        return {
          stock: inventory(uid),
          // Completed exchanges and admin removals debit stock. Keep zero balances distinct
          // from never-owned items so library grants cannot revive traded copies.
          tradedAway: Object.fromEntries(
            rows("SELECT sku FROM stock WHERE uid=? AND n=0", uid).map((r) => [r.sku, true]),
          ),
          remaining: remaining(uid, now),
          review: p.review,
          rolls: p.rolls,
          offers: rows(
            "SELECT * FROM offers WHERE (src=? OR dst=?) AND created>? AND status IN ('open','approval') ORDER BY id DESC",
            uid,
            uid,
            now - DAY,
          ),
          ...history(uid),
        };
      }
      if (op === "inventory") {
        requireThat(
          user(b.target) &&
            b.target !== uid &&
            one(
              "SELECT uid FROM players WHERE uid=? AND session IS NOT NULL AND expires>?",
              b.target,
              now,
            ),
          "Choose another paired player",
        );
        return { stock: inventory(b.target) };
      }
      if (op === "import") {
        requireThat(
          !p.review &&
            b.stock &&
            typeof b.stock === "object" &&
            !Array.isArray(b.stock) &&
            Object.keys(b.stock).length,
          "No eligible import",
        );
        for (const [id, n] of Object.entries(b.stock))
          requireThat(
            known(id) && qty(n, 1e7) && !["reaper", "gothic_tomes"].includes(id),
            "Invalid legacy collection",
          );
        exec(
          "UPDATE players SET legacy=?,review='pending' WHERE uid=?",
          JSON.stringify(b.stock),
          uid,
        );
        return { ok: true };
      }
      if (op === "roll") {
        requireThat(p.rolls === b.sequence, "Refresh your inventory before rolling again");
        requireThat(now - p.last_roll >= 900, "Roll in progress");
        const sku = pick(rules, (p.rolls + 1) % 10 === 0, random);
        change(uid, sku, 1);
        exec("UPDATE players SET rolls=rolls+1,last_roll=? WHERE uid=?", now, uid);
        return { sku, rolls: p.rolls + 1, n: stock(uid, sku) };
      }
      if (op === "offer") {
        const { target, give, take, giveN, takeN } = b;
        requireThat(
          user(target) &&
            target !== uid &&
            one(
              "SELECT uid FROM players WHERE uid=? AND session IS NOT NULL AND expires>?",
              target,
              now,
            ),
          "Choose a paired player",
        );
        requireThat(
          known(give) && known(take) && give !== take && qty(giveN) && qty(takeN),
          "Choose different auras and valid quantities",
        );
        requireThat(
          stock(uid, give) >= giveN && stock(target, take) >= takeN,
          "Insufficient copies",
        );
        requireThat(
          remaining(uid, now).every(Boolean) && remaining(target, now).every(Boolean),
          "Trade limit reached",
        );
        const recent = rows(
          "SELECT dst,created FROM offers WHERE src=? AND created>? ORDER BY id DESC LIMIT 51",
          uid,
          now - DAY,
        );
        requireThat(
          recent.length < 50 && (!recent.length || now - recent[0].created >= 3000),
          "Too many offers",
        );
        requireThat(
          !one(
            "SELECT id FROM offers WHERE src=? AND dst=? AND created>? AND status IN ('open','approval')",
            uid,
            target,
            now - DAY,
          ),
          "Offer already open",
        );
        exec(
          "INSERT INTO offers(src,dst,give_id,give_n,get_id,get_n,status,created) VALUES(?,?,?,?,?,?,'open',?)",
          uid,
          target,
          give,
          giveN,
          take,
          takeN,
          now,
        );
        return { id: one("SELECT last_insert_rowid() AS id").id };
      }
    }
    requireThat(qty(b.id, Number.MAX_SAFE_INTEGER), "Select an offer");
    const t = one("SELECT * FROM offers WHERE id=?", b.id);
    requireThat(
      t && ["open", "approval"].includes(t.status) && now - t.created < DAY,
      "Closed or expired trade",
    );
    const set = (status, by = null) =>
      exec("UPDATE offers SET status=?,reviewer=? WHERE id=?", status, by, t.id);
    if (op === "cancel" && t.src === uid) {
      set("cancelled");
      return { ok: true };
    }
    if (op === "decline" && t.dst === uid) {
      set("declined");
      return { ok: true };
    }
    if (review) {
      requireThat(t.status === "approval", "Recipient must accept first");
      if (op === "reject") {
        set("rejected", actor);
        return { ok: true };
      }
    } else {
      requireThat(
        op === "accept" && t.dst === uid && t.status === "open",
        "Only the recipient may accept",
      );
      exec("UPDATE offers SET accepted=? WHERE id=?", now, t.id);
      if (catalog[t.give_id].owner || catalog[t.get_id].owner) {
        set("approval");
        return { pending: true };
      }
    }
    requireThat(
      [t.src, t.dst].every((u) => remaining(u, now).every(Boolean)),
      "Trade limit reached",
    );
    change(t.src, t.give_id, -t.give_n);
    change(t.dst, t.get_id, -t.get_n);
    change(t.dst, t.give_id, t.give_n);
    change(t.src, t.get_id, t.get_n);
    exec(
      "UPDATE offers SET status='completed',completed=?,reviewer=? WHERE id=?",
      now,
      review ? actor : null,
      t.id,
    );
    learn(t, now);
    return { completed: true };
  };
}
