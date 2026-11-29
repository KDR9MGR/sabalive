-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/staff_live_audio_test.sql
-- Proves 20261130100000 (Master panel Go Live: an AUDIO live as well as a video live): admin_start_live_v2 makes a video live exactly like admin_start_live and an audio live
-- (mode audio, 8 seats, MS cloud, the host's uid, the staff_live_sessions record), refuses a wrong live type and every account admin_start_live refuses, only staff can call it,
-- the panel can broadcast into an audio live (staff_live_publish_host), the stale-live job still ends it, and the old admin_start_live is untouched. Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'master@x'),
  ('b3000000-0000-0000-0000-000000000003', 'super@x'),
  ('b4000000-0000-0000-0000-000000000004', 'mgr@x'),
  ('a1000000-0000-0000-0000-000000000001', 'host1@x'),
  ('a2000000-0000-0000-0000-000000000002', 'host2@x'),
  ('a3000000-0000-0000-0000-000000000003', 'host3@x'),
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
create function pg_temp.err(sql text) returns text language plpgsql as $$ begin execute sql; return ''; exception when others then return sqlerrm; end $$;

-- a phone-started live, for the "already live" check
select pg_temp.as_user('c5000000-0000-0000-0000-000000000005');
insert into public.live_streams (id, host_id, title, mode) values ('f5000000-0000-0000-0000-000000000005', 'c5000000-0000-0000-0000-000000000005', 'phone live', 'video');

-- 1 who may start: a plain user and an agency manager are refused
select pg_temp.as_user('d1000000-0000-0000-0000-000000000001');
create temp table e1 as select pg_temp.err($q$select public.admin_start_live_v2('a1000000-0000-0000-0000-000000000001', 'x', 'audio')$q$) as m;
select pg_temp.as_user('b4000000-0000-0000-0000-000000000004');
create temp table e2 as select pg_temp.err($q$select public.admin_start_live_v2('a1000000-0000-0000-0000-000000000001', 'x', 'video')$q$) as m;
insert into r(check_name, ok) select '1 a plain user and an agency manager cannot start a live (audio or video)',
  (select m from e1) like 'Only a Master or Super Admin%' and (select m from e2) like 'Only a Master or Super Admin%';

-- 2 a Master starts an AUDIO live: mode audio, 8 seats, MS cloud, title trimmed, the app's own uid for the host
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
create temp table a as select public.admin_start_live_v2('a1000000-0000-0000-0000-000000000001', '  Late night talk  ', 'audio') as id;
insert into r(check_name, ok) select '2 an audio live is a running audio room on MS cloud with 8 seats, the title trimmed and the host uid the app works out',
  (select count(*) from public.live_streams l join a on a.id = l.id
    where l.host_id = 'a1000000-0000-0000-0000-000000000001' and l.status = 'live' and l.mode = 'audio' and l.rtc_provider = 'livekit'
      and l.seat_count = 8 and l.title = 'Late night talk' and l.category = 'Chatting' and l.host_agora_uid = 2009257832 and l.featured_rank is null) = 1;
insert into r(check_name, ok) select '3 staff_live_sessions names who started the audio live',
  (select started_by from public.staff_live_sessions where stream_id = (select id from a)) = 'b1000000-0000-0000-0000-000000000001';

-- 4 a video live through v2 is the same row admin_start_live makes (the default seat count, mode video), for a Master and a Super Admin; the mode may be typed in any case
select pg_temp.as_user('b3000000-0000-0000-0000-000000000003');
create temp table v as select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'Video via v2', ' VIDEO ') as id;
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
create temp table old as select public.admin_start_live('a3000000-0000-0000-0000-000000000003', 'Video the old way') as id;
insert into r(check_name, ok) select '4 a video live through v2 matches the one admin_start_live makes (mode, provider, category, seat count)',
  (select count(*) from public.live_streams a1, public.live_streams b1
    where a1.id = (select id from v) and b1.id = (select id from old)
      and a1.mode = 'video' and b1.mode = 'video' and a1.rtc_provider = b1.rtc_provider and a1.category = b1.category and a1.seat_count = b1.seat_count) = 1;
update public.live_streams set status = 'ended', ended_at = now() where id in ((select id from v), (select id from old));

