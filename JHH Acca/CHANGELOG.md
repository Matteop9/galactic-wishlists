# Changelog — The Acca (JHH Acca)

## v0.12.0 — 2026-12-06

App entry stays open until the Wednesday after the weekend. On 5 Dec four JHP picks (Dom, George,
Sandy, Will) were made in the chat but never transcribed, and were swept to no-picks at midnight.
The audit log showed the window had really shut at 21:50: settling the eight picks that were in
flipped the week to `settled`, and both `window_open()` and the client treat anything but
`scheduled`/`open` as closed. The group-chat deadline (Friday 8 PM, rules §1) is unchanged.

- **Migration `0030`** (live): `create_gameweek` closes windows at `gw_date + 4` 23:59 UK, and the
  23 scheduled weeks were moved to match (Thu 18:00 → Wed 23:59, so two weeks are never open at
  once; Wednesday is also where `fetchCurrentGameweek`'s four-day look-back hands over).
- **`reconcile_gameweek_status(gw)`** replaces the three hand-copied "settled or closed?" tails in
  `settle_pick`, `admin_upsert_pick` and `admin_edit_pick`. While the window is open a week is only
  `settled` when every participant has a pick and all are settled; otherwise it stays `open`.
  After the close it is `settled`/`closed` exactly as before. A manual early `closed` is respected.
  Internal only (revoked from `PUBLIC`/`anon`/`authenticated`).
- **`tick_gameweeks`** reconciles after the no-pick sweep, so a week whose last open items were
  no-picks ends `settled` rather than sitting on `closed`. The sweep itself, the 48h grace and
  `insert_no_picks` are untouched — no-picks simply land on Wednesday night instead of Saturday.
- **`admin_edit_pick`** opens at Saturday 23:59 (`least(window_closes, Sat 23:59)`) instead of at
  window close, so corrections don't wait until Wednesday. A corrected pick is locked, so a player
  can't overwrite it during late entry. `window_open()` and the picks RLS policies are unchanged:
  players still can't touch a settled or locked pick.
- **One-off for 5 Dec** (data, not in the migration): `window_closes` → Wed 9 Dec 23:59, status
  `open`, and the four swept `N/A` rows un-settled and unlocked so they could be overwritten from
  Enter Pick. Three were entered within ten minutes.
- **Frontend**: Enter Pick's banner reads the close time from the gameweek instead of hard-coding
  "Saturday 23:59"; This Week says "Late entry open" once the weekend has been played;
  `isMatchday` is capped at the Sunday (an incomplete week would otherwise poll and show
  "Matchday" until Wednesday); the admin **Edit** link appears once Saturday is over rather than
  at window close. Rules §1 updated.
- **Trade-off to know about**: an unsettled, unlocked pick stays editable by its team until it is
  settled, now through to Wednesday rather than Saturday 23:59 — that includes picks on Sunday
  matches. Same trust model as before (the chat is the record, every write is audited with
  IP/UA); settling or locking a pick freezes it.
- **Until a week is complete** the Gameweeks summary row and the leaderboard's GW-history margin
  (both keyed on `settled`) wait for the last pick or Wednesday night. Scores and tables don't.
- Rehearsed against the live 5 Dec week in a rolled-back block as the real admin and a non-admin
  teammate: all-present-settled-but-one-missing stays `open`; late insert and no-pick overwrite
  pass RLS; a player edit of a settled pick changes 0 rows; the post-close tick sweeps the missing
  player (N/A, team average, locked) and the week ends `settled`; the Saturday guard raises.
- **Migration `0031`** (live): the sweep's update branch also finalises an `N/A` row that has a
  result but was never locked. A pending no-pick the admin had already tapped to L was skipped
  (`result is null` only) and kept placeholder odds for good; with settlement now routinely
  ahead of the close that would have been the normal case. Still idempotent (finalised rows are
  locked) and still confined to the 48h after a close. Rehearsed on the live week, rolled back:
  one write across two ticks, the other eleven picks byte-identical.
- **Will, 5 Dec**: his no-pick was rewritten by hand to `BTTS` MK Dons v Cambridge, void
  `invalid` (result 0, locked), on the admin's instruction. Odds weren't supplied, so the row
  still carries the old no-pick figure of 1.69 — Average Odds only, never Score.
- Repo housekeeping: `0029_admin_late_picks.sql` (live since 3 Oct, `admin_upsert_pick`) is now in
  `supabase/migrations/`; its Enter Pick UI is still only on `claude/jhh-late-picks`. The live
  `0028_intl_break_only` migration is still not in this repo.

## v0.11.0 — 2026-11-08

Admins can correct any pick after its window has closed. Prompted by Matt's 7 Nov pick (Southampton
1.66, lost) never making it into the app, so the midnight sweep recorded it as a no-pick; that row
was fixed by hand the same day (`N/A` 1.64 → `Win` Southampton 1.66, result 0; week scores
unchanged, Matt's form −2 → −1).

- **`admin_edit_pick`** (migration `0028`): admin-only RPC that rewrites one pick for a closed
  gameweek, settled or not, and settles it in the same call (method / team(s) / odds / result /
  void reason). Validation mirrors `settle_pick`; week status is reconciled the same way
  (settled ↔ closed). A changed selection drops the pick's fixture link and match suggestion so
  live chips can't show the old team's match. Refuses weeks whose window is still open (Enter Pick
  covers those) and scheduled/skipped weeks. Revoked from `PUBLIC`/`anon`.
- **No-pick corrections** settle at the team's average odds on the spot, same convention as
  `insert_no_picks`, excluding the player's own row. `insert_no_picks` itself is deliberately not
  reused: it also inserts no-picks for anyone missing a row, which must never run against
  historical weeks.
- **Why not "reopen the week"**: `tick_gameweeks` re-closes any open week past `window_closes` on
  its next tick, reopening would re-arm the 48h no-pick sweep and rewrite the recorded window, and
  a settled week would bounce through `closed` for everyone. Editing the row avoids all of it.
- **Gameweek page**: admins get **Edit** on every pick once the window has closed; the sheet takes
  method, selection, odds and result (Pending / W / L / PP / INV) and saves them together. Editing a
  no-pick starts the result at Pending so the new selection gets a deliberate W/L. Saving
  invalidates every query, since one pick can move week scores, sweeps, tables, form and honours.
- Team-suggestion logic (`pickOptionsFor`) moved to `src/lib/teams.ts`, shared by Enter Pick and
  the edit sheet.
- Tested against the live DB inside a rolled-back transaction as the real admin, a non-admin and
  `anon`: BTTS win re-scores the week (JHP 4.94 → 6.84) and keeps it settled; Pending flips it to
  closed; back to no-pick re-settles at 1.64; all six validation errors and both permission denials
  fire.

## v0.10.0 — 2026-09-02

Loading states and motion. Feedback-queue request: *"Loading pages, animations"* — clarified as
pages looking broken while data loads, not the v0.9.1 hang.

- **New primitives**: `.skel` shimmer, `.page-in` fade, `.pressable`/`.cta` press affordances in
  `src/index.css` (all on the existing 1.6s `pulse-dot` tempo, all disabled under
  `prefers-reduced-motion` — which now also silences the live dot), plus
  `src/components/Skeleton.tsx` (`Skeleton` / `SkeletonPanel` / `SkeletonAccaCard` /
  `PageSkeleton`) and a shared `LoadFailed` card in `ui.tsx`. Skeleton geometry mirrors the real
  rows (acca 44px, leaderboard 38px, gameweek 48px, banner 44px) so the swap doesn't shift layout.
  No new dependency — still the same five.
- **`RequireAuth`** takes an optional `skeleton` and defaults to `PageSkeleton`. The old gate was a
  9px "Loading…" centred in `min-h-[60dvh]`; top-anchoring it alone removes most of the
  "broken screen" read. `usePlayer` now also returns `ready`, and `['players']` gets a 5-minute
  `staleTime` so a cache eviction no longer re-gates the whole app.
- **The `isPending` trap**: a react-query v5 query with `enabled: false` reports `isPending`
  forever, and half the queries here are dependent. Every page composes
  `parentQ.isPending || (!!parentQ.data && childQ.isPending)` with a comment at the site — a naive
  `childQ.isPending` would turn "No gameweek scheduled" into a permanent shimmer.
  `isError` is explicitly *not* loading and falls through to `LoadFailed`.
- **Empty states that were lies** are now gated on `!loading`: ThisWeek's "No gameweek scheduled."
  / "No picks in yet", EnterPick's "No gameweek scheduled." and "You're not taking part…" (which
  every player saw for a beat before `stm` resolved), Admin's "Admins only.", GameweekDetail's
  literal `…` title, PlayerProfile's `0.00`/`#–` stat tiles (wrong numbers, worse than a
  placeholder), and Login's full sign-in form flashing at an already-signed-in user.
