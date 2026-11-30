-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/featured_viewer_boost_test.sql
-- Proves 20261130110000 (featured lives stay on top in apps that sort by viewer_count): the lift puts each featured running live just above the most watched live that is NOT
-- featured and above the featured lives below it (rank 1 on top), the real audience is always shown - lift, the viewer-count trigger keeps the lift on joins / leaves and still writes
-- nothing when nothing changed, the refresh is idempotent, an un-featured or ended live gets its real count back, and an app user can neither write the lift nor call the refresh.
-- It orders the lives the way the OLD app does (viewer_count desc, started_at desc). Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'master@x'),
  ('d1000000-0000-0000-0000-000000000001', 'plain@x');
insert into public.staff_roles (user_id, role) values ('b1000000-0000-0000-0000-000000000001', 'admin');
-- five hosts and twenty-five possible viewers
insert into auth.users (id, email)
  select ('a' || n || '000000-0000-0000-0000-000000000001')::uuid, 'host' || n || '@x' from generate_series(1, 5) n;
insert into auth.users (id, email)
  select ('e' || lpad(n::text, 7, '0') || '-0000-0000-0000-000000000000')::uuid, 'viewer' || n || '@x' from generate_series(1, 25) n;

create temp table r (n serial, check_name text, ok boolean);
grant all on r to authenticated, anon;
grant usage on sequence r_n_seq to authenticated, anon;
create function pg_temp.as_user(u text) returns void language sql as $$ select set_config('request.jwt.claim.sub', u, false) $$;
create function pg_temp.refused(sql text) returns boolean language plpgsql as $$ begin execute sql; return false; exception when others then return true; end $$;
create function pg_temp.vid(n integer) returns uuid language sql as $$ select ('e' || lpad(n::text, 7, '0') || '-0000-0000-0000-000000000000')::uuid $$;
-- n viewers (numbers from..to) join a live
create function pg_temp.join_viewers(stream uuid, from_n integer, to_n integer) returns void language sql as
  $$ insert into public.live_stream_viewers (live_stream_id, viewer_id) select stream, pg_temp.vid(g) from generate_series(from_n, to_n) g $$;
-- what the old app lists, in its order (viewer_count desc, started_at desc), as the short names L1..L5
create function pg_temp.old_app_order() returns text language sql as $$
  select string_agg(title, ',' order by viewer_count desc, started_at desc) from public.live_streams where status = 'live'
$$;
create function pg_temp.shown(t text) returns integer language sql as $$ select viewer_count from public.live_streams where title = t $$;
create function pg_temp.boost(t text) returns integer language sql as $$ select featured_boost from public.live_streams where title = t $$;

-- five running lives. L1 is the most watched organic live; L3 and L4 will be featured; L2 and L5 stay organic / get featured later. started_at differs so ties would be visible.
insert into public.live_streams (id, host_id, title, mode, status, started_at, last_heartbeat_at) values
  ('f1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000001', 'L1', 'audio', 'live', now() - interval '50 minutes', now()),
  ('f2000000-0000-0000-0000-000000000002', 'a2000000-0000-0000-0000-000000000001', 'L2', 'video', 'live', now() - interval '40 minutes', now()),
  ('f3000000-0000-0000-0000-000000000003', 'a3000000-0000-0000-0000-000000000001', 'L3', 'audio', 'live', now() - interval '30 minutes', now()),
  ('f4000000-0000-0000-0000-000000000004', 'a4000000-0000-0000-0000-000000000001', 'L4', 'audio', 'live', now() - interval '20 minutes', now()),
  ('f5000000-0000-0000-0000-000000000005', 'a5000000-0000-0000-0000-000000000001', 'L5', 'video', 'live', now() - interval '10 minutes', now());
-- real audiences (the trigger counts them): L1 8, L2 4, L3 3, L4 10, L5 0
select pg_temp.join_viewers('f1000000-0000-0000-0000-000000000001', 1, 8);
select pg_temp.join_viewers('f2000000-0000-0000-0000-000000000002', 9, 12);
select pg_temp.join_viewers('f3000000-0000-0000-0000-000000000003', 13, 15);
select pg_temp.join_viewers('f4000000-0000-0000-0000-000000000004', 1, 10);

