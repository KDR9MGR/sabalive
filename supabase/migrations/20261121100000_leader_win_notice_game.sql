-- The game-win strip for LEADER games (owner, 2026-11-21: "the game winning strip is not showing game icon in it, can we fix it from backend").
--
-- Why it showed no icon (and no game name either): `_game_win_notice_after_win()` (20261107100000) looks the game up in `sud_games` for a 'sud:...' round and in `merchant_games` for a
-- NUMERIC game id (Tulasi). A Leader round is written by `leader_apply_coin` with game_id = 'leader:<id>' and game_type = 'leader:<id>' (the prefix is deliberate: a plain number would have
-- been read as a Tulasi game and shown the WRONG game), so neither branch matched and the notice was saved with game_name and game_image_url both null. The app draws the game's picture only
-- when game_image_url is not null (notice_strip.dart `showReceiverAvatar`), so the strip had no game on it. On production 553 of the 1,108 notices (every Leader win) had neither.
--
-- Two changes, both additive in effect:
--   1. `_game_win_notice_after_win()` gets a third branch: a 'leader:<id>' round reads name and image_url from `leader_games` (provider_game_id = <id>). The body is otherwise the one of
--      20261107100000, byte for byte; the trigger is not touched. It still swallows every error, so a notice problem can never touch a payout.
--   2. The nine production games get their picture: `leader_games.image_url` is set to the public address of the icon in the storage bucket `gift-assets` (folder games/leader/), but only
--      where image_url is still empty (a picture set in the panel is never replaced). The icons MUST be uploaded first (scripts/prod/leader_upload_icons.sh --apply, which also checks that
--      every address answers 200): the Games tab then draws the same picture from the server instead of the copy bundled in the app. Rows 101-109 exist only on production, so on
--      staging / scratch databases the update matches nothing.
-- Notices that are already saved stay as they are (they are cleared after 2 days); only wins from now on carry the game.
-- Rollback: supabase/rollbacks/20261121100000_down.sql
set lock_timeout = '5s';

create or replace function public._game_win_notice_after_win()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_name text;
  v_avatar text;
  v_ghost boolean;
  v_game text;
  v_image text;
begin
  select name, avatar_url, coalesce(is_ghost, false) into v_name, v_avatar, v_ghost from public.profiles where id = new.profile_id;
  if not found or v_ghost then
    return new;   -- a monitoring (ghost) account never shows up in public
  end if;
  if coalesce(new.game_type, '') like 'sud:%' then
    select name, image_url into v_game, v_image from public.sud_games where provider_game_id = new.game_id;
  elsif coalesce(new.game_type, '') like 'leader:%' then
    select name, image_url into v_game, v_image from public.leader_games where provider_game_id = substr(new.game_type, 8);
  elsif coalesce(new.game_id, '') ~ '^[0-9]{1,18}$' then
    select name, image_url into v_game, v_image from public.merchant_games where id = new.game_id::bigint;
  end if;
  insert into public.game_win_notices (profile_id, winner_name, winner_avatar_url, game_name, game_image_url, coins)
  values (new.profile_id, coalesce(nullif(btrim(v_name), ''), 'Someone'), v_avatar, v_game, v_image, new.coin);
  delete from public.game_win_notices where created_at < now() - interval '2 days';
  return new;
exception when others then
  return new;   -- never let a notice problem touch a game payout
end;
$$;
revoke execute on function public._game_win_notice_after_win() from public, anon, authenticated;

-- the pictures of the nine production games (empty ones only)
update public.leader_games g
   set image_url = 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/' || v.file, updated_at = now()
  from (values
    ('101', 'fruit_77_fiesta.webp'), ('102', 'arab_nations_cup.webp'), ('103', 'royal_battle.webp'),
    ('104', 'fish_vi.webp'), ('105', 'teen_patti.webp'), ('106', 'yammy_slots.webp'),
    ('107', 'fruit_party.webp'), ('108', 'greedy_lion.webp'), ('109', 'dragon_tiger_ii.webp')
  ) as v(provider_game_id, file)
 where g.provider_game_id = v.provider_game_id and g.image_url is null;

reset lock_timeout;
