-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/staff_live_and_featured_test.sql
-- Proves 20261129100000 (Master panel: Go live as a host, and Featured lives): only a Master / Super Admin can start a live for a host account, the live is an ordinary
-- row every app can read (video, MS cloud, the host's uid equals the app's own liveKitUidOf), the account that goes live must be allowed to (not a ghost, not staff, not
-- banned, not already live), the record of who started it is staff-only, heartbeats / publish checks / featuring work only for staff and only on the right lives, an app
-- user cannot write the featured order, and an app that creates a live the old way is untouched. Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'master@x'),
  ('b3000000-0000-0000-0000-000000000003', 'super@x'),
  ('b4000000-0000-0000-0000-000000000004', 'mgr@x'),
  ('b2000000-0000-0000-0000-000000000002', 'host3@x'),
  ('00000000-0000-0000-0000-000000000000', 'zero@x'),
  ('a1000000-0000-0000-0000-000000000001', 'host1@x'),
  ('c2000000-0000-0000-0000-000000000002', 'host2@x'),
  ('c3000000-0000-0000-0000-000000000003', 'ghost@x'),
  ('c4000000-0000-0000-0000-000000000004', 'banned@x'),
  ('c5000000-0000-0000-0000-000000000005', 'phonehost@x'),
  ('d1000000-0000-0000-0000-000000000001', 'plain@x');
update public.profiles set is_ghost = true where id = 'c3000000-0000-0000-0000-000000000003';
insert into public.agencies (id, name) values ('a0000000-0000-0000-0000-00000000000a', 'Agency A');
insert into public.staff_roles (user_id, role, agency_id) values
  ('b1000000-0000-0000-0000-000000000001', 'admin', null),
  ('b3000000-0000-0000-0000-000000000003', 'super_admin', null),
  ('b4000000-0000-0000-0000-000000000004', 'agency_manager', 'a0000000-0000-0000-0000-00000000000a');
insert into public.user_bans (user_id, kind, reason) values ('c4000000-0000-0000-0000-000000000004', 'account', 'test');

create temp table r (n serial, check_name text, ok boolean);
grant all on r to authenticated, anon;
grant usage on sequence r_n_seq to authenticated, anon;
create function pg_temp.as_user(u text) returns void language sql as $$ select set_config('request.jwt.claim.sub', u, false) $$;
create function pg_temp.refused(sql text) returns boolean language plpgsql as $$ begin execute sql; return false; exception when others then return true; end $$;
-- the message of the error a statement raises ('' when it does not)
create function pg_temp.err(sql text) returns text language plpgsql as $$ begin execute sql; return ''; exception when others then return sqlerrm; end $$;

-- a phone-started live (the old way), by a plain app user, for the "an app is untouched" checks
select pg_temp.as_user('c5000000-0000-0000-0000-000000000005');
insert into public.live_streams (id, host_id, title, mode) values ('f5000000-0000-0000-0000-000000000005', 'c5000000-0000-0000-0000-000000000005', 'phone live', 'video');

-- 1 who may start: a plain user and an agency manager are refused, a Master and a Super Admin are not
select pg_temp.as_user('d1000000-0000-0000-0000-000000000001');
create temp table e1 as select pg_temp.err($q$select public.admin_start_live('a1000000-0000-0000-0000-000000000001', 'x')$q$) as m;
select pg_temp.as_user('b4000000-0000-0000-0000-000000000004');
create temp table e2 as select pg_temp.err($q$select public.admin_start_live('a1000000-0000-0000-0000-000000000001', 'x')$q$) as m;
insert into r(check_name, ok) select '1 a plain user and an agency manager cannot start a live for someone',
  (select m from e1) like 'Only a Master or Super Admin%' and (select m from e2) like 'Only a Master or Super Admin%';

-- 2 a Master starts a live for host1: an ordinary row an app can read
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
create temp table s as select public.admin_start_live('a1000000-0000-0000-0000-000000000001', '  Welcome night  ') as id;
insert into r(check_name, ok) select '2 the live is a running video live on MS cloud (livekit), title trimmed, category as the app uses',
  (select count(*) from public.live_streams l join s on s.id = l.id
    where l.host_id = 'a1000000-0000-0000-0000-000000000001' and l.status = 'live' and l.mode = 'video' and l.rtc_provider = 'livekit'
      and l.title = 'Welcome night' and l.category = 'Chatting' and l.featured_rank is null) = 1;

-- 3 the host's uid is what the app works out itself (vectors from test/rtc_provider_test.dart: liveKitUidOf)
insert into r(check_name, ok) select '3 host_agora_uid equals the app''s liveKitUidOf of the host account',
  (select host_agora_uid from public.live_streams where id = (select id from s)) = 2009257832;
