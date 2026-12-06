-- 0030 — app entry stays open until Wednesday 23:59 UK
--
-- 5 Dec 2026: four players had picked in the group chat but never transcribed
-- them, and were swept to no-picks at Saturday midnight. Worse, the window had
-- really shut at 21:50 — settling the eight picks that were in flipped the week
-- to 'settled', and both window_open() and the client treat anything but
-- 'scheduled'/'open' as closed.
--
-- The group-chat deadline is unchanged (Friday 8 PM, rules §1). Only the app's
-- transcription window moves:
--
-- 1. Windows close on the Wednesday after the weekend (gw_date + 4, 23:59 UK),
--    the last moment the client still treats that weekend as the current
--    gameweek (fetchCurrentGameweek's four-day look-back). The next window
--    opens Thursday 18:00, so two weeks are never open at once.
-- 2. reconcile_gameweek_status() replaces the three hand-copied "settled or
--    closed?" tails (settle_pick, admin_upsert_pick, admin_edit_pick). While
--    the window is open a week only becomes 'settled' when every participant
--    has a pick AND all of them are settled; otherwise it stays 'open', so
--    settling on Saturday night no longer locks out whoever hasn't entered
--    yet. An admin's manual early 'closed' is left alone.
-- 3. tick_gameweeks reconciles after the no-pick sweep, so a week whose last
--    open items were no-picks ends 'settled' instead of sitting on 'closed'.
-- 4. admin_edit_pick's "window is still open" guard moves to Saturday 23:59
--    (or the window close if that is earlier): corrections must not wait until
--    Wednesday. A corrected pick is locked, so players can't overwrite it.
--
-- Unchanged: window_open(), the picks RLS policies (settled or locked picks
-- stay closed to players), insert_no_picks, and the 48h sweep grace — it just
-- starts from the later close. No-picks therefore land on Wednesday night.
--
-- The 5 Dec 2026 week itself was reopened by hand the same day (window_closes
-- -> Wed 9 Dec 23:59, status 'open', the four swept N/A rows un-settled and
-- unlocked); that one-off is data, not part of this migration.

-- 1) one place decides a gameweek's status ------------------------------------

create or replace function reconcile_gameweek_status(p_gw uuid)
returns void
language plpgsql security definer set search_path = public as
$$
declare
  g gameweeks;
  v_window_open boolean;
  v_unsettled boolean;
  v_missing boolean;
  v_target text;
begin
  select * into g from gameweeks where id = p_gw;
  if not found or g.status in ('scheduled', 'skipped') then return; end if;

  v_window_open := now() < g.window_closes;
  v_unsettled := exists (select 1 from picks where gameweek_id = p_gw and result is null);
  -- Someone still to enter only matters while they still can; after the close
  -- the sweeper fills the gaps with no-picks.
  v_missing := v_window_open and exists (
    select 1 from gw_participants(p_gw) gp
    where not exists (select 1 from picks x
                       where x.gameweek_id = p_gw and x.player_id = gp.player_id));

  if not v_unsettled and not v_missing then
    v_target := 'settled';
  elsif v_window_open and g.status <> 'closed' then
    v_target := 'open';
  else
    v_target := 'closed';
  end if;

  update gameweeks set status = v_target where id = p_gw and status <> v_target;
end
$$;

-- Internal only: called from the security-definer functions below and by cron.
revoke execute on function reconcile_gameweek_status(uuid) from public, anon, authenticated;

-- 2) settle_pick ---------------------------------------------------------------

create or replace function settle_pick(p_pick uuid, p_result smallint, p_void_reason text default null)
returns void
language plpgsql security definer set search_path = public as
$$
declare gw uuid;
begin
  if not is_admin() then raise exception 'Admins only'; end if;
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
  update picks set result = p_result, void_reason = p_void_reason
   where id = p_pick returning gameweek_id into gw;
  if gw is null then raise exception 'Pick not found'; end if;
  perform reconcile_gameweek_status(gw);
end
$$;

-- 3) admin_upsert_pick (0029) — same body, shared status tail ------------------

create or replace function admin_upsert_pick(
  p_gw uuid,
  p_player uuid,
  p_method text,
  p_team text,
  p_second_team text,
  p_odds numeric
)
returns uuid
language plpgsql security definer set search_path = public as
$$
declare
  g gameweeks%rowtype;
  pid uuid;
