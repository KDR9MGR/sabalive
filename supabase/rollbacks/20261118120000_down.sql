-- Down script for supabase/migrations/20261118120000_leader_games_enabled_on.sql: switches the Leader games off again (the key is removed, which counts as off).
begin;
set local lock_timeout = '5s';
update public.app_config set feature_flags = feature_flags - 'leader_games_enabled' where id;
commit;
