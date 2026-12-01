-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/nov_window_diamonds_rollback_test.sql
-- Proves supabase/rollbacks/20261201100000_down.sql: every re-dated row gets its exact real time back, every wallet is back to what it held before the fix, the November runs are back to
-- their old totals, the log table and the one-off function are gone, running it twice is harmless, and when somebody has already used the panel's Undo on the November run in between
-- the rollback does not give those diamonds back a second time. Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-0000000000a1', 'master@x'),
  ('b1000000-0000-0000-0000-0000000000b1', 'h1@x'), ('b4000000-0000-0000-0000-0000000000b4', 'h4@x');
insert into public.staff_roles (user_id, role) values ('a1000000-0000-0000-0000-0000000000a1', 'admin');
create temp table r (n serial, check_name text, ok boolean);
create function pg_temp.ist(t text) returns timestamptz language sql as $$ select (t::timestamp) at time zone 'Asia/Kolkata' $$;
create function pg_temp.bal(p text) returns bigint language sql as $$ select diamonds from public.wallets where profile_id = p::uuid $$;

-- H1: November 1000, window 500. H4: November gifts 300 + Lucky Box 200, window gift 40 + Lucky Box 60
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_id, note, created_at) values
  ('b1000000-0000-0000-0000-0000000000b1', 'gift_received', 'diamonds', 1000, null, null, pg_temp.ist('2026-11-10 12:00')),
  ('b1000000-0000-0000-0000-0000000000b1', 'gift_received', 'diamonds', 500, null, null, pg_temp.ist('2026-12-01 02:00:00.123456')),
  ('b4000000-0000-0000-0000-0000000000b4', 'gift_received', 'diamonds', 300, null, null, pg_temp.ist('2026-11-10 12:00')),
  ('b4000000-0000-0000-0000-0000000000b4', 'grant', 'diamonds', 200, 'e1000000-0000-0000-0000-0000000000e1', 'lucky_box', pg_temp.ist('2026-11-12 12:00')),
  ('b4000000-0000-0000-0000-0000000000b4', 'gift_received', 'diamonds', 40, null, null, pg_temp.ist('2026-12-01 03:00')),
  ('b4000000-0000-0000-0000-0000000000b4', 'grant', 'diamonds', 60, 'e2000000-0000-0000-0000-0000000000e2', 'lucky_box', pg_temp.ist('2026-12-01 04:30'));
select public._diamond_reset_run_one('2026-11', 'gift', null, true);
select public._diamond_reset_run_one('2026-11', 'reward', null, true);

-- the world just before the fix
create temp table before_bal as select profile_id as id, diamonds as bal from public.wallets;
create temp table before_runs as select id, source, diamonds, wallets from public.diamond_reset_runs where period = '2026-11';
create temp table before_times as select id, created_at from public.wallet_ledger;
create temp table before_ledger as select count(*) as n from public.wallet_ledger;

delete from public.diamond_window_fix_rows;   -- the migration ran once on an empty ledger already
select public._apply_dec1_window_fix();
insert into r(check_name, ok) select '0 after the fix: H1 and H4 hold 0 (the 05:00 reset left exactly the window diamonds), the 3 window rows are on 30 Nov, the supplement is in the runs',
  pg_temp.bal('b1000000-0000-0000-0000-0000000000b1') = 0 and pg_temp.bal('b4000000-0000-0000-0000-0000000000b4') = 0
  and (select count(*) from public.wallet_ledger l join before_times b on b.id = l.id where l.created_at <> b.created_at) = 3
  and (select diamonds from public.diamond_reset_runs where period = '2026-11' and source = 'gift') > (select diamonds from before_runs where source = 'gift');

\i supabase/rollbacks/20261201100000_down.sql

insert into r(check_name, ok) select '1 every re-dated row has its EXACT original time back (microseconds included)',
  not exists (select 1 from public.wallet_ledger l join before_times b on b.id = l.id where l.created_at is distinct from b.created_at);
insert into r(check_name, ok) select '2 every wallet is back to what it held before the fix (H1 500, H4 100)',
  not exists (select 1 from before_bal b where pg_temp.bal(b.id::text) is distinct from b.bal)
  and pg_temp.bal('b1000000-0000-0000-0000-0000000000b1') = 500 and pg_temp.bal('b4000000-0000-0000-0000-0000000000b4') = 100;
insert into r(check_name, ok) select '3 the November runs are back to their old totals',
  not exists (select 1 from before_runs b join public.diamond_reset_runs r2 on r2.id = b.id where r2.diamonds <> b.diamonds or r2.wallets <> b.wallets);
insert into r(check_name, ok) select '4 the log table and the one-off function are gone, the other reset functions are still there',
  to_regclass('public.diamond_window_fix_rows') is null
  and (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname = '_apply_dec1_window_fix') = 0
  and (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('_diamond_reset_plan', '_diamond_reset_run_one', 'admin_undo_diamond_reset')) = 3;
insert into r(check_name, ok) select '5 the rollback is on record (audit row) and the ledger only grew by the give-back rows (one per supplement row: 3, after the 3 the fix wrote)',
  (select count(*) from public.audit_logs where action = 'diamonds.window_fix_undone') = 1
  and (select count(*) from public.wallet_ledger) - (select n from before_ledger) = 3 + 3;

create temp table after_down as select count(*) as n, coalesce(sum(amount), 0) as s from public.wallet_ledger;
\i supabase/rollbacks/20261201100000_down.sql
insert into r(check_name, ok) select '6 running the down script a second time changes nothing and raises nothing',
  (select n from after_down) = (select count(*) from public.wallet_ledger) and (select s from after_down) = (select coalesce(sum(amount), 0) from public.wallet_ledger);

-- ---------- the guard: apply again, an admin Undoes the November gifting run, THEN the rollback
\i supabase/migrations/20261201100000_nov_window_diamonds.sql
select set_config('request.jwt.claim.sub', 'a1000000-0000-0000-0000-0000000000a1', false);
select public.admin_undo_diamond_reset((select id from before_runs where source = 'gift'), '2026-11');
create temp table after_undo as select pg_temp.bal('b1000000-0000-0000-0000-0000000000b1') as h1, pg_temp.bal('b4000000-0000-0000-0000-0000000000b4') as h4;
\i supabase/rollbacks/20261201100000_down.sql
insert into r(check_name, ok) select '7 after an Undo of the gifting run (it gave everything back, supplement included) the rollback does NOT give the gifting supplement back again: H1 unchanged',
  pg_temp.bal('b1000000-0000-0000-0000-0000000000b1') = (select h1 from after_undo);
insert into r(check_name, ok) select '8 ... but it still gives the reward supplement back (that run was not undone): H4 + 60',
  pg_temp.bal('b4000000-0000-0000-0000-0000000000b4') = (select h4 from after_undo) + 60;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