- **`placeholderData: keepPreviousData` per-query, never global** — only on the four queries that
  re-key from a control on the screen the user is already looking at (`leaderboard`,
  `teamLeaderboard`, `seasonLeaderboard`, `formGrid`), paired with `isPlaceholderData` dimming.
  Global would make `['pickScores', gwId]` show last week's picks under this week's date and
  `['playerPicks', id]` show one player's history under another's name. `['seasons']` and
  `['gameweeks']` get 5-minute `staleTime` instead — a cached query never enters `isPending`.
- **Bundle**: vendor `manualChunks` in `vite.config.ts` (309 KB app + 312 KB vendor, was one
  621 KB chunk), so a weekly release only invalidates the app half. Route-level `React.lazy` was
  rejected: the pages are small next to vendor, and a chunk fetch per tab would add exactly the
  blank frame this release removes.
- **Motion**: `pressable` on rows/tabs/toggles and `cta` on the accent buttons (the app had zero
  touch feedback), 140ms TabBar colour transition, `-webkit-tap-highlight-color: transparent`, and
  a `ScrollToTop` in `Shell` — React Router preserved scroll, so a deep gameweek link landed
  mid-page. Deliberately out: count-up numbers, staggered list entry, minimum skeleton dwell,
  spinners, route slide transitions.
