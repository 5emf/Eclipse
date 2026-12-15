# Eclipse control: the website (Lovable)

A website where you edit three things and press Save; each save is one commit on `5emf/Eclipse` (branch `main`):

| File | What it controls in the script | Re-read by the script |
|---|---|---|
| `credits.json` | the Credits window: people, sections, links, layout, colours, entrance animation, avatar ring, hover | every 20 s (RepoSync), or `credits reload` |
| `tags.json` | every nametag (the same file the in-game tag editor and Pupdates use) | every 20 s |
| `staff.json` | the ranks beside names in the player list (OWNER, CO-OWNER, ECLIPSED ADMIN, HELPER, your own) | every 20 s |
| `news.json` | the News window (dock button next to Auras): posts with title, text, date, tag, colour, pin, picture, one link | every 20 s, or `news reload` |

The script (build 197+) shows built-in defaults until `credits.json` / `staff.json` exist, so nothing breaks before the first save.

## What is in this folder

| File | Put it in the Lovable project at |
|---|---|
| `web/credits.ts`, `web/tags.ts`, `web/staff.ts`, `web/news.ts` | `src/lib/eclipse/` **and** `supabase/functions/_shared/` (same files in both) |
| `web/supabase/functions/eclipse-github/index.ts` | `supabase/functions/eclipse-github/index.ts` |
| `web/reference.html` | not in the project: open it in a browser (or the preview link) and show it to Lovable as the design |
| `presets/eclipsed_admin_tag.json` | used by the "Add Eclipsed Admin tag" button (prompt 4) |

The three `.ts` files are the script's own rules: `tools/test_credits.mjs` and `tools/test_site_rules.mjs` check that they give exactly what Eclipse.lua gives. Don't let Lovable rewrite them; if a change is needed, change the script and these files together.

## One-time setup

1. **GitHub token** (github.com > Settings > Developer settings > Fine-grained tokens): repository access *Only select repositories* = `5emf/Eclipse`, permission *Contents: Read and write*, nothing else. Copy it.
2. In Lovable: create the project, turn on **Lovable Cloud** (Supabase), and turn on **email sign-in**.
3. In Supabase > Edge Functions > Secrets add:
   - `GITHUB_TOKEN` = the token
   - `EDITOR_EMAILS` = the e-mail addresses allowed to save, comma-separated
4. The token never goes in the website's own code or in Lovable chat history beyond the Secrets screen.

## Prompts (paste one at a time, wait for each to finish)

**1. Files**
> Create these files exactly as I paste them, without changing their contents: `src/lib/eclipse/credits.ts`, `src/lib/eclipse/tags.ts`, `src/lib/eclipse/staff.ts`, `src/lib/eclipse/news.ts`, the same four files again under `supabase/functions/_shared/`, and the edge function `supabase/functions/eclipse-github/index.ts`. Deploy the edge function.

