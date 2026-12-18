# Eclipse aura trading

Build 289 adds a Trades page to the Auras window. Open it with the trade command. Trade History and Report scam are player actions in the game. Android and the control panel show the management log, approval queues and private reports. The Android name is Eclipse. The app keeps the original package ID and signing key to preserve installation data.

## Build 290 production

The game calls `https://eclipse-control-center.meowjaelol.workers.dev/api/eclipse-github`. The control panel and trade ledger deploy together from `5emf/eclipse-control-center` on `main`. The Worker has a private SQLite Durable Object binding named `TRADE_BOOK`. Keep the binding, class and object name stable across releases to retain the same inventories. No separate public trading Worker or shared secret is needed. Android builds using the former Lovable host need their own endpoint update.

1. Keep `EDITOR_EMAILS` and `AURA_OWNER_EMAILS` set on the server. The Android account must be in both. If there are multiple aura owners, set `MOBILE_OWNER_EMAIL` to the single allowed owner. Set `AUDIT_EMAILS` for the separate audit log. The app uses a Supabase password or an existing account's email code. For the code option, configure the Supabase email template to include `{{ .Token }}` and keep web sign-in links available.
2. When updating the trading logic, copy `worker.mjs`, `book.mjs` and `catalog.json` from this directory into the control repository's `trading/` directory. Run both test suites before deployment.
3. Verify the signed-in owner can use the Trade log at `/panel#trades`. Never embed private credentials in the game or client.
4. Check the owner sign-in first. With two test accounts, issue codes, pair, submit a saved collection and approve once. Grant a regular and a restricted copy. Accept an exchange involving a restricted copy and verify both balances stay unchanged until approval. Verify the history entry from each side, report once, and use the management queue to mark it reviewed. Verify the other player cannot read the report.
5. The Android workflow's manual dispatch builds testing artifacts. A push matching its paths can publish the update channel. Use a test commit marked [skip ci] and manual dispatch until release is authorized.

## How access and inventory work

- In Control → Trade log and approvals, issue a one-time code for a numeric Roblox ID. Verify the person receiving it before sharing privately. This verifies possession of the issued code, without a Roblox OAuth connection. A new code revokes the previous pairing. Codes expire in ten minutes and paired sessions last thirty days. The ledger stores hashes. Remember device is off by default. If enabled it writes a plaintext player session to a per-ID file. Forget device clears the local session. Reissue a code to revoke server access.
- Player-owned items in the ledger can be exchanged. Permanent library access and shared equipment stay separate. Grant copies in the trade log to create transferable inventory. Old device rolls need a single explicit import and approval per account. Review claimed quantities and check for duplicate shared-device collections before approval. Local files cannot prove ownership. An approved import supersedes the local counts and never deletes the original save.
- Paired rolls use the server's sequence, secure randomness, published odds, and every tenth roll's luck bonus. The Worker reads the public aura_rng.json on main, caching rules for 20 seconds. Missing settings use the shipped defaults. Read errors halt issuance. Unpaired rolling stays local. The ledger never takes a client-selected roll result.
- A trade exchanges one aura type on each side, 1 to 100 copies per side, within 24 hours. Both inventories and both quotas are checked at settlement in one SQLite transaction. Restricted exchanges need recipient acceptance and owner approval. The defaults are 3 per UTC day, 10 per week from Monday and 30 per calendar month. Only completed exchanges count. Pending offers do not reserve stock.
- Base points use rarity priors. An online log-linear model updates relative unit values from completed quantities. Residuals and changes are bounded. At most one exchange per pair per 24 hours trains the estimate. The ≈ label indicates observed data. Points are advisory and have no cash value.
- Trade History loads the player's completed exchanges in pages of 20. Each participant can submit one private report per completed exchange. The server attaches the recorded items, quantities and IDs. Owners and audit readers can inspect reports. Only owners can mark them reviewed. Review leaves the trade, inventory and limits unchanged.

## Local checks

Use Node 24, Python 3 and Lua 5.4 from the repository root.

```sh
python3 trading/catalog.py
node trading/test.mjs
lua5.4 tools/test_trades.lua Eclipse.lua
lua5.4 tools/test_peer.lua Eclipse.lua
cd trading
npx wrangler@4 deploy --dry-run --outdir /tmp/eclipse-trade-test
npx wrangler@4 dev --local --ip 127.0.0.1 --port 8788 --var TRADE_SECRET:fixture-only
```

In another terminal run `node trading/smoke.mjs` from the repository root. This uses only the disposable local database. Keep catalog.json synchronized with the control repository's src/lib/eclipse/trade-catalog.json when shipping new auras. Test mobile changes with the instructions in that repository's mobile/README.md.