- Dev-only `/skeleton-lab.html` (vite dev only, not in the build, same pattern as
  `/emblem-lab.html`) renders every placeholder for height/rhythm checking without signing in.

## v0.9.1 — 2026-08-28

Fixes the app hanging indefinitely on `Loading…` (reported twice in two days, hit more than one player, on both apps).

- **`useAuth`**: `setLoading(false)` lived only in the `getSession()` success path — no `.catch()`, no fallback. supabase-js 2.112.2 serialises auth-token access behind a `navigator.locks` Web Lock, and a tab suspended while holding it (backgrounded mobile PWA, second tab) leaves `getSession()` permanently unsettled — so `RequireAuth` rendered `Loading…` with no way out. A hard refresh drops the lock, which is why refreshing always "fixed" it.
- The gate now has **three independent exits**: `onAuthStateChange` is subscribed *first* so its `INITIAL_SESSION` event clears `loading` on its own; `.catch()` handles a rejection; an 8s timeout falls through to the login redirect rather than hanging. Previously all three depended on one promise resolving.
- Backend was healthy through both incidents — Postgres (19/60 connections, no long transactions, no statement timeouts), PostgREST and GoTrue all clean, with successful logins from other players throughout. No server-side change was needed.
- Same fix shipped to Milky Bay (v0.5.1) — the file was identical in both apps.

## v0.9.0 — 2026-08-27

Team logos are editable at runtime — a new club no longer needs a code change.

