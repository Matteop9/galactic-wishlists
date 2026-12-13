-- mb_0021 — app entry stays open until the Wednesday after; a pick can replace a no-pick
--
-- Same change The Acca got a week earlier (JHH 0030). 12 Dec 2026: Tim's two
-- picks were made in the chat but never transcribed, so the Saturday-midnight
-- sweep wrote two -1 no-picks. An admin then tried to reopen the week by hand
-- (unlock, un-settle, status -> 'scheduled' -> 'open') and tick_gameweeks shut
-- it again within two minutes, because window_closes was still in the past.
--
-- The chat deadline is unchanged (Thursday 8pm, rules §1). Only the app's
-- transcription window moves:
--
-- 1. Windows close on the Wednesday after the weekend at 12:00 UK
--    (gw_date + 4) — the same instant the next week's window opens, so two
--    weeks are never open at once, and the last moment the client still shows
--    that weekend as the current gameweek. No-picks are swept then.
--    mb_0020 already keeps an incomplete card 'open' while members mark
--    results, so settling early does not shut anyone out.
-- 2. upsert_pick: a pick written over a no-pick row replaces the penalty. It
--    used to change the wording and leave is_no_pick (and result 0 / locked)
--    in place, so the row still scored -1 and the cards still showed "No
--    pick" — there was no way, even for an admin, to turn a swept no-pick into
--    the real pick. Now the row becomes an ordinary pending pick, and a
--    'settled' week drops back to awaiting results. Who may write is
--    unchanged: admins any time, members only while the window is open and
--    only over an unsettled, unlocked row — so a swept (settled, locked)
--    no-pick is still an admin call.
-- 3. settle_pick: un-marking a result in a complete, fully marked week sent it
--    to 'closed' even with the window open. The client judges the window by
--    timestamps, so it offered an entry form the database then refused. While
--    the window is open the week now goes back to 'open' instead.
--
-- Unchanged: window_open(), insert_no_picks, tick_gameweeks and its 48h sweep
-- grace (now Wed noon -> Fri noon), and the members' 7-days-after-close limit
-- for marking results — which, measured from the later close, now runs to the
-- Wednesday after next at noon. src/lib/settle.ts uses the same sum, so the
-- cards and the database still agree.
--
-- The 12 Dec 2026 week itself was reopened by hand the same day (Tim's two
-- no-pick rows deleted, window_closes -> Wed 16 Dec 12:00, status 'open');
-- that one-off is data, not part of this migration.

-- 1) new gameweeks close Wednesday 12:00 UK ------------------------------------

create or replace function milkybay.create_gameweek(p_date date, p_season uuid default null)
returns uuid
language plpgsql security definer set search_path = milkybay as
$$
declare sid uuid; gid uuid;
begin
  if not is_admin() then raise exception 'Admins only'; end if;
  if extract(isodow from p_date) <> 6 then
    raise exception 'Gameweeks start on a Saturday — % is a %', p_date, to_char(p_date, 'FMDay');
  end if;
  if p_season is not null then
    sid := p_season;
  else
    select id into sid from seasons
     where p_date between start_date and end_date
     order by start_date limit 1;
    if sid is null then
      raise exception 'No season covers % — add or extend a season first', p_date;
    end if;
  end if;
  insert into gameweeks (season_id, gw_date, window_opens, window_closes)
  values (sid, p_date, uk_ts(p_date - 3, '12:00'), uk_ts(p_date + 4, '12:00'))
  returning id into gid;
  return gid;
end
$$;

-- 2) move every not-yet-open window to the new Wednesday close -----------------

update milkybay.gameweeks set window_closes = milkybay.uk_ts(gw_date + 4, '12:00')
 where status = 'scheduled';

-- 3) upsert_pick: a pick replaces a no-pick ------------------------------------

create or replace function milkybay.upsert_pick(
  p_gameweek uuid,
  p_player uuid,
  p_kind text,
  p_selection text,
  p_odds numeric,
  p_game text default null,
  p_odds_display text default null
)
returns uuid
language plpgsql security definer set search_path = milkybay as
$$
declare
  pid uuid;
  v_was_no_pick boolean;
