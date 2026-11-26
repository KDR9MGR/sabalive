-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/vip_xp_boost_test.sql
-- Proves (20261111100000_vip_xp_boost): a person whose active VIP lists "High Speed Upgrade" earns DOUBLE level XP from gifts (Wealth when they send, Charm when they
-- receive), the level follows the doubled XP, and everybody else is exactly as before: no VIP, a VIP without that benefit, and a VIP whose days ended. The XP total stops at
-- the integer limit instead of refusing the gift; the multiplier function is not callable by app users; the gift trigger is still the same trigger.
-- Every line ends in ok = t; the last line says ALL PASSED or how many failed.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-000000000001', 'vip@x'), ('a2000000-0000-0000-0000-000000000002', 'plain@x'), ('a3000000-0000-0000-0000-000000000003', 'nobenefit@x'),
  ('a4000000-0000-0000-0000-000000000004', 'expired@x'), ('a5000000-0000-0000-0000-000000000005', 'receiver@x');
insert into public.gifts (id, name, emoji, price_coins) values ('d0000000-0000-0000-0000-000000000001', 'Rose', 'r', 1);
delete from public.track_levels;
insert into public.track_levels (track, level, xp_required) values
  ('wealth', 1, 0), ('wealth', 2, 100), ('wealth', 3, 1000), ('wealth', 4, 5000),
  ('charm', 1, 0), ('charm', 2, 100), ('charm', 3, 1000), ('charm', 4, 5000);
-- two products: one WITH the benefit, one without it
insert into public.vip_products (id, name, price_coins, duration_days) values
  ('b1000000-0000-0000-0000-000000000001', 'Fast VIP', 100, 30), ('b2000000-0000-0000-0000-000000000002', 'Plain VIP', 100, 30);
insert into public.vip_product_benefits (product_id, kind) values
  ('b1000000-0000-0000-0000-000000000001', 'high_speed_upgrade'), ('b1000000-0000-0000-0000-000000000001', 'comment_box'),
  ('b2000000-0000-0000-0000-000000000002', 'comment_box');
insert into public.user_vip (profile_id, product_id, expires_at) values
  ('a1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', now() + interval '10 days'),   -- active, has the benefit
  ('a3000000-0000-0000-0000-000000000003', 'b2000000-0000-0000-0000-000000000002', now() + interval '10 days'),   -- active, no such benefit
  ('a4000000-0000-0000-0000-000000000004', 'b1000000-0000-0000-0000-000000000001', now() - interval '1 day');      -- had it, ended

create temp table r (n serial, check_name text, ok boolean);
create function pg_temp.gift(p_from text, p_to text, p_coins int) returns void language sql as $$
  insert into public.gift_transactions (sender_id, receiver_id, gift_id, coins)
  values (p_from::uuid, p_to::uuid, 'd0000000-0000-0000-0000-000000000001', p_coins);
$$;
create function pg_temp.w(p_id text) returns text language sql as $$ select wealth_xp || '/' || wealth_level from public.profiles where id = p_id::uuid $$;
create function pg_temp.c(p_id text) returns text language sql as $$ select charm_xp || '/' || charm_level from public.profiles where id = p_id::uuid $$;

-- ---------------------------------------------------------------- 1. the multiplier
insert into r(check_name, ok) select '1 the multiplier is 2 for the owner of a product with the benefit, 1 for no VIP, a VIP without it, an ended VIP and an unknown person',
  public.vip_xp_multiplier('a1000000-0000-0000-0000-000000000001') = 2
  and public.vip_xp_multiplier('a2000000-0000-0000-0000-000000000002') = 1
  and public.vip_xp_multiplier('a3000000-0000-0000-0000-000000000003') = 1
  and public.vip_xp_multiplier('a4000000-0000-0000-0000-000000000004') = 1
  and public.vip_xp_multiplier(gen_random_uuid()) = 1;

-- ---------------------------------------------------------------- 2. a gift between two ordinary people: exactly the coins
select pg_temp.gift('a2000000-0000-0000-0000-000000000002', 'a5000000-0000-0000-0000-000000000005', 100);
insert into r(check_name, ok) select '2 plain -> plain, 100 coins: Wealth XP 100 for the sender (level 2) and Charm XP 100 for the receiver (level 2), as before',
  pg_temp.w('a2000000-0000-0000-0000-000000000002') = '100/2' and pg_temp.c('a5000000-0000-0000-0000-000000000005') = '100/2';

