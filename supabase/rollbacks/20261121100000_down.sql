-- Down script for supabase/migrations/20261121100000_leader_win_notice_game.sql  (the Leader branch of the game-win notice + the nine Leader game pictures)
-- Applied BY HAND only, when that migration has to be undone. It puts the function back exactly as 20261107100000 had it (a Leader win then leaves a notice with no game name and no
-- picture again) and clears the picture of a Leader game only where it is still the address the migration set (a picture set in the panel since is kept). The uploaded files in the
-- storage bucket gift-assets/games/leader/ are not deleted (harmless, and the app's own copies still draw the tiles).
begin;
set local lock_timeout = '5s';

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

update public.leader_games
   set image_url = null, updated_at = now()
 where image_url like 'https://sfehzhtqtpuobnrvzvzp.supabase.co/storage/v1/object/public/gift-assets/games/leader/%';

commit;