select pg_temp.as_user('b3000000-0000-0000-0000-000000000003');
create temp table s2 as select public.admin_start_live('c2000000-0000-0000-0000-000000000002', 'Super live') as id;
insert into r(check_name, ok) select '4 a Super Admin can start one too (host_agora_uid of another account is a different number)',
  (select host_agora_uid from public.live_streams where id = (select id from s2)) is not null
  and (select host_agora_uid from public.live_streams where id = (select id from s2)) <> 2009257832;
-- the other numbers the app's own test publishes (test/rtc_provider_test.dart): an id starting b2.. and the all-zero id
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
create temp table s3 as select public.admin_start_live('b2000000-0000-0000-0000-000000000002', 'vector b2') as id;
create temp table s4 as select public.admin_start_live('00000000-0000-0000-0000-000000000000', 'vector zero') as id;
insert into r(check_name, ok) select '5 the uid loop gives the app''s other published numbers (b2.. = 4254212883, all zeros = 3192360657)',
  (select host_agora_uid from public.live_streams where id = (select id from s3)) = 4254212883
  and (select host_agora_uid from public.live_streams where id = (select id from s4)) = 3192360657;
update public.live_streams set status = 'ended', ended_at = now() where id in ((select id from s3), (select id from s4));

-- 6 refusals: a ghost, a staff account, a banned account, an account already live (a phone live and a panel live), a missing host, no title, a title over 80
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
create temp table ref as select
  pg_temp.err($q$select public.admin_start_live('c3000000-0000-0000-0000-000000000003', 'x')$q$) as ghost,
  pg_temp.err($q$select public.admin_start_live('b4000000-0000-0000-0000-000000000004', 'x')$q$) as staff,
  pg_temp.err($q$select public.admin_start_live('c4000000-0000-0000-0000-000000000004', 'x')$q$) as banned,
  pg_temp.err($q$select public.admin_start_live('a1000000-0000-0000-0000-000000000001', 'x')$q$) as live_panel,
  pg_temp.err($q$select public.admin_start_live('c5000000-0000-0000-0000-000000000005', 'x')$q$) as live_phone,
  pg_temp.err($q$select public.admin_start_live(null, 'x')$q$) as nohost,
  pg_temp.err($q$select public.admin_start_live('99999999-0000-0000-0000-000000000099', 'x')$q$) as nosuch,
  pg_temp.err($q$select public.admin_start_live('d1000000-0000-0000-0000-000000000001', '   ')$q$) as notitle,
  pg_temp.err($q$select public.admin_start_live('d1000000-0000-0000-0000-000000000001', repeat('a', 81))$q$) as longtitle;
insert into r(check_name, ok) select '6 a ghost, a staff account, a banned account, an account already live, no host, no title and a too long title are all refused',
  ghost like 'A monitoring%' and staff like 'A staff account%' and banned <> '' and live_panel like 'This account is already live' and live_phone like 'This account is already live'
  and nohost like 'Choose the host%' and nosuch like 'Choose the host%' and notitle like 'Give the live a title%' and longtitle like 'Give the live a title%'
from ref;
insert into r(check_name, ok) select '7 a refused start leaves no live behind',
  (select count(*) from public.live_streams) = 5 and (select count(*) from public.staff_live_sessions) = 4;

-- 8 the record of who started it: staff read it, an app user sees nothing and cannot write it
insert into r(check_name, ok) select '8 staff_live_sessions names who started each live',
  (select started_by from public.staff_live_sessions where stream_id = (select id from s)) = 'b1000000-0000-0000-0000-000000000001'
  and (select started_by from public.staff_live_sessions where stream_id = (select id from s2)) = 'b3000000-0000-0000-0000-000000000003';
set role authenticated;
select pg_temp.as_user('d1000000-0000-0000-0000-000000000001');
insert into r(check_name, ok) select '9 an app user reads no row of staff_live_sessions and cannot write one',
  (select count(*) from public.staff_live_sessions) = 0
  and pg_temp.refused($q$insert into public.staff_live_sessions (stream_id, started_by) values ('f5000000-0000-0000-0000-000000000005', 'd1000000-0000-0000-0000-000000000001')$q$)
  and pg_temp.refused($q$delete from public.staff_live_sessions$q$);
-- the app user cannot write the featured order straight into the table either (column grants), nor call the staff functions
insert into r(check_name, ok) select '10 an app user cannot write featured_rank, cannot call the staff functions',
  pg_temp.refused($q$update public.live_streams set featured_rank = 1 where id = 'f5000000-0000-0000-0000-000000000005'$q$)
  and pg_temp.err($q$select public.admin_set_live_featured('f5000000-0000-0000-0000-000000000005', 1)$q$) like 'Only a Master%'
  and pg_temp.err($q$select public.admin_heartbeat_live('f5000000-0000-0000-0000-000000000005')$q$) like 'Only a Master%'
  and pg_temp.err($q$select public.staff_live_publish_host('f5000000-0000-0000-0000-000000000005')$q$) like 'Only a Master%';
