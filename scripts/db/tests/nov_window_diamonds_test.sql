-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/nov_window_diamonds_test.sql
-- Proves 20261201100000 (diamonds received 1 Dec 2026 00:00-05:00 India time count as NOVEMBER): the supplementary reset takes what the 05:00 reset left, by the same rule (capped by the wallet,
-- never diamonds that came after 05:00, never a ghost, a pulled-back Lucky Box win is left out), is attached to the existing November runs (their totals grow, the panel's Undo gives it all back),
-- the diamond rows of the window - and only those - are moved to just before midnight on 30 Nov in their original order with the real times logged, Salary now reads them as November,
-- re-dating sends no notice and changes no balance, and it all runs once. Every check prints ok = t.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-0000000000a1', 'master@x'),
  ('b1000000-0000-0000-0000-0000000000b1', 'h1@x'), ('b2000000-0000-0000-0000-0000000000b2', 'h2@x'), ('b3000000-0000-0000-0000-0000000000b3', 'h3@x'),
  ('b4000000-0000-0000-0000-0000000000b4', 'h4@x'), ('b5000000-0000-0000-0000-0000000000b5', 'h5@x'), ('b6000000-0000-0000-0000-0000000000b6', 'ghost@x');
insert into public.staff_roles (user_id, role) values ('a1000000-0000-0000-0000-0000000000a1', 'admin');
update public.profiles set is_ghost = true where id = 'b6000000-0000-0000-0000-0000000000b6';

create temp table r (n serial, check_name text, ok boolean);
create function pg_temp.ist(t text) returns timestamptz language sql as $$ select (t::timestamp) at time zone 'Asia/Kolkata' $$;
create function pg_temp.bal(p text) returns bigint language sql as $$ select diamonds from public.wallets where profile_id = p::uuid $$;
create function pg_temp.id(n integer) returns uuid language sql as $$ select ('b' || n || '000000-0000-0000-0000-0000000000b' || n)::uuid $$;

-- ---------- the situation as it was on 1 Dec at 05:00 (all times India time)
-- H1: November gifts 1000; window gifts 400 (00:00:00) and 100 (04:59:59.999)
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at) values
  (pg_temp.id(1), 'gift_received', 'diamonds', 1000, null, pg_temp.ist('2026-11-10 12:00')),
  (pg_temp.id(1), 'gift_received', 'diamonds', 400, null, pg_temp.ist('2026-12-01 00:00:00')),
  (pg_temp.id(1), 'gift_received', 'diamonds', 100, null, pg_temp.ist('2026-12-01 04:59:59.999'));
-- H2: November 800; window 300 (then withdraws 200 after the reset)
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at) values
  (pg_temp.id(2), 'gift_received', 'diamonds', 800, null, pg_temp.ist('2026-11-10 12:00')),
  (pg_temp.id(2), 'gift_received', 'diamonds', 300, null, pg_temp.ist('2026-12-01 02:00'));
-- H3: November 600; window 150 (then 70 more AFTER 05:00)
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at) values
  (pg_temp.id(3), 'gift_received', 'diamonds', 600, null, pg_temp.ist('2026-11-10 12:00')),
  (pg_temp.id(3), 'gift_received', 'diamonds', 150, null, pg_temp.ist('2026-12-01 01:30'));
-- H4: November gifts 300 + Lucky Box 200; window gift 40, Lucky Box 60, and a Lucky Box win of 50 that was pulled back
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_id, note, created_at) values
  (pg_temp.id(4), 'gift_received', 'diamonds', 300, null, null, pg_temp.ist('2026-11-10 12:00')),
  (pg_temp.id(4), 'grant', 'diamonds', 200, 'e1000000-0000-0000-0000-0000000000e1', 'lucky_box', pg_temp.ist('2026-11-12 12:00')),
  (pg_temp.id(4), 'gift_received', 'diamonds', 40, null, null, pg_temp.ist('2026-12-01 03:00')),
  (pg_temp.id(4), 'grant', 'diamonds', 60, 'e2000000-0000-0000-0000-0000000000e2', 'lucky_box', pg_temp.ist('2026-12-01 02:00'));
