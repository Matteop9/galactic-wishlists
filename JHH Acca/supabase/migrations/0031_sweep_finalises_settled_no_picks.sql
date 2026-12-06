-- 0031 — the no-pick sweep also finalises a no-pick an admin settled by hand
--
-- A "no pick" recorded before the close is a pending N/A row at placeholder
-- odds; insert_no_picks gives it the sheet convention at close (team-average
-- odds that week, result 0, locked). Its update branch only matched rows with
-- `result is null`, so a pending no-pick the admin had already tapped to L kept
-- its placeholder odds for good. With the window now running to Wednesday
-- (0030) settlement almost always comes first — it happened within minutes on
-- the reopened 5 Dec week (Will, N/A at a stale 1.69).
--
-- The branch now also takes N/A rows that have a result but were never locked.
-- Finalised rows are locked, so it stays idempotent, and admin_edit_pick's
-- no-picks (written locked) are left alone. The sweep still only ever runs in
-- the 48h after a window closes, never against historical weeks.

create or replace function insert_no_picks(p_gw uuid)
returns void
language plpgsql security definer set search_path = public as
$$
begin
  update picks pk
     set odds = sub.o, result = 0, locked = true
    from (
      select gp.player_id, coalesce(team_avg.v, gw_avg.v, 1.50) as o
      from gw_participants(p_gw) gp
      left join lateral (
        select round(avg(pk2.odds), 2) as v
        from picks pk2
        join gw_participants(p_gw) gp2 on gp2.player_id = pk2.player_id
        where pk2.gameweek_id = p_gw and pk2.method <> 'N/A'
          and gp2.team_name = gp.team_name
      ) team_avg on true
      left join lateral (
        select round(avg(pk2.odds), 2) as v
        from picks pk2
        where pk2.gameweek_id = p_gw and pk2.method <> 'N/A'
      ) gw_avg on true
    ) sub
   where pk.gameweek_id = p_gw and pk.player_id = sub.player_id
     and pk.method = 'N/A' and (pk.result is null or not pk.locked);

  insert into picks (gameweek_id, player_id, method, team, second_team, odds, result, locked)
  select p_gw, gp.player_id, 'N/A', 'N/A', null,
         coalesce(team_avg.v, gw_avg.v, 1.50), 0, true
  from gw_participants(p_gw) gp
  left join lateral (
    select round(avg(pk.odds), 2) as v
    from picks pk
    join gw_participants(p_gw) gp2 on gp2.player_id = pk.player_id
    where pk.gameweek_id = p_gw and pk.method <> 'N/A'
      and gp2.team_name = gp.team_name
  ) team_avg on true
  left join lateral (
    select round(avg(pk.odds), 2) as v
    from picks pk
    where pk.gameweek_id = p_gw and pk.method <> 'N/A'
  ) gw_avg on true
  where not exists (
    select 1 from picks x where x.gameweek_id = p_gw and x.player_id = gp.player_id
  )
  on conflict (gameweek_id, player_id) do nothing;
end
$$;
