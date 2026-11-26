-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/vip_xp_boost_rollback_test.sql
-- Proves supabase/rollbacks/20261111100000_down.sql: the multiplier function is gone, gifts earn the plain coins as XP for everybody again (a VIP with the benefit too), a second
-- run is harmless, and the migration applies again (doubling is back).
insert into auth.users (id, email) values ('a1000000-0000-0000-0000-000000000001', 'vip@x'), ('a5000000-0000-0000-0000-000000000005', 'receiver@x');
insert into public.gifts (id, name, emoji, price_coins) values ('d0000000-0000-0000-0000-000000000001', 'Rose', 'r', 1);
delete from public.track_levels;
insert into public.track_levels (track, level, xp_required) values ('wealth', 1, 0), ('wealth', 2, 100), ('charm', 1, 0), ('charm', 2, 100);
insert into public.vip_products (id, name, price_coins, duration_days) values ('b1000000-0000-0000-0000-000000000001', 'Fast VIP', 100, 30);
insert into public.vip_product_benefits (product_id, kind) values ('b1000000-0000-0000-0000-000000000001', 'high_speed_upgrade');
insert into public.user_vip (profile_id, product_id, expires_at) values ('a1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', now() + interval '10 days');

insert into public.gift_transactions (sender_id, receiver_id, gift_id, coins) values ('a1000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000005', 'd0000000-0000-0000-0000-000000000001', 100);
select '1 before: the VIP earned double (expect 200)' as check, wealth_xp from public.profiles where id = 'a1000000-0000-0000-0000-000000000001';

\i supabase/rollbacks/20261111100000_down.sql
select '2 the multiplier function is gone (expect 0)' as check, count(*) as n from pg_proc where proname = 'vip_xp_multiplier';
insert into public.gift_transactions (sender_id, receiver_id, gift_id, coins) values ('a1000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000005', 'd0000000-0000-0000-0000-000000000001', 100);
select '3 after: the same person now earns the plain 100 (expect 300 = 200 + 100)' as check, wealth_xp from public.profiles where id = 'a1000000-0000-0000-0000-000000000001';

\i supabase/rollbacks/20261111100000_down.sql
select '4 a second rollback is harmless (expect 0)' as check, count(*) as n from pg_proc where proname = 'vip_xp_multiplier';

\i supabase/migrations/20261111100000_vip_xp_boost.sql
insert into public.gift_transactions (sender_id, receiver_id, gift_id, coins) values ('a1000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000005', 'd0000000-0000-0000-0000-000000000001', 100);
select '5 re-applied: doubling is back (expect 500 = 300 + 200)' as check, wealth_xp from public.profiles where id = 'a1000000-0000-0000-0000-000000000001';