insert into public.wallet_ledger (id, profile_id, kind, currency, amount, reference_id, note, created_at) values
  ('d1000000-0000-0000-0000-0000000000d1', pg_temp.id(4), 'grant', 'diamonds', 50, 'e3000000-0000-0000-0000-0000000000e3', 'lucky_box', pg_temp.ist('2026-12-01 01:00'));
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, reference_id, note, created_at) values
  (pg_temp.id(4), 'grant_reversal', 'diamonds', -50, 'wallet_ledger', 'd1000000-0000-0000-0000-0000000000d1', 'pull back', pg_temp.ist('2026-12-01 03:30'));
-- H5: November 100 + one at 23:59:59 on 30 Nov; at exactly 05:00:00 on 1 Dec a gift of 10 (NOT in the window); an admin grant of 25 inside the window (not a gift)
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at) values
  (pg_temp.id(5), 'gift_received', 'diamonds', 100, null, pg_temp.ist('2026-11-05 12:00')),
  (pg_temp.id(5), 'gift_received', 'diamonds', 20, null, pg_temp.ist('2026-11-30 23:59:59')),
  (pg_temp.id(5), 'gift_received', 'diamonds', 10, null, pg_temp.ist('2026-12-01 05:00:00')),
  (pg_temp.id(5), 'grant', 'diamonds', 25, 'bonus', pg_temp.ist('2026-12-01 02:00'));
-- a ghost somebody put diamonds on in the window
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at) values
  (pg_temp.id(6), 'gift_received', 'diamonds', 90, null, pg_temp.ist('2026-12-01 02:30'));

-- ---------- the 05:00 reset, as it ran (the real functions)
select public._diamond_reset_run_one('2026-11', 'gift', null, true);
select public._diamond_reset_run_one('2026-11', 'reward', null, true);
-- ---------- what happened after 05:00
insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at) values
  (pg_temp.id(2), 'withdrawal', 'diamonds', -200, null, pg_temp.ist('2026-12-01 09:00')),
  (pg_temp.id(3), 'gift_received', 'diamonds', 70, null, pg_temp.ist('2026-12-01 08:00')),
  (pg_temp.id(3), 'withdrawal', 'diamonds', -100, null, pg_temp.ist('2026-12-01 09:30'));    -- H3 holds 120: 70 are December's (after 05:00), so only 50 of its 150 window diamonds are still there

-- before the fix: the numbers the plan below is checked against
create temp table before_bal as select p.id, coalesce((select diamonds from public.wallets w where w.profile_id = p.id), 0) as bal from public.profiles p where p.id::text like 'b_000000-%';
create temp table before_runs as select source, diamonds, wallets, id from public.diamond_reset_runs where period = '2026-11';
create temp table before_times as select id, created_at from public.wallet_ledger;
create temp table before_notes as select count(*) as n from public.notifications;

insert into r(check_name, ok) select '0 the situation: after the 05:00 reset H1 holds 500 (all window), H2 100 after its withdrawal, H3 120 (150 window + 70 later - 100 withdrawn), H4 150, H5 35',
  pg_temp.bal(pg_temp.id(1)::text) = 500 and pg_temp.bal(pg_temp.id(2)::text) = 100 and pg_temp.bal(pg_temp.id(3)::text) = 120
  and pg_temp.bal(pg_temp.id(4)::text) = 150 and pg_temp.bal(pg_temp.id(5)::text) = 35 and pg_temp.bal(pg_temp.id(6)::text) = 90;

-- ---------- the fix (the migration already ran it once on an empty ledger: clear its log to run it on this one)
delete from public.diamond_window_fix_rows;
create temp table fix as select public._apply_dec1_window_fix() as r;

insert into r(check_name, ok) select '1 it reports what it did: 8 rows moved, gifting 690 diamonds from 4 wallets, reward 60 from 1',
  (select (r ->> 'done')::boolean and (r ->> 'redated')::int = 8 and (r ->> 'gift_diamonds')::bigint = 690 and (r ->> 'gift_wallets')::int = 4
          and (r ->> 'reward_diamonds')::bigint = 60 and (r ->> 'reward_wallets')::int = 1 from fix);
insert into r(check_name, ok) select '2 balances: H1 0, H2 0 (it only held 100), H3 70 (it took only 50: the 70 that came after 05:00 are kept), H4 50, H5 35 (no gift in the window), the ghost 90 (never touched)',
  pg_temp.bal(pg_temp.id(1)::text) = 0 and pg_temp.bal(pg_temp.id(2)::text) = 0 and pg_temp.bal(pg_temp.id(3)::text) = 70
  and pg_temp.bal(pg_temp.id(4)::text) = 50 and pg_temp.bal(pg_temp.id(5)::text) = 35 and pg_temp.bal(pg_temp.id(6)::text) = 90;
