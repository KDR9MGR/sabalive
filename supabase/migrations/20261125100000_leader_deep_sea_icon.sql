-- The picture of the tenth Leader game, "Deep sea fishing" (game 110; owner, 2026-11-25: "will get around the Deep sea fishing icon", then sent the file).
-- The game itself was added to `leader_games` on 2026-11-25 by scripts/prod/leader_sync_games.sh (data, not a migration), without a picture. This sets its `image_url` to the public
-- address of the icon in the storage bucket `gift-assets` (folder games/leader/), but only while image_url is still empty (a picture set by hand is never replaced). The icon MUST be
-- uploaded first (scripts/prod/leader_upload_icons.sh --apply, which also checks that the address answers 200). The Games tab draws image_url, and the game-win strip reads it through
-- `_game_win_notice_after_win()` (20261121100000), so both show the picture from the next load / next win; no app build is needed. On staging / scratch databases game 110 does not
-- exist, so the update matches nothing. Additive and idempotent.
-- Rollback: supabase/rollbacks/20261125100000_down.sql
set lock_timeout = '5s';

update public.leader_games
   set image_url = 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/deep_sea_fishing.webp', updated_at = now()
 where provider_game_id = '110' and image_url is null;

reset lock_timeout;