-- ---------------------------------------------------------------- 3. the VIP SENDS: Wealth doubled, the receiver (plain) is not
select pg_temp.gift('a1000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000005', 100);
insert into r(check_name, ok) select '3 the VIP sends 100 coins: their Wealth XP is 200 (double), the plain receiver gets 100 more Charm XP (200 in all), not doubled',
  pg_temp.w('a1000000-0000-0000-0000-000000000001') = '200/2' and pg_temp.c('a5000000-0000-0000-0000-000000000005') = '200/2';

-- ---------------------------------------------------------------- 4. the VIP RECEIVES: Charm doubled, the plain sender is not
select pg_temp.gift('a2000000-0000-0000-0000-000000000002', 'a1000000-0000-0000-0000-000000000001', 100);
insert into r(check_name, ok) select '4 the VIP receives 100 coins: their Charm XP is 200 (double); the plain sender gets 100 more Wealth XP (200)',
  pg_temp.c('a1000000-0000-0000-0000-000000000001') = '200/2' and pg_temp.w('a2000000-0000-0000-0000-000000000002') = '200/2';

-- ---------------------------------------------------------------- 5. a level is reached by the doubled XP
select pg_temp.gift('a1000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000005', 400);   -- Wealth 200 + 800 = 1000 -> level 3 (without the boost: 600, level 2)
insert into r(check_name, ok) select '5 400 coins from the VIP are 800 XP: Wealth 1000 = level 3 (an ordinary person would be at 600 and level 2)',
  pg_temp.w('a1000000-0000-0000-0000-000000000001') = '1000/3';

-- ---------------------------------------------------------------- 6. a VIP without the benefit and an ended VIP are ordinary
select pg_temp.gift('a3000000-0000-0000-0000-000000000003', 'a4000000-0000-0000-0000-000000000004', 100);
select pg_temp.gift('a4000000-0000-0000-0000-000000000004', 'a3000000-0000-0000-0000-000000000003', 50);
insert into r(check_name, ok) select '6 a VIP without the benefit and a VIP that ended earn exactly the coins (no doubling)',
  pg_temp.w('a3000000-0000-0000-0000-000000000003') = '100/2' and pg_temp.c('a4000000-0000-0000-0000-000000000004') = '100/2'
  and pg_temp.w('a4000000-0000-0000-0000-000000000004') = '50/1' and pg_temp.c('a3000000-0000-0000-0000-000000000003') = '50/1';

-- ---------------------------------------------------------------- 7. the days ending turns it off
update public.user_vip set expires_at = now() - interval '1 minute' where profile_id = 'a1000000-0000-0000-0000-000000000001';
select pg_temp.gift('a1000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000005', 10);
insert into r(check_name, ok) select '7 once the VIP days have ended the same person earns the plain coins again (1000 + 10)',
  pg_temp.w('a1000000-0000-0000-0000-000000000001') = '1010/3';
update public.user_vip set expires_at = now() + interval '10 days' where profile_id = 'a1000000-0000-0000-0000-000000000001';

-- ---------------------------------------------------------------- 8. no overflow: the total stops at the integer limit and the gift still goes through
update public.profiles set wealth_xp = 2147483000 where id = 'a1000000-0000-0000-0000-000000000001';
select pg_temp.gift('a1000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000005', 1000);
insert into r(check_name, ok) select '8 near the integer limit the doubled XP is capped at 2147483647 and the gift is not refused',
  (select wealth_xp from public.profiles where id = 'a1000000-0000-0000-0000-000000000001') = 2147483647
  and exists (select 1 from public.gift_transactions where sender_id = 'a1000000-0000-0000-0000-000000000001' and coins = 1000);

-- ---------------------------------------------------------------- 9. who can call what, and the trigger is the same one
insert into r(check_name, ok) select '9 app users can not call the multiplier; the gift trigger is still the one trigger on gift_transactions',
  not has_function_privilege('authenticated', 'public.vip_xp_multiplier(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.vip_xp_multiplier(uuid)', 'execute')
  and (select count(*) from pg_trigger where tgname = 'award_wealth_charm_xp_trigger' and tgrelid = 'public.gift_transactions'::regclass) = 1;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED (' || count(*) || ' checks)' else count(*) filter (where not ok) || ' CHECK(S) FAILED' end as result from r;
