# Changelog — Milky Bay

## 0.8.0 — 2026-12-13

App entry stays open until the Wednesday after the weekend. The same change The Acca got a week
earlier (its `0030`). On 12 Dec Tim's two picks were made in the chat but never typed in, the
Saturday-midnight sweep wrote two −1 no-picks, and an admin trying to reopen the week by hand
was undone by `mb-gw-tick` within two minutes.

- **Windows close Wednesday 12:00 UK** (`gw_date + 4`), not Saturday 23:59 (`mb_0021`):
  `create_gameweek` for new weeks, plus the 19 already-scheduled ones. Noon rather than The
  Acca's 23:59 because the next week's window opens at Wednesday noon and the client hands over
  to it then; the two windows now meet and never overlap. No-picks are swept at the new close.
  The chat deadline (Thursday 8pm, rules §1) is untouched, so no `rules_sections` edit.
- **`upsert_pick`: a pick replaces a no-pick.** Writing over an `is_no_pick` row used to change
  the wording and leave the flag, `result 0` and `locked` in place, so it still scored −1 and
  still read "No pick" on the cards; not even an admin could turn a swept no-pick into the real
  pick. The row now becomes an ordinary pending pick and a `settled` week drops back to awaiting
  results (`open` inside the window, `closed` after). Who may write is unchanged: admins any
  time, members only inside the window and only over an unsettled, unlocked row.
- **`settle_pick`: un-marking inside the window reopens the week.** Undo on a complete, fully
  marked card sent it to `closed` even with days of window left; the client goes by timestamps
  and offered an entry form the database refused. It now goes to `open`; after the window,
  `closed` as before.
- **Knock-on, deliberate:** members can mark results until 7 days after the close, which is now
  the Wednesday after next at noon (was the following Saturday night). `src/lib/settle.ts` uses
  the same sum, so cards and database still agree. The sweep's 48h grace runs Wed noon → Fri
  noon. A pick stays editable by any member until someone marks its result, now through
  Wednesday; marking results as they come in is what locks them.
- **Client**: This Week and Enter Picks show the real close time from `window_closes` instead of
  a hard-coded "Sat 23:59", with its date (`ukDeadline`, "Wed 16 Dec, 12:00") because the
  window now opens and closes on a Wednesday at noon, and say "late entry" once the weekend has
  started. A week that is `settled` inside the window (complete card, everything marked; now
  the normal Sun–Wed state) no longer shows a countdown or an entry form the server would
  refuse; Enter Picks says "This week is settled" instead.
- **One-off, same day (data, not in the migration):** the 12 Dec week was reopened until Wed
  16 Dec 12:00 and Tim's two swept no-pick rows deleted, so his slots are free to enter.
- Not built: a screen for an admin to enter a pick into a week after its window has closed. The
  RPC allows it; Enter Picks only ever targets the current week.
- Tested: 13 cases rehearsed against the live 12 Dec week inside a rolled-back transaction
  (member late entry through the `authenticated` role, incomplete card stays open, complete card
  settles, undo reopens, member overwrite of a settled pick refused, sweep and settle at the new
  close, member entry after close refused, admin replacing a swept no-pick, admin edit of a
  settled pick keeping its result, new gameweek closing Wednesday noon). `tsc` + `vite build`
  pass. This Week and Enter Picks rendered in headless Chromium against a mocked Supabase in six
  states (late, pre-weekend, settled in-window as member and admin, closed as member and
  admin); not exercised against the real project with a real login.

## 0.7.0 — 2026-12-02

Anyone in the syndicate can mark a pick won or lost. Settling was admin-only, which made three
admins the bottleneck for every result.

- **`settle_pick` opened to members** (`mb_0020`). Same RPC, same signature, same grants; the
  `is_admin()` gate becomes `is_player()` plus member limits. A member can set a real pick to
  won, lost or back to pending, on anyone's pick, from the moment the pick window opens until
  7 days after it closes (the following Saturday night). Still admin-only: voiding
  (postponed / invalid) and un-voiding, no-pick rows (the -1 marker, which a "clear" would
  otherwise erase), skipped gameweeks, and anything older than the 7 days. The existing audit
  trigger already records who changed each pick, so there is no new stamp column.
