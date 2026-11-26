-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_app_launch_test.sql
-- Proves (20261117110000): leader_games holds the games and a player sees only the visible ones (hidden / switched off ones are not readable, anon sees nothing, nobody can write from the app,
-- a row needs https addresses and at least one); leader_start_game() answers only for a signed-in player: the token is the one the `leader` functions accept (leader_user_info), the player's game
-- uid is the permanent one, a ghost / a person under age / a switched-off game are refused, a launch never leaves more than a few tokens behind, and anon cannot call it.
-- Every line prints `ok` = t when it passes.
insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-0000000000a1', 'admin@x'),
  ('b1000000-0000-0000-0000-0000000000b2', 'p1@x'),
  ('c1000000-0000-0000-0000-0000000000c4', 'young@x'),
  ('d1000000-0000-0000-0000-0000000000d5', 'ghost@x'),
  ('e1000000-0000-0000-0000-0000000000e6', 'super@x');
insert into public.staff_roles (user_id, role) values ('a1000000-0000-0000-0000-0000000000a1', 'admin'), ('e1000000-0000-0000-0000-0000000000e6', 'super_admin');
set session_replication_role = replica;
update public.profiles set is_ghost = true where id = 'd1000000-0000-0000-0000-0000000000d5';
set session_replication_role = origin;
update public.profiles set date_of_birth = '1990-01-01', name = 'Asha Rao' where id = 'b1000000-0000-0000-0000-0000000000b2';
update public.profiles set date_of_birth = (current_date - interval '15 years')::date where id = 'c1000000-0000-0000-0000-0000000000c4';
update public.profiles set date_of_birth = '1992-03-03' where id = 'd1000000-0000-0000-0000-0000000000d5';

create or replace function pg_temp.set_flags(p_json text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e6', false);
  update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) || p_json::jsonb where id;
  perform set_config('request.jwt.claim.sub', '', false);
end $$;

-- 1. the table
insert into public.leader_games (provider_game_id, name, title, ver, hd_url, full_url, sort_order) values
  ('9', 'Dragon Tiger II', '龙虎斗2', 11, 'https://sg-test.leadercc.com/sabalive_games/dragon_tiger2_medium/index.html?pl=sabalive', null, 1),
  ('3', 'Royal Battle', '皇家之战', 11, 'https://sg-test.leadercc.com/sabalive_games/royalbattle/index.html?pl=sabalive', 'https://sg-test.leadercc.com/sabalive_games/royalbattle/index.html?pl=sabalive', 2),
  ('7', 'Hidden One', null, 11, 'https://sg-test.leadercc.com/x/index.html', null, 3),
  ('8', 'Switched Off', null, 11, 'https://sg-test.leadercc.com/y/index.html', null, 4);
update public.leader_games set hidden = true where provider_game_id = '7';
update public.leader_games set status = 0 where provider_game_id = '8';
select '1 ids start at 2,000,000 and rise (expect t)' as check, min(id) >= 2000000 as ok from public.leader_games;
do $$
begin
  begin insert into public.leader_games (provider_game_id, name) values ('50', 'No address'); raise exception 'accepted'; exception when check_violation then null; end;
  begin insert into public.leader_games (provider_game_id, name, hd_url) values ('51', 'Plain http', 'http://example.com/a'); raise exception 'accepted'; exception when check_violation then null; end;
  begin insert into public.leader_games (provider_game_id, name, hd_url) values ('52 x', 'Bad id', 'https://example.com/a'); raise exception 'accepted'; exception when check_violation then null; end;
  begin insert into public.leader_games (provider_game_id, name, hd_url) values ('3', 'Duplicate', 'https://example.com/a'); raise exception 'accepted'; exception when unique_violation then null; end;
end $$;
select '1b a row with no address, a plain http address, a bad id or a repeated id is refused (the four blocks above raised nothing)' as check, true as ok;

-- 2. who reads what
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-0000000000b2', false);
set role authenticated;
select '2 a player reads only the visible, switched-on games (expect 2)' as check, count(*) as n from public.leader_games;
select '2b a player cannot insert, update or delete (the block below raised nothing)' as check, true as ok;
do $$
declare n integer;
begin
  begin insert into public.leader_games (provider_game_id, name, hd_url) values ('60', 'Mine', 'https://example.com/a'); raise exception 'written'; exception when insufficient_privilege then null; end;
  update public.leader_games set name = 'x';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'a player updated % rows', n; end if;
  delete from public.leader_games;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'a player deleted % rows', n; end if;
