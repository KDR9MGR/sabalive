-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/staff_live_audio_rollback_test.sql
-- Proves supabase/rollbacks/20261130100000_down.sql: admin_start_live_v2 is gone, admin_start_live (video) still works, an audio live that was started from the panel is still an
-- ordinary live row that the stale-live job ends, and running the script twice is harmless. Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'master@x'),
  ('a1000000-0000-0000-0000-000000000001', 'host1@x'),
  ('a2000000-0000-0000-0000-000000000002', 'host2@x');
insert into public.staff_roles (user_id, role) values ('b1000000-0000-0000-0000-000000000001', 'admin');
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
create temp table audio_live as select public.admin_start_live_v2('a1000000-0000-0000-0000-000000000001', 'before the rollback', 'audio') as id;
create temp table r (n serial, check_name text, ok boolean);

insert into r(check_name, ok) select '0 before the rollback: admin_start_live_v2 and admin_start_live exist',
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = 'admin_start_live_v2') = 1
  and (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = 'admin_start_live') = 1;

\i supabase/rollbacks/20261130100000_down.sql

insert into r(check_name, ok) select '1 admin_start_live_v2 is gone and admin_start_live is still there',
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = 'admin_start_live_v2') = 0
  and (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = 'admin_start_live') = 1;
insert into r(check_name, ok) select '2 the audio live that was started from the panel is still an ordinary running audio row',
  (select count(*) from public.live_streams where id = (select id from audio_live) and status = 'live' and mode = 'audio' and seat_count = 8) = 1;
create temp table video_live as select public.admin_start_live('a2000000-0000-0000-0000-000000000002', 'old function still works') as id;
insert into r(check_name, ok) select '3 admin_start_live still starts a video live',
  (select mode from public.live_streams where id = (select id from video_live)) = 'video';
update public.live_streams set last_heartbeat_at = now() - interval '5 minutes' where id = (select id from audio_live);
select public.end_stale_live_streams();
insert into r(check_name, ok) select '4 the stale-live job still ends the leftover audio live once its beat is old',
  (select status from public.live_streams where id = (select id from audio_live)) = 'ended';

\i supabase/rollbacks/20261130100000_down.sql
insert into r(check_name, ok) select '5 running the down script a second time changes nothing and raises nothing',
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = 'admin_start_live_v2') = 0;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
