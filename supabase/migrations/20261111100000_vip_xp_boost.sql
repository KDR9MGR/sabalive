-- VIP "High Speed Upgrade" does its job: while a person owns a VIP product that lists that benefit, the level XP they earn from gifts is DOUBLED
-- (owner, 2026-11-11: "if a user purchases VIP, all the functions of VIP will automatically be applied ... the level will increase by 2 times").
--
-- Additive: ONE new function, and a new body for the existing gift trigger function `award_wealth_charm_xp()` (same name, same trigger, same signature, so nothing
-- that calls it changes). A person with no VIP gets exactly what they got before (multiplier 1). Wealth XP is the sender's (what they spend), Charm XP the receiver's
-- (what they receive); each is doubled for the person who has the benefit. It only affects gifts from now on: XP already earned is not touched.
--
-- Safe against failure: the multiplier is one indexed read (`user_vip_profile_idx`) and can not raise; an XP total is capped at the integer column's maximum instead of
-- overflowing (an overflow would have refused the gift).
-- A product the panel later hides keeps working for the people who already own it ("owners keep their days"); a person whose days ended is back to x1.
-- Not changed: gift coins, the wallet, diamonds, rankings (they count coins, not XP), the levels table.

create or replace function public.vip_xp_multiplier(p_profile uuid)
returns integer
language sql stable security definer set search_path = public
as $$
  select case when exists (
    select 1
      from public.user_vip uv
      join public.vip_product_benefits b on b.product_id = uv.product_id and b.kind = 'high_speed_upgrade'
     where uv.profile_id = p_profile
       and uv.expires_at > now()
  ) then 2 else 1 end;
$$;
-- the gift trigger (security definer) calls it; nobody else needs to
revoke execute on function public.vip_xp_multiplier(uuid) from public, anon, authenticated;

create or replace function public.award_wealth_charm_xp()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_sender_x integer := public.vip_xp_multiplier(new.sender_id);
  v_receiver_x integer := public.vip_xp_multiplier(new.receiver_id);
begin
  update public.profiles set
    wealth_xp = least(wealth_xp::bigint + new.coins::bigint * v_sender_x, 2147483647)::integer,
    wealth_level = coalesce((
      select max(level) from public.track_levels
      where track = 'wealth' and xp_required <= least(profiles.wealth_xp::bigint + new.coins::bigint * v_sender_x, 2147483647)
    ), 1)
  where id = new.sender_id;

  update public.profiles set
    charm_xp = least(charm_xp::bigint + new.coins::bigint * v_receiver_x, 2147483647)::integer,
    charm_level = coalesce((
      select max(level) from public.track_levels
      where track = 'charm' and xp_required <= least(profiles.charm_xp::bigint + new.coins::bigint * v_receiver_x, 2147483647)
    ), 1)
  where id = new.receiver_id;

  return new;
end;
$$;
