-- Featured lives stay on top of the live list in EVERY app build, also the ones that cannot read the featured order (owner, 2026-11-30: "option 2 on prod").
-- Apps older than the next bundle sort the list by live_streams.viewer_count (most watched first). They do not know live_streams.featured_rank (20261129100000), so featuring a live
-- changed nothing there. Until a build with the featured order is everywhere, a featured RUNNING live is shown with its real audience PLUS a "lift" that puts it just above the most
-- watched live that is not featured, in the order set in the panel (rank 1 on top). The lift is stored apart (live_streams.featured_boost), so the real number is always
-- viewer_count - featured_boost, and the panel's Go Live page shows it.
--
--   * live_streams.featured_boost       the lift (0 = none). Apps cannot write it (column grants); it is read like any column.
--   * recompute_live_stream_viewer_count()   the trigger that keeps viewer_count right on every join / leave now writes real count + lift (a running live only). Still writes nothing
--                                       when the number is unchanged (20260926093000: no needless Realtime events).
--   * refresh_featured_viewer_boosts()  works the lift out: nothing for a live that ended or is not featured any more; then walking the featured lives from the lowest priority to the top,
--                                       each one shows at least one more than everything below it (and than the top live that is not featured). Only writes what changed. Runs
--                                       when a featured order changes (trigger below) and every 30 seconds (pg_cron), because the most watched live changes as people come and go.
--   * live_streams_featured_boost       after a featured_rank change, runs the refresh at once so the panel's click shows in the apps within seconds.
-- A SETTING in the panel (Go Live -> Lives right now): "Lift featured lives for older apps" On / Off, and a MINIMUM shown (owner, 2026-11-30: "fake view count to 200"). The lowest featured live is shown as at
-- least that many (the ones above it one more each, so the order stays strict); 0 means "just above the most watched live" only. Starts On with 200. Off removes every lift at once. Table
-- featured_boost_settings (one row, staff read it, only admin_set_featured_boost writes it: Master / Super Admin, minimum 0 to 1000).
-- TEMPORARY by design: when every app build reads featured_rank (next bundle + forced update), the down script (supabase/rollbacks/20261130110000_down.sql) takes the lift away
-- and puts the plain trigger back: nothing else depends on it.
-- Side effect, on purpose: a featured live's card and its room show the lifted number to everybody (it is the only thing an old app sorts by). The staff dashboard's total of
-- viewers (system-ops) also counts the lift while lives are featured.
--
-- ADDS one column with a constant default (no table rewrite), one small table, three functions, one trigger and one job; CHANGES the body of one existing trigger function (same name, same
-- arguments, same return type: an app never calls it). live_streams is busy: lock_timeout makes the ALTER give up instead of queueing every heartbeat behind it, and the
-- migration can simply be run again.
set local lock_timeout = '5s';

alter table public.live_streams add column if not exists featured_boost integer not null default 0;

create table if not exists public.featured_boost_settings (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default true,
  minimum_shown integer not null default 0 check (minimum_shown between 0 and 1000),
  updated_at timestamptz not null default now(),
  updated_by uuid
);
alter table public.featured_boost_settings enable row level security;
drop policy if exists "Master and Super Admin read the featured lift settings" on public.featured_boost_settings;
create policy "Master and Super Admin read the featured lift settings"
  on public.featured_boost_settings for select using (public.is_admin_or_above());
-- written only by admin_set_featured_boost below
revoke all on public.featured_boost_settings from anon, authenticated;
grant select on public.featured_boost_settings to authenticated;
insert into public.featured_boost_settings (singleton, enabled, minimum_shown) values (true, true, 200) on conflict (singleton) do nothing;

-- ---------------------------------------------------------------------------------------------------------------------------------------------
-- The viewer-count trigger: real audience + the lift of a featured running live.
create or replace function public.recompute_live_stream_viewer_count()
returns trigger language plpgsql security definer set search_path = public
as $$
declare
  v_stream_id uuid := coalesce(new.live_stream_id, old.live_stream_id);
  v_count integer;
  v_boost integer;
begin
  select count(*) into v_count from public.live_stream_viewers
    where live_stream_id = v_stream_id and left_at is null;
  select case when s.status = 'live' then s.featured_boost else 0 end into v_boost
    from public.live_streams s where s.id = v_stream_id;
  v_count := v_count + coalesce(v_boost, 0);
  update public.live_streams
  set viewer_count = v_count
  where id = v_stream_id and viewer_count is distinct from v_count;
  return null;
end;
$$;

