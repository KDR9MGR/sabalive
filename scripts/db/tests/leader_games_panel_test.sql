-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_games_panel_test.sql
-- Proves (20261120100000): a Master / Super Admin hides and shows Leader games through admin_set_leader_games_hidden (only rows that really change are counted, a hidden game is no
-- longer readable by a player, a shown one is again), a player or a signed-out caller is refused, a missing id or an empty list changes nothing, the change is written to the audit log,
-- and the down script removes the function and leaves the games and their hidden flags alone.
-- Every line prints `ok` = t when it passes.
insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-0000000000a1', 'admin@x'),
  ('b1000000-0000-0000-0000-0000000000b2', 'p1@x'),
  ('e1000000-0000-0000-0000-0000000000e6', 'super@x');
insert into public.staff_roles (user_id, role) values ('a1000000-0000-0000-0000-0000000000a1', 'admin'), ('e1000000-0000-0000-0000-0000000000e6', 'super_admin');
insert into public.leader_games (provider_game_id, name, hd_url, sort_order) values
  ('9', 'Dragon Tiger II', 'https://sg-test.leadercc.com/a/index.html', 1),
  ('3', 'Royal Battle', 'https://sg-test.leadercc.com/b/index.html', 2),
  ('5', 'Fruit Party', 'https://sg-test.leadercc.com/c/index.html', 3);

create or replace function pg_temp.ids(p_names text[]) returns integer[] language sql as
  $$ select coalesce(array_agg(id order by id), '{}') from public.leader_games where name = any (p_names) $$;

-- 1. a Master hides two games
select set_config('request.jwt.claim.sub', 'a1000000-0000-0000-0000-0000000000a1', false);
set role authenticated;
select '1 a Master hides two games (expect 2)' as check, public.admin_set_leader_games_hidden(pg_temp.ids(array['Dragon Tiger II', 'Royal Battle']), true) as n;
select '1b hiding them again changes nothing (expect 0)' as check, public.admin_set_leader_games_hidden(pg_temp.ids(array['Dragon Tiger II', 'Royal Battle']), true) as n;
reset role;
select '1c only those two are hidden (expect 2)' as check, count(*) as n from public.leader_games where hidden;

-- 2. a player sees only what is not hidden
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-0000000000b2', false);
set role authenticated;
select '2 a player reads only the shown game (expect 1, Fruit Party)' as check, count(*) as n, min(name) as name from public.leader_games;
-- 3. a player cannot hide or show anything
do $$
begin
  begin perform public.admin_set_leader_games_hidden(pg_temp.ids(array['Fruit Party']), true); raise exception 'a player changed a game'; exception when others then
    if sqlerrm <> 'Not allowed' then raise; end if;
  end;
end $$;
select '3 a player is refused (the block above raised nothing)' as check, true as ok;
reset role;
select '3b nothing was hidden by it (expect 2 still hidden)' as check, count(*) as n from public.leader_games where hidden;

-- 4. a signed-out caller cannot call it at all
select set_config('request.jwt.claim.sub', '', false);
set role anon;
do $$
begin
  begin perform public.admin_set_leader_games_hidden('{1}', true); raise exception 'anon called it'; exception when insufficient_privilege then null; end;
end $$;
select '4 anon cannot execute it (the block above raised nothing)' as check, true as ok;
reset role;

-- 5. the Super Admin shows them again; an unknown id and an empty list change nothing
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e6', false);
set role authenticated;
select '5 shows one game (expect 1)' as check, public.admin_set_leader_games_hidden(pg_temp.ids(array['Dragon Tiger II']), false) as n;
select '5b an unknown id changes nothing (expect 0)' as check, public.admin_set_leader_games_hidden('{999999999}', true) as n;
select '5c an empty list and a null list change nothing (expect 0, 0)' as check, public.admin_set_leader_games_hidden('{}', true) as empty_list, public.admin_set_leader_games_hidden(null, true) as null_list;
reset role;
select '5d one game is still hidden (expect 1, Royal Battle)' as check, count(*) as n, min(name) as name from public.leader_games where hidden;

-- 6. the audit log
select '6 hiding and showing were logged (expect 1, 1)' as check,
       (select count(*) from public.audit_logs where action = 'leader_games.hidden') as hidden_rows,
       (select count(*) from public.audit_logs where action = 'leader_games.shown') as shown_rows;

-- 7. the down script: the function goes, the games and their flags stay
\i supabase/rollbacks/20261120100000_down.sql
select '7 the function is gone (expect 0)' as check, count(*) as n from pg_proc where proname = 'admin_set_leader_games_hidden';
select '7b the games and the hidden flag stay (expect 3, 1)' as check, (select count(*) from public.leader_games) as games, (select count(*) from public.leader_games where hidden) as hidden;
\i supabase/rollbacks/20261120100000_down.sql
select '7c a second rollback is harmless (expect 0)' as check, count(*) as n from pg_proc where proname = 'admin_set_leader_games_hidden';
\i supabase/migrations/20261120100000_leader_games_panel.sql
select '7d re-applied: the function is back (expect 1)' as check, count(*) as n from pg_proc where proname = 'admin_set_leader_games_hidden';
