-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/vip_tier_owner_items_test.sql
-- Proves 20261116110000_vip_tier_and_owner_items:
--   * every product has a tier, 'vip' by default; the panel's v2 save sets 'svip' / 'vip' and refuses any other word; the old save still works and leaves the tier alone;
--   * a benefit of the removed kind 'join_entry_effect' is NOT saved (an old row disappears at the next save) and does not count against "one entry effect";
--   * "use_picture" makes the Entry Effect (and Vehicle, Frame, Theme) item from the picture, as before;
--   * an item that is NEW to a product reaches the people who own it NOW (until their own VIP ends, put on, the old one taken off); somebody whose VIP ended, and somebody who never
--     bought it, get nothing;
--   * saving the product again with the item already in it changes nothing for an owner who took it off, and a new picture on the item's own Store item reaches its owners in place;
--   * only a Master / Super Admin can use v2.
-- Every line ends in ok = t; the last line says ALL PASSED or how many failed.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'owner@x'), ('b2000000-0000-0000-0000-000000000002', 'expired@x'), ('b3000000-0000-0000-0000-000000000003', 'never@x'),
  ('e1000000-0000-0000-0000-0000000000e1', 'master@x'), ('b9000000-0000-0000-0000-000000000009', 'plain@x');
insert into public.staff_roles (user_id, role) values ('e1000000-0000-0000-0000-0000000000e1', 'admin');
insert into public.wallet_ledger (profile_id, kind, currency, amount, note) values
  ('b1000000-0000-0000-0000-000000000001', 'grant', 'coins', 50000000, 'test'), ('b2000000-0000-0000-0000-000000000002', 'grant', 'coins', 50000000, 'test');
insert into public.store_items (id, category, name, emoji, price_coins, duration_days, asset_url, status) values
  ('a1000000-0000-0000-0000-0000000000a1', 'entry_effect', 'Shop Walk-in', 'w', 100, 7, 'https://x.example/shop-walk.svga', 'active');

create temp table r (n serial, check_name text, ok boolean);
grant all on r to authenticated, anon;
grant usage, select on sequence r_n_seq to authenticated, anon;
create temp table ctx (k text primary key, v text);
grant all on ctx to authenticated;
create function pg_temp.refused(sql text, expected text) returns boolean language plpgsql as $$
begin
  execute sql;
  return false;
exception when others then
  return sqlerrm like '%' || expected || '%';
