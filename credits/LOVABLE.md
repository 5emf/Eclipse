# Eclipse control: the website (Lovable)

A website where you edit three things and press Save; each save is one commit on `5emf/Eclipse` (branch `main`):

| File | What it controls in the script | Re-read by the script |
|---|---|---|
| `credits.json` | the Credits window: people, sections, links, layout, colours, entrance animation, avatar ring, hover | every 20 s (RepoSync), or `credits reload` |
| `tags.json` | every nametag (the same file the in-game tag editor and Pupdates use) | every 20 s |
| `staff.json` | the ranks beside names in the player list (OWNER, CO-OWNER, ECLIPSED ADMIN, HELPER, your own) | every 20 s |
| `news.json` | the News window (dock button next to Auras): posts with title, text, date, tag, colour, pin, picture, one link | every 20 s, or `news reload` |
| `moderation.json` | script bans, kicks (once, one server) and server bans (one server, 24 h); changed only through the Moderation tab's actions, never saved as a whole | every 20 s |
| `aura_library.json` | which auras each player has in their Auras library (the Library page shows non-staff only those); Gothic Tomes may only be given / taken by `AURA_OWNER_EMAILS` | every 20 s |
| `audit.json` | the staff audit log (newest 500 actions, from the game and the site); written by every moderation action, read only by `AUDIT_EMAILS` | when someone opens it (`auditlog` in game, the Audit log tab) |

The script (build 197+) shows built-in defaults until `credits.json` / `staff.json` exist, so nothing breaks before the first save.

## What is in this folder

| File | Put it in the Lovable project at |
|---|---|
| `web/credits.ts`, `web/tags.ts`, `web/staff.ts`, `web/news.ts`, `web/moderation.ts`, `web/auralib.ts` | `src/lib/eclipse/` **and** `supabase/functions/_shared/` (same files in both) |
| `web/auraview_core.ts`, `web/auraview.ts`, `web/AuraPreviews.tsx` | `src/lib/eclipse/` only (the Aura previews tab, prompt 10; needs `npm i three`) |
| `web/supabase/functions/eclipse-github/index.ts` | `supabase/functions/eclipse-github/index.ts` |
| `web/reference.html` | not in the project: open it in a browser (or the preview link) and show it to Lovable as the design |
| `presets/eclipsed_admin_tag.json` | used by the "Add Eclipsed Admin tag" button (prompt 4) |

The `.ts` files are the script's own rules: `tools/test_credits.mjs` and `tools/test_site_rules.mjs` check that they give exactly what Eclipse.lua gives. Don't let Lovable rewrite them; if a change is needed, change the script and these files together.

## One-time setup

1. **GitHub token** (github.com > Settings > Developer settings > Fine-grained tokens): repository access *Only select repositories* = `5emf/Eclipse`, permission *Contents: Read and write*, nothing else. Copy it.
2. In Lovable: create the project, turn on **Lovable Cloud** (Supabase), and turn on **email sign-in**.
3. In Supabase > Edge Functions > Secrets add:
   - `GITHUB_TOKEN` = the token
   - `EDITOR_EMAILS` = the e-mail addresses allowed to save, comma-separated
   - `AUDIT_EMAILS` = the e-mail addresses allowed to READ the audit log (the whitelist; each must also be in EDITOR_EMAILS). Unset = nobody sees it
   - `AURA_OWNER_EMAILS` = the e-mail address(es) allowed to give and take owner-only auras (Gothic Tomes). Every other editor's save that changes one is refused (403)
   - `ROBLOX_API_KEY` (optional) = an Open Cloud API key (create.roblox.com > Open Cloud > API Keys) with the permission *legacy-asset: read*: the Aura previews then show each particle's real picture; without it they use Roblox's thumbnail of the picture (lower quality, and some come back empty)
   - `EDITOR_NAMES` (optional) = `email=RobloxName,email2=Name2`: the name the audit log shows for that editor's actions ("Eclipse control" otherwise). E-mail addresses never go into the repository
4. The token never goes in the website's own code or in Lovable chat history beyond the Secrets screen.

## Prompts (paste one at a time, wait for each to finish)

**1. Files**
> Create these files exactly as I paste them, without changing their contents: `src/lib/eclipse/credits.ts`, `src/lib/eclipse/tags.ts`, `src/lib/eclipse/staff.ts`, `src/lib/eclipse/news.ts`, `src/lib/eclipse/moderation.ts`, `src/lib/eclipse/auralib.ts`, the same six files again under `supabase/functions/_shared/`, and the edge function `supabase/functions/eclipse-github/index.ts`. Deploy the edge function.

