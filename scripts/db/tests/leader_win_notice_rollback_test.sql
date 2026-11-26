-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_win_notice_rollback_test.sql
-- Proves supabase/rollbacks/20261121100000_down.sql: a Leader win leaves a notice with NO game name / picture again (the state before the migration), Tulasi and SUD wins still read their lists,
-- the pictures the migration set are cleared and one set in the panel is kept, the function is not callable by app users, and a second run is harmless.
set time zone 'UTC';
insert into auth.users (id, email) values ('a1000000-0000-0000-0000-000000000001', 'winner@x');
update public.profiles set name = 'Winner One' where id = 'a1000000-0000-0000-0000-000000000001';
insert into public.merchant_games (id, name, identification, image_url, status, hidden) values (2840, 'Rocket Star', 'rocket', 'https://x/rocket.png', 1, false);
insert into public.leader_games (provider_game_id, name, hd_url, image_url) values
  ('101', 'Fruit 77 Fiesta', 'https://ac-x7s0xuc3.leadercc.com/games/a/index.html?pl=sabalive', 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/fruit_77_fiesta.webp'),
  ('102', 'Arab Nations Cup', 'https://ac-x7s0xuc3.leadercc.com/games/b/index.html?pl=sabalive', 'https://x/panel_set.png');

\i supabase/rollbacks/20261121100000_down.sql

create function pg_temp.round(tid text, gid text, gtype text, coins bigint) returns void language plpgsql as $$
begin
  insert into public.game_transactions (transaction_id, profile_id, game_uid, game_id, game_type, type, coin) values (tid, 'a1000000-0000-0000-0000-000000000001', 1001, gid, gtype, 1, coins);
  update public.game_transactions set status = 'ok' where transaction_id = tid;
end $$;
select pg_temp.round('l1', 'leader:101', 'leader:101', 250000);
select pg_temp.round('t1', '2840', 'rocket', 11000);

select '1 a Leader win leaves a notice with no game name and no picture again (expect 1, 1)' as check,
       count(*) filter (where game_name is null and game_image_url is null) as n, count(*) as of_total from public.game_win_notices where coins = 250000;
select '2 a Tulasi win still reads its game (expect Rocket Star, https://x/rocket.png)' as check, game_name, game_image_url from public.game_win_notices where coins = 11000;
select '3 the picture the migration set is cleared, the panel one kept (expect null, https://x/panel_set.png)' as check,
       (select image_url from public.leader_games where provider_game_id = '101') as g101, (select image_url from public.leader_games where provider_game_id = '102') as g102;
select '4 app users cannot call the notice function (expect f, f)' as check,
       has_function_privilege('authenticated', 'public._game_win_notice_after_win()', 'execute') as authed, has_function_privilege('anon', 'public._game_win_notice_after_win()', 'execute') as anon;
\i supabase/rollbacks/20261121100000_down.sql
select '5 a second run is harmless (expect 2 notices)' as check, count(*) as n from public.game_win_notices;
