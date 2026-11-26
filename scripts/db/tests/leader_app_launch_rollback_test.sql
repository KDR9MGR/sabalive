-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_app_launch_rollback_test.sql
-- Proves the down script of 20261117110000: the games table and the launch function go, the server API of 20261116100000 (tokens, login, bets) is untouched and still works,
-- a second rollback is harmless, and the migration can be applied again.
insert into auth.users (id, email) values ('b1000000-0000-0000-0000-0000000000b2', 'p1@x'), ('e1000000-0000-0000-0000-0000000000e6', 'super@x');
insert into public.staff_roles (user_id, role) values ('e1000000-0000-0000-0000-0000000000e6', 'super_admin');
update public.profiles set date_of_birth = '1990-01-01' where id = 'b1000000-0000-0000-0000-0000000000b2';
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e6', false);
update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"games_enabled": true, "leader_games_enabled": true}'::jsonb where id;
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-0000000000b2', false);
insert into public.leader_games (provider_game_id, name, hd_url) values ('9', 'Dragon Tiger II', 'https://sg-test.leadercc.com/a/index.html');
select '1 before: a launch works (expect t)' as check, (public.leader_start_game() ->> 'ok')::boolean as ok;

\i supabase/rollbacks/20261117110000_down.sql

select '2 the table and the function are gone (expect 0, 0)' as check,
       (select count(*) from information_schema.tables where table_schema = 'public' and table_name = 'leader_games') as tbl,
       (select count(*) from pg_proc where proname = 'leader_start_game') as fn;
select '3 the server API is untouched (expect t, t)' as check,
       (public.leader_issue_token('b1000000-0000-0000-0000-0000000000b2') ->> 'ok')::boolean as token_works,
       (select count(*) from pg_proc where proname in ('leader_user_info', 'leader_apply_coin', 'leader_supply_order', 'leader_log_event')) = 4 as functions_there;

\i supabase/rollbacks/20261117110000_down.sql
select '4 a second rollback is harmless (expect 0)' as check, count(*) as n from pg_proc where proname = 'leader_start_game';

\i supabase/migrations/20261117110000_leader_app_launch.sql
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-0000000000b2', false);
select '5 re-applied: a launch works again (expect t)' as check, (public.leader_start_game() ->> 'ok')::boolean as ok;
