-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_deep_sea_icon_test.sql
-- Proves (20261125100000_leader_deep_sea_icon): the picture is set for Leader game 110 only while it is empty; a picture set by hand is kept; no other game is touched; running the
-- migration again changes nothing; the down script clears only the address the migration set. Every line ends in ok = t; the last line says ALL PASSED or how many failed.
create temp table r (n serial, check_name text, ok boolean);
insert into public.leader_games (provider_game_id, name, hd_url, image_url) values
  ('110', 'Deep sea fishing', 'https://ac-x7s0xuc3.leadercc.com/games/deep_sea_fish_medium/index.html?pl=sabalive&v=12', null),
  ('104', 'Fish VI', 'https://ac-x7s0xuc3.leadercc.com/games/fish6_medium/index.html?pl=sabalive&v=12', null),
  ('105', 'Teen Patti', 'https://ac-x7s0xuc3.leadercc.com/games/in_teen_patti_medium/index.html?pl=sabalive&v=13', 'https://x/own.png');

\i supabase/migrations/20261125100000_leader_deep_sea_icon.sql
insert into r(check_name, ok) select '1 game 110 gets the Deep sea fishing picture address',
  (select image_url from public.leader_games where provider_game_id = '110') = 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/deep_sea_fishing.webp';
insert into r(check_name, ok) select '2 no other game is touched (104 stays empty, 105 keeps its own picture)',
  (select image_url from public.leader_games where provider_game_id = '104') is null
  and (select image_url from public.leader_games where provider_game_id = '105') = 'https://x/own.png';

-- a picture set by hand is never replaced
update public.leader_games set image_url = 'https://x/hand.png' where provider_game_id = '110';
\i supabase/migrations/20261125100000_leader_deep_sea_icon.sql
insert into r(check_name, ok) select '3 a picture set by hand on game 110 is kept when the migration runs again',
  (select image_url from public.leader_games where provider_game_id = '110') = 'https://x/hand.png';

-- the down script clears only the address the migration set
\i supabase/rollbacks/20261125100000_down.sql
insert into r(check_name, ok) select '4 the down script leaves a hand-set picture alone',
  (select image_url from public.leader_games where provider_game_id = '110') = 'https://x/hand.png';
update public.leader_games set image_url = null where provider_game_id = '110';
\i supabase/migrations/20261125100000_leader_deep_sea_icon.sql
\i supabase/rollbacks/20261125100000_down.sql
insert into r(check_name, ok) select '5 after the migration and the down script game 110 has no picture again, 105 still keeps its own',
  (select image_url from public.leader_games where provider_game_id = '110') is null
  and (select image_url from public.leader_games where provider_game_id = '105') = 'https://x/own.png';

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
