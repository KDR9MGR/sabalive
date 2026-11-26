-- Down script for supabase/migrations/20261125100000_leader_deep_sea_icon.sql (the picture of Leader game 110, Deep sea fishing)
-- Applied BY HAND only. Clears the picture of game 110 only where it is still the address the migration set (a picture set by hand since is kept). The uploaded file in the storage
-- bucket gift-assets/games/leader/ is not deleted (harmless).
begin;
set local lock_timeout = '5s';

update public.leader_games
   set image_url = null, updated_at = now()
 where provider_game_id = '110'
   and image_url = 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/deep_sea_fishing.webp';

commit;
