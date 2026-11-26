-- Down script for supabase/migrations/20261111100000_vip_xp_boost.sql: puts back the gift trigger's body of migration 20261004100000 (XP = the coins, for everybody) and removes
-- the multiplier function. XP that was already doubled for VIP owners stays as it is (it is a number in profiles; the Master -> Levels page can re-level, but the extra XP is not taken back).
begin;
set local lock_timeout = '5s';

create or replace function public.award_wealth_charm_xp()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  update public.profiles set
    wealth_xp = wealth_xp + new.coins,
    wealth_level = coalesce((
      select max(level) from public.track_levels
      where track = 'wealth' and xp_required <= profiles.wealth_xp + new.coins
    ), 1)
  where id = new.sender_id;

  update public.profiles set
    charm_xp = charm_xp + new.coins,
    charm_level = coalesce((
      select max(level) from public.track_levels
      where track = 'charm' and xp_required <= profiles.charm_xp + new.coins
    ), 1)
  where id = new.receiver_id;

  return new;
end;
$$;

drop function if exists public.vip_xp_multiplier(uuid);

commit;