-- 5 the default: no live type means video
create temp table d as select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'No type given') as id;
insert into r(check_name, ok) select '5 leaving the live type out starts a video live',
  (select mode from public.live_streams where id = (select id from d)) = 'video';
update public.live_streams set status = 'ended', ended_at = now() where id = (select id from d);

-- 6 a wrong live type is refused, and so is a missing one
create temp table m as select
  pg_temp.err($q$select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'x', 'pk')$q$) as pk,
  pg_temp.err($q$select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'x', '')$q$) as empty,
  pg_temp.err($q$select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'x', null)$q$) as nul,
  pg_temp.err($q$select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'x', 'video; drop table x')$q$) as junk;
insert into r(check_name, ok) select '6 pk, an empty type, null and junk are refused ("Choose a video live or an audio live")',
  pk like 'Choose a video live%' and empty like 'Choose a video live%' and nul like 'Choose a video live%' and junk like 'Choose a video live%'
from m;

-- 7 the same account rules as admin_start_live
create temp table ref as select
  pg_temp.err($q$select public.admin_start_live_v2('c3000000-0000-0000-0000-000000000003', 'x', 'audio')$q$) as ghost,
  pg_temp.err($q$select public.admin_start_live_v2('b4000000-0000-0000-0000-000000000004', 'x', 'audio')$q$) as staff,
  pg_temp.err($q$select public.admin_start_live_v2('c4000000-0000-0000-0000-000000000004', 'x', 'audio')$q$) as banned,
  pg_temp.err($q$select public.admin_start_live_v2('a1000000-0000-0000-0000-000000000001', 'x', 'audio')$q$) as live_panel,
  pg_temp.err($q$select public.admin_start_live_v2('c5000000-0000-0000-0000-000000000005', 'x', 'video')$q$) as live_phone,
  pg_temp.err($q$select public.admin_start_live_v2(null, 'x', 'audio')$q$) as nohost,
  pg_temp.err($q$select public.admin_start_live_v2('99999999-0000-0000-0000-000000000099', 'x', 'audio')$q$) as nosuch,
  pg_temp.err($q$select public.admin_start_live_v2('d1000000-0000-0000-0000-000000000001', '   ', 'audio')$q$) as notitle,
  pg_temp.err($q$select public.admin_start_live_v2('d1000000-0000-0000-0000-000000000001', repeat('a', 81), 'audio')$q$) as longtitle;
insert into r(check_name, ok) select '7 a ghost, a staff account, a banned account, an account already live, no host, no title and a too long title are refused for audio too',
  ghost like 'A monitoring%' and staff like 'A staff account%' and banned <> '' and live_panel like 'This account is already live' and live_phone like 'This account is already live'
  and nohost like 'Choose the host%' and nosuch like 'Choose the host%' and notitle like 'Give the live a title%' and longtitle like 'Give the live a title%'
from ref;
insert into r(check_name, ok) select '8 a refused start leaves no live behind',
  (select count(*) from public.live_streams where status = 'live') = 2     -- the phone live and the audio live
  and (select count(*) from public.live_streams) = 5 and (select count(*) from public.staff_live_sessions) = 4;   -- phone, audio, video via v2, video the old way, no type given

-- 9 the panel can broadcast into the audio live: staff_live_publish_host answers with the host
insert into r(check_name, ok) select '9 staff_live_publish_host answers for the running audio live (the panel may publish its microphone as the host)',
  public.staff_live_publish_host((select id from a)) = 'a1000000-0000-0000-0000-000000000001';

-- 10 an app user and anon cannot call it
set role authenticated;
select pg_temp.as_user('d1000000-0000-0000-0000-000000000001');
insert into r(check_name, ok) select '10 an app user is refused by the function itself',
  pg_temp.err($q$select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'x', 'audio')$q$) like 'Only a Master%';
set role anon;
insert into r(check_name, ok) select '11 anon cannot call it',
  pg_temp.refused($q$select public.admin_start_live_v2('a2000000-0000-0000-0000-000000000002', 'x', 'audio')$q$);
reset role;

-- 12 a panel audio live whose tab was closed is ended by the existing stale-live job
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
update public.live_streams set last_heartbeat_at = now() - interval '5 minutes' where id = (select id from a);
select public.end_stale_live_streams();
insert into r(check_name, ok) select '12 the stale-live job ends a panel audio live that stops beating',
  (select status from public.live_streams where id = (select id from a)) = 'ended';

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