end $$;
grant execute on function pg_temp.refused(text, text) to authenticated, anon;
insert into ctx values
  ('F1', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/frame1.svga'),
  ('W1', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/walk1.svga'),
  ('W2', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/walk2.svga'),
  ('CAR', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/car.mp4');

-- 1. tier basics
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
insert into ctx select 'old', public.admin_save_vip_product(null, 'Old way', null, null, 500, 30, 'active', 1, '[]'::jsonb)::text;
insert into ctx select 'vip', public.admin_save_vip_product_v2(null, 'VIP 1', null, null, 1000, 30, 'active', 1, jsonb_build_array(
  jsonb_build_object('kind', 'avatar_frame', 'image_url', (select v from ctx where k = 'F1'), 'use_picture', true),
  jsonb_build_object('kind', 'join_entry_effect', 'image_url', (select v from ctx where k = 'W1'), 'use_picture', true),
  jsonb_build_object('kind', 'comment_box')))::text;
insert into ctx select 'svip', public.admin_save_vip_product_v2(null, 'SVIP 1', null, null, 5000, 30, 'active', 2, '[]'::jsonb, 'svip')::text;
reset role;
insert into r(check_name, ok) select '1 an existing-style product (the old save) is a VIP, the v2 save with no tier is a VIP, and an SVIP is an SVIP',
  (select tier from public.vip_products where id = (select v::uuid from ctx where k = 'old')) = 'vip'
  and (select tier from public.vip_products where id = (select v::uuid from ctx where k = 'vip')) = 'vip'
  and (select tier from public.vip_products where id = (select v::uuid from ctx where k = 'svip')) = 'svip';
insert into r(check_name, ok) select '2 the check refuses any other tier, and the column too',
  pg_temp.refused($q$select public.admin_save_vip_product_v2(null, 'X', null, null, 1, 1, 'active', 0, '[]'::jsonb, 'gold')$q$, 'The tier must be VIP or SVIP')
  and pg_temp.refused($q$update public.vip_products set tier = 'gold'$q$, 'vip_products_tier_check');
insert into r(check_name, ok) select '3 the removed kind join_entry_effect is not saved (and made no item), the other benefits are',
  not exists (select 1 from public.vip_product_benefits where product_id = (select v::uuid from ctx where k = 'vip') and kind = 'join_entry_effect')
  and (select count(*) from public.vip_product_benefits where product_id = (select v::uuid from ctx where k = 'vip')) = 2
  and (select count(*) from public.store_items where status = 'vip_only') = 1;

-- 2. who may use v2
set role authenticated;
select set_config('request.jwt.claim.sub', 'b9000000-0000-0000-0000-000000000009', false);
insert into r(check_name, ok) select '4 an ordinary person cannot use v2',
  pg_temp.refused($q$select public.admin_save_vip_product_v2(null, 'X', null, null, 1, 1, 'active', 0, '[]'::jsonb)$q$, 'Only a Master or Super Admin');
reset role;

-- 3. two people buy VIP 1: one now, one whose VIP then ends; a third never does
set role authenticated;
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'vip'));
select set_config('request.jwt.claim.sub', 'b2000000-0000-0000-0000-000000000002', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'vip'));
reset role;
update public.user_vip set expires_at = now() - interval '1 day' where profile_id = 'b2000000-0000-0000-0000-000000000002';
-- the owner is wearing the shop walk-in (their own choice) before the VIP gets an entry effect
insert into public.user_items (profile_id, item_id, expires_at, equipped) values ('b1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-0000000000a1', now() + interval '5 days', true);

-- 4. the Master adds an ENTRY EFFECT picture to the product the owner already has
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
select public.admin_save_vip_product_v2((select v::uuid from ctx where k = 'vip'), 'VIP 1', null, null, 1000, 30, 'active', 1, jsonb_build_array(
  jsonb_build_object('kind', 'avatar_frame', 'image_url', (select v from ctx where k = 'F1'), 'use_picture', true,
                     'link_item_id', (select b.link_item_id::text from public.vip_product_benefits b where b.product_id = (select v::uuid from ctx where k = 'vip') and b.kind = 'avatar_frame')),
  jsonb_build_object('kind', 'entry_effect', 'image_url', (select v from ctx where k = 'W1'), 'use_picture', true),
  jsonb_build_object('kind', 'comment_box')));
reset role;
insert into ctx select 'walk', b.link_item_id::text from public.vip_product_benefits b where b.product_id = (select v::uuid from ctx where k = 'vip') and b.kind = 'entry_effect' on conflict do nothing;
insert into r(check_name, ok) select '5 the new entry effect is a vip_only Store item made from the picture',
  (select status || '/' || category || '/' || asset_url from public.store_items where id = (select v::uuid from ctx where k = 'walk')) = 'vip_only/entry_effect/' || (select v from ctx where k = 'W1');
insert into r(check_name, ok) select '6 the owner HAS it now, until their own VIP ends, and it is ON; the walk-in they wore is OFF (kept in the Bag)',
  (select equipped from public.user_items where profile_id = 'b1000000-0000-0000-0000-000000000001' and item_id = (select v::uuid from ctx where k = 'walk')) = true
  and (select expires_at from public.user_items where profile_id = 'b1000000-0000-0000-0000-000000000001' and item_id = (select v::uuid from ctx where k = 'walk'))
      = (select expires_at from public.user_vip where profile_id = 'b1000000-0000-0000-0000-000000000001')
  and (select equipped from public.user_items where profile_id = 'b1000000-0000-0000-0000-000000000001' and item_id = 'a1000000-0000-0000-0000-0000000000a1') = false;
insert into r(check_name, ok) select '7 somebody whose VIP ended, and somebody who never bought it, get nothing',
  not exists (select 1 from public.user_items where profile_id in ('b2000000-0000-0000-0000-000000000002', 'b3000000-0000-0000-0000-000000000003') and item_id = (select v::uuid from ctx where k = 'walk'));
insert into r(check_name, ok) select '8 the join row carries the entry effect now (what other people see when the owner walks in)',
  (select count(*) from public.user_items ui join public.store_items si on si.id = ui.item_id
    where ui.profile_id = 'b1000000-0000-0000-0000-000000000001' and ui.equipped and si.category = 'entry_effect' and ui.expires_at > now()) = 1;
insert into r(check_name, ok) select '9 the audit row says how many items were given to current owners',
  exists (select 1 from public.audit_logs where action = 'vip_product.update' and target like '%[vip]%' and target like '%1 items given to current owners%');

-- 5. saving again (an edit that adds nothing) puts nothing back on
update public.user_items set equipped = false where profile_id = 'b1000000-0000-0000-0000-000000000001' and item_id = (select v::uuid from ctx where k = 'walk');
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
select public.admin_save_vip_product_v2((select v::uuid from ctx where k = 'vip'), 'VIP 1 renamed', null, null, 1200, 30, 'active', 1, jsonb_build_array(
  jsonb_build_object('kind', 'avatar_frame', 'image_url', (select v from ctx where k = 'F1'), 'use_picture', true,
                     'link_item_id', (select b.link_item_id::text from public.vip_product_benefits b where b.product_id = (select v::uuid from ctx where k = 'vip') and b.kind = 'avatar_frame')),
  jsonb_build_object('kind', 'entry_effect', 'image_url', (select v from ctx where k = 'W2'), 'use_picture', true, 'link_item_id', (select v from ctx where k = 'walk')),
  jsonb_build_object('kind', 'comment_box')));
reset role;
insert into r(check_name, ok) select '10 an owner who took the item off is not made to wear it again by a later save (price / name / picture change)',
  (select equipped from public.user_items where profile_id = 'b1000000-0000-0000-0000-000000000001' and item_id = (select v::uuid from ctx where k = 'walk')) = false;
insert into r(check_name, ok) select '11 a new picture on the item itself reaches its owners in place (same item, new picture, no duplicate)',
  (select asset_url from public.store_items where id = (select v::uuid from ctx where k = 'walk')) = (select v from ctx where k = 'W2')
  and (select count(*) from public.store_items where category = 'entry_effect' and status = 'vip_only') = 1;
insert into r(check_name, ok) select '12 the product kept its tier and took the new name and price',
  (select tier || '/' || name || '/' || price_coins from public.vip_products where id = (select v::uuid from ctx where k = 'vip')) = 'vip/VIP 1 renamed/1200';

-- 6. a product turned into an SVIP keeps its owners and its items
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
select public.admin_save_vip_product_v2((select v::uuid from ctx where k = 'svip'), 'SVIP 1', null, null, 5000, 30, 'active', 2, jsonb_build_array(
  jsonb_build_object('kind', 'vehicle', 'image_url', (select v from ctx where k = 'CAR'), 'use_picture', true)), 'svip');
reset role;
insert into r(check_name, ok) select '13 a vehicle added to an SVIP nobody owns is made but given to nobody',
  (select count(*) from public.store_items where category = 'vehicle' and status = 'vip_only') = 1
  and not exists (select 1 from public.user_items ui join public.store_items si on si.id = ui.item_id where si.category = 'vehicle');
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
insert into ctx select 'legacy', public.admin_save_vip_product_v2(null, 'Legacy', null, null, 10, 1, 'inactive', 0, jsonb_build_array(
  jsonb_build_object('kind', 'join_entry_effect', 'image_url', (select v from ctx where k = 'W1'), 'use_picture', true)))::text;
reset role;
insert into r(check_name, ok) select '14 a save that still sends the removed join_entry_effect (an old panel tab) does not fail: it saves the product with no such benefit and makes no item',
  (select count(*) from public.vip_product_benefits where product_id = (select v::uuid from ctx where k = 'legacy')) = 0
  and (select count(*) from public.store_items where category = 'entry_effect' and status = 'vip_only') = 1;

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED' else count(*) filter (where not ok) || ' FAILED' end as result from r;
