-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/salary_month_summary_fast_test.sql
-- Proves 20261128100000 (Salary -> Monthly report -> "By month" timed out): the new one-pass salary_month_summary() returns EXACTLY what the old version (a loop that ran
-- salary_report() once per month, copied below as pg_temp.old_summary) returned, for every month of the window, for a Master, for one agency, for an agency manager's own
-- scope and for other window sizes, on data that has the awkward cases: IST month edges, a Lucky Box reward that was pulled back, payslips (processing and paid, one in a
-- month with no earnings), a suspended host, a banned host, a ghost host, a host with only Lucky Box rewards, one live session that crosses midnight, two sessions on one day,
-- and a month with more than 2,000 hosts (the report shows the biggest 2,000, the summary counts the same ones). Also: the partial index exists and is used, an app user /
-- anon cannot call it, a non-staff user is refused. Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'master@x'),
  ('b2000000-0000-0000-0000-000000000002', 'mgrA@x'),
  ('c1000000-0000-0000-0000-000000000001', 'host1@x'),
  ('c2000000-0000-0000-0000-000000000002', 'host2@x'),
  ('c3000000-0000-0000-0000-000000000003', 'host3@x'),
  ('c4000000-0000-0000-0000-000000000004', 'host4@x'),
  ('c5000000-0000-0000-0000-000000000005', 'host5@x'),
  ('c6000000-0000-0000-0000-000000000006', 'host6@x'),
  ('c7000000-0000-0000-0000-000000000007', 'host7@x'),
  ('c8000000-0000-0000-0000-000000000008', 'ghost8@x'),
  ('d1000000-0000-0000-0000-000000000001', 'plain@x');
update public.profiles set is_ghost = true where id = 'c8000000-0000-0000-0000-000000000008';
insert into public.agencies (id, name) values
  ('a0000000-0000-0000-0000-00000000000a', 'Agency A'),
  ('a0000000-0000-0000-0000-00000000000b', 'Agency B');
insert into public.staff_roles (user_id, role, agency_id) values
  ('b1000000-0000-0000-0000-000000000001', 'admin', null),
  ('b2000000-0000-0000-0000-000000000002', 'agency_manager', 'a0000000-0000-0000-0000-00000000000a');
insert into public.host_profiles (profile_id, agency_id, status) values
  ('c1000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a', 'active'),
  ('c2000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-00000000000a', 'active'),
  ('c3000000-0000-0000-0000-000000000003', 'a0000000-0000-0000-0000-00000000000a', 'suspended'),
  ('c4000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-00000000000b', 'active'),
  ('c5000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-00000000000a', 'active'),
  ('c6000000-0000-0000-0000-000000000006', 'a0000000-0000-0000-0000-00000000000a', 'active'),
  ('c7000000-0000-0000-0000-000000000007', 'a0000000-0000-0000-0000-00000000000b', 'active'),
  ('c8000000-0000-0000-0000-000000000008', 'a0000000-0000-0000-0000-00000000000a', 'active');
insert into public.user_bans (user_id, kind, reason) values ('c5000000-0000-0000-0000-000000000005', 'account', 'test');
insert into public.salary_slabs (name, min_diamonds, min_live_hours, min_live_days, payment_usd) values
  ('Bronze', 100000, 0, 0, 2000), ('Silver', 500000, 0, 0, 10000), ('Gold', 500000, 10, 10, 25000);
insert into public.salary_slabs (name, min_diamonds, min_live_hours, min_live_days, payment_usd, active) values ('Retired', 1, 0, 0, 99999, false);

-- an India-time moment: month offset from now (0 = this month), day of month, clock time
create function pg_temp.at(off int, day int, hhmm text) returns timestamptz language sql stable as $$
  select ((date_trunc('month', now() at time zone 'Asia/Kolkata') + make_interval(months => off) + make_interval(days => day - 1)) + hhmm::time) at time zone 'Asia/Kolkata'
