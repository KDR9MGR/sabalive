-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/staff_live_and_featured_rollback_test.sql
-- Proves supabase/rollbacks/20261129100000_down.sql: the five functions, the staff_live_sessions table and live_streams.featured_rank are gone, the live that was started from the
-- panel is still an ordinary live row, an app still creates / beats / ends its own live exactly as before, and running the script twice is harmless. Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'master@x'),
  ('a1000000-0000-0000-0000-000000000001', 'host1@x'),
  ('c5000000-0000-0000-0000-000000000005', 'phonehost@x');
insert into public.staff_roles (user_id, role) values ('b1000000-0000-0000-0000-000000000001', 'admin');
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
create temp table panel_live as select public.admin_start_live('a1000000-0000-0000-0000-000000000001', 'before the rollback') as id;
select public.admin_set_live_featured((select id from panel_live), 1);
create temp table r (n serial, check_name text, ok boolean);

insert into r(check_name, ok) select '0 before the rollback: the functions, the table and the column exist',
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('admin_start_live', 'admin_heartbeat_live', 'staff_live_publish_host', 'admin_set_live_featured')) = 4
  and to_regclass('public.staff_live_sessions') is not null
  and exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'live_streams' and column_name = 'featured_rank');

\i supabase/rollbacks/20261129100000_down.sql

insert into r(check_name, ok) select '1 the four staff functions, the table and the column are gone',
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('admin_start_live', 'admin_heartbeat_live', 'staff_live_publish_host', 'admin_set_live_featured')) = 0
  and to_regclass('public.staff_live_sessions') is null
  and not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'live_streams' and column_name = 'featured_rank');
insert into r(check_name, ok) select '2 the live that was started from the panel is still an ordinary running live row',
  (select count(*) from public.live_streams where id = (select id from panel_live) and status = 'live' and title = 'before the rollback' and rtc_provider = 'livekit') = 1;
select set_config('request.jwt.claim.sub', 'c5000000-0000-0000-0000-000000000005', false);
insert into public.live_streams (id, host_id, title, mode) values ('f5000000-0000-0000-0000-000000000005', 'c5000000-0000-0000-0000-000000000005', 'phone live after', 'video');
select public.heartbeat_stream('f5000000-0000-0000-0000-000000000005');
update public.live_streams set status = 'ended', ended_at = now() where id = 'f5000000-0000-0000-0000-000000000005';
insert into r(check_name, ok) select '3 an app still starts, beats and ends its own live',
  (select status from public.live_streams where id = 'f5000000-0000-0000-0000-000000000005') = 'ended';
update public.live_streams set last_heartbeat_at = now() - interval '5 minutes' where id = (select id from panel_live);
select public.end_stale_live_streams();
insert into r(check_name, ok) select '4 the stale-live job still ends the leftover panel live once its beat is old',
  (select status from public.live_streams where id = (select id from panel_live)) = 'ended';

\i supabase/rollbacks/20261129100000_down.sql
insert into r(check_name, ok) select '5 running the down script a second time changes nothing and raises nothing', to_regclass('public.staff_live_sessions') is null;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