- **`team_badges` table** (migration `0025`): admin-writable, player-readable override layer that sits on top of the build-time crest maps. Resolution order is now sport emoji → `team_badges` → football-data `CRESTS` → `SDB_BADGES` → initials chip. `badge_url` null means “deliberately no logo” (e.g. `Draw`), which keeps a non-club name out of the admin's missing list. Stamped (`updated_at`/`updated_by` server-side) and audited like every other mutable table.
- **Admin → Team logos**: checks every team name ever picked against the crest maps and lists whatever is still on an initials chip, with usage counts. Per row: **FIND** (TheSportsDB search straight from the browser — the API sends `Access-Control-Allow-Origin: *`, so no proxy/edge function), **URL** (paste any https image link) and **SKIP** (not a club). Saved crests are live for every player on their next load; overrides can be changed or removed from the same panel.
- **`src/lib/sportsdb.ts`** + **`src/hooks/useTeamBadges.ts`**: client-side club search (free key `123`, same one the bulk script uses) and a single shared react-query read of the override table — one request per session, not one per chip.
- **Gaps closed on the way in**: `Monza` (football-data 5911) and `Deportivo la Coruna` (560) added to the static `CRESTS` map — both were plain football-data clubs that had never been mapped. `Barnet` (the club that prompted this), `St Gallen` and `Apoel Nicosia` seeded into `team_badges`; the latter two are the names `fetch-badges.ts` could never resolve by name search (its aliases hit a reserve side / nothing), so they had been stuck on initials since v0.4.0.
- **`grant update (team)`** (migration `0026`): PostgREST's upsert compiles to `on conflict (team) do update set team = excluded.team, …`, so a `badge_url`-only column grant made every re-save of an existing override fail with `42501`. Caught by replaying the client's exact statement under the `authenticated` role.
- **`audit()`** (migration `0027`): `row_id` now falls back to a `team` key after `id`/`token`, so text-keyed tables land identifiable audit rows. Tables with an `id` are unaffected (it short-circuits first); `EXECUTE` revokes re-issued with the replace.
- `scripts/fetch-badges.ts` stays the bulk-sweep tool; its header now points one-off additions at the admin panel.

## v0.8.1 — 2026-08-25

Fixes from a full security / usability / stale-data review (no new features).

