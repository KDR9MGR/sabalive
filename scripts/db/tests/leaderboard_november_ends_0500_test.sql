-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leaderboard_november_ends_0500_test.sql
-- Proves 20261201110000 (November 2026 ends at 05:00 India time on 1 Dec, for the leaderboards): at exact instants around 1 Dec and 1 Jan the month's window is what the owner asked for;
-- every other month, and every day and week, still behave exactly as the 00:10 version (compared with the old formulas over a long run of instants); the two functions the rankings read
-- keep their names and arguments and answer for now(); callers without rights still cannot run them. Every check prints ok = t.
set time zone 'UTC';
create temp table r (n serial, check_name text, ok boolean);

-- the OLD functions (20261101120000), kept here as the yardstick
create function pg_temp.old_start(p_unit text, p_at timestamptz) returns timestamptz language sql as $$
  select (date_trunc(p_unit, (p_at - interval '10 minutes') at time zone 'Asia/Kolkata') + interval '10 minutes') at time zone 'Asia/Kolkata' $$;
create function pg_temp.old_bounds(p_unit text, p_at timestamptz, p_back integer) returns table (starts_at timestamptz, ends_at timestamptz) language plpgsql as $$
declare v_step interval; v_local timestamp;
begin
  v_step := case p_unit when 'day' then interval '1 day' when 'week' then interval '1 week' when 'month' then interval '1 month' end;
  v_local := date_trunc(p_unit, (p_at - interval '10 minutes') at time zone 'Asia/Kolkata') + interval '10 minutes' - greatest(coalesce(p_back, 0), 0) * v_step;
  starts_at := v_local at time zone 'Asia/Kolkata'; ends_at := (v_local + v_step) at time zone 'Asia/Kolkata'; return next;
end $$;
create function pg_temp.ist(t text) returns timestamptz language sql as $$ select (t::timestamp) at time zone 'Asia/Kolkata' $$;
-- "2026-12-01 05:00" -> the month window as text, for one instant and one step back
create function pg_temp.win(p_at text, p_back integer) returns text language sql as $$
  select to_char(starts_at at time zone 'Asia/Kolkata', 'YYYY-MM-DD HH24:MI:SS') || ' -> ' || to_char(ends_at at time zone 'Asia/Kolkata', 'YYYY-MM-DD HH24:MI:SS')
    from public.ist_period_bounds_at('month', pg_temp.ist(p_at), p_back) $$;
create function pg_temp.mstart(p_at text) returns text language sql as $$
  select to_char(public.ist_period_start_at('month', pg_temp.ist(p_at)) at time zone 'Asia/Kolkata', 'YYYY-MM-DD HH24:MI:SS') $$;

-- 1 the month start, at the moments that matter
insert into r(check_name, ok) select '1 November is still running until 05:00 on 1 Dec: 30 Nov 23:59, 1 Dec 00:09, 00:10 and 04:59:59 all give the month that started on 1 Nov at 00:10',
  pg_temp.mstart('2026-11-30 23:59:00') = '2026-11-01 00:10:00' and pg_temp.mstart('2026-12-01 00:09:00') = '2026-11-01 00:10:00'
  and pg_temp.mstart('2026-12-01 00:10:00') = '2026-11-01 00:10:00' and pg_temp.mstart('2026-12-01 04:59:59') = '2026-11-01 00:10:00';
insert into r(check_name, ok) select '2 December starts at 05:00:00 on 1 Dec and stays December until 1 Jan 00:10',
  pg_temp.mstart('2026-12-01 05:00:00') = '2026-12-01 05:00:00' and pg_temp.mstart('2026-12-15 12:00:00') = '2026-12-01 05:00:00'
  and pg_temp.mstart('2027-01-01 00:09:59') = '2026-12-01 05:00:00';
insert into r(check_name, ok) select '3 January starts at the usual 00:10 on 1 Jan, and every later month at 00:10 too',
  pg_temp.mstart('2027-01-01 00:10:00') = '2027-01-01 00:10:00' and pg_temp.mstart('2027-02-01 00:09:00') = '2027-01-01 00:10:00'
  and pg_temp.mstart('2027-02-01 00:10:00') = '2027-02-01 00:10:00' and pg_temp.mstart('2026-10-01 00:09:00') = '2026-09-01 00:10:00';