-- 1 before anything is featured: the shown counts are the real ones, no lift, and the refresh finds nothing to change
create temp table before_xmin as select id, xmin::text as x from public.live_streams;
insert into r(check_name, ok) select '1 nothing featured: shown = real (8, 4, 3, 10, 0), no lift anywhere, old-app order by viewers',
  pg_temp.shown('L1') = 8 and pg_temp.shown('L2') = 4 and pg_temp.shown('L3') = 3 and pg_temp.shown('L4') = 10 and pg_temp.shown('L5') = 0
  and (select count(*) from public.live_streams where featured_boost <> 0) = 0
  and pg_temp.old_app_order() = 'L4,L1,L2,L3,L5';
create temp table run0 as select public.refresh_featured_viewer_boosts() as changed;
insert into r(check_name, ok) select '2 the refresh with nothing featured changes nothing and writes no row',
  (select changed from run0) = 0 and not exists (select 1 from public.live_streams l join before_xmin b on b.id = l.id where l.xmin::text <> b.x);

-- 3 the owner's situation: L3 (3 viewers) featured at rank 1, L4 (10 viewers) at rank 2, the most watched organic live has 8
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select public.admin_set_live_featured('f4000000-0000-0000-0000-000000000004', 2);
select public.admin_set_live_featured('f3000000-0000-0000-0000-000000000003', 1);
insert into r(check_name, ok) select '3 featuring lifts L3 just above everything: L3 shows 11 (real 3 + lift 8), L4 shows 10 (its real audience is already above the organic 8)',
  pg_temp.shown('L3') = 11 and pg_temp.boost('L3') = 8 and pg_temp.shown('L4') = 10 and pg_temp.boost('L4') = 0;
insert into r(check_name, ok) select '4 the old app now lists rank 1 first, then rank 2, then the rest by viewers',
  pg_temp.old_app_order() = 'L3,L4,L1,L2,L5';
insert into r(check_name, ok) select '5 the lives that are not featured are untouched (8, 4, 0 and no lift)',
  pg_temp.shown('L1') = 8 and pg_temp.shown('L2') = 4 and pg_temp.shown('L5') = 0
  and pg_temp.boost('L1') = 0 and pg_temp.boost('L2') = 0 and pg_temp.boost('L5') = 0;
insert into r(check_name, ok) select '6 the real audience is always shown - lift (L3 = 3, L4 = 10)',
  (select viewer_count - featured_boost from public.live_streams where title = 'L3') = 3
  and (select viewer_count - featured_boost from public.live_streams where title = 'L4') = 10;

-- 7 people come and go in the featured room: the trigger keeps the lift (real + 8) and writes only when the number changes
select pg_temp.join_viewers('f3000000-0000-0000-0000-000000000003', 16, 16);
insert into r(check_name, ok) select '7 a viewer joins the featured live: shown 12 (real 4 + the same lift of 8)',
  pg_temp.shown('L3') = 12 and pg_temp.boost('L3') = 8;
update public.live_stream_viewers set left_at = now() where live_stream_id = 'f3000000-0000-0000-0000-000000000003' and viewer_id = pg_temp.vid(16);
insert into r(check_name, ok) select '8 that viewer leaves: back to 11',
  pg_temp.shown('L3') = 11 and pg_temp.boost('L3') = 8;
create temp table beat_xmin as select id, xmin::text as x from public.live_streams where title = 'L3';
update public.live_stream_viewers set joined_at = joined_at where live_stream_id = 'f3000000-0000-0000-0000-000000000003' and left_at is null;   -- a heartbeat-like touch
insert into r(check_name, ok) select '9 a heartbeat-style touch of the viewer rows writes nothing to the live (no Realtime churn)',
  (select xmin::text from public.live_streams where title = 'L3') = (select x from beat_xmin);

-- 10 an organic live becomes more popular than the lifted ones: the next refresh (the 30-second job) lifts them above it again, still in order
select pg_temp.join_viewers('f1000000-0000-0000-0000-000000000001', 17, 21);   -- L1 now 13
insert into r(check_name, ok) select '10 before the job runs, L1 (13) is above the featured L3 (11): the gap the 30-second job closes',
  pg_temp.old_app_order() = 'L1,L3,L4,L2,L5';
