-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_win_notice_test.sql
-- Proves (20261121100000_leader_win_notice_game): a LEADER game win (game_id / game_type 'leader:<id>', written 'pending' then 'ok' like every provider) leaves a notice that carries the game's NAME and
-- PICTURE from `leader_games`; a Leader game without a picture still carries its name; a Leader game id that happens to equal a Tulasi game id is NOT read as the Tulasi game (the wrong name /
-- picture the 'leader:' prefix exists to prevent); Tulasi and SUD wins still read their own lists; the 5,000 threshold, bets, rejected rounds, ghosts and the "a notice problem never blocks a payout"
-- rule are unchanged; the picture update of the migration fills only EMPTY pictures of games 101-109 and never replaces one set in the panel.
-- Every line ends in ok = t; the last line says ALL PASSED or how many failed.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-000000000001', 'winner@x'), ('a2000000-0000-0000-0000-000000000002', 'ghost@x');
set session_replication_role = replica;
update public.profiles set is_ghost = true where id = 'a2000000-0000-0000-0000-000000000002';
set session_replication_role = origin;
update public.profiles set name = 'Winner One', avatar_url = 'https://x/avatar.png' where id = 'a1000000-0000-0000-0000-000000000001';
-- a Tulasi game whose id is the same number as a Leader game id on purpose
insert into public.merchant_games (id, name, identification, image_url, status, hidden) values (107, 'Tulasi Seven', 'seven', 'https://x/tulasi7.png', 1, false);
insert into public.sud_games (id, provider_game_id, name, image_url, uses_coins, status) values (1000001, '9000000000000000002', 'Ludo Master', 'https://x/ludo.png', true, 1);
insert into public.leader_games (provider_game_id, name, hd_url, image_url) values
  ('107', 'Fruit Party', 'https://ac-x7s0xuc3.leadercc.com/games/fruit_party_medium/index.html?pl=sabalive', 'https://x/fruit_party.webp'),
  ('105', 'Teen Patti',  'https://ac-x7s0xuc3.leadercc.com/games/in_teen_patti_medium/index.html?pl=sabalive', null);

create temp table r (n serial, check_name text, ok boolean);
create function pg_temp.round(tid text, who uuid, gid text, gtype text, typ int, coins bigint, final text default 'ok') returns void language plpgsql as $$
begin
  insert into public.game_transactions (transaction_id, profile_id, game_uid, game_id, game_type, type, coin, ext) values (tid, who, 1001, gid, gtype, typ, coins, case when gtype like 'leader:%' then 'leader' end);
  update public.game_transactions set status = final where transaction_id = tid;
end $$;

-- exactly the shape leader_apply_coin writes: game_id and game_type both 'leader:<id>'
select pg_temp.round('l1', 'a1000000-0000-0000-0000-000000000001', 'leader:107', 'leader:107', 1, 250000);
insert into r(check_name, ok) select '1 a Leader win leaves a notice with the game name and picture from leader_games',
  (select count(*) from public.game_win_notices) = 1
  and (select (winner_name, game_name, game_image_url, coins)::text from public.game_win_notices)
      = '("Winner One","Fruit Party",https://x/fruit_party.webp,250000)';

select pg_temp.round('l2', 'a1000000-0000-0000-0000-000000000001', 'leader:105', 'leader:105', 1, 90000);
insert into r(check_name, ok) select '2 a Leader game with no picture yet still carries its name (the picture is empty)',
  (select count(*) from public.game_win_notices where game_name = 'Teen Patti' and game_image_url is null and coins = 90000) = 1;

insert into r(check_name, ok) select '3 a Leader game id equal to a Tulasi id is NOT read as the Tulasi game',
  (select count(*) from public.game_win_notices where game_name = 'Tulasi Seven') = 0;

select pg_temp.round('l3', 'a1000000-0000-0000-0000-000000000001', 'leader:999', 'leader:999', 1, 70000);
insert into r(check_name, ok) select '4 a Leader game that is not in the list still shows the win (name and picture empty)',
  (select count(*) from public.game_win_notices where coins = 70000 and game_name is null and game_image_url is null) = 1;