-- 4 the windows (the panel's "Now" and "Last month")
insert into r(check_name, ok) select '4 in December: this month is 1 Dec 05:00 -> 1 Jan 00:10 and LAST month (November) is 1 Nov 00:10 -> 1 Dec 05:00',
  pg_temp.win('2026-12-15 12:00:00', 0) = '2026-12-01 05:00:00 -> 2027-01-01 00:10:00' and pg_temp.win('2026-12-15 12:00:00', 1) = '2026-11-01 00:10:00 -> 2026-12-01 05:00:00'
  and pg_temp.win('2026-12-15 12:00:00', 2) = '2026-10-01 00:10:00 -> 2026-11-01 00:10:00';
insert into r(check_name, ok) select '5 at 03:00 on 1 Dec November is the current month (1 Nov 00:10 -> 1 Dec 05:00) and October the one before',
  pg_temp.win('2026-12-01 03:00:00', 0) = '2026-11-01 00:10:00 -> 2026-12-01 05:00:00' and pg_temp.win('2026-12-01 03:00:00', 1) = '2026-10-01 00:10:00 -> 2026-11-01 00:10:00';
insert into r(check_name, ok) select '6 in January: last month (December) is 1 Dec 05:00 -> 1 Jan 00:10; this month 1 Jan 00:10 -> 1 Feb 00:10',
  pg_temp.win('2027-01-15 12:00:00', 1) = '2026-12-01 05:00:00 -> 2027-01-01 00:10:00' and pg_temp.win('2027-01-15 12:00:00', 0) = '2027-01-01 00:10:00 -> 2027-02-01 00:10:00';
insert into r(check_name, ok) select '7 the windows join up: each month ends exactly where the next one starts, across Nov / Dec / Jan',
  (select e1 = s2 and e2 = s3 from (select
      (select ends_at from public.ist_period_bounds_at('month', pg_temp.ist('2027-01-15 12:00:00'), 2)) as e1,
      (select starts_at from public.ist_period_bounds_at('month', pg_temp.ist('2027-01-15 12:00:00'), 1)) as s2,
      (select ends_at from public.ist_period_bounds_at('month', pg_temp.ist('2027-01-15 12:00:00'), 1)) as e2,
      (select starts_at from public.ist_period_bounds_at('month', pg_temp.ist('2027-01-15 12:00:00'), 0)) as s3) q);

-- 8 everything else is exactly the old behaviour: day and week at any time, month before December 2026, over a long run of instants (every 97 minutes for 14 months)
create temp table grid as select g as at from generate_series(timestamptz '2026-01-01 00:00+00', timestamptz '2027-03-01 00:00+00', interval '97 minutes') g;
insert into r(check_name, ok) select '8 day and week: the same answer as the old functions at every instant (start and the windows back 0, 1 and 2)',
  not exists (select 1 from grid, unnest(array['day', 'week']) u
               where public.ist_period_start_at(u, at) is distinct from pg_temp.old_start(u, at)
                  or exists (select 1 from generate_series(0, 2) b
                              where (select (starts_at, ends_at) from public.ist_period_bounds_at(u, at, b)) is distinct from (select (starts_at, ends_at) from pg_temp.old_bounds(u, at, b))));
insert into r(check_name, ok) select '9 month start: the same as the old function at every instant before 1 Dec 00:10 India time (so every month up to and including November reads as before)',
  not exists (select 1 from grid where at < pg_temp.ist('2026-12-01 00:10:00') and public.ist_period_start_at('month', at) is distinct from pg_temp.old_start('month', at));
insert into r(check_name, ok) select '9b month windows: the same as the old function at every instant before 1 Nov 00:10 (windows 0, 1 and 2: Oct and earlier are untouched; November'' own window now ends at 05:00 instead)',
  not exists (select 1 from grid, generate_series(0, 2) b
               where at < pg_temp.ist('2026-11-01 00:10:00')
                 and (select (starts_at, ends_at) from public.ist_period_bounds_at('month', at, b)) is distinct from (select (starts_at, ends_at) from pg_temp.old_bounds('month', at, b)));
insert into r(check_name, ok) select '10 month start and the current window: the same as the old function at every instant from 1 Jan 2027 00:10 on',
  not exists (select 1 from grid
               where at >= pg_temp.ist('2027-01-01 00:10:00')
                 and (public.ist_period_start_at('month', at) is distinct from pg_temp.old_start('month', at)
                   or (select (starts_at, ends_at) from public.ist_period_bounds_at('month', at, 0)) is distinct from (select (starts_at, ends_at) from pg_temp.old_bounds('month', at, 0))));
insert into r(check_name, ok) select '11 the exception is exactly December: the month start differs from the old one at EVERY instant from 1 Dec 00:10 to 1 Jan 00:10 India time',
  (select count(*) from grid where at >= pg_temp.ist('2026-12-01 00:10:00') and at < pg_temp.ist('2027-01-01 00:10:00')) > 400
  and not exists (select 1 from grid
                   where at >= pg_temp.ist('2026-12-01 00:10:00') and at < pg_temp.ist('2027-01-01 00:10:00')
                     and public.ist_period_start_at('month', at) is not distinct from pg_temp.old_start('month', at));

-- 12 the two functions the rankings read: same names and arguments, they answer for now()
insert into r(check_name, ok) select '12 ist_period_start(unit) and ist_period_bounds(unit, back) answer exactly what the _at functions say for now()',
  public.ist_period_start('month') = public.ist_period_start_at('month', now())
  and public.ist_period_start('day') = pg_temp.old_start('day', now()) and public.ist_period_start('week') = pg_temp.old_start('week', now())
  and (select (starts_at, ends_at) from public.ist_period_bounds('month', 1)) = (select (starts_at, ends_at) from public.ist_period_bounds_at('month', now(), 1))
  and (select (starts_at, ends_at) from public.ist_period_bounds('day', 0)) = (select (starts_at, ends_at) from pg_temp.old_bounds('day', now(), 0));
create function pg_temp.refused(p_sql text) returns boolean language plpgsql as $$ begin execute p_sql; return false; exception when others then return true; end $$;
insert into r(check_name, ok) select '13 an unknown period is still refused (the _at function and the old-named ones)',
  pg_temp.refused($q$select * from public.ist_period_bounds_at('year', now(), 0)$q$) and pg_temp.refused($q$select * from public.ist_period_bounds('year', 0)$q$);

-- 14 not callable by apps
insert into r(check_name, ok) select '14 anon and signed-in users cannot run any of the five functions (they are used by the ranking functions, which run as the database owner)',
  not has_function_privilege('anon', 'public.ist_period_start(text)', 'execute') and not has_function_privilege('authenticated', 'public.ist_period_start(text)', 'execute')
  and not has_function_privilege('anon', 'public.ist_period_bounds(text, integer)', 'execute') and not has_function_privilege('authenticated', 'public.ist_period_bounds(text, integer)', 'execute')
  and not has_function_privilege('authenticated', 'public.ist_period_start_at(text, timestamptz)', 'execute')
  and not has_function_privilege('authenticated', 'public.ist_period_bounds_at(text, timestamptz, integer)', 'execute')
  and not has_function_privilege('authenticated', 'public.ist_month_boundary(date)', 'execute');

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