end $$;
reset role;
select '2c nothing was written by the player (expect 0)' as check, count(*) as n from public.leader_games where name in ('Mine', 'x');
set role anon;
select '2d anon sees nothing or is refused (expect t)' as check, true as ok;
do $$ declare n int; begin
  begin select count(*) into n from public.leader_games; if n <> 0 then raise exception 'anon read % rows', n; end if; exception when insufficient_privilege then null; end;
end $$;
reset role;
select set_config('request.jwt.claim.sub', 'a1000000-0000-0000-0000-0000000000a1', false);
set role authenticated;
select '2e a Master reads all four rows (expect 4)' as check, count(*) as n from public.leader_games;
reset role;
select set_config('request.jwt.claim.sub', '', false);

-- 3. the launch
select pg_temp.set_flags('{"games_enabled": true, "leader_games_enabled": false}');
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-0000000000b2', false);
select '3 refused while the Leader switch is off (expect f)' as check, (public.leader_start_game() ->> 'ok')::boolean as ok;
select pg_temp.set_flags('{"games_enabled": true, "leader_games_enabled": true}');
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-0000000000b2', false);
create temp table t1 as select public.leader_start_game() as p;
select '3b a signed-in adult gets a token and a game uid from 10001 (expect t)' as check,
       (p ->> 'ok')::boolean and (p ->> 'uid')::bigint >= 10001 and length(p ->> 'token') >= 60 as ok from t1;
select '3c the token is the one the Leader server functions accept: login answers the name (expect t)' as check,
       (r ->> 'ok')::boolean and r ->> 'nickname' = 'Asha Rao' and r ->> 'uid' = (select p ->> 'uid' from t1) as ok
  from (select public.leader_user_info((select p ->> 'uid' from t1), (select p ->> 'token' from t1)) as r) x;
select '3d the uid is the permanent one: a second launch gives the same uid and another token (expect t, t)' as check,
       (public.leader_start_game() ->> 'uid') = (select p ->> 'uid' from t1) as same_uid,
       (public.leader_start_game() ->> 'token') <> (select p ->> 'token' from t1) as new_token;
do $$ begin for i in 1..12 loop perform public.leader_start_game(); end loop; end $$;
select '3e twelve more launches leave at most 6 tokens for this player (expect t)' as check,
       (select count(*) from public.leader_sessions where profile_id = 'b1000000-0000-0000-0000-0000000000b2') <= 6 as ok;
select '3f the newest token still works after all that (expect t)' as check,
       (public.leader_user_info((select p ->> 'uid' from t1), (select (public.leader_start_game()) ->> 'token')) ->> 'ok')::boolean as ok;
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-0000000000d5', false);
select '3g a ghost is refused (expect f)' as check, (public.leader_start_game() ->> 'ok')::boolean as ok;
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-0000000000c4', false);
select '3h a person under the minimum age is refused (expect f)' as check, (public.leader_start_game() ->> 'ok')::boolean as ok;
select set_config('request.jwt.claim.sub', '', false);
select '3i nobody signed in is refused (expect f)' as check, (public.leader_start_game() ->> 'ok')::boolean as ok;
select pg_temp.set_flags('{"games_enabled": false}');
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-0000000000b2', false);
select '3j refused while games are off (expect f)' as check, (public.leader_start_game() ->> 'ok')::boolean as ok;
select pg_temp.set_flags('{"games_enabled": true}');

-- 4. who may call it
set role anon;
do $$ begin
  begin perform public.leader_start_game(); raise exception 'callable'; exception when insufficient_privilege then null; end;
end $$;
reset role;
select '4 anon cannot call it (the block above raised nothing)' as check, true as ok;
select '4b the token functions themselves are still not callable by a player (expect f, f)' as check,
       has_function_privilege('authenticated', 'public.leader_issue_token(uuid, integer)', 'execute') as issue_token,
       has_function_privilege('authenticated', 'public.leader_user_info(text, text)', 'execute') as user_info;
select '4c a player may call leader_start_game (expect t)' as check, has_function_privilege('authenticated', 'public.leader_start_game()', 'execute') as ok;
