-- Leader games, the PANEL side (owner, 2026-11-20: "the new game we setup, do the panel thing for this as well as we done for the past 2 games with on and off switch"):
-- the Games page lists the Leader games (they are read with the staff policy of 20261117110000) and hides / shows them in the app, like the Tulasi and SUD lists.
--
--   admin_set_leader_games_hidden(ids, hidden)   Master and above. Hides or shows games in the app (leader_games.hidden). Returns how many rows changed. The list sync
--                                                (scripts/staging/leader_sync_games.sh) never touches `hidden`, so a Sync does not undo it.
--
-- The ON / OFF switch needs no database change: it is app_config.feature_flags.leader_games_enabled (20261116100000), set from the panel's Release controls.
-- Additive only: one new function. Nothing the Play app uses is touched.
-- Rollback: supabase/rollbacks/20261120100000_down.sql
set lock_timeout = '5s';

create or replace function public.admin_set_leader_games_hidden(p_ids integer[], p_hidden boolean)
returns integer
language plpgsql security definer set search_path = public
as $$
declare
  v_n integer;
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Not allowed';
  end if;
  update public.leader_games
     set hidden = coalesce(p_hidden, false), updated_at = now()
   where id = any (coalesce(p_ids, '{}')) and hidden is distinct from coalesce(p_hidden, false);
  get diagnostics v_n = row_count;
  if v_n > 0 then
    insert into public.audit_logs (actor_id, action, target, severity)
      values (auth.uid(), case when coalesce(p_hidden, false) then 'leader_games.hidden' else 'leader_games.shown' end, v_n || ' game(s): ' || array_to_string(p_ids, ','), 'info');
  end if;
  return v_n;
end;
$$;
revoke execute on function public.admin_set_leader_games_hidden(integer[], boolean) from public, anon;
grant execute on function public.admin_set_leader_games_hidden(integer[], boolean) to authenticated;

reset lock_timeout;
