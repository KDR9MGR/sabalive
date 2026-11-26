-- Down script for supabase/migrations/20261117110000_leader_app_launch.sql  (the Leader games list table and the app's launch function)
-- Applied BY HAND only, when that migration has to be undone. Both are new, so nothing old is affected. The rows of leader_games are dropped with the table (they can be read again from
-- the company's list with scripts/staging/leader_sync_games.sh); tokens already issued stay in leader_sessions (the 20261116100000 script drops that table).
begin;
set local lock_timeout = '5s';

drop function if exists public.leader_start_game();
drop table if exists public.leader_games;

commit;
