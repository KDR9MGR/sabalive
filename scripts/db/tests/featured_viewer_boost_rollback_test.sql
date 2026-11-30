-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/featured_viewer_boost_rollback_test.sql
-- Proves supabase/rollbacks/20261130110000_down.sql: every lifted live shows its real audience again, the column, the two functions and the trigger are gone, the viewer-count
-- trigger is the plain one again (real audience only, writes nothing when unchanged), the featured ORDER (featured_rank) is untouched, and running the script twice is harmless.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'master@x'),
  ('a1000000-0000-0000-0000-000000000001', 'host1@x'),
  ('a2000000-0000-0000-0000-000000000001', 'host2@x');
insert into public.staff_roles (user_id, role) values ('b1000000-0000-0000-0000-000000000001', 'admin');
insert into auth.users (id, email)
  select ('e' || lpad(n::text, 7, '0') || '-0000-0000-0000-000000000000')::uuid, 'viewer' || n || '@x' from generate_series(1, 12) n;
insert into public.live_streams (id, host_id, title, mode, status, started_at, last_heartbeat_at) values
  ('f1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000001', 'organic', 'audio', 'live', now() - interval '20 minutes', now()),
  ('f2000000-0000-0000-0000-000000000002', 'a2000000-0000-0000-0000-000000000001', 'featured', 'audio', 'live', now() - interval '10 minutes', now());
insert into public.live_stream_viewers (live_stream_id, viewer_id)
  select 'f1000000-0000-0000-0000-000000000001', ('e' || lpad(g::text, 7, '0') || '-0000-0000-0000-000000000000')::uuid from generate_series(1, 9) g;
insert into public.live_stream_viewers (live_stream_id, viewer_id)
  select 'f2000000-0000-0000-0000-000000000002', ('e' || lpad(g::text, 7, '0') || '-0000-0000-0000-000000000000')::uuid from generate_series(10, 11) g;
update public.featured_boost_settings set minimum_shown = 0;     -- the plain lift, so the numbers below are the simple ones
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
select public.admin_set_live_featured('f2000000-0000-0000-0000-000000000002', 1);
create temp table r (n serial, check_name text, ok boolean);

insert into r(check_name, ok) select '0 before the rollback: the featured live is lifted (real 2 shown as 10), the column, functions, settings table and trigger exist',
  (select viewer_count from public.live_streams where title = 'featured') = 10
  and (select featured_boost from public.live_streams where title = 'featured') = 8
  and exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'live_streams' and column_name = 'featured_boost')
  and (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('refresh_featured_viewer_boosts', 'featured_boost_on_rank_change', 'admin_set_featured_boost')) = 3
  and to_regclass('public.featured_boost_settings') is not null
  and exists (select 1 from pg_trigger where tgname = 'live_streams_featured_boost');

\i supabase/rollbacks/20261130110000_down.sql

insert into r(check_name, ok) select '1 the lifted live shows its real audience again (2), the organic live is unchanged (9)',
  (select viewer_count from public.live_streams where title = 'featured') = 2
  and (select viewer_count from public.live_streams where title = 'organic') = 9;
insert into r(check_name, ok) select '2 the column, the three functions, the settings table and the trigger are gone',
  not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'live_streams' and column_name = 'featured_boost')
  and (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('refresh_featured_viewer_boosts', 'featured_boost_on_rank_change', 'admin_set_featured_boost')) = 0
  and to_regclass('public.featured_boost_settings') is null
  and not exists (select 1 from pg_trigger where tgname = 'live_streams_featured_boost');
insert into r(check_name, ok) select '3 the featured ORDER is untouched (the panel still has it, apps with the featured order still read it)',
  (select featured_rank from public.live_streams where title = 'featured') = 1;
-- the plain trigger: a viewer joins the formerly featured live and the count is simply the real audience
insert into public.live_stream_viewers (live_stream_id, viewer_id) values ('f2000000-0000-0000-0000-000000000002', 'e0000012-0000-0000-0000-000000000000');
insert into r(check_name, ok) select '4 the viewer-count trigger is the plain one again: a third viewer makes it 3, not 11',
  (select viewer_count from public.live_streams where title = 'featured') = 3;
create temp table x as select xmin::text as x from public.live_streams where title = 'featured';
update public.live_stream_viewers set joined_at = joined_at where live_stream_id = 'f2000000-0000-0000-0000-000000000002';
insert into r(check_name, ok) select '5 and it still writes nothing when the count did not change (no Realtime churn)',
  (select xmin::text from public.live_streams where title = 'featured') = (select x from x);

\i supabase/rollbacks/20261130110000_down.sql
insert into r(check_name, ok) select '6 running the down script a second time changes nothing and raises nothing',
  (select viewer_count from public.live_streams where title = 'featured') = 3;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