begin
  if not is_player() then
    raise exception 'Not a Milky Bay player';
  end if;
  if not (is_admin() or window_open(p_gameweek)) then
    raise exception 'The pick window for that gameweek is closed';
  end if;
  if p_kind not in ('W', 'random') then
    raise exception 'Bad acca kind %', p_kind;
  end if;
  if coalesce(trim(p_selection), '') = '' then
    raise exception 'A selection is required';
  end if;
  if p_odds is null or p_odds < 1.0 then
    raise exception 'Odds must be 1.0 or better';
  end if;
  if not exists (select 1 from players where id = p_player and plays) then
    raise exception 'Not a playing Milky Bay member';
  end if;

  select is_no_pick into v_was_no_pick from picks
   where gameweek_id = p_gameweek and player_id = p_player and acca_kind = p_kind;

  insert into picks (gameweek_id, player_id, acca_kind, game, selection, odds, odds_display)
  values (p_gameweek, p_player, p_kind, nullif(trim(p_game), ''),
          trim(p_selection), p_odds, nullif(trim(p_odds_display), ''))
  on conflict (gameweek_id, player_id, acca_kind) do update
    set game = excluded.game,
        selection = excluded.selection,
        odds = excluded.odds,
        odds_display = excluded.odds_display,
        -- Over a no-pick this is the real pick arriving late: drop the penalty
        -- marker and its settled/locked state. A real pick keeps its result.
        is_no_pick = false,
        result = case when picks.is_no_pick then null else picks.result end,
        void_reason = case when picks.is_no_pick then null else picks.void_reason end,
        locked = case when picks.is_no_pick then false else picks.locked end
    where is_admin() or (picks.result is null and not picks.locked)
  returning id into pid;

  if pid is null then
    raise exception 'That pick is already settled or locked';
  end if;

  -- The no-pick it replaced counted as settled; the week now has a pick
  -- awaiting its result again.
  if coalesce(v_was_no_pick, false) then
    update gameweeks
       set status = case when now() < window_closes then 'open' else 'closed' end
     where id = p_gameweek and status = 'settled';
  end if;

  return pid;
end
$$;

-- 4) settle_pick: an un-marked result reopens a week whose window is open ------

create or replace function milkybay.settle_pick(p_pick uuid, p_result smallint, p_void_reason text default null)
returns void
language plpgsql security definer set search_path = milkybay as
$$
declare
  pk milkybay.picks%rowtype;
  v_admin boolean;
begin
  if not is_player() then raise exception 'Not a Milky Bay player'; end if;
  v_admin := is_admin();

  if p_result is not null and p_result not in (0, 1) then
    raise exception 'Result must be 0, 1 or null';
  end if;
  if p_void_reason is not null then
    if p_void_reason not in ('invalid', 'postponed') then
      raise exception 'Void reason must be invalid or postponed';
    end if;
    if p_result is distinct from 0::smallint then
      raise exception 'Void picks score 0 — settle with result 0';
    end if;
  end if;

  select * into pk from picks where id = p_pick for update;
  if not found then raise exception 'Pick not found'; end if;

  if not v_admin then
    if p_void_reason is not null then
      raise exception 'Only an admin can void a pick';
    end if;
    if pk.is_no_pick then
      raise exception 'Only an admin can change a no-pick penalty';
    end if;
    if pk.void_reason is not null then
      raise exception 'That pick was voided; only an admin can change it';
    end if;
    -- By TIMESTAMP, not status (same reasoning as window_open): a late cron
    -- sweep must not open or shut this early.
    if not exists (
      select 1 from gameweeks g
      where g.id = pk.gameweek_id
        and g.status <> 'skipped'
        and now() >= g.window_opens
        and now() < g.window_closes + interval '7 days'
    ) then
      raise exception 'Results for that gameweek are closed; ask an admin';
    end if;
  end if;

  update picks set result = p_result, void_reason = p_void_reason where id = p_pick;

  if exists (select 1 from picks where gameweek_id = pk.gameweek_id and result is null) then
    -- Something is awaiting a result again. With the window still open that is
    -- an open week (the client judges by timestamps and offers the entry
    -- form); after it, 'closed' as before.
    update gameweeks
       set status = case when now() < window_closes then 'open' else 'closed' end
     where id = pk.gameweek_id and status = 'settled';
  else
    -- Everything entered has a result. Before mb_0020 that always flipped the
    -- week to 'settled' — harmless while admins settled in one batch after the
    -- weekend, but members now mark Friday-night and Saturday-lunchtime results
    -- as they happen, and 'settled' shuts window_open() for anyone who hasn't
    -- got their picks in yet. So while the pick window is still open, only
    -- settle a COMPLETE card (every playing member has both accas in); an
    -- incomplete one stays 'open' and tick_gameweeks settles it after the
    -- no-pick sweep.
    update gameweeks g set status = 'settled'
     where g.id = pk.gameweek_id
       and g.status in ('open', 'closed')
       and (
         now() >= g.window_closes
         or not exists (
           select 1
           from players pl
           cross join (values ('W'), ('random')) k(kind)
           where pl.plays
             and not exists (
               select 1 from picks x
               where x.gameweek_id = g.id and x.player_id = pl.id and x.acca_kind = k.kind
             )
         )
       );
  end if;
end
$$;