insert into r(check_name, ok) select '3 no wallet went below zero and nobody lost more than the window gave them',
  not exists (select 1 from public.wallets where diamonds < 0)
  and (select sum(b.bal) - sum(pg_temp.bal(b.id::text)) from before_bal b where b.id <> pg_temp.id(6)) = 690 + 60;

-- the run records
insert into r(check_name, ok) select '4 the November runs grew by what was taken: gifting 2820 -> 3510 diamonds (5 wallets), reward 150 -> 210 (1 wallet)',
  (select diamonds = 3510 and wallets = 5 from public.diamond_reset_runs where period = '2026-11' and source = 'gift')
  and (select diamonds = 210 and wallets = 1 from public.diamond_reset_runs where period = '2026-11' and source = 'reward')
  and (select diamonds = 2820 and wallets = 5 from before_runs where source = 'gift') and (select diamonds = 150 and wallets = 1 from before_runs where source = 'reward');
insert into r(check_name, ok) select '5 every supplement row points at its November run, is a grant_reversal and says what it is',
  (select count(*) from public.wallet_ledger l join public.diamond_window_fix_rows f on f.ledger_id = l.id and f.role = 'supplement'
    where l.kind = 'grant_reversal' and l.reference_table = 'diamond_reset_runs' and l.note like 'Diamond reset 2026-11 (%, 1 Dec 00:00-05:00 added)'
      and l.reference_id in (select id from public.diamond_reset_runs where period = '2026-11')) = 5
  and (select count(*) from public.diamond_window_fix_rows where role = 'supplement') = 5;

-- the re-dating
insert into r(check_name, ok) select '6 the 8 window diamond rows are now between 23:59:58 and 23:59:59 on 30 Nov (India time), all of them logged with their real time',
  (select count(*) from public.diamond_window_fix_rows where role = 'redated') = 8
  and (select count(*) from public.diamond_window_fix_rows f join public.wallet_ledger l on l.id = f.ledger_id
        where f.role = 'redated' and l.created_at >= pg_temp.ist('2026-11-30 23:59:58') and l.created_at < pg_temp.ist('2026-11-30 23:59:59')
          and f.original_created_at >= pg_temp.ist('2026-12-01 00:00:00') and f.original_created_at < pg_temp.ist('2026-12-01 05:00:00')) = 8;
insert into r(check_name, ok) select '7 their order is kept (by original time, then id)',
  (select array_agg(l.id order by l.created_at, l.id) = array_agg(l.id order by f.original_created_at, l.id)
     from public.diamond_window_fix_rows f join public.wallet_ledger l on l.id = f.ledger_id where f.role = 'redated');
insert into r(check_name, ok) select '8 nothing else was moved: the 05:00:00 gift, the Nov 30 23:59:59 gift, the admin grant, the later gift, the withdrawal, the pull-back and every November row keep their time',
  not exists (select 1 from before_times b join public.wallet_ledger l on l.id = b.id
               where l.created_at is distinct from b.created_at and l.id not in (select ledger_id from public.diamond_window_fix_rows where role = 'redated'));
insert into r(check_name, ok) select '9 a gift at exactly 05:00:00 is not in the window; the admin grant inside it is not a gift: both stay on 1 Dec',
  (select created_at from public.wallet_ledger where profile_id = pg_temp.id(5) and amount = 10) = pg_temp.ist('2026-12-01 05:00:00')
  and (select created_at from public.wallet_ledger where profile_id = pg_temp.id(5) and note = 'bonus') = pg_temp.ist('2026-12-01 02:00:00');
insert into r(check_name, ok) select '10 the pulled-back Lucky Box win moved with the others (it is November''s) but was not taken again',
  (select created_at from public.wallet_ledger where id = 'd1000000-0000-0000-0000-0000000000d1') < pg_temp.ist('2026-12-01 00:00:00')
  and (select created_at from public.wallet_ledger where kind = 'grant_reversal' and reference_id = 'd1000000-0000-0000-0000-0000000000d1') = pg_temp.ist('2026-12-01 03:30:00')
  and (select sum(amount) from public.diamond_window_fix_rows f where f.role = 'supplement' and f.profile_id = pg_temp.id(4)) = 100;

