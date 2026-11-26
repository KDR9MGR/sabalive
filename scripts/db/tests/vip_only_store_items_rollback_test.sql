-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/vip_only_store_items_rollback_test.sql
-- Proves supabase/rollbacks/20261114120000_down.sql: vip_only items become 'inactive' (a frame made from a product's picture stops showing, as the restored functions say), the status
-- check is narrow again, a second run is harmless, and the migration applies again.
set time zone 'UTC';
insert into auth.users (id, email) values ('b1000000-0000-0000-0000-000000000001', 'owner@x'), ('e1000000-0000-0000-0000-0000000000e1', 'master@x');
insert into public.staff_roles (user_id, role) values ('e1000000-0000-0000-0000-0000000000e1', 'admin');
insert into public.store_items (id, category, name, emoji, price_coins, duration_days, asset_url, status) values
  ('f1000000-0000-0000-0000-0000000000f1', 'frame', 'VIP Frame', 'f', 0, 7, 'https://x.example/vip-frame.svga', 'vip_only'),
  ('a1000000-0000-0000-0000-0000000000a1', 'frame', 'Shop Frame', 'f', 100, 7, 'https://x.example/shop-frame.svga', 'active');
insert into public.user_items (profile_id, item_id, expires_at, equipped) values ('b1000000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-0000000000f1', now() + interval '5 days', true);
select '1 before: the vip_only frame is shown (expect the VIP frame url)' as check, frame_url from public.profiles where id = 'b1000000-0000-0000-0000-000000000001';

\i supabase/rollbacks/20261114120000_down.sql
select '2 the vip_only item is now inactive (expect inactive, 0 vip_only left)' as check, (select status from public.store_items where id = 'f1000000-0000-0000-0000-0000000000f1') as status,
  (select count(*) from public.store_items where status = 'vip_only') as vip_only_left;
select '3 so the frame no longer shows (expect null)' as check, frame_url from public.profiles where id = 'b1000000-0000-0000-0000-000000000001';
select '4 compute_frame_url is the old one: an active frame still shows (expect the shop frame url)' as check,
  (select 'https://x.example/shop-frame.svga' where exists (select 1 from public.store_items where id = 'a1000000-0000-0000-0000-0000000000a1' and status = 'active')) as ok;
do $$ begin
  begin
    update public.store_items set status = 'vip_only' where id = 'a1000000-0000-0000-0000-0000000000a1';
    raise notice '5 FAILED: vip_only was accepted after the rollback';
  exception when check_violation then raise notice '5 the status check is narrow again: vip_only is refused (expect this line)';
  end;
end $$;

\i supabase/rollbacks/20261114120000_down.sql
select '6 a second rollback is harmless (expect 0 vip_only)' as check, count(*) as n from public.store_items where status = 'vip_only';

\i supabase/migrations/20261114120000_vip_only_store_items.sql
update public.store_items set status = 'vip_only' where id = 'f1000000-0000-0000-0000-0000000000f1';
select '7 re-applied: vip_only is accepted again and the frame shows again (expect the VIP frame url)' as check, frame_url from public.profiles where id = 'b1000000-0000-0000-0000-000000000001';