- **Premature-settle lockout fixed in the same function.** `settle_pick` used to flip the
  gameweek to `settled` as soon as every entered pick had a result. Harmless while admins
  settled in one batch after the weekend, but members will mark Friday-night results as they
  happen, and `settled` shuts `window_open()` for anyone whose picks aren't in yet. While the
  pick window is still open it now only settles a complete card (every playing member has both
  accas); an incomplete one stays `open`.
- **`tick_gameweeks`** gains one statement in the 48h sweep loop: after the no-pick sweep, a
  `closed` gameweek with at least one real pick and nothing pending becomes `settled`. Without
  it, a card held open by the rule above would sit on `closed` until someone re-marked a pick.
- **`AccaCard`** takes `canSettle`. Tapping a leg (every leg now, not only the long ones) opens
  Won / Lost, plus Undo once it has a result. Two taps by design, so scrolling can't settle
  anything. The mutation awaits the `pickScores` refetch before folding the leg, so the tick or
  cross is on screen when the buttons go. A server refusal shows inline under the buttons. The
  row drops `role="button"` while it holds real buttons (no nested interactive roles), and an
  open W leg keeps its crest.
- **`src/lib/settle.ts`**: `canSettleGameweek` mirrors the database's 7-day window so the cards
  only offer buttons the server will accept; `canSettlePick` hides them on no-picks and voids.
  Admins get the same window on the cards and keep the Admin page for older weeks and voids.
- This Week and Gameweek detail show a one-line hint while any real pick is still pending.
- Tested: `mb_0020` against a local Postgres running the real `mb_0001`/`0002`/`0008` (45
  cases: who, when, what, gameweek status transitions, the tick sweep), and the card flow in a
  browser against a mocked Supabase (14 checks).

## 0.6.0 — 2026-09-02

Loading states and motion — ported from The Acca v0.10.0. This release also finally **ships
v0.5.1**, which was written on 28 Aug but never deployed (prod was still on 0.5.0, so the auth
hang was still reachable here).

- **New primitives, copied verbatim from The Acca**: `.skel` shimmer, `.page-in` fade and
  `.pressable`/`.cta` press affordances in `src/index.css` (all off under
  `prefers-reduced-motion`), `src/components/Skeleton.tsx`, and a shared `LoadFailed` card in
  `ui.tsx`. No new dependency.
- **`Shell` restructured**: `RequireAuth` wrapped the whole shell here, so the tab bar vanished
  during every load — the gate now sits inside, around `<Outlet/>` only, with `TabBar` outside it.
  `RequireAuth` takes an optional `skeleton` and defaults to `PageSkeleton` instead of a 9px
  "Loading…" centred in `min-h-[60dvh]`. `usePlayer` gains `ready`, and `['players']` a 5-minute
  `staleTime`.
- **The `isPending` trap**: a react-query v5 query with `enabled: false` is pending forever, so
  every page composes `parentQ.isPending || (!!parentQ.data && childQ.isPending)` — Standings in
  particular guards on `!!range` (a custom range with no dates yet is a real answer) and on the
  active tab. `isError` falls through to `LoadFailed`.
- **Skeletons** on This Week (two acca cards + week points), Standings (main + mini tables),
  Gameweeks, Gameweek detail, Rules, Player profile history, Admin, Login and Link; the
  `…`/`· · ·` title placeholders became real bars.
- **`placeholderData: keepPreviousData`** on `['leaderboard']` and `['miniLeaderboard']` only,
  with `isPlaceholderData` dimming. Not global — a route-param query would show the wrong
  player's data. `['seasons']`/`['gameweeks']` get 5-minute `staleTime` instead.
