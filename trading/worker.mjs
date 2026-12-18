import { openBook, Invalid } from "./book.mjs";
const json = (data, status = 200) =>
  Response.json(data, { status, headers: { "Cache-Control": "no-store" } });
const randomKey = () => crypto.randomUUID().replaceAll("-", "");
async function hash(text) {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text),
  );
  return Array.from(new Uint8Array(digest), (b) =>
    b.toString(16).padStart(2, "0"),
  ).join("");
}
export class TradeBook {
  constructor(ctx) {
    this.storage = ctx.storage;
    this.execute = openBook((q, ...v) => this.storage.sql.exec(q, ...v));
    this.rulesAt = 0;
  }
  async fetch(req) {
    try {
      const { body, role, actor, principal } = await req.json();
      const { op } = body;
      const pairing = op === "pair";
      const secret =
        op === "issue" ? randomKey() : pairing ? body.code : body.session;
      const session = pairing ? randomKey() + randomKey() : null;
      const proof =
        typeof secret === "string" && secret.length >= 32
          ? await hash(secret)
          : null;
      const newSession = session ? await hash(session) : null;
      if (op === "roll" && Date.now() - this.rulesAt > 20000) {
        const r = await fetch(
          "https://raw.githubusercontent.com/5emf/Eclipse/main/aura_rng.json",
          { cache: "no-store" },
        ).catch(() => null);
        if (!r) return json({ error: "Roll settings unavailable" }, 503);
        if (!r.ok && r.status !== 404)
          return json({ error: "Roll settings unavailable" }, 503);
        const rules = r.ok ? (await r.json()).rules : {};
        if (!rules || typeof rules !== "object")
          return json({ error: "Invalid roll settings" }, 503);
        this.rules = rules;
        this.rulesAt = Date.now();
      }
      const ctx = {
        inventoryOwner: role === "inventoryOwner",
        principal: role === "inventoryOwner" || role === "inventoryStaff" ? principal : null,
        owner: role === "owner",
        audit: role === "audit",
        actor,
        proof,
        newSession,
        now: Date.now(),
        rules: this.rules,
        random: crypto.getRandomValues(new Uint32Array(1))[0] / 4294967296,
      };
      const result = this.storage.transactionSync(() =>
        this.execute(body, ctx),
      );
      if (op === "issue") result.code = secret;
      if (session) result.session = session;
      return json(result);
    } catch (e) {
      return e instanceof Invalid
        ? json({ error: e.message }, 400)
        : json({ error: "Trade service unavailable" }, 503);
    }
  }
}
export default {
  async fetch(req, env) {
    if (
      req.method !== "POST" ||
      !env.TRADE_SECRET ||
      req.headers.get("Authorization") !== "Bearer " + env.TRADE_SECRET
    )
      return json({ error: "Control service only" }, 403);
    return env.BOOK.get(env.BOOK.idFromName("v1")).fetch(req);
  },
};