begin
  if not is_admin() then raise exception 'Admins only'; end if;

  select * into g from gameweeks where id = p_gw;
  if g.id is null then raise exception 'Gameweek not found'; end if;
  if g.status = 'skipped' then raise exception 'Gameweek is skipped'; end if;

  if not exists (select 1 from gw_participants(p_gw) where player_id = p_player) then
    raise exception 'Player is not taking part in this gameweek';
  end if;

  if p_method not in ('Win', 'BTTS', 'N/A') then
    raise exception 'Method must be Win, BTTS or N/A';
  end if;
  if p_method = 'N/A' then
    p_team := 'N/A';
    p_second_team := null;
    p_odds := coalesce(p_odds, 1.5);
  else
    p_team := nullif(btrim(p_team), '');
    p_second_team := nullif(btrim(p_second_team), '');
    if p_team is null then raise exception 'Selection is required'; end if;
    if p_method = 'BTTS' and p_second_team is null then
      raise exception 'BTTS picks need a second team';
    end if;
    if p_method = 'Win' then p_second_team := null; end if;
    if p_odds is null or p_odds < 1.5 then raise exception 'Odds must be at least 1.50'; end if;
  end if;

  insert into picks (gameweek_id, player_id, method, team, second_team, odds)
  values (p_gw, p_player, p_method, p_team, p_second_team, round(p_odds, 2))
  on conflict (gameweek_id, player_id) do update
    set method       = excluded.method,
        team         = excluded.team,
        second_team  = excluded.second_team,
        odds         = excluded.odds,
        result       = null,
        void_reason  = null,
        locked       = false,
        -- a different selection invalidates the fixture match; same selection keeps it
        fixture_id   = case when (picks.method, picks.team, picks.second_team)
                                 is distinct from (excluded.method, excluded.team, excluded.second_team)
                            then null else picks.fixture_id end,
        fixture_side = case when (picks.method, picks.team, picks.second_team)
                                 is distinct from (excluded.method, excluded.team, excluded.second_team)
                            then null else picks.fixture_side end,
        match_confidence = case when (picks.method, picks.team, picks.second_team)
                                     is distinct from (excluded.method, excluded.team, excluded.second_team)
                                then null else picks.match_confidence end
  returning id into pid;

  -- A late no-pick after close takes the sheet convention immediately rather
  -- than waiting on (or missing) the sweeper's 48h grace window.
  if p_method = 'N/A' and now() >= g.window_closes then
    perform insert_no_picks(p_gw);
  end if;

  perform reconcile_gameweek_status(p_gw);

  return pid;
end
$$;

-- 4) admin_edit_pick (0028) — guard at Saturday 23:59, shared status tail ------

create or replace function admin_edit_pick(
  p_gw uuid,
  p_player uuid,
  p_method text,
  p_team text,
  p_second_team text,
  p_odds numeric,
  p_result smallint,
  p_void_reason text default null
) returns uuid
language plpgsql security definer set search_path = public as
$$
declare
  g gameweeks;
  prev picks;
  pid uuid;
  v_team text := nullif(btrim(p_team), '');
  v_second text := nullif(btrim(p_second_team), '');
  v_odds numeric := round(p_odds, 2);
  v_result smallint := p_result;
  v_void text := p_void_reason;
  v_relink boolean;