- **Motion**: `pressable` on rows/tabs/toggles, `cta` on accent buttons, 140ms TabBar colour
  transition, `-webkit-tap-highlight-color: transparent`, and a `ScrollToTop` in `Shell`.
- **Bundle**: vendor `manualChunks` (284 KB app + 312 KB vendor), so a release only invalidates
  the app half. Route-level lazy loading deliberately rejected.

## 0.5.1 — 2026-08-28

Fixes the app hanging indefinitely on `Loading…` — ported from The Acca v0.9.1 (`useAuth` was identical in both apps).

- **`useAuth`**: `setLoading(false)` lived only in the `getSession()` success path, so a stalled
  auth Web Lock (`navigator.locks`, supabase-js 2.112.2) left the app rendering `Loading…`
  forever. Now has three independent exits: `onAuthStateChange` subscribed first so
  `INITIAL_SESSION` clears the gate, `.catch()` on rejection, and an 8s timeout.
- No schema change, no migration.

## 0.5.0 — 2026-08-27

Team logos are editable at runtime — ported from The Acca v0.9.0 (its
migrations `0025`–`0027` folded into one here, with the gotchas already fixed).

- **`milkybay.team_badges`** (`mb_0019`): admin-writable, player-readable
  override layer above the build-time crest maps. Resolution order is now
  `team_badges` → football-data `CRESTS` → `SDB_BADGES` → initials chip.
  `badge_url` null means “deliberately no logo”, which keeps a selection that
  isn't a club out of the admin's missing list. Stamped (`updated_at` /
  `updated_by` server-side) and audited like every other mutable table.
- **Admin → Team logos**: checks every W-acca selection ever picked against the
  crest maps and lists whatever is still on an initials chip, with pick counts.
  Per row: **FIND** (TheSportsDB search straight from the browser — the API
  sends `Access-Control-Allow-Origin: *`, so no proxy or edge function),
  **URL** (paste any https image link) and **SKIP** (not a club). Saved crests
  are live for every player on their next load; overrides can be changed or
  removed from the same panel. The panel only reads the picks table when the
  section is expanded.
- **`src/lib/sportsdb.ts`** + **`src/hooks/useTeamBadges.ts`**: client-side club
  search (TheSportsDB free key `123`) and a single shared react-query read of
  the override table — one request per session, not one per chip.
- Carried over from The Acca's fixes so MB never hits them: the column grant
  includes `team` (PostgREST's upsert writes the conflict column, so a
  `badge_url`-only grant fails `42501` on every re-save), and `milkybay.audit()`
  now falls back to a `team` key for `row_id` on text-keyed tables. Static
  `CRESTS` also gains `Monza` (5911) and `Deportivo la Coruna` (560).
- Verified against the live schema by replaying the client's exact statements:
  admin upsert/skip/delete all succeed and audit with the right actor, a
  non-admin player can read but is blocked from insert (grant) and update
  (policy).

## 0.4.0 — 2026-08-25

Pick entry and pick display upgrades, ported from The Acca where noted.

- **Tap-to-expand pick legs**: long selections (Random acca bet-builders
  especially) truncated with no way to read the full text. Legs with a game
  line or a selection over ~22 chars now show a small chevron and toggle
  open on tap — on the acca cards (This Week / gameweek detail) and in the
  player-profile pick history. Expanded view puts the game on its own muted
  line and wraps the selection in full; void/sole-loser chips stay visible
  in both states.
