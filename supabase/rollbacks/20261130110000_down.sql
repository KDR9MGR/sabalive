-- Down script for supabase/migrations/20261130110000_featured_viewer_boost.sql
-- Applied BY HAND only. Takes the "lift" off featured lives and puts the viewer-count trigger back exactly as it was (20260926093000): the 30-second job, the trigger, the three
-- new functions, the settings table and live_streams.featured_boost go. Every live's shown count is first put back to its real audience (shown - lift), so nothing is left inflated.
-- Featured ORDER (featured_rank) is not touched: the panel keeps working, apps with the featured order keep listing featured lives first, older apps go back to sorting by viewers.
-- Also the way out when the next bundle and a forced update make the lift unnecessary.
begin;
set local lock_timeout = '5s';

do $outer$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') and exists (select 1 from cron.job where jobname = 'featured-viewer-boost') then
    perform cron.unschedule('featured-viewer-boost');
  end if;
end;
$outer$;

drop trigger if exists live_streams_featured_boost on public.live_streams;
drop function if exists public.featured_boost_on_rank_change();

-- the viewer-count trigger as it was before: real audience only (20260926093000_quiet_heartbeat_churn.sql)
create or replace function public.recompute_live_stream_viewer_count()
returns trigger language plpgsql security definer set search_path = public
as $$
declare
  v_stream_id uuid := coalesce(new.live_stream_id, old.live_stream_id);
  v_count integer;
begin
  select count(*) into v_count from public.live_stream_viewers
    where live_stream_id = v_stream_id and left_at is null;
  update public.live_streams
  set viewer_count = v_count
  where id = v_stream_id and viewer_count is distinct from v_count;
  return null;
end;
$$;

-- every shown count back to the real audience, then the column goes (only if it is still there: the script can be run twice)
do $outer$
begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'live_streams' and column_name = 'featured_boost') then
    update public.live_streams set viewer_count = greatest(viewer_count - featured_boost, 0), featured_boost = 0 where featured_boost <> 0;
    alter table public.live_streams drop column featured_boost;
  end if;
end;
$outer$;

drop function if exists public.refresh_featured_viewer_boosts();
drop function if exists public.admin_set_featured_boost(boolean, integer);
drop table if exists public.featured_boost_settings;

commit;