$$;
create function pg_temp.gift(p_host int, p_amount bigint, p_at timestamptz, p_kind text default 'gift_received', p_note text default 'test') returns void language sql as $$
  insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at)
  values (('c' || p_host || '000000-0000-0000-0000-00000000000' || p_host)::uuid, p_kind, 'diamonds', p_amount, p_note, p_at);
$$;

-- gifts: three months back, last month, this month; the edges of an IST month (23:59 / 00:00) and other kinds do not count
select pg_temp.gift(1, 400000, pg_temp.at(-1, 10, '12:00')); select pg_temp.gift(1, 200000, pg_temp.at(-1, 1, '00:00') - interval '1 minute'); select pg_temp.gift(1, 300000, pg_temp.at(-1, 1, '00:00'));
select pg_temp.gift(1, 100000, pg_temp.at(0, 2, '09:00')); select pg_temp.gift(1, 50000, pg_temp.at(-1, 15, '10:00'), 'grant');
select pg_temp.gift(2, 650000, pg_temp.at(-1, 5, '12:00')); select pg_temp.gift(2, 120000, pg_temp.at(-3, 5, '12:00'));
select pg_temp.gift(3, 700000, pg_temp.at(-1, 5, '12:00'));   -- suspended host: counted as earning, not as reaching a slab
select pg_temp.gift(4, 800000, pg_temp.at(-1, 5, '12:00'));   -- other agency
select pg_temp.gift(5, 700000, pg_temp.at(-1, 5, '12:00'));   -- banned
select pg_temp.gift(8, 900000, pg_temp.at(-1, 5, '12:00'));   -- ghost: never counted
-- Lucky Box: host 6 only has rewards; host 1 has one reward that is pulled back (a reversal row two months later) and one that stays
insert into public.wallet_ledger (id, profile_id, kind, currency, amount, note, reference_id, created_at) values
  ('e0000000-0000-0000-0000-000000000001', 'c6000000-0000-0000-0000-000000000006', 'grant', 'diamonds', 5000, 'lucky_box', gen_random_uuid(), pg_temp.at(-1, 7, '10:00')),
  ('e0000000-0000-0000-0000-000000000002', 'c1000000-0000-0000-0000-000000000001', 'grant', 'diamonds', 7000, 'lucky_box', gen_random_uuid(), pg_temp.at(-1, 8, '10:00')),
  ('e0000000-0000-0000-0000-000000000003', 'c1000000-0000-0000-0000-000000000001', 'grant', 'diamonds', 9000, 'lucky_box', gen_random_uuid(), pg_temp.at(-1, 9, '10:00')),
  ('e0000000-0000-0000-0000-000000000004', 'c2000000-0000-0000-0000-000000000002', 'grant', 'diamonds', 3000, 'lucky_box', gen_random_uuid(), pg_temp.at(-2, 9, '10:00'));
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, reference_id, note, created_at)
  values ('c1000000-0000-0000-0000-000000000001', 'grant_reversal', 'diamonds', -9000, 'wallet_ledger', 'e0000000-0000-0000-0000-000000000003', 'Pulled back: Lucky Box reward', pg_temp.at(0, 1, '08:00'));
-- a reversal that does NOT point at a ledger row (a diamond reset) must not hide a reward
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, reference_id, note, created_at)
  values ('c2000000-0000-0000-0000-000000000002', 'grant_reversal', 'diamonds', -100, 'diamond_reset_runs', 'e0000000-0000-0000-0000-000000000004', 'reset', pg_temp.at(0, 1, '08:00'));

