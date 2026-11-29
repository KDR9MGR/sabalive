-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/salary_month_summary_fast_rollback_test.sql
-- Proves supabase/rollbacks/20261128100000_down.sql: the partial index is gone, salary_month_summary() is the old loop again (it reads salary_report()) and still returns the same
-- numbers, nobody gained the right to call it, salary_report() was never touched, and running the script twice is harmless.
set time zone 'UTC';
insert into auth.users (id, email) values ('b1000000-0000-0000-0000-000000000001', 'master@x'), ('c1000000-0000-0000-0000-000000000001', 'host1@x');
insert into public.agencies (id, name) values ('a0000000-0000-0000-0000-00000000000a', 'Agency A');
insert into public.staff_roles (user_id, role) values ('b1000000-0000-0000-0000-000000000001', 'admin');
insert into public.host_profiles (profile_id, agency_id, status) values ('c1000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-00000000000a', 'active');
insert into public.salary_slabs (name, min_diamonds, payment_usd) values ('Bronze', 100000, 2000);
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at)
values ('c1000000-0000-0000-0000-000000000001', 'gift_received', 'diamonds', 400000, 'test',
        ((date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month' + interval '9 days') + time '12:00') at time zone 'Asia/Kolkata');
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);

create function pg_temp.last_month() returns text language sql stable as $$ select to_char(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month', 'YYYY-MM') $$;
create function pg_temp.body() returns text language sql stable as $$ select pg_get_functiondef('public.salary_month_summary(integer, uuid)'::regprocedure) $$;
create function pg_temp.report_body() returns text language sql stable as $$ select md5(pg_get_functiondef('public.salary_report(text, uuid)'::regprocedure)) $$;
create table pg_temp.before as select pg_temp.report_body() as report_md5;

select '0 before the rollback: the new one-pass summary, the index exists (expect f, t)' as check,
       pg_temp.body() like '%salary_report(%' as reads_report, exists (select 1 from pg_indexes where indexname = 'wallet_ledger_reversal_idx') as index_exists;

\i supabase/rollbacks/20261128100000_down.sql

select '1 the partial index is gone (expect f)' as check, exists (select 1 from pg_indexes where indexname = 'wallet_ledger_reversal_idx') as index_exists;
select '2 the summary is the old loop again: it reads salary_report (expect t)' as check, pg_temp.body() like '%salary_report(%' as reads_report;
select '3 it still answers, with last month''s gift diamonds (expect 1 host earning, 400000 diamonds, 1 reaching the slab, 2000.00)' as check, hosts_earning, diamonds_earned, hosts_with_slab, payment_total
  from public.salary_month_summary(12) where month = pg_temp.last_month();
select '4 anon cannot call it, authenticated can (expect f, t)' as check,
       has_function_privilege('anon', 'public.salary_month_summary(integer, uuid)', 'execute') as anon_can,
       has_function_privilege('authenticated', 'public.salary_month_summary(integer, uuid)', 'execute') as authenticated_can;
select '5 salary_report was never touched (expect t)' as check, pg_temp.report_body() = (select report_md5 from pg_temp.before) as unchanged;

\i supabase/rollbacks/20261128100000_down.sql
select '6 a second run is harmless: still the old loop, still no index (expect t, f)' as check, pg_temp.body() like '%salary_report(%' as reads_report, exists (select 1 from pg_indexes where indexname = 'wallet_ledger_reversal_idx') as index_exists;