- **W acca team combobox** (ported from The Acca's `TeamCombobox`): the
  "team to win" field suggests clubs as you type — crest, name, and how
  often the group has picked them. Options = usage counts mined from
  `v_pick_scores` (W-kind, paged at 1,000 like The Acca — same PostgREST
  cap, same Supabase project) merged with a seeded `KNOWN_TEAMS` list from
  the crest tables, so search works from week one. Free text still always
  allowed — the dropdown is a shortcut, not a gate.
- **Club crests**: new `lib/teams.ts` (football-data.org crest ids) +
  `lib/badges.ts` (generated TheSportsDB URLs, copied from The Acca) and a
  `TeamBadge` component with initials-chip fallback. Badges show in the
  combobox and next to W acca picks on the cards.
- **Decimal odds stepper** replaces the free-text odds field on both accas:
  −/+ buttons in 0.05 steps (clamped at the per-acca minimum, W 1.50 /
  Random 1.70), decimal-only typing for exact odds. Odds state stays TEXT
  while typing so the decimal point survives re-renders (same trick as The
  Acca). Fractional entry is retired: `odds_display` is written as null
  (edits clear stale fractional displays; settled rows keep theirs), and
  prefill converts to decimal. `parseOdds`/`isFractional` stay in
  `format.ts` for display of historical rows.
- **Save semantics**: an acca is skipped when its selection is blank (odds
  are now prefilled, so the old "both fields empty" skip no longer worked);
  selections are trimmed before save.

## 0.3.2 — 2026-08-25

Fixes from a full security / usability / stale-data review.

- **Timezone**: `today` computed in `Europe/London` (`londonToday()` helper) — fixes an off-by-one in the 00:00–01:00 BST window in `fetchCurrentGameweek` and Standings.
- **`fetchCurrentGameweek`**: shows the just-played weekend Sun–Tue instead of jumping to next week's empty card.
- **Pick window**: EnterPick/ThisWeek derive "open" from the `window_opens`/`window_closes` timestamps, not just status — usable the moment it opens (Wed noon) rather than up to 5 minutes later when the cron flips the status. "Sat midnight" copy corrected to "Sat 23:59".
- **Resilience**: a failed players fetch no longer bounces a signed-in user to `/link` ("every name is claimed") — `RequireAuth` shows a retry screen; feedback submit surfaces errors; `useCountdown` clears on null.
- **`create_gameweek`** (migration `mb_0018`): friendly errors + Saturday guard instead of a raw `P0002`.
- **Security hardening** (migration `mb_0017`): `uk_ts` search_path pinned; `app_config`/`feedback` reads scoped to author/admin.
- **Fixes**: Pick button glow recoloured to Milky Bay blue (was The Acca's lime); dead `Card`/`dayMonth`/`longDate` removed.

## 0.3.1 — 2026-08-20

- **Saving a pick failed with `permission denied for table picks`** — the first
  real pick entry in the app's life (only mb_0007 seed rows existed until now).
  The client used a PostgREST upsert, which compiles to
  `insert ... on conflict (gameweek_id, player_id, acca_kind) do update set
  gameweek_id = excluded.gameweek_id, player_id = ..., acca_kind = ..., ...` —
  every payload column lands in the SET list, conflict target included.
  Postgres checks UPDATE privilege on every column in that SET list **at plan
  time**, even for a row that never conflicts, so the deliberately tight column
  grants from mb_0003 (`grant update (game, selection, odds, odds_display)`)
  rejected the statement outright with 42501. Reproduced in-database as
  `authenticated`, then verified fixed the same way.
- **Fix (mb_0016)**: picks now write through `milkybay.upsert_pick(...)`, a
  security-definer RPC, matching `settle_pick`/`lock_pick`. Same authorisation
  as the mb_0011 policies (anyone in the syndicate transcribes anyone's picks
  while the window's open; admins any time), same four mutable columns, and the
  stamp trigger still records who typed it in. Grants stay tight —
  `result`/`void_reason`/`is_no_pick`/`locked` and the `submitted_*` stamps are
  still un-writable from the client.
- **One write path**: the now-redundant `insert`/`update` grants and the
  `mb_picks_insert`/`mb_picks_update` policies are dropped, so a client can't
  route around the RPC's checks. Direct table inserts as `authenticated` now
  fail, as intended.
- Min odds (W 1.50 / Random 1.70) stay a UI warning, never a constraint — real
  chat picks must always transcribe.

## 0.3.0 — 2026-08-19

Emblem grammar: honours emblems redesigned from the shared design canvas (`JHH Acca/docs/Emblem Grammar.dc.html`).

- **Repetition retired** (`Honours.tsx`): one crown mark whose tier = seasons won and one spoon mark whose tier = last-place finishes, instead of a glyph per honour. Both lineages run the register sequence FLANK → BASE (chevrons; spoons point DOWN — demotion stripes) → CREST (rays / stink lines) → FRAME (ring; the spoon's breaks open at the base) → PLINTH (banner; the spoon's arrives torn). Tier 9+ = one more chevron per tier, unbounded. A 2-crown + half player went from 3 glyphs to 2; width worst case drops ~25%.
- **Designed halves**: half crown and half spoon are now a left-half-solid path + full outline at 55% opacity (per-mark `<defs>` gradients gone — also kills the duplicate-gradient-id risk when several halves rendered on one page).
- **The poo is drawn** (new `--color-poo #b1794f`): single evenodd path, eyes punched through the fill so the ground supplies the second tone; themeable, OS-consistent. The half state is a designed mark — **the Pat** (flattened, one eye) — replacing the emoji clipped via `overflow:hidden`. Same hover position (7px, absolute, top-0 inside the line box).
- **Sizing normalised**: all marks render at `height = size` (spoons no longer size+2), bottom-aligned, gap 0.3 × size. Crown path unchanged (same silhouette, recentred coordinates).

## 0.2.2 — 2026-08-19

- **Admin dropdown writes were no-ops**: the gameweek status, mini-league and
  feedback-status `<select>`s read `e.target.value` INSIDE the react-query
  `mutationFn`. By the time the mutation ran (a microtask later), React had
  re-rendered and snapped the controlled select back to its prop value, so the
  PATCH wrote the row's OLD value — a 200 that changed nothing (confirmed in
  the audit trail: every update had old = new). Fix: capture the value
  synchronously in the onChange handler before calling `mutate`. Rule going
  forward: never read from a React event object inside a deferred closure.

## 0.2.1 — 2026-08-19

- **💩 clipping fix**: names use `truncate` (overflow hidden), which cut off
  the poo floating above the text box. It now sits at `top-0` INSIDE the line
  box, resting on the letter's head with a slight overlap — verified fully
  inside the clip area with rows still 46px.
- **All Time includes history**: the score column folds in the recorded 24/25
  and 25/26 season totals (Harry 151.08 leads all-time); Win%, Avg and Miss
  stay picks-era (26/27 onwards) with a note saying so.
- **Custom range tab** on Standings: two date inputs → `leaderboard(range)`;
  26/27 onwards only (noted).
- **Gameweeks grouped**: "This season so far" (current + settled, newest
  first) above "Upcoming" (also descending).

## 0.2.0 — 2026-08-19

- **Season is 26/27** (renamed from 25/26 — the agreement doc was a year
  behind; dates unchanged).
- **First-class mini leagues** (migration `mb_0013`): `mini_leagues` table +
  `gameweeks.mini_league_id` + `mini_leaderboard(p_mini)` RPC. Admin creates
  mini leagues and assigns/unassigns gameweeks per row in Admin → Gameweeks;
  Standings → Mini tab shows the selected mini league's table. The agreement's
  "Jersey Weekend Mini League" is seeded with the first 6 gameweeks.
- **Past seasons imported** (`season_history`, user-supplied): full 24/25 and
  25/26 final tables shown in a new Standings → History tab. Honours updated:
  Tim gains the 25/26 crown (74.53), Luke the 25/26 spoon (62.12), and Sandy's
  22/23 spoon becomes a **half_wooden_spoon** (half season) — new award kind
  with a half-filled spoon emblem.
- **Admin-editable rules** (migration `mb_0014`): rules live in
  `rules_sections` (audited table — every edit records old/new wording, actor,
  IP, UA). Admin → Rules edits sections in place; the Rules page renders from
  the table, with History generated from honours + season_history.
- **Feedback queue** (migration `mb_0015`): submit from You → Feedback & ideas;
  admins triage (new/planned/done/dismissed) in Admin → Feedback. Audited.
- **💩 of shame**: players who have never won a season (no crown, no half
  crown — currently Sandy and Liam) get a tiny poo hovering over the first
  letter of their name, absolutely positioned so table rows don't grow.

## 0.1.1 — 2026-08-19

- **Full season calendar** (migration `mb_0012`): 34 gameweeks — the played
  Aug 15 opener plus every real Premier League 26/27 weekend (Sat 22 Aug 2026
  → Sat 29 May 2027), sourced from football-data.org. Eight blank weekends
  skipped (international breaks / FA Cup / winter break: 26 Sep, 3 Oct,
  14 Nov, 9 Jan, 13 Feb, 6 Mar, 27 Mar, 3 Apr). Season `end_date` extended to
  2027-05-31 — PL matchday 38 is Sun 30 May, later than the agreement's
  guessed 24 May. PL dates beyond ~matchday 9 are placeholder Saturdays; if a
  whole round ever moves weekends, adjust via Admin (create / skip).
- **Anyone can enter anyone's picks** (migration `mb_0011`, group decision):
  the own-picks-only policy is replaced — any linked member can enter/edit any
  member's picks while the window is open (admins any time). `submitted_by`
  still stamps who transcribed it, and the Enter Picks player picker now shows
  for everyone.

## 0.1.0 — 2026-08-19

First release. "Milky Bay": weekly two-acca tracker for the Milky Bay Betting
Syndicate (Harry, Luke, Tim, Sandy, Liam), built on The Acca's architecture.

**Infrastructure**
- Same Supabase project as The Acca, fully isolated in the `milkybay` Postgres
  schema (migrations `mb_0001`–`mb_0010`). PostgREST exposure via in-database
  config (`pgrst.db_schemas`).
- **Shared logins**: auth.users is project-scoped, so one account works in
  both apps (same `@players.jhh-acca.app` alias domain). New `link_player` RPC
  lets an existing Acca user claim their Milky Bay name with the group code.
- Shared-auth guard both ways: `admin_unlink_player` (both schemas — JHH
  migration `0022`) only deletes the auth user when the *other* app no longer
  references it.
- Window sweeper on pg_cron (`mb-gw-tick`, every 5 min): opens/closes entry
  windows, sweeps −1 no-pick rows for 48h after close.
- RLS: reads need a claimed player; picks are own-row while the window is
  open (admins any time — they transcribe from the chat); `result`/`void`/
  `locked` un-writable via the API; full audit trail with IP + UA.

**Rules engine (v_pick_scores)**
- Two picks per player per week: W acca (min 1.50) + Random acca (min 1.70,
  game + free-text bet-builder). Fractional odds accepted ("4/5" → 1.80,
  original kept for display).
- Win = decimal odds capped at 2.50. Sole loser of an acca = −1 × odds,
  uncapped (group-confirmed). No pick = −1 per missed acca. Voids score 0
  with no knock-ons and don't count toward the sole-loser test.
- A loss stays unscored until the whole acca settles (sole-loser is
  undecidable mid-settlement); wins/no-picks/voids score immediately.
- Mini league = the same leaderboard over the season's first 6 gameweeks.

**App**
- This Week (both acca cards + week points), Standings (Season / Mini League /
  All Time), Gameweeks + detail, player profiles with pick history, the
  Season 25/26 agreement as a Rules page, full Admin (gameweeks, settle
  W/L/PP/INV, accounts with both-apps warnings, adjustments, join code, audit).
- Honours: crown per season won, half-crown for the 22/23 half season, wooden
  spoon per last place — seeded history (22/23 Luke½/Sandy🥄, 23/24 Tim/Liam🥄,
  24/25 Harry/Luke🥄) shown next to names everywhere.
- Week 1 (Sat 15 Aug) seeded from the real results and validated against
  hand-computed scores: Tim 4.10 · Harry 3.36 · Sandy 1.72 · Liam 1.61 ·
  Luke 0.00 (migration `mb_0009` gate).