-- ---------------------------------------------------------------------------------------------------------------------------------------------
-- Works the lift out for every live. Returns how many lives it changed. Safe to run any time and as often as you like (a run that finds nothing to change writes nothing).
create or replace function public.refresh_featured_viewer_boosts()
returns integer
language plpgsql security definer set search_path = public
as $$
declare
  v_level integer;
  v_enabled boolean;
  v_min integer;
  v_changed integer := 0;
  v_n integer;
  v_real integer;
  v_shown integer;
  v_boost integer;
  r record;
begin
  -- one run at a time (the 30-second job and a click in the panel can meet)
  perform pg_advisory_xact_lock(hashtext('refresh_featured_viewer_boosts'));

  -- the setting (no row = On with no minimum: the plain lift)
  select enabled, minimum_shown into v_enabled, v_min from public.featured_boost_settings where singleton;
  v_enabled := coalesce(v_enabled, true);
  v_min := coalesce(v_min, 0);

  -- 1. a live that ended, or is not featured any more (or the lift is switched Off), keeps no lift: its shown count goes back to the real one
  update public.live_streams
     set viewer_count = greatest(viewer_count - featured_boost, 0), featured_boost = 0
   where featured_boost <> 0 and (status <> 'live' or featured_rank is null or not v_enabled);
  get diagnostics v_n = row_count;
  v_changed := v_changed + v_n;
  if not v_enabled then
    return v_changed;
  end if;

  -- 2. the count to beat: the most watched running live that is not featured, or one below the minimum, whichever is more
  select coalesce(max(s.viewer_count), 0) into v_level
    from public.live_streams s
   where s.status = 'live' and s.featured_rank is null;
  v_level := greatest(v_level, v_min - 1);

  -- 3. from the lowest priority to the top: each featured live shows at least one more than everything below it
  for r in
    select s.id, s.featured_boost, s.viewer_count
      from public.live_streams s
     where s.status = 'live' and s.featured_rank is not null
     order by s.featured_rank desc, s.id desc
  loop
    select count(*) into v_real from public.live_stream_viewers where live_stream_id = r.id and left_at is null;
    v_shown := greatest(v_real, v_level + 1);
    v_boost := v_shown - v_real;
    if r.featured_boost <> v_boost or r.viewer_count <> v_shown then
      update public.live_streams set featured_boost = v_boost, viewer_count = v_shown where id = r.id;
      v_changed := v_changed + 1;
    end if;
    v_level := v_shown;
  end loop;

  return v_changed;
end;
$$;
-- run by the database itself (the job and the trigger below); nobody calls it from an app or the panel
revoke execute on function public.refresh_featured_viewer_boosts() from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------------------------------------
-- The panel's switch and minimum. Master / Super Admin only; refreshes the lifts at once.
create or replace function public.admin_set_featured_boost(p_enabled boolean, p_minimum integer)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can change this';
  end if;
  if p_enabled is null then
    raise exception 'Choose On or Off';
  end if;
  if p_minimum is null or p_minimum < 0 or p_minimum > 1000 then
    raise exception 'The minimum is a number from 0 to 1000';
  end if;
  insert into public.featured_boost_settings (singleton, enabled, minimum_shown, updated_at, updated_by)
  values (true, p_enabled, p_minimum, now(), auth.uid())
  on conflict (singleton) do update
    set enabled = excluded.enabled, minimum_shown = excluded.minimum_shown, updated_at = now(), updated_by = auth.uid();
  perform public.refresh_featured_viewer_boosts();
end;
$$;
revoke execute on function public.admin_set_featured_boost(boolean, integer) from public, anon;
grant execute on function public.admin_set_featured_boost(boolean, integer) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------------------------------------
-- A change of the featured order (admin_set_live_featured is the only writer) refreshes the lift in the same moment.
create or replace function public.featured_boost_on_rank_change()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  perform public.refresh_featured_viewer_boosts();
  return null;
end;
$$;
revoke execute on function public.featured_boost_on_rank_change() from public, anon, authenticated;

drop trigger if exists live_streams_featured_boost on public.live_streams;
create trigger live_streams_featured_boost
  after update of featured_rank on public.live_streams
  for each statement execute function public.featured_boost_on_rank_change();

-- ---------------------------------------------------------------------------------------------------------------------------------------------
-- Every 30 seconds (the most watched live not featured changes as people join and leave). Same pg_cron shape as pk-forfeit-sweep.
do $outer$
begin
  if not exists (select 1 from cron.job where jobname = 'featured-viewer-boost') then
    perform cron.schedule('featured-viewer-boost', '30 seconds', $sql$select public.refresh_featured_viewer_boosts()$sql$);
  end if;
end;
$outer$;

-- Lives that are featured already (before this migration) are lifted now, not at the first 30-second run.
select public.refresh_featured_viewer_boosts();