(then paste each file's contents)

**2. Shell, sign-in and loading**
> Build a dark single-page app named "Eclipse control" that looks like the attached reference page (near-black background #0b0a0d, panels #141318, borders #2a2830, accent orange #ff7a2f, pale blue #9fd3ff for "on", Inter font). Only signed-in users see it (email magic link). Four tabs: Credits, Tags, Staff ranks, News. On load, call the edge function `eclipse-github` with `{ action: "read" }` (supabase.functions.invoke) and keep, for each file, its `content` and `sha`. If `credits.json` or `staff.json` is null, start from `DEFAULT` in credits.ts / staff.ts. Show a sticky bar with "Unsaved changes", a Save button and a Reload button. Save calls `{ action: "save", message, files: [{ name, content, sha }] }` with only the files that changed, then stores the new shas from a fresh read. On HTTP 409 show "Changed on GitHub since you loaded it" with a Reload button; show any `error` text from the function.

**3. Credits tab**
> Credits tab, laid out like the reference: left an editor, right a live preview of the in-game window. Keep the data as a `Credits` object and run it through `sanitize()` from credits.ts after every edit. Editor: window title, layout (LAYOUTS), columns 2-3 when grid, width 320-720, accent colour, name font (FONTS), footer text; Movement: entrance (INTROS), stagger 0-0.3 s, ring style (RINGS), ring speed -720..720, ring width 1-6, hover (HOVERS), avatar shape (AVATARS). Entries list (max MAX_ENTRIES): add person / header / text / divider, drag to reorder (and up/down buttons), hide, delete; a person has name, Roblox user id (with a "Find by username" button that calls `{ action: "robloxUser", username }`), role, handle, note, colour, picture link, Profile button on/off, and up to MAX_LINKS link buttons (label + https url). Preview: draw the window from `layout()` and `cardParts()` with absolutely positioned divs at those exact pixel numbers (do not use flex/grid for it), animate each card with `introAt()` and the avatar ring with `ringAt()` every animation frame, exactly like the reference page's `drawCredits` and `tick`. A Replay entrance button restarts the animation. Show the `credits.json` that Save would commit in a collapsible box.

**4. Tags tab**
> Tags tab: list every tag from tags.json (search box), select one to edit: name, text, sub line, colour, rainbow, glitch, font (FONTS from tags.ts), size 8-48, height above head 0-12, picture mode none/avatar/custom with image link, round, backdrop on/off/colour/transparency/image. Wearers: list of user ids with names; "Give tag" takes a Roblox username, looks it up with robloxUser, and uses `giveTag()` (one tag per player). Picture upload: read a PNG/JPG/GIF up to 2 MB, name it `tags/img/<first 16 hex of its SHA-256>.<ext>`, call `{ action: "upload", path, base64 }`, then set the image field to the returned raw link. Preview like the reference (`drawTag` + `tagTick`: red/blue glitch copies, rainbow). Add a button "Add Eclipsed Admin tag" that inserts the tag from `presets/eclipsed_admin_tag.json` (pasted below) if no tag has that name. Run the list through `sanitizeTags()` before saving.

**5. Staff tab**
> Staff ranks tab: ranks (label, colour, order 1-99, optional tag name, perms checkboxes from PERMS with the note "audit = may read the audit log in game; the others are stored for later"), add / delete rank; members (username or user id + rank dropdown), add / remove. Preview the player list like the reference's `drawStaff`, sorted with `rankFor()`. When a member is added to a rank that has a tag, also give them that tag in tags.json with `giveTag()` and save both files in the same Save (one commit). Run through `sanitizeStaff()` before saving.

**6. News tab**
> News tab: the posts from news.json (null = no posts yet), shown in the order `sorted()` gives (pinned first, then newest). "New post" uses `newPost(news, today)` (today = the local date as YYYY-MM-DD). Each post: title, text (multi-line), date picker, tag (short word like Update / Event), colour, pinned switch, picture (link, or upload a PNG/JPG/GIF through `{ action: "upload" }` like the Tags tab), one link button (label + https url), delete, move up / down. Preview on the right like a card in Eclipse's News window: a dark card with a coloured left bar, a line "PINNED   UPDATE   2026-12-14" in the post colour, the title in bold, the picture, the text in grey, the link button. Run the posts through `sanitizeNews()` before saving and save as news.json. Keep each post's `id` once it has one: Eclipse remembers which ids a player has seen, so a changed id shows a post as new again.

**7. Moderation tab** (already have the site? paste prompt 1's new file `moderation.ts` into both places and redeploy the function first)
> Add a "Moderation" tab. Top: a players box (Roblox usernames or user ids, comma-separated; each username is turned into `{ userId, name }` with `{ action: "robloxUser", username }`, a bare number is used as the id), a reason box, and a "Server JobId" box with a dropdown of `recentServers(auditEntries, moderationList)` from moderation.ts and the hint "in game: type `jobid` to copy it". Buttons: Kick (once, that server), Server ban (that server, 24 h), Ban from script (every server), Unban, Lift server ban; Kick and Server ban are disabled until the JobId matches `JOB_ID`; Kick / Server ban / Ban ask "Are you sure?" first. Each button calls `{ action: "moderate", op, targets, reason, jobId }` and shows the returned `message`, plus "skipped: …" for `skipped` (owners and tag editors cannot be targeted). After each action read `moderation.json` again (`{ action: "read", files: ["moderation.json"] }`). Below, three lists from moderation.json: Script bans (name / id, reason, Unban button), Server bans (name, JobId shortened to 8 letters, time left of 24 h from `at`, Lift button), Recent kicks (name, JobId, "x minutes ago", greyed after 10 minutes). Never save moderation.json with the Save bar: it is read-only for the page and only changes through `moderate`, so every change is also written to the audit log in the same commit.

**8. Audit log tab**
> On load call `{ action: "me" }`; only when `canAudit` is true show an "Audit log" tab (hide it otherwise; the function refuses everyone else anyway). The tab calls `{ action: "audit" }` and shows `auditView(entries, filter)` from moderation.ts: newest first, one row per entry: local date and time from `at` (seconds), who (`byName`, else `by`), the action as a coloured pill (ban / serverban red, kick orange, unban / unserverban green, bring blue), the targets' names (else ids), the reason, the result in grey, and the JobId shortened to 8 letters with a copy button. Filters: action dropdown (all + AUDIT_ACTIONS) and a search box for a player or staff name / id. A Reload button. Read-only: there is no way to edit or delete entries.

**9. Aura libraries tab**
> Add an "Aura libraries" tab. Read `aura_library.json` (null = nobody has anything yet) and `auras.json` with `{ action: "read", files: ["aura_library.json", "auras.json"] }`. Left: the players in the file (look up each user id's name once with robloxUser if you have only the id; add a player with a username box + robloxUser), search box. Right, for the chosen player: their auras as chips with an X, and an "Add aura" box with suggestions from `knownIds(owners, auras)` (auralib.ts) plus free text (lower case letters, digits, `_`; the full list comes from typing `auraids` in game, which copies it). Gothic Tomes (`OWNER_ONLY`) shows a lock badge; only when `{ action: "me" }` says `auraOwner` can it be added or removed, otherwise its chip and the suggestion are disabled with "Only the owner can give this". Every edit goes through `libChange()` and then `sanitizeAuraLibrary()`; Save writes `aura_library.json` with the Save bar like the other files (409 = changed on GitHub, reload). A note at the top: "Players see only the auras listed here (plus ones they rolled); tag managers see every aura. Changes reach the game within about 20 s."

**10. Aura previews tab** (paste the three files `auraview_core.ts`, `auraview.ts`, `AuraPreviews.tsx` into `src/lib/eclipse/` exactly as they are, install `three`, and redeploy the edge function from this kit first: it has the new `assetImages` action)
> Add an "Aura previews" tab that renders `<AuraPreviews invoke={invoke} />` from `src/lib/eclipse/AuraPreviews.tsx`, where `invoke = (body) => supabase.functions.invoke("eclipse-github", { body }).then((r) => { if (r.error) throw r.error; return r.data; })`. Give it the full width of the page. Do not rewrite the three files; only style the area around the component to match the other tabs.

What the tab shows: every aura Eclipse can wear (Gothic Tomes, the 116 AURAS.rbxm auras on the dummies saved with them, the 36 rarity auras with their name and odds floating above, the 10 built-in ones, and the 507 VFX pack effects), each running on a rig you can turn (drag) and zoom (wheel): R6 / R15 body, "Walk in a circle" (trails only show while moving), a colour for the built-in auras, gallery pictures made in the browser, search and kind filters, and each aura's id with a Copy button (the ids the Aura libraries tab and `giveaura` use). The data comes from `assets/auras/previews_v1.json` on the script's asset branch (made by `tools/make_aura_previews.py` from AURAS.rbxm and Eclipse.lua; re-run it and bump `_v` when AURAS.rbxm changes) and `assets/vfx/`.

## Notes

- Saves go to `main`, where the script reads them. Commits say "(via Eclipse control)" and contain no e-mail address.
- Two people saving the same file: the second gets a 409 and must reload; nothing is overwritten silently. The in-game tag editor also writes tags.json, so reload before big tag edits.
- Ranks are display-only today, with one exception: the `audit` perm lets that rank read the staff audit log in game (`auditlog`, build 229). On the site the audit whitelist is `AUDIT_EMAILS` (the site knows e-mails, not Roblox accounts).
- Moderation from the site acts like the in-game commands: a kick reaches players running Eclipse in that server within about 20 s and only once; a server ban keeps them out of that one server for 24 h; a script ban kicks them whenever they run Eclipse. Players without Eclipse are not affected. Owners and the script's tag editors are never targeted.
- `audit.json` and `moderation.json` sit in the public repository: anyone can read them on GitHub. The whitelist only covers the site's and the game's viewers. The other `perms` are saved so staff powers can be wired to them later (`UIAPI.Staff.can(player, "kick")` in the script).
- Roblox's username lookup (`users.roblox.com/v1/usernames/users`) is from memory and was not reachable from the build machine.
