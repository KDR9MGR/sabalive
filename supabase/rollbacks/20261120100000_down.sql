-- Down script for supabase/migrations/20261120100000_leader_games_panel.sql  (the panel's hide / show function for the Leader games)
-- Applied BY HAND only, when that migration has to be undone. The function is new, so nothing old is affected; games already hidden stay hidden (leader_games.hidden is not touched),
-- and the panel's Games page then shows "Leader games need the database update" for that card until the migration is applied again.
begin;
set local lock_timeout = '5s';

drop function if exists public.admin_set_leader_games_hidden(integer[], boolean);

commit;
