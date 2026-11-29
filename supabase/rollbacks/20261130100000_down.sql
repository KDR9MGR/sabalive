-- Down script for supabase/migrations/20261130100000_staff_live_audio.sql
-- Applied BY HAND only. Removes admin_start_live_v2 (the panel's "Go Live" choice of an audio or a video live). admin_start_live (video only) stays, so the panel keeps working
-- for video lives; the panel's Audio choice then says the database update is missing.
--
-- Cannot be undone by this script: an audio live that is running stays an ordinary live row (it ends by itself within 90 s of the panel closing, or the host ends it).
begin;
set local lock_timeout = '5s';

drop function if exists public.admin_start_live_v2(uuid, text, text);

commit;