- **Timezone**: `today` is computed in `Europe/London` via a `londonToday()` helper, not a UTC slice — fixes an off-by-one day in the 00:00–01:00 BST window across `fetchCurrentGameweek`, `isMatchday`, Admin, Gameweeks and Standings.
- **`fetchCurrentGameweek`**: keeps returning the just-played weekend for a few days after it closes (was jumping to next week's empty gameweek from Sunday).
- **Rules page**: explicit loading + error states on the markdown fetch (was a silent blank card + unhandled rejection).
- **`useCountdown`**: clears its text when the target goes null.
- **Admin**: team-level adjustments can target **JHP** as well as VDL (was hardcoded); password reset uses a masked inline input, not a native `prompt()`; stale Test Weekend checklist removed.
- **`create_gameweek`** (migration `0024`): friendly errors (no season covers the date / not a Saturday) instead of a raw `P0002`.
- **`scripts/checks.sql`**: gate 1 pinned to `'2026-08-09'` so it stops false-alarming as `ALL-TIME MISMATCH` once Season 7 settles.
- **Security hardening** (migration `0023`): internal cron-only functions (`live_tick`, `insert_no_picks`, `tick_gameweeks`, `process_poll_responses`, `audit`, `stamp_pick`) revoked from `PUBLIC`; `app_config` and `feedback` reads scoped to author/admin.
- **Dead code**: retired magic-link flow removed (Claim/AuthCallback pages + routes + claim-token/`claimPlayer`/`renameSeasonTeam` queries); unused `Card`/`Overline`, `TeamWeekHeader`/`pickRowLink`. Public-repo hygiene: join-code literal scrubbed to a placeholder, duplicate zips + `New Additions/` removed, `*.tsbuildinfo` untracked.

## v0.8.0 — 2026-08-19

Emblem grammar: champion stars extended to tiers 5–8+ from the design canvas (`docs/Emblem Grammar.dc.html`, brief in `docs/emblem-design-brief.md`).

- **`ChampStars.tsx`**: shipped tiers 1–4 stay canonical (identical paths); tiers 5–8 are new canon generated by the register sequence FLANK (laurel/wings) → BASE (chevrons) → CREST (rays) → FRAME (laurel seals into a ring) → PLINTH (banner). **Tier 9+ is a rule, not art**: one more BASE chevron per tier, viewBox height +2 — the lineage is unbounded. Names: T5 Double Marshal Star, T6 Radiant, T7 Ringed, T8 Crested.
- **Sizing normalised**: every tier now renders at the same height (`height = size`, width by aspect), replacing the old per-10-viewBox-units scale — silhouette carries rank, runs share one baseline (`items-end`), and a T8 can never blow up a row. Only visible change to shipped marks: T4 renders 10px tall instead of 12px in default rows.
- **Run gap** now 0.3 × render height (3px at 10px) per the composition rule.
- Same grammar shipped to Milky Bay in the same session (crown/spoon lineages + vector poo, MB v0.3.0). No DB changes.

## v0.7.1 — 2026-08-19

Shared-auth guard for Milky Bay (migration `0022`).

- The new **Milky Bay** app (sibling project, `milkybay` schema in the SAME Supabase project) links its players to the same `auth.users` rows — one login works in both apps. `admin_unlink_player()` previously deleted the auth user outright, which would have destroyed a shared user's Milky Bay login too; it now only deletes the auth user when no `milkybay.players` row references it (Milky Bay's own `admin_unlink_player` carries the mirror-image guard).
- Note: `admin_reset_password()` intentionally still resets the shared password — it is one account across both apps; the Milky Bay admin UI says so explicitly.
- Also project-wide from the Milky Bay build: PostgREST now exposes `public, graphql_public, milkybay` via in-database config (`alter role authenticator set pgrst.db_schemas`, Milky Bay migration `mb_0010`). If "Exposed schemas" is ever edited in the Supabase dashboard, reset that role setting first (`alter role authenticator reset pgrst.db_schemas`).

## v0.7.0 — 2026-08-19

Champion stars: evolving emblems next to names for past season winners.