-- live sessions: host 1 = 12 days x 90 min last month (so the Gold slab's live time is met); one session of host 1 starts 23:30 IST on the last day of month -2 and runs past midnight;
-- host 2 = two 40-minute sessions on ONE day (80 min = one live day) and one more day of 30 min; host 1 also has one session that never ended (current month)
insert into public.live_streams (host_id, title, status, mode, started_at, ended_at, last_heartbeat_at)
select 'c1000000-0000-0000-0000-000000000001', 'l', 'ended', 'video', ts, ts + interval '90 minutes', ts + interval '90 minutes'
  from generate_series(pg_temp.at(-1, 2, '10:00'), pg_temp.at(-1, 13, '10:00'), interval '1 day') ts;
insert into public.live_streams (host_id, title, status, mode, started_at, ended_at, last_heartbeat_at) values
  ('c1000000-0000-0000-0000-000000000001', 'l', 'ended', 'video', pg_temp.at(-1, 1, '00:00') - interval '30 minutes', pg_temp.at(-1, 1, '00:00') + interval '60 minutes', pg_temp.at(-1, 1, '00:00') + interval '60 minutes'),
  ('c2000000-0000-0000-0000-000000000002', 'l', 'ended', 'video', pg_temp.at(-1, 3, '10:00'), pg_temp.at(-1, 3, '10:40'), pg_temp.at(-1, 3, '10:40')),
  ('c2000000-0000-0000-0000-000000000002', 'l', 'ended', 'video', pg_temp.at(-1, 3, '18:00'), pg_temp.at(-1, 3, '18:40'), pg_temp.at(-1, 3, '18:40')),
  ('c2000000-0000-0000-0000-000000000002', 'l', 'ended', 'video', pg_temp.at(-1, 4, '10:00'), pg_temp.at(-1, 4, '10:30'), pg_temp.at(-1, 4, '10:30'));
insert into public.live_streams (host_id, title, status, mode, started_at, ended_at, last_heartbeat_at) values
  ('c1000000-0000-0000-0000-000000000001', 'l', 'live', 'video', pg_temp.at(0, 1, '00:01'), null, pg_temp.at(0, 1, '01:01'));

-- payslips: host 1 processing (month -1), host 2 paid (month -1), host 7 (agency B) only a payslip in a month with no earnings, host 3's for the suspended one
create function pg_temp.period(off int) returns text language sql stable as $$ select to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') + make_interval(months => off), 'Mon YYYY') $$;
insert into public.salary_payments (payee_id, role, agency_id, period, base_amount, status) values
  ('c1000000-0000-0000-0000-000000000001', 'host', 'a0000000-0000-0000-0000-00000000000a', pg_temp.period(-1), 10000, 'processing'),
  ('c2000000-0000-0000-0000-000000000002', 'host', 'a0000000-0000-0000-0000-00000000000a', pg_temp.period(-1), 10000, 'paid'),
  ('c7000000-0000-0000-0000-000000000007', 'host', 'a0000000-0000-0000-0000-00000000000b', pg_temp.period(-4), 777, 'processing'),
  ('c3000000-0000-0000-0000-000000000003', 'host', 'a0000000-0000-0000-0000-00000000000a', pg_temp.period(-1), 10000, 'on_hold');

-- the OLD summary: a loop that runs salary_report() once per month (exact copy of migration 20261022100000, renamed; security definer like the original)
create function pg_temp.old_summary(p_months integer default 12, p_agency uuid default null)
returns table (month text, period text, month_ended boolean, hosts_earning integer, diamonds_earned bigint, hosts_with_slab integer, payment_total numeric,
               payslips integer, payslips_usd numeric, paid_usd numeric, diamonds_rewards bigint)
language plpgsql stable security definer set search_path = public
as $$
#variable_conflict use_column
declare
  v_n integer := least(greatest(coalesce(p_months, 12), 1), 24);
  v_cur date := date_trunc('month', now() at time zone 'Asia/Kolkata')::date;
  v_d date;
  i integer;
begin
  if public.current_staff_role() is null then raise exception 'Staff only'; end if;
  for i in 0 .. v_n - 1 loop
    v_d := (v_cur - make_interval(months => i))::date;
    return query
    select to_char(v_d, 'YYYY-MM'), to_char(v_d, 'Mon YYYY'), (i > 0),
           (count(*) filter (where r.diamonds_earned > 0))::int,
           coalesce(sum(r.diamonds_earned), 0)::bigint,
           (count(*) filter (where r.slab_id is not null and r.blocked_reason is null))::int,
           coalesce(sum(r.payment_usd) filter (where r.slab_id is not null and r.blocked_reason is null), 0)::numeric,
           (count(r.payslip_id))::int,
           coalesce(sum(sp.net_amount), 0)::numeric,
           coalesce(sum(sp.net_amount) filter (where sp.status = 'paid'), 0)::numeric,
           coalesce(sum(r.diamonds_rewards), 0)::bigint
      from public.salary_report(to_char(v_d, 'YYYY-MM'), p_agency) r
      left join public.salary_payments sp on sp.id = r.payslip_id;
  end loop;
end;
$$;

-- "same answer": how many rows only the old / only the new version returns (both must be 0) and how many rows were compared
create function pg_temp.same(p_months int, p_agency uuid) returns text language plpgsql as $$
declare a int; b int; c int;
begin
  create temp table o_t on commit drop as select * from pg_temp.old_summary(p_months, p_agency);
  create temp table n_t on commit drop as select * from public.salary_month_summary(p_months, p_agency);
  select count(*) into a from (select * from o_t except select * from n_t) q;
  select count(*) into b from (select * from n_t except select * from o_t) q;
  select count(*) into c from n_t;
  drop table o_t; drop table n_t;
  return a || ' only old, ' || b || ' only new, ' || c || ' rows';
end $$;

-- 1. a normal user is refused
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000001', false);
create function pg_temp.refused(p_sql text, p_expect text) returns boolean language plpgsql as $$
begin execute p_sql; return false; exception when others then return sqlerrm like p_expect; end $$;
select '1 a normal user cannot read the summary (expect t)' as check, pg_temp.refused('select * from public.salary_month_summary(12)', 'Staff only%') as ok;

-- 2. app users and anon cannot execute it, a signed-in staff account can
select '2 anon cannot execute, authenticated can (expect f, t)' as check,
       has_function_privilege('anon', 'public.salary_month_summary(integer, uuid)', 'execute') as anon_can,
       has_function_privilege('authenticated', 'public.salary_month_summary(integer, uuid)', 'execute') as authenticated_can;

-- 3. a Master: the new summary equals the old one for all 12 months, and for other window sizes
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
select '3a Master, 12 months: same as the old loop (expect 0 only old, 0 only new, 12 rows)' as check, pg_temp.same(12, null) as result;
select '3b Master, 3 months (expect 0 / 0 / 3)' as check, pg_temp.same(3, null) as result;
select '3c Master, 1 month (expect 0 / 0 / 1)' as check, pg_temp.same(1, null) as result;
select '3d Master, 24 months (expect 0 / 0 / 24)' as check, pg_temp.same(24, null) as result;
select '3e Master, one agency (expect 0 / 0 / 12)' as check, pg_temp.same(12, 'a0000000-0000-0000-0000-00000000000a') as result;
select '3f Master, the other agency (expect 0 / 0 / 12)' as check, pg_temp.same(12, 'a0000000-0000-0000-0000-00000000000b') as result;

-- 4. the numbers themselves for last month (a regression that kept both versions wrong the same way would not be caught by the comparison)
--    earned: host1 400000 + 300000 (the 00:00 edge is in this month, 23:59 of the month before is not) = 700000; host2 650000; host3 700000 (suspended); host4 800000; host5 700000 (banned)
--    = 3,550,000 over 5 hosts; ghost excluded; rewards: 5000 (host6) + 7000 (host1) + 3000? no, that one is two months back; the 9000 one was pulled back = 12000
--    slab: Gold needs 500000 + 10 h + 10 days: host1 has 12 days x 90 min (18 h) -> Gold 25000; host2 650000 but 1 live day -> Silver 10000; host4 800000 no live time -> Silver 10000; host3 and host5 are blocked
select '4a last month: 5 hosts earn, 3,550,000 diamonds, 12,000 reward diamonds (expect 5, 3550000, 12000)' as check, hosts_earning, diamonds_earned, diamonds_rewards
  from public.salary_month_summary(12) where month = to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month', 'YYYY-MM');
select '4b last month: 3 hosts reach a slab (not the suspended or banned ones), payment 45000 (expect 3, 45000.00)' as check, hosts_with_slab, payment_total
  from public.salary_month_summary(12) where month = to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month', 'YYYY-MM');
select '4c last month: 3 payslips (host1, host2, host3), net 30000 in all, 10000 paid (expect 3, 30000.00, 10000.00)' as check, payslips, payslips_usd, paid_usd
  from public.salary_month_summary(12) where month = to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month', 'YYYY-MM');
select '4d a payslip in a month with no earnings still counts (expect 1, 777.00, 0 hosts earning)' as check, payslips, payslips_usd, hosts_earning
  from public.salary_month_summary(12) where month = to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '4 months', 'YYYY-MM');