(then paste each file's contents)

**2. Shell, sign-in and loading**
> Build a dark single-page app named "Eclipse control" that looks like the attached reference page (near-black background #0b0a0d, panels #141318, borders #2a2830, accent orange #ff7a2f, pale blue #9fd3ff for "on", Inter font). Only signed-in users see it (email magic link). Four tabs: Credits, Tags, Staff ranks, News. On load, call the edge function `eclipse-github` with `{ action: "read" }` (supabase.functions.invoke) and keep, for each file, its `content` and `sha`. If `credits.json` or `staff.json` is null, start from `DEFAULT` in credits.ts / staff.ts. Show a sticky bar with "Unsaved changes", a Save button and a Reload button. Save calls `{ action: "save", message, files: [{ name, content, sha }] }` with only the files that changed, then stores the new shas from a fresh read. On HTTP 409 show "Changed on GitHub since you loaded it" with a Reload button; show any `error` text from the function.

**3. Credits tab**
> Credits tab, laid out like the reference: left an editor, right a live preview of the in-game window. Keep the data as a `Credits` object and run it through `sanitize()` from credits.ts after every edit. Editor: window title, layout (LAYOUTS), columns 2-3 when grid, width 320-720, accent colour, name font (FONTS), footer text; Movement: entrance (INTROS), stagger 0-0.3 s, ring style (RINGS), ring speed -720..720, ring width 1-6, hover (HOVERS), avatar shape (AVATARS). Entries list (max MAX_ENTRIES): add person / header / text / divider, drag to reorder (and up/down buttons), hide, delete; a person has name, Roblox user id (with a "Find by username" button that calls `{ action: "robloxUser", username }`), role, handle, note, colour, picture link, Profile button on/off, and up to MAX_LINKS link buttons (label + https url). Preview: draw the window from `layout()` and `cardParts()` with absolutely positioned divs at those exact pixel numbers (do not use flex/grid for it), animate each card with `introAt()` and the avatar ring with `ringAt()` every animation frame, exactly like the reference page's `drawCredits` and `tick`. A Replay entrance button restarts the animation. Show the `credits.json` that Save would commit in a collapsible box.

**4. Tags tab**
> Tags tab: list every tag from tags.json (search box), select one to edit: name, text, sub line, colour, rainbow, glitch, font (FONTS from tags.ts), size 8-48, height above head 0-12, picture mode none/avatar/custom with image link, round, backdrop on/off/colour/transparency/image. Wearers: list of user ids with names; "Give tag" takes a Roblox username, looks it up with robloxUser, and uses `giveTag()` (one tag per player). Picture upload: read a PNG/JPG/GIF up to 2 MB, name it `tags/img/<first 16 hex of its SHA-256>.<ext>`, call `{ action: "upload", path, base64 }`, then set the image field to the returned raw link. Preview like the reference (`drawTag` + `tagTick`: red/blue glitch copies, rainbow). Add a button "Add Eclipsed Admin tag" that inserts the tag from `presets/eclipsed_admin_tag.json` (pasted below) if no tag has that name. Run the list through `sanitizeTags()` before saving.

**5. Staff tab**
> Staff ranks tab: ranks (label, colour, order 1-99, optional tag name, perms checkboxes from PERMS with the note "stored for later, nothing uses them yet"), add / delete rank; members (username or user id + rank dropdown), add / remove. Preview the player list like the reference's `drawStaff`, sorted with `rankFor()`. When a member is added to a rank that has a tag, also give them that tag in tags.json with `giveTag()` and save both files in the same Save (one commit). Run through `sanitizeStaff()` before saving.

**6. News tab**
> News tab: the posts from news.json (null = no posts yet), shown in the order `sorted()` gives (pinned first, then newest). "New post" uses `newPost(news, today)` (today = the local date as YYYY-MM-DD). Each post: title, text (multi-line), date picker, tag (short word like Update / Event), colour, pinned switch, picture (link, or upload a PNG/JPG/GIF through `{ action: "upload" }` like the Tags tab), one link button (label + https url), delete, move up / down. Preview on the right like a card in Eclipse's News window: a dark card with a coloured left bar, a line "PINNED   UPDATE   2026-12-14" in the post colour, the title in bold, the picture, the text in grey, the link button. Run the posts through `sanitizeNews()` before saving and save as news.json. Keep each post's `id` once it has one: Eclipse remembers which ids a player has seen, so a changed id shows a post as new again.

## Notes

- Saves go to `main`, where the script reads them. Commits say "(via Eclipse control)" and contain no e-mail address.
- Two people saving the same file: the second gets a 409 and must reload; nothing is overwritten silently. The in-game tag editor also writes tags.json, so reload before big tag edits.
- Ranks are display-only today, with one exception: the `audit` perm lets that rank read the staff audit log in game (`auditlog`, build 229). The other `perms` are saved so staff powers can be wired to them later (`UIAPI.Staff.can(player, "kick")` in the script).
- Roblox's username lookup (`users.roblox.com/v1/usernames/users`) is from memory and was not reachable from the build machine.