- **`season_champions()` RPC** (migration `0021`): computes past winners entirely from the existing scoring functions — gold (individual) via `cross join lateral season_leaderboard(id)`, silver (team) via `team_leaderboard(start_date, end_date)` — so adjustments, sweeps and the sweep double are included for free and future seasons award themselves once the last gameweek settles. A season counts only when `kind = 'league'`, `end_date` has passed, at least one gameweek is settled and none are still scheduled/open/closed. Gold is all-time (S1–S6: George, Dom, George, Henry, Tom, Henry — S5 by Score, the app's canonical metric); **silver is Season 5 onwards only** (`start_date >= 2025-08-16`), since S1–S4 team labels are a retrospective backfill. Ties: all rank-1 rows share the star; recording the real tie-breaker round as a Bonus adjustment breaks the tie in data. Granted to `authenticated, service_role`, revoked from `anon`.
- **`ChampStars` component** (`src/components/ChampStars.tsx`): one shared `['seasonChampions']` react-query cache (`staleTime: Infinity`); inline SVG emblem that *evolves with win count* instead of repeating glyphs (MW2-rank style) — 1 win = star, 2 = star in wreath, 3 = winged star, 4+ = winged star + chevron. Gold emblem then silver, `title` tooltip lists the seasons. New `--color-silver` token (#c0c8d2).
- Rendered everywhere names appear: Standings (main + sandbox rows), Player Profile header, This Week acca cards, gameweek detail, form grid, Enter Pick teammate chips, Admin accounts, match panel. Not on Login (pre-auth — `anon` can't call the RPC, by design).
- **checks.sql gate 5**: gold winners must exactly match the documented list (one per season). All five gates re-run clean (0 rows) after the migration.

## v0.6.0 — 2026-08-19

Post-Test-Weekend fixes: decimal odds input, Saturday-midnight app deadline, void picks.

- **Decimal input fix**: Enter Pick's odds field was a controlled *number* — typing `1.` parsed to `1` and re-rendered without the dot, so the decimal point could never be typed. Odds are now held as text while typing (digits + one dot, comma coerced to dot), parsed on save; the ± steppers still snap to 2dp.
- **App entry deadline → Saturday 23:59 UK** (migration `0020`): picks are made in the group chat by Friday 8 PM (rules §1 unchanged) and transcribed later, so the app must not lock first. `create_gameweek()` now sets `window_closes = uk_ts(gw_date, '23:59')` and all 40 scheduled Season 7/8 windows were moved in the same migration. Knock-ons handled:
  - `live_tick()` and the client live-score gates keyed on `status = 'closed'`, which no longer means "match day". New `isMatchday()` helper client-side (`open` on the Saturday itself, or `closed`), `status in ('open','closed')` in `live_tick()` — polling still Saturday-only via `gw_date = today`.
  - Settlement can now precede window close, so `tick_gameweeks()` sweeps `insert_no_picks()` for any gameweek within 48h after `window_closes` (idempotent), instead of only on the open→closed transition; the settle toggles no longer hide while the window is `open`.
- **Void picks** (rules §6): new `picks.void_reason` (`invalid` | `postponed`), exposed on `v_pick_scores` (appended last; also restores `security_invoker=on`, silently dropped by 0019). `settle_pick()` gains `p_void_reason` (old 2-arg signature dropped, not overloaded) — a void reason forces result 0. Admin settle row is now **W / L / PP / INV**; void picks show a muted POSTP/INVALID chip on gameweek pages, acca cards and pick history. Scoring is untouched: a void pick scores 0 exactly like a loss, per the rules.
- **"No pick" on Enter Pick**: third method option records `method 'N/A'` for a teammate who didn't pick (placeholder odds, unsettled, replaceable until the window closes). At close, `insert_no_picks()` now also *finalises* manually-recorded rows to the sheet convention — odds = team average that week, result 0, locked.
- All four `scripts/checks.sql` gates re-run clean after the migration (0 rows).

## v0.5.0 — 2026-08-10

Feedback-queue items 1–4 (submitted in-app; the BTTS/scoreline item is deferred).

- **Standings period dropdown**: the horizontally-scrolling pill strip is replaced by a native `<select>`. The `tabs` memo already ordered the current season first, so the default selection is "this season" with no change to the ranking logic. Custom still reveals the two date inputs.
- **International-break filter** (migration `0019`): `v_pick_scores` gains a trailing `is_international_break` column (appended, so `create or replace` is legal and `v_team_week_scores` is untouched); `leaderboard()` and `team_leaderboard()` are dropped and recreated with a third `p_exclude_breaks boolean default false` parameter filtering both the pick CTE and the adjustments/sweeps CTEs, then re-granted to `authenticated, service_role`. Client-side, the GW-margin chart and the form grid filter on the same break dates so the whole page agrees. **Default is include** — every existing call is unchanged. Verified: all-time total identical at `1255.7651115551115554` with the flag off, `1223.7251115551115554` (−32.04, −48 entries) with it on, and all four `scripts/checks.sql` gates still return zero rows.
- **Gameweek week summary**: the Gameweeks list shows `9/12 · VDL +2.01` under each settled week — legs landed over legs played, then the winning team and margin. Sourced entirely from the existing `v_team_week_scores` view via the shared `['allTeamWeekScores']` query key (no new SQL, cache-shared with Standings). Leader is derived from the data rather than hardcoded, so Test Weekend's `Team 1`–`Team 6` render correctly; level weeks say "level".
- **Form look-back window**: 5 / 10 / 20 selector on the Form panel, passed to the existing `form_grid(last_n, as_of)` RPC. `FormGrid` shrinks cells from 26px to 20px past 8 weeks and, beyond that, scrolls *inside its own card* with the name column pinned — the page body never scrolls sideways.

## v0.4.0 — 2026-08-10

- **Lower-league badges**: `scripts/fetch-badges.ts` resolves every club without a football-data.org crest against TheSportsDB (conservative matching: Soccer-only, exact > alternate > substring, alias table for nicknames like Stockport→Stockport County, Hearts→Heart of Midlothian; rate-limit-aware and resumable) and generates `src/lib/badges.ts`. `crestUrl()` now falls back football-data → TheSportsDB `/small` (64px) → initials chip. Rerun the script when a brand-new club appears.
- **International breaks** (migration `0018`): `gameweeks.is_international_break` flag; admin toggles it per week (🌍 BREAK button), which also flips `live_enabled` off/on — `live_tick()` already gates on that, so the Saturday poller stays silent. Break weeks show a 🌍 INT'L BREAK chip on This Week / Gameweeks / detail; Enter Pick shows a break banner and suggests **sports** (with emoji badges — ⚽🏈🥊🐎…) instead of clubs, while normal weeks no longer suggest sport categories. The four historical break weeks (2025-09-06, 2025-10-11, 2025-11-15, 2026-03-28) were back-tagged by their sport picks.

## v0.3.0 — 2026-08-10

Phase 2 polish pass (full request list tracked in `docs/phase-2.md`):

- **Standings** (renamed from Table/Leaderboards): sortable columns (P/W/Score/S/M, toggle asc/desc), plus a **GW history diverging bar chart** — one row per settled gameweek, bar pulls left (VDL) or right (JHP) by that week's margin, scaled to the range, linked through to the gameweek, load-more paged.
- **Team picker**: Enter Pick inputs are now search comboboxes over every team ever picked (usage counts, club badges), free text still allowed for new teams. Badges (`crests.football-data.org`, ~110 clubs mapped in `src/lib/teams.ts`) also show on acca cards, gameweek detail and pick history; unmapped clubs fall back to initials chips.
- **Team-name canonicalisation** (migration `0017`): 29 variants fixed in `picks` (e.g. Athletico→Atletico Madrid, Middlesborough→Middlesbrough, Villareal→Villarreal, Palmero→Palermo, Spurs→Tottenham, Leipzig→RB Leipzig, Hull City→Hull, Notts Forest→Nottingham Forest) + whitespace trim. Text-only — odds/results untouched; all-time totals still reconcile (VDL 656.4740 / JHP 599.2911). `picks_stamp` trigger disabled during the update so historical `submitted_at/by` survive. Seed CSV intentionally keeps original spellings.
- **Feedback table** (`feedback`, RLS: own insert, all read, admin status updates, audited): submit from You → Settings, review with new/planned/done/dismissed statuses in Admin → Feedback Queue.
- **Changelog on the front page**: What's New panel on This Week, driven by `src/lib/changelog.ts`.
- **Adjustments made visible**: listed on the gameweek page and in Admin (with remove). Heads-up: adjustments on test-season gameweeks only ever appear in the sandbox tab, never in real standings — by design.
- **Names wear team colours** everywhere (standings, cards, form grid, admin, pick entry, profiles); `--color-vdl` shifted from amber to a clear yellow (#f6c437) per "blue and yellow".
- **Picks page**: prominent "group chat first" notice.
- **JHP Test Weekend pairs** (Team 4: Dom+George, 5: Harry+Matt, 6: Sandy+Will) added to the same 15 Aug sandbox gameweek — 2/2 pair sweeps double for them too.
- **Load more**: profile pick history no longer stops at 15.
- Routes: `/standings` is canonical; `/table` kept for old bookmarks.

## v0.2.0 — 2026-08-10

Username + password auth (replaces magic links entirely — no email, no Supabase redirect-URL config needed):
- First-time flow: pick your name from the unclaimed list → choose username + password → enter the shared **group code** (set post-deploy on Admin → Join code, never committed) → in.
- Auth users created server-side (`register_player` RPC, bcrypt via pgcrypto, synthetic `@players.jhh-acca.app` emails); registration guards verified (wrong code / taken username / short password / claimed name all rejected). Registrations are audited with IP + user agent like everything else.
- Admin → Accounts: see usernames, edit the group code, **reset password**, **unlink** (frees the name to re-register) — full recovery without email.
- End-to-end verified: register → auto sign-in → full data access; sign-out/sign-in round trip.

## v0.1.0 — 2026-08-10

First full build, live at https://jhh-acca.vercel.app.

### Database (Supabase, 15 migrations)
- Complete domain model: players, seasons (league/special/test), gameweeks, picks, adjustments, disputes, claim tokens, fixtures, audit log, LLM config/usage.
- **Seed import validated to the penny**: all 1,287 historical picks across 108 gameweeks; the validation gate proves the scoring layer reproduces the workbook exactly (George 119.7279, VDL 656.4740, JHP 599.2911, per-row effective odds = sheet odds on every row, including the 18 doubled rows and the two pre-rule 6/6 weeks).
- Scoring in SQL: `leaderboard()`, `team_leaderboard()`, `season_leaderboard()`, `form_grid()`; generalised sweep double (6/6 for league, 2/2 for Test Weekend pairs), gated on season `double_rule` and never on a season final; stored odds never mutated.
- Test season isolation: sandbox picks structurally excluded from all real stats (verified by rollback test).
- RLS: reads need a claimed player; teammate pick entry while the window is open; `result`/`locked` un-writable via the API (settlement via `settle_pick` RPC); audit log immutable; policies wrapped for InitPlan performance.
- Full audit trail: every write on mutable tables records actor, before/after, client IP and user agent.
- Gameweek windows Thu 18:00 → Fri 20:00 UK computed per-row (BST/GMT-proof), 5-minute cron sweeper, auto N/A no-picks at team average odds on close.
- Live scores layer entirely in Postgres: pg_net poller (1 req/min, Sat 14:00–19:30 UK window), Vault-stored API tokens, fixtures ingest verified against the real football-data.org API (20 fixtures for 15 Aug). LLM pick→fixture matching via OpenRouter with confidence threshold + admin queue; usage logged to `llm_usage`.

### App (Vite + React + TS + Tailwind v4)
- "Friday Night Slip" design system: dark theme, Saira Condensed / Archivo / Spline Sans Mono, team colours, method badges, ×2 gold chip (market odds never mutated in display).
- Pages: This Week (acca cards, countdown/live banner), Leaderboards (season pills, All Time by score-per-match, tug bar, form grid, custom range, Test Weekend sandbox tab, provisional live table toggle), Gameweeks + detail (sweep banner, settle toggles with FT suggestions, dispute raise/resolve, admin match queue), Enter Pick (teammate entry, odds stepper, window enforcement), Player profile (stat tiles, method split, history), Admin (claim links, disputes, GW skip/create, adjustments, LLM usage tracking, test checklist, audit view), Rules.
- Magic-link auth + one-time claim links; unclaimed accounts see nothing.

### Seeded for Test Weekend (Sat 15 Aug)
- Test season with pairs: Matteo+Henry / Fraser+Ausy / Tom+Luke; window Thu 13 Aug 18:00 → Fri 14 Aug 20:00 UK; 2/2 pair sweep doubles (verified).
- Season 7 (22 Aug – 19 Dec) and Season 8 (2 Jan – 22 May) gameweek calendars pre-created; final Saturdays exempt from doubling.
