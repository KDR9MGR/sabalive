-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_api_rollback_test.sql
-- Proves supabase/rollbacks/20261116100000_down.sql: every Leader object is gone, the coins a Leader game already moved stay in the ledger (real money history),
-- Tulasi / SUD are untouched, a second run is harmless, and the migration applies again.
insert into auth.users (id, email) values ('b1000000-0000-0000-0000-0000000000b2', 'p1@x'), ('e1000000-0000-0000-0000-0000000000e6', 'super@x');
insert into public.staff_roles (user_id, role) values ('e1000000-0000-0000-0000-0000000000e6', 'super_admin');
update public.profiles set date_of_birth = '1990-01-01' where id = 'b1000000-0000-0000-0000-0000000000b2';
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, note) values ('b1000000-0000-0000-0000-0000000000b2', 'purchase', 'coins', 1000, 'coin_purchases', 'funds');
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e6', false);
update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"games_enabled": true, "leader_games_enabled": true}'::jsonb where id;
create temp table tk as select public.leader_issue_token('b1000000-0000-0000-0000-0000000000b2') as p;
select '1 before: a bet works (expect 0)' as check,
       (public.leader_apply_coin((p ->> 'uid'), (p ->> 'token'), 'o1', '101', 'r1', 100, 1, 1, '', '') ->> 'code')::int as code from tk;

\i supabase/rollbacks/20261116100000_down.sql

select '2 every Leader object is gone (expect 0, 0)' as check,
       (select count(*) from pg_proc where proname like 'leader\_%' or proname like '\_leader\_%') as fns,
       (select count(*) from information_schema.tables where table_schema = 'public' and table_name in ('leader_sessions', 'leader_events', 'leader_supply_orders')) as tbls;
select '3 the coins that were moved stay in the ledger (expect -100)' as check, amount from public.wallet_ledger where kind = 'game_bet' and note = 'leader:101';
select '4 Tulasi and SUD are untouched (expect 1, 1)' as check,
       (select count(*) from pg_proc where proname = 'game_apply_balance') as tulasi,
       (select count(*) from pg_proc where proname = 'sud_apply_score') as sud;

\i supabase/rollbacks/20261116100000_down.sql
select '5 a second rollback is harmless (expect 0)' as check, count(*) as n from pg_proc where proname = 'leader_apply_coin';

\i supabase/migrations/20261116100000_leader_games_api.sql
create temp table tk2 as select public.leader_issue_token('b1000000-0000-0000-0000-0000000000b2') as p;
select '6 re-applied: a token and a bet work again (expect 0)' as check,
       (public.leader_apply_coin((p ->> 'uid'), (p ->> 'token'), 'o2', '101', 'r2', 50, 1, 1, '', '') ->> 'code')::int as code from tk2;