select pg_temp.round('l4', 'a1000000-0000-0000-0000-000000000001', 'leader:107', 'leader:107', 1, 4999);
select pg_temp.round('l5', 'a1000000-0000-0000-0000-000000000001', 'leader:107', 'leader:107', 0, 900000);
select pg_temp.round('l6', 'a1000000-0000-0000-0000-000000000001', 'leader:107', 'leader:107', 1, 80000, 'rejected');
select pg_temp.round('l7', 'a2000000-0000-0000-0000-000000000002', 'leader:107', 'leader:107', 1, 60000);
insert into r(check_name, ok) select '5 below 5,000, a bet, a rejected round and a ghost still leave nothing', (select count(*) from public.game_win_notices) = 3;

select pg_temp.round('t1', 'a1000000-0000-0000-0000-000000000001', '107', 'seven', 1, 11000);
insert into r(check_name, ok) select '6 a Tulasi win (numeric game id 107) still reads merchant_games',
  (select count(*) from public.game_win_notices where coins = 11000 and game_name = 'Tulasi Seven' and game_image_url = 'https://x/tulasi7.png') = 1;

select pg_temp.round('s1', 'a1000000-0000-0000-0000-000000000001', '9000000000000000002', 'sud:9000000000000000002', 1, 12345);
insert into r(check_name, ok) select '7 a SUD win still reads sud_games',
  (select count(*) from public.game_win_notices where coins = 12345 and game_name = 'Ludo Master' and game_image_url = 'https://x/ludo.png') = 1;

-- a notice that cannot be written never blocks the payout
alter table public.game_win_notices add constraint zz_always_fails check (coins < 0) not valid;
select pg_temp.round('l8', 'a1000000-0000-0000-0000-000000000001', 'leader:107', 'leader:107', 1, 9999);
insert into r(check_name, ok) select '8 when the notice cannot be written the Leader transaction is still accepted',
  (select status from public.game_transactions where transaction_id = 'l8') = 'ok' and (select count(*) from public.game_win_notices where coins = 9999) = 0;
alter table public.game_win_notices drop constraint zz_always_fails;

-- the migration's picture update (the same statement, run here on fresh rows): fills EMPTY pictures of 101-109 only, never a picture set in the panel
insert into public.leader_games (provider_game_id, name, hd_url, image_url) values
  ('101', 'Fruit 77 Fiesta', 'https://ac-x7s0xuc3.leadercc.com/games/fruit_77_fiesta/index.html?pl=sabalive', null),
  ('102', 'Arab Nations Cup', 'https://ac-x7s0xuc3.leadercc.com/games/arabnationscup/index.html?pl=sabalive', 'https://x/panel_set.png'),
  ('555', 'Not ours', 'https://ac-x7s0xuc3.leadercc.com/games/x/index.html?pl=sabalive', null);
update public.leader_games g
   set image_url = 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/' || v.file, updated_at = now()
  from (values
    ('101', 'fruit_77_fiesta.webp'), ('102', 'arab_nations_cup.webp'), ('103', 'royal_battle.webp'),
    ('104', 'fish_vi.webp'), ('105', 'teen_patti.webp'), ('106', 'yammy_slots.webp'),
    ('107', 'fruit_party.webp'), ('108', 'greedy_lion.webp'), ('109', 'dragon_tiger_ii.webp')
  ) as v(provider_game_id, file)
 where g.provider_game_id = v.provider_game_id and g.image_url is null;
insert into r(check_name, ok) select '9 an empty picture of game 101 / 105 is filled, a picture set in the panel (102, 107) and a game outside 101-109 (555) are not touched',
  (select image_url from public.leader_games where provider_game_id = '101') = 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/fruit_77_fiesta.webp'
  and (select image_url from public.leader_games where provider_game_id = '105') = 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/teen_patti.webp'
  and (select image_url from public.leader_games where provider_game_id = '102') = 'https://x/panel_set.png'
  and (select image_url from public.leader_games where provider_game_id = '107') = 'https://x/fruit_party.webp'
  and (select image_url from public.leader_games where provider_game_id = '555') is null;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
