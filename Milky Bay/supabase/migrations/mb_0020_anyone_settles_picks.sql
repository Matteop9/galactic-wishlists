-- Group decision (2026-12-02): anyone in the syndicate can mark a pick won or
-- lost, the same way anyone can transcribe a pick (mb_0011). Until now
-- settle_pick was admin-only, which made three admins the bottleneck for every
-- result. The audit trigger (mb_0008) already records WHO changed each pick.
--
-- What a member (non-admin) can do:
--   * set a real pick to won (1), lost (0) or back to pending (null)
--   * only from the moment the pick window opens until 7 days after it closes
--     (i.e. until the following Saturday night) — older weeks are history, and
--     a stray tap there would silently move the season table
-- What stays admin-only:
--   * voiding (postponed / invalid) and un-voiding — that's a rules call (§9)
--   * no-pick rows — they are the -1 penalty marker, not a result
--   * anything outside the 7-day window, and skipped gameweeks
--
-- Signature and grants are unchanged (create or replace keeps the ACL from
-- mb_0003), so the client RPC call is the same one the Admin page already uses.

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
    update gameweeks set status = 'closed'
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

-- Window sweeper: unchanged except for the last statement in the loop. A card
-- that was fully marked before the window closed but was missing someone's
-- picks is held 'open' by settle_pick above; once the sweep has added the
-- no-pick rows (result 0) nothing is pending any more, so settle it here —
-- otherwise it would sit on 'closed' until someone re-marked a pick.
create or replace function milkybay.tick_gameweeks()
returns void
language plpgsql security definer set search_path = milkybay as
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

  for gw in
    select id from gameweeks
    where now() >= window_closes
      and now() < window_closes + interval '48 hours'
      and status in ('closed', 'settled')
  loop
    perform insert_no_picks(gw.id);

    update gameweeks g set status = 'settled'
     where g.id = gw.id
       and g.status = 'closed'
       and exists (select 1 from picks p where p.gameweek_id = g.id and not p.is_no_pick)
       and not exists (select 1 from picks p where p.gameweek_id = g.id and p.result is null);
  end loop;
end
$$;