create temp table run1 as select public.refresh_featured_viewer_boosts() as changed;
insert into r(check_name, ok) select '11 the refresh lifts them again: L3 shows 15, L4 shows 14, above L1 (13), in rank order',
  pg_temp.shown('L3') = 15 and pg_temp.shown('L4') = 14 and pg_temp.shown('L1') = 13 and pg_temp.old_app_order() = 'L3,L4,L1,L2,L5' and (select changed from run1) = 2;
create temp table before_again as select id, xmin::text as x from public.live_streams;
create temp table run2 as select public.refresh_featured_viewer_boosts() as changed;
insert into r(check_name, ok) select '12 running the refresh again changes nothing and writes no row',
  (select changed from run2) = 0 and not exists (select 1 from public.live_streams l join before_again b on b.id = l.id where l.xmin::text <> b.x);

-- 13 a third featured live with no audience at all: strictly descending lift, all above the organic top
select public.admin_set_live_featured('f5000000-0000-0000-0000-000000000005', 3);
insert into r(check_name, ok) select '13 three featured lives: strictly descending (rank 1 > rank 2 > rank 3 > the organic top of 13) and the old app lists them in rank order',
  pg_temp.shown('L3') > pg_temp.shown('L4') and pg_temp.shown('L4') > pg_temp.shown('L5') and pg_temp.shown('L5') > pg_temp.shown('L1')
  and pg_temp.old_app_order() = 'L3,L4,L5,L1,L2';

-- 14 moving the order: rank 2 and 3 swap
select public.admin_set_live_featured('f5000000-0000-0000-0000-000000000005', 2);
select public.admin_set_live_featured('f4000000-0000-0000-0000-000000000004', 3);
insert into r(check_name, ok) select '14 reordering the featured lives re-sorts the old app at once (L3, L5, L4, then L1, L2)',
  pg_temp.old_app_order() = 'L3,L5,L4,L1,L2';

-- 15 un-featuring gives the real count back and removes the lift
select public.admin_set_live_featured('f3000000-0000-0000-0000-000000000003', null);
insert into r(check_name, ok) select '15 un-featuring L3 gives it its real 3 back (no lift); the others stay lifted above the organic top',
  pg_temp.shown('L3') = 3 and pg_temp.boost('L3') = 0 and pg_temp.shown('L5') > pg_temp.shown('L4') and pg_temp.shown('L4') > pg_temp.shown('L1')
  and pg_temp.old_app_order() like 'L5,L4,L1,%';

-- 16 a featured live that ends gives its real count back and keeps no lift; people leaving its room afterwards do not bring a lift back
update public.live_streams set status = 'ended', ended_at = now() where id = 'f4000000-0000-0000-0000-000000000004';
select public.refresh_featured_viewer_boosts();
insert into r(check_name, ok) select '16 a featured live that ended: lift 0 and the real 10 back',
  pg_temp.boost('L4') = 0 and pg_temp.shown('L4') = 10;
update public.live_stream_viewers set left_at = now() where live_stream_id = 'f4000000-0000-0000-0000-000000000004' and viewer_id = pg_temp.vid(1);
insert into r(check_name, ok) select '17 a viewer leaving an ended room: the real count (9), no lift',
  pg_temp.shown('L4') = 9 and pg_temp.boost('L4') = 0;

-- 18 an app user can neither write the lift nor call the refresh; anon neither
set role authenticated;
select pg_temp.as_user('d1000000-0000-0000-0000-000000000001');
insert into r(check_name, ok) select '18 an app user cannot write featured_boost or viewer_count of someone else''s live, and cannot call the refresh',
  pg_temp.refused($q$update public.live_streams set featured_boost = 500 where id = 'f1000000-0000-0000-0000-000000000001'$q$)
  and pg_temp.refused($q$select public.refresh_featured_viewer_boosts()$q$)
  and pg_temp.refused($q$select public.featured_boost_on_rank_change()$q$);
set role anon;
insert into r(check_name, ok) select '19 anon cannot call the refresh',
  pg_temp.refused($q$select public.refresh_featured_viewer_boosts()$q$);
reset role;

-- 20 the lift is part of every running featured live only: a live that was never featured never has one
insert into r(check_name, ok) select '20 no live that is not featured (or ended) carries a lift',
  (select count(*) from public.live_streams where featured_boost <> 0 and (featured_rank is null or status <> 'live')) = 0;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