select '4e twelve rows, newest first, only the current month is "in progress" (expect 12, t, 11)' as check, count(*) as months,
       (array_agg(month order by month desc))[1] = to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM') as newest_first, count(*) filter (where month_ended) as ended
  from public.salary_month_summary(12);

-- 5. an agency manager sees only their agency: the same as the old loop, and none of agency B's host (4, 7)
select set_config('request.jwt.claim.sub', 'b2000000-0000-0000-0000-000000000002', false);
select '5a agency manager, 12 months: same as the old loop (expect 0 / 0 / 12)' as check, pg_temp.same(12, null) as result;
select '5b agency manager: last month 4 hosts earn, not host 4 of the other agency (expect 4, 2750000)' as check, hosts_earning, diamonds_earned
  from public.salary_month_summary(12) where month = to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month', 'YYYY-MM');

-- 6. more than 2,000 hosts in one month: the report shows the biggest 2,000 and so does the summary
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
insert into auth.users (id, email) select md5('x' || i)::uuid, 'x' || i || '@x' from generate_series(1, 2050) i;
insert into public.agencies (id, name) values ('a0000000-0000-0000-0000-0000000000cc', 'Agency C');
insert into public.host_profiles (profile_id, agency_id, status) select md5('x' || i)::uuid, 'a0000000-0000-0000-0000-0000000000cc', 'active' from generate_series(1, 2050) i;
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at)
select md5('x' || i)::uuid, 'gift_received', 'diamonds', 1000 + i, 'test', pg_temp.at(-1, 6, '12:00') from generate_series(1, 2050) i;
select '6a 2,050 hosts earned last month: the summary counts 2,000 like the report, same as the old loop (expect 0 / 0 / 12)' as check, pg_temp.same(12, null) as result;
select '6b last month counts the report''s 2,000 biggest earners (expect 2000 rows in the report; summary hosts_earning 2000)' as check,
       (select count(*) from public.salary_report(to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month', 'YYYY-MM'))) as report_rows,
       (select hosts_earning from public.salary_month_summary(12) where month = to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month', 'YYYY-MM')) as summary_hosts;

create function pg_temp.explain_lines(q text) returns setof text language plpgsql as $$
declare r text;
begin for r in execute 'explain ' || q loop return next r; end loop; end $$;

-- 7. the partial index exists, holds only reversal rows, and the pulled-back question uses it
select '7a the index exists and is partial on grant_reversal (expect t)' as check,
       (select indexdef like '%(reference_id)%' and indexdef like '%grant_reversal%' from pg_indexes where indexname = 'wallet_ledger_reversal_idx') as ok;
set enable_seqscan = off;
select '7b the pulled-back check reads that index (expect t)' as check,
       (select string_agg(plan, ' ') like '%wallet_ledger_reversal_idx%' from (select pg_temp.explain_lines(
         $q$select 1 from public.wallet_ledger l where l.note = 'lucky_box' and not exists (select 1 from public.wallet_ledger x where x.reference_table = 'wallet_ledger' and x.reference_id = l.id and x.kind = 'grant_reversal')$q$)) p(plan)) as ok;
reset enable_seqscan;