-- the reports now read November
create temp table novtab as select profile_id, sum(amount) as d from public.wallet_ledger
  where currency = 'diamonds' and kind = 'gift_received' and created_at >= pg_temp.ist('2026-11-01 00:00') and created_at < pg_temp.ist('2026-12-01 00:00') group by 1;
create temp table dectab as select profile_id, sum(amount) as d from public.wallet_ledger
  where currency = 'diamonds' and kind = 'gift_received' and created_at >= pg_temp.ist('2026-12-01 00:00') and created_at < pg_temp.ist('2027-01-01 00:00') group by 1;
insert into r(check_name, ok) select '11 by the Salary report''s own window, November now holds the gifts (H1 1500, H2 1100, H3 750, H4 340, H5 120 + 0) and December only what came at 05:00 or later (H3 70, H5 10)',
  (select d from novtab where profile_id = pg_temp.id(1)) = 1500 and (select d from novtab where profile_id = pg_temp.id(2)) = 1100 and (select d from novtab where profile_id = pg_temp.id(3)) = 750
  and (select d from novtab where profile_id = pg_temp.id(4)) = 340 and (select d from novtab where profile_id = pg_temp.id(5)) = 120
  and (select d from dectab where profile_id = pg_temp.id(3)) = 70 and (select d from dectab where profile_id = pg_temp.id(5)) = 10
  and not exists (select 1 from dectab where profile_id in (pg_temp.id(1), pg_temp.id(2), pg_temp.id(4)));
-- and through the real Salary function, as a Master
select set_config('request.jwt.claim.sub', 'a1000000-0000-0000-0000-0000000000a1', false);
create temp table sal as select host_id, diamonds_earned, diamonds_rewards from public.salary_report('2026-11');
insert into r(check_name, ok) select '12 salary_report(''2026-11'') itself: H1 earned 1500, H3 750, H4 340 gifting and 260 Lucky Box (200 + 60; the pulled-back 50 nets out)',
  (select diamonds_earned from sal where host_id = pg_temp.id(1)) = 1500 and (select diamonds_earned from sal where host_id = pg_temp.id(3)) = 750
  and (select diamonds_earned from sal where host_id = pg_temp.id(4)) = 340 and (select diamonds_rewards from sal where host_id = pg_temp.id(4)) = 260;
reset role;

-- no notice for the re-dating itself, one standard notice per supplement row
insert into r(check_name, ok) select '13 the five supplement rows each sent the standard "reclaimed by an admin" notice and nothing else was sent',
  (select count(*) from public.notifications) - (select n from before_notes) = 5
  and (select count(*) from public.notifications n where n.body like '%were reclaimed from your wallet by an admin' and n.profile_id in (pg_temp.id(1), pg_temp.id(2), pg_temp.id(3), pg_temp.id(4))) >= 5;

-- once only
create temp table after_rows as select count(*) as n from public.wallet_ledger;
create temp table fix2 as select public._apply_dec1_window_fix() as r;
insert into r(check_name, ok) select '14 running it again does nothing (no new row, no new balance change)',
  (select not (r ->> 'done')::boolean from fix2) and (select n from after_rows) = (select count(*) from public.wallet_ledger)
  and pg_temp.bal(pg_temp.id(3)::text) = 70;

-- nobody can call it
insert into r(check_name, ok) select '15 nobody but the database owner can call the one-off function or read the log',
  not has_function_privilege('anon', 'public._apply_dec1_window_fix()', 'execute') and not has_function_privilege('authenticated', 'public._apply_dec1_window_fix()', 'execute')
  and not has_table_privilege('anon', 'public.diamond_window_fix_rows', 'select') and not has_table_privilege('authenticated', 'public.diamond_window_fix_rows', 'insert');

-- the panel's Undo of the November gifting run gives back everything, supplement included
select set_config('request.jwt.claim.sub', 'a1000000-0000-0000-0000-0000000000a1', false);
select public.admin_undo_diamond_reset((select id from before_runs where source = 'gift'), '2026-11');
insert into r(check_name, ok) select '16 Undo of the November gifting run: H1 gets back its 1000 + 500 (1500), H3 gets 600 + 50 back (70 + 650 = 720)',
  pg_temp.bal(pg_temp.id(1)::text) = 1500 and pg_temp.bal(pg_temp.id(3)::text) = 720;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
