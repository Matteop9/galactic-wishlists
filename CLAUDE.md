# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Each project lives in its own subfolder. Standalone HTML/JS tools — no build process, no dependencies.

### Personal (public exposure fine, any tech stack)
- **`galactic-wishlist/`** — Batch-adds items to 6 Galactic Tycoons game wishlists via API, driven by `config.json`
- **`GT plan/`** — Galactic Tycoons knowledge base + tools (untracked; `API_Key.txt` is the Extended API key, never commit it). **`GT plan/refill/`** = "GT Refill", live at gt-refill.vercel.app: one-button base resupply that reproduces the game's Resupply tab (consumables from the API rate, inputs from in-game production orders + live task timings, netted; fills every base to equal days of cover within warehouse space / ship loads) and writes planet wishlists via `additems` deltas. Single static `index.html`, no build. Deploy: `vercel deploy --prod` from the subfolder.
- **`us-trip/`** — Interactive US road trip planner (Sept 2025) — Leaflet map, day-by-day navigation, animated character marker
- **`wobbl/`** — Jelly business landing page: brand showcase, product range, collab pitching, events. Dark chrome aesthetic. Single-file, no dependencies.
- **`altar/`** — Wedding services site for Maddie & Sophie. Services: nannies, gel nails, photography, hair + wobbl favours crossover. Basket + enquiry checkout, Supabase order submission (anon insert). Dark editorial aesthetic. LocalStorage prefix `altar_`. Stack: Supabase CDN + Google Fonts (Playfair Display, Inter, Nunito).
- **`rent-finder/`** — London rental tracker: saved searches + new-listing email alerts. Sources individual listings via Apify scrapers (Rightmove + Zoopla) because no clean rental-listings API exists. Stack: Next.js 16 (App Router) + Supabase (Postgres + magic-link auth) + Apify REST API + Vercel Cron + Resend. Pluggable `RentalSource` adapter; "new" = unseen `(search, portal, external_id)`.
- **`lms/`** — Last Man Standing football survivor game (freemium, web-now/iOS-later). Organiser creates a league, picks competitions + house rules (lives, draws, missed-pick, all-out), players pick one team per game week to win; no team re-use; last survivor wins. Stack: Next.js 16 (App Router) + Supabase (Postgres + RLS + magic-link) + api.football-data.org + Vercel Cron. All rules live on the `leagues` row. Settlement engine in `src/lib/rules.ts`; `/api/cron/settle` locks + resolves rounds. Freemium = 1 free league per owner per year.
- **`Chelsea-Tracker/`** — Chelsea Supporters Club ticket application tracker, live at chelsea-tracker.vercel.app. No logins (person picker), per-game interest levels, apply-email drafting from template, outcome + 8-game-limit tracking, in-app deadline editing. Stack: Next.js 16 (App Router) + Vercel Blob (versioned single-JSON-document store — writes create new timestamped blobs because Blob overwrites are eventually consistent). Members are seeded via the live API, never committed (public repo).
- **`JHH Acca/`** — "The Acca": 12-man two-team (VDL v JHP) weekly accumulator tracker, live at jhh-acca.vercel.app. Replaces `Odds.xlsx` — 1,287 historical picks imported and validated to 4dp against the workbook (never re-import without re-running `scripts/checks.sql`). Stack: Vite + React + TS + Tailwind v4 + Supabase (Postgres does EVERYTHING: scoring views/functions, RLS incl. teammate pick entry + un-writable `result` column, audit trail w/ IP+UA, pg_cron window sweeper, pg_net live-score poller + OpenRouter pick-matching with tokens in Vault — no edge functions). App entry window Thu 18:00 → the Wednesday after 23:59 UK (chat deadline stays Fri 8 PM); a week stays `open` until every participant's pick is in and settled or the window closes — status is decided only by `reconcile_gameweek_status` (migration `0030`), never hand-rolled. Sweep double (6/6; 2/2 for test pairs) applied at scoring time only, market odds never mutated. Test-kind seasons are structurally invisible to real stats. ⚠️ `football-data key.txt` + `Open Router Key.txt` gitignored — never commit (public repo). Deploy: `vercel deploy --prod` from the subfolder.
- **`Milky Bay/`** — Weekly two-acca tracker for a second friend group (Harry, Luke, Tim, Sandy, Liam), forked from `JHH Acca/`. **Same Supabase project as The Acca**, isolated in the `milkybay` Postgres schema (migrations `mb_00xx`); PostgREST exposure is the in-database `pgrst.db_schemas` role setting — if you ever edit "Exposed schemas" in the dashboard, run `alter role authenticator reset pgrst.db_schemas` first. **Logins shared with The Acca** (same `@players.jhh-acca.app` alias domain; `link_player` RPC claims a Milky Bay name for an existing Acca login; unlink in either app guarded — JHH migration `0022`; password resets affect both apps). Rules: two picks/player/week (W acca min 1.50 + Random acca min 1.70 bet-builder, fractional odds accepted), win = odds capped 2.50, sole-loser penalty −1×odds uncapped, no-pick −1. Season named **26/27** (gameweeks match real PL 26/27 weekends). Mini leagues are first-class (admin creates + assigns GWs per row; "Jersey Weekend" = first 6 seeded). Rules are admin-editable in-app (`rules_sections`, audited). Honours seeded 22/23→25/26 (crowns / half-crown / spoons / half-spoon) + full 24/25 & 25/26 tables in `season_history`; never-won-a-season players wear a tiny 💩 over their name (half poo for a half-season-only winner). Feedback queue: submit on You, triage in Admin. Results: ANY member marks any pick won/lost from the cards (`settle_pick`, `mb_0020`) from window open until 7 days after close; voids, no-pick rows and older weeks stay admin-only. No teams, no live scores, no LLM. Deadlines social (Thu 8pm chat); app window Wed noon → the Wednesday after the weekend at noon (`mb_0021`; it meets the next week's opening, never overlaps), pg_cron `mb-gw-tick` sweeps no-picks at the close; `upsert_pick` over a no-pick row replaces the penalty with a real pending pick. Stack: Vite + React + TS + Tailwind v4; same env vars as JHH. Deploy: `vercel deploy --prod` from the subfolder.
- **`LeaguePredictor/`** — "Spot On": predict-the-final-table game with mates, live at spot-on-liart.vercel.app. Predict the complete final table + top scorer per competition before the season; 1 pt per position off, −5 for calling the top scorer, lowest wins. Leagues with invite codes; picks hidden until a lock deadline, then live leaderboard. Stack: Next.js 16 (App Router) + Vercel Blob **private** store (versioned-doc pattern, reads need `Authorization: Bearer BLOB_READ_WRITE_TOKEN`) + api.football-data.org (cached in-store: standings 15 min / scorers + fixtures 1 h / teams 7 d — free tier is 10 req/min, never call per page view; ⚠️ some competitions return junk datetime strings as match `status`, so fixture filtering deny-lists dead states + checks `score.winner`). Hand-rolled auth (bcryptjs + jose JWT cookie). Pure engines, both unit-tested: scoring `src/lib/scoring.ts` (golden-tested against the original Excel) + cheering logic `src/lib/rooting.ts`. Post-lock pages: the grid `/leagues/[id]/table` (tabs: everyone's picks board / vs the actual table) and `/leagues/[id]/fixtures` (who-to-cheer-for guide + "the room"). ⚠️ `Key.txt` + `Standings.xlsx` contain the API token and are gitignored — never commit them (public repo). Deploy: **push to main** — the Vercel project is git-connected with Root Directory `LeaguePredictor` and a `vercel.json` ignoreCommand that skips builds when a push doesn't touch this folder; `vercel deploy --prod` from the subfolder NO LONGER works with a Root Directory set. Authed local smoke test: `node scripts/smoke.mjs <leagueId>` against `next dev`.

- **`FlatMatch/`** — "Flat Swipe": two people swipe left/right on 1,325 London flat listings (embedded in `index.html`), Matches tab shows flats both liked. LIVE at flat-swipe.vercel.app; rooms via `?room=CODE` (auto-generated + copy button on the join screen). **Same Supabase project as The Acca**, isolated in the `flatswipe` schema (`swipes` table keyed `(room, user_key)`, anon RLS, Realtime + 20 s poll fallback); exposed via the in-database `pgrst.db_schemas` role setting like `milkybay`/`tenpins`. Single static file, no build; publishable key hardcoded (public by design). Deploy: `vercel --prod` from the subfolder.

- **`skydex/`** — "SkyDex": verified plane-spotting logbook, live at sky-dex.com + iOS App Store (bundle `com.skydex.mobile`). Photograph an aircraft you can actually see; server verifies GPS + compass + pitch against live ADS-B; the catch becomes a rarity-graded collectible card. Books, feed + comments, leaderboards, community photo review, user blocking. Stack: Next.js 16 (App Router) + Supabase (Postgres + RLS + Apple/Google OAuth, EU/London) + ADS-B providers (adsb.lol/adsb.fi/airplanes.live) + FR24 API + Capacitor 8 hosted-mode iOS shell (Codemagic CI at repo-root `codemagic.yaml`) + Vercel. Release runbook in `skydex/AGENTS.md` (manual `npx vercel --prod` deploys, migrations via Supabase MCP); App Store review pack in `skydex/APP_REVIEW.md`.

- **`FitnessTracker/`** — "Coach": agentic gym/cardio/weight tracker, Vercel project `fitness-coach`. One chat thread is the whole app: AI SDK 7 `ToolLoopAgent` (Claude Sonnet 5.5 via Vercel AI Gateway, Haiku 5.5 for in-workout turns; `ANTHROPIC_API_KEY` bypasses the gateway) with ~30 Zod tools; every write goes through a tool; tool results render as cards. Coach OWNS the programme (Nippard-style PPL A/B, abs last, 3 lifts + 3 cardio/wk) — builds it at onboarding, edits it at the Sunday weekly review (cron), explains via `programme_changes`. Gym-floor fast path: `src/lib/quickparse.ts` logs "60x10 @1"/"same"/"+2.5" with no model call. Weight = Renpho → Apple Health → Health Auto Export → `/api/ingest/hae` (header `x-hae-token`); trend = gap-aware EWMA α0.1. Stack: Next.js 16 (Cache Components — request-time pages must `await connection()`) + Neon Postgres (Vercel Marketplace) + Drizzle (`npm run db:push`, `db:seed`) + Recharts + passcode auth (`PASSCODE_HASH` is `b64:`-wrapped bcrypt so dotenv `$` expansion can't mangle it). Pure logic in `src/lib/{training,trend,stats,quickparse,hae}.ts` is unit-tested (`npm test`). Deploy: `vercel deploy --prod` from the subfolder.

- **`Grass/`** — "Grass AI": faithful engine for the card game Grass (Jeff London) + trained players. `Co-Work Handoff/` holds the plan and rulebook; `grass-ai/` is a NESTED git repo (ignored by this monorepo, no remote) with the Python engine, PettingZoo env, neuroevolution trainer, IS-MCTS search player and analysis. RULES.md there is the single source of truth (house rules signed off by hand-play). Python 3.12 lives inside the project at `grass-ai/.python/`; run via `.venv\Scripts\python.exe`. Read `grass-ai/CHANGELOG.md` and the memory note before touching it.

### Work (keep private, target enterprise stack)
- **`alteryx-documenter/`** — Parses Alteryx workflow XML files and generates plain-text documentation
- **`task-tracker/`** — Task tracking tool, live at matteop9.github.io/task-tracker
- **`hubspot-task-creator/`** — Extracts tasks from Teams transcripts via Claude, interactive review/edit with knowledge base, sends to HubSpot. Stack: Supabase (auth + PostgreSQL) + Claude Haiku + HubSpot Tasks API

> **Convention:** Every new project gets its own subfolder here. All new projects must be classified as personal or work.

## Running Locally

HTML files with `fetch()` calls must be served over HTTP (not `file://`):

```bash
python -m http.server 8000
# or
npx http-server
```

## Architecture

### galactic-wishlist/galactic-wishlist.html + config.json

`config.json` is the single source of truth — it contains the bearer token, all 6 wishlist API endpoints, and item lists. The HTML loads this file at runtime (with `?v=Date.now()` cache-busting) and auto-generates the UI from it.

Request flow: user clicks "Run All" → `runAll()` marks all rows as loading → `Promise.allSettled()` fires all 6 POST requests in parallel → per-row status updates as each settles.

The canvas animation (stars, shooting stars, supernovas, nebulas) sits behind the UI via `pointer-events: none`.

### alteryx-documenter/alteryx-documenter.html

Self-contained XML parser and doc generator:

1. User uploads `.yxmd`/`.yxwz`/`.yxmc` file
2. `walkNodes()` recursively traverses XML, building a tool registry with parent/child relationships
3. `extractDetail()` handles 20+ tool-specific configurations (Join, Filter, Formula, Summarize, etc.)
4. `buildExecutiveSummary()` + per-tool sections produce the formatted output text

### hubspot-task-creator/index.html

Single-file app. No build process. Supabase JS loaded via CDN.

Flow: login → paste/upload transcript → Claude extracts tasks (owner, description, company, due) → knowledge base corrections auto-applied (highlighted amber) → user reviews/edits inline → send to HubSpot Tasks API → corrections learned and saved back to Supabase.

**Supabase tables:** `owner_map`, `name_corrections`, `sessions`, `tasks`. Schema in `schema.sql`.

**All keys** (Supabase URL/key, Anthropic key, HubSpot token) stored in browser `localStorage` with prefix `htc_`. No secrets in the repo.

**Transcript formats supported:** Teams WebVTT (`.vtt`), Fireflies tab-separated (`.txt`), plain text.

**HubSpot:** Uses CRM v3 Tasks API (`POST /crm/v3/objects/tasks`). Designed to add company/contact/deal associations later without restructuring.

## config.json Schema (galactic-wishlist)

```json
{
  "last_updated": "<ISO datetime>",
  "bearer_token": "Bearer <token>",
  "requests": [
    { "name": "<wishlist name>", "url": "<API endpoint>", "items": [{ "id": <int>, "am": <int> }] }
  ]
}
```

When updating `config.json`, always update `last_updated` to the current datetime.

## Changelog

Keep `CHANGELOG.md` updated with every meaningful change. Commit messages for config updates follow the pattern: `Update config — YYYY-MM-DD HH:MM:SS`.