begin
  if not is_admin() then raise exception 'Admins only'; end if;

  select * into g from gameweeks where id = p_gw;
  if not found then raise exception 'Gameweek not found'; end if;
  if g.status in ('scheduled', 'skipped') then
    raise exception 'This gameweek is %', g.status;
  end if;
  -- Corrections open at Saturday 23:59 even though late entry now runs on to
  -- Wednesday; before that it is still the players' window.
  if now() < least(g.window_closes, uk_ts(g.gw_date, '23:59')) then
    raise exception 'Saturday isn''t over yet — use Enter Pick';
  end if;

  select * into prev from picks where gameweek_id = p_gw and player_id = p_player;
  if prev.id is null
     and not exists (select 1 from gw_participants(p_gw) where player_id = p_player) then
    raise exception 'That player isn''t in this gameweek';
  end if;

  if p_method is null or p_method not in ('Win', 'BTTS', 'N/A') then
    raise exception 'Method must be Win, BTTS or N/A';
  end if;

  if p_method = 'N/A' then
    v_team := 'N/A';
    v_second := null;
    v_result := 0;
    v_void := null;
    -- Same odds convention as insert_no_picks: the team's average that week,
    -- else the gameweek's, else 1.50. This player's own row is excluded — it
    -- may still hold the real pick being replaced.
    select coalesce(
             (select round(avg(pk.odds), 2)
                from picks pk
                join gw_participants(p_gw) gp on gp.player_id = pk.player_id
               where pk.gameweek_id = p_gw and pk.method <> 'N/A'
                 and pk.player_id <> p_player
                 and gp.team_name = (select team_name from gw_participants(p_gw)
                                      where player_id = p_player limit 1)),
             (select round(avg(pk.odds), 2)
                from picks pk
               where pk.gameweek_id = p_gw and pk.method <> 'N/A'
                 and pk.player_id <> p_player),
             1.50)
      into v_odds;
  else
    if v_team is null then raise exception 'Pick a team'; end if;
    if p_method = 'BTTS' and v_second is null then
      raise exception 'BTTS needs a second team';
    end if;
    if p_method = 'Win' then v_second := null; end if;
    if v_odds is null or v_odds < 1.0 then
      raise exception 'Odds must be at least 1.00';
    end if;
    if v_result is not null and v_result not in (0, 1) then
      raise exception 'Result must be 0, 1 or null';
    end if;
    if v_void is not null then
      if v_void not in ('invalid', 'postponed') then
        raise exception 'Void reason must be invalid or postponed';
      end if;
      if v_result is distinct from 0::smallint then
        raise exception 'Void picks score 0 — settle with result 0';
      end if;
    end if;
  end if;

  v_relink := prev.id is null
    or (prev.method, prev.team, prev.second_team)
       is distinct from (p_method, v_team, v_second);

  insert into picks (gameweek_id, player_id, method, team, second_team, odds,
                     result, void_reason, locked)
  values (p_gw, p_player, p_method, v_team, v_second, v_odds,
          v_result, v_void, true)
  on conflict (gameweek_id, player_id) do update
     set method = excluded.method,
         team = excluded.team,
         second_team = excluded.second_team,
         odds = excluded.odds,
         result = excluded.result,
         void_reason = excluded.void_reason,
         locked = true,
         fixture_id = case when v_relink then null else picks.fixture_id end,
         fixture_side = case when v_relink then null else picks.fixture_side end,
         match_confidence = case when v_relink then null else picks.match_confidence end
  returning id into pid;

  if v_relink then
    delete from match_suggestions where pick_id = pid;
  end if;

  perform reconcile_gameweek_status(p_gw);

  return pid;
end
$$;

-- 5) tick_gameweeks: reconcile after the sweep ---------------------------------

create or replace function tick_gameweeks()
returns void
language plpgsql security definer set search_path = public as
$$
declare gw record;
begin
  update gameweeks set status = 'open'
   where status = 'scheduled'
     and now() >= window_opens
     and now() < window_closes;

  update gameweeks set status = 'closed'
   where status = 'open'
     and now() >= window_closes;

  -- insert_no_picks is idempotent; re-running inside the 48h grace window is
  -- cheap and covers weeks the admin settled before the window closed. The
  -- reconcile settles a week whose only open items were those no-picks.
  for gw in
    select id from gameweeks
    where now() >= window_closes
      and now() < window_closes + interval '48 hours'
      and status in ('closed', 'settled')
  loop
    perform insert_no_picks(gw.id);
    perform reconcile_gameweek_status(gw.id);
  end loop;
end
$$;

-- 6) new gameweeks close Wednesday 23:59 UK -------------------------------------

create or replace function create_gameweek(p_date date, p_season uuid default null)
returns uuid
language plpgsql security definer set search_path = public as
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
     where kind <> 'test' and p_date between start_date and end_date
     order by start_date limit 1;
    if sid is null then
      raise exception 'No season covers % — add or extend a season first', p_date;
    end if;
  end if;
  insert into gameweeks (season_id, gw_date, window_opens, window_closes)
  values (sid, p_date, uk_ts(p_date - 2, '18:00'), uk_ts(p_date + 4, '23:59'))
  returning id into gid;
  return gid;
end
$$;

-- 7) move every not-yet-open window to the new Wednesday close -----------------

update gameweeks set window_closes = uk_ts(gw_date + 4, '23:59')
 where status = 'scheduled';
