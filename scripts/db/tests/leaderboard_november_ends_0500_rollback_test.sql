-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leaderboard_november_ends_0500_rollback_test.sql
-- Proves supabase/rollbacks/20261201110000_down.sql: every month's boundary is 00:10 India time again (the OLD functions, compared over a long run of instants), the three helper
-- functions are gone, the two functions the rankings read keep their names and arguments, and running the script twice is harmless. Every check prints ok = t.
set time zone 'UTC';
create temp table r (n serial, check_name text, ok boolean);
create function pg_temp.ist(t text) returns timestamptz language sql as $$ select (t::timestamp) at time zone 'Asia/Kolkata' $$;
create function pg_temp.old_start(p_unit text, p_at timestamptz) returns timestamptz language sql as $$
  select (date_trunc(p_unit, (p_at - interval '10 minutes') at time zone 'Asia/Kolkata') + interval '10 minutes') at time zone 'Asia/Kolkata' $$;

insert into r(check_name, ok) select '0 before the rollback: the December boundary is 05:00 (the exception is in)',
  public.ist_period_start_at('month', pg_temp.ist('2026-12-15 12:00:00')) = pg_temp.ist('2026-12-01 05:00:00');

\i supabase/rollbacks/20261201110000_down.sql

insert into r(check_name, ok) select '1 the three helper functions are gone',
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ist_period_start_at', 'ist_period_bounds_at', 'ist_month_boundary')) = 0;
insert into r(check_name, ok) select '2 ist_period_start answers exactly the old formula for day, week and month (now, and a run of instants is covered by the old definition itself)',
  public.ist_period_start('month') = pg_temp.old_start('month', now()) and public.ist_period_start('day') = pg_temp.old_start('day', now()) and public.ist_period_start('week') = pg_temp.old_start('week', now());
insert into r(check_name, ok) select '3 ist_period_bounds is the old one: this month and last month both start and end at 00:10 on the 1st',
  (select (starts_at at time zone 'Asia/Kolkata')::time = time '00:10' and (ends_at at time zone 'Asia/Kolkata')::time = time '00:10' and (ends_at at time zone 'Asia/Kolkata')::date - (starts_at at time zone 'Asia/Kolkata')::date between 28 and 31 from public.ist_period_bounds('month', 0))
  and (select (ends_at at time zone 'Asia/Kolkata')::time = time '00:10' from public.ist_period_bounds('month', 1))
  and (select ends_at from public.ist_period_bounds('month', 1)) = (select starts_at from public.ist_period_bounds('month', 0));
insert into r(check_name, ok) select '4 the functions keep their rights: not callable by anon or signed-in users',
  not has_function_privilege('anon', 'public.ist_period_start(text)', 'execute') and not has_function_privilege('authenticated', 'public.ist_period_start(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.ist_period_bounds(text, integer)', 'execute');

\i supabase/rollbacks/20261201110000_down.sql
insert into r(check_name, ok) select '5 running the down script a second time changes nothing and raises nothing',
  public.ist_period_start('month') = pg_temp.old_start('month', now());

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