-- the owner of a live can still end it (the app's own endStream) and a host can still beat its own heartbeat
select pg_temp.as_user('c5000000-0000-0000-0000-000000000005');
insert into r(check_name, ok) select '11 an app host still beats and renames its own live the old way (featured_rank stays empty)',
  (select featured_rank from public.live_streams where id = 'f5000000-0000-0000-0000-000000000005') is null
  and pg_temp.err($q$select public.heartbeat_stream('f5000000-0000-0000-0000-000000000005')$q$) = ''
  and pg_temp.err($q$update public.live_streams set title = 'renamed by its host' where id = 'f5000000-0000-0000-0000-000000000005'$q$) = '';
reset role;

-- 12 heartbeat: moves a panel live's beat, leaves a phone live alone, and a live that ended is not revived
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
update public.live_streams set last_heartbeat_at = now() - interval '80 seconds' where id in ((select id from s), 'f5000000-0000-0000-0000-000000000005');
select public.admin_heartbeat_live((select id from s));
select public.admin_heartbeat_live('f5000000-0000-0000-0000-000000000005');
insert into r(check_name, ok) select '12 admin_heartbeat_live refreshes a panel live only (a phone live is not the panel''s to keep alive)',
  (select last_heartbeat_at from public.live_streams where id = (select id from s)) > now() - interval '5 seconds'
  and (select last_heartbeat_at from public.live_streams where id = 'f5000000-0000-0000-0000-000000000005') < now() - interval '70 seconds';

-- 13 which host the panel may broadcast as: only a running, panel-started live
insert into r(check_name, ok) select '13 staff_live_publish_host answers for a running panel live, refuses a phone live, a missing live and an ended one',
  public.staff_live_publish_host((select id from s)) = 'a1000000-0000-0000-0000-000000000001'
  and pg_temp.err($q$select public.staff_live_publish_host('f5000000-0000-0000-0000-000000000005')$q$) like 'This is not a running live started from the panel'
  and pg_temp.err($q$select public.staff_live_publish_host(gen_random_uuid())$q$) like 'This is not a running live started from the panel';
update public.live_streams set status = 'ended', ended_at = now() where id = (select id from s2);
insert into r(check_name, ok) select '14 once a panel live has ended the panel can no longer get a publisher for it',
  pg_temp.err(format($q$select public.staff_live_publish_host(%L)$q$, (select id from s2))) like 'This is not a running live started from the panel';

-- 15 featuring: set, reorder, unfeature, bounds, only a running live
select public.admin_set_live_featured((select id from s), 2);
select public.admin_set_live_featured('f5000000-0000-0000-0000-000000000005', 1);
insert into r(check_name, ok) select '15 a Master features a panel live and a phone live, with an order',
  (select featured_rank from public.live_streams where id = (select id from s)) = 2
  and (select featured_rank from public.live_streams where id = 'f5000000-0000-0000-0000-000000000005') = 1
  and (select array_agg(id order by featured_rank) from public.live_streams where featured_rank is not null) = array[ 'f5000000-0000-0000-0000-000000000005'::uuid, (select id from s) ];
insert into r(check_name, ok) select '16 an order outside 1 to 999 is refused; an ended live cannot be featured',
  pg_temp.err($q$select public.admin_set_live_featured('f5000000-0000-0000-0000-000000000005', 0)$q$) like 'The order is a number%'
  and pg_temp.err($q$select public.admin_set_live_featured('f5000000-0000-0000-0000-000000000005', 1000)$q$) like 'The order is a number%'
  and pg_temp.err(format($q$select public.admin_set_live_featured(%L, 3)$q$, (select id from s2))) like 'That live is not running any more';
select public.admin_set_live_featured((select id from s), null);
insert into r(check_name, ok) select '17 unfeaturing empties the order and is harmless on a live that was never featured or has ended',
  (select featured_rank from public.live_streams where id = (select id from s)) is null
  and pg_temp.err(format($q$select public.admin_set_live_featured(%L, null)$q$, (select id from s2))) = ''
  and pg_temp.err($q$select public.admin_set_live_featured(gen_random_uuid(), null)$q$) = '';

-- 18 anon cannot call any of the new functions
set role anon;
insert into r(check_name, ok) select '18 anon cannot call the new functions',
  pg_temp.refused($q$select public.admin_start_live('a1000000-0000-0000-0000-000000000001', 'x')$q$)
  and pg_temp.refused($q$select public.admin_heartbeat_live(gen_random_uuid())$q$)
  and pg_temp.refused($q$select public.staff_live_publish_host(gen_random_uuid())$q$)
  and pg_temp.refused($q$select public.admin_set_live_featured(gen_random_uuid(), 1)$q$);
reset role;

-- 19 end_stale_live_streams still ends a panel live that stops beating (the panel closed)
update public.live_streams set last_heartbeat_at = now() - interval '5 minutes' where id = (select id from s);
select public.end_stale_live_streams();
insert into r(check_name, ok) select '19 a panel live whose tab was closed is ended by the existing stale-live job',
  (select status from public.live_streams where id = (select id from s)) = 'ended';

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
