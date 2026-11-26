-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/vip_only_picture_test.sql
-- Proves 20261114120000_vip_only_store_items: a VIP benefit can use its OWN picture as the item the buyer wears.
--   * the panel's save makes a Store item with status 'vip_only' from each "use_picture" benefit (right category, the picture, a name), links it, all in one step;
--   * a vip_only item is NOT on sale (not in the app's Store list = status 'active', purchase_store_item refuses it) yet a VIP purchase gives it and PUTS IT ON, the profile shows
--     the frame, the join row carries the entry effect and vehicle, a host gets the room skin;
--   * saving the product again with the benefit's own item changes that item IN PLACE (same id, no duplicate) and the owners' profiles show the new picture;
--   * a use_picture on a normal Store link leaves that item alone and makes a new one; the refusals (not a linkable kind, no picture, two entry effects, not staff);
--   * 'inactive' still means nobody shows the item, and the status check still rejects anything else.
-- Every line ends in ok = t; the last line says ALL PASSED or how many failed.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'buyer@x'), ('b2000000-0000-0000-0000-000000000002', 'host@x'), ('e1000000-0000-0000-0000-0000000000e1', 'master@x'),
  ('b9000000-0000-0000-0000-000000000009', 'plain@x');
insert into public.staff_roles (user_id, role) values ('e1000000-0000-0000-0000-0000000000e1', 'admin');
insert into public.wallet_ledger (profile_id, kind, currency, amount, note) values
  ('b1000000-0000-0000-0000-000000000001', 'grant', 'coins', 50000000, 'test'), ('b2000000-0000-0000-0000-000000000002', 'grant', 'coins', 50000000, 'test');
insert into public.live_streams (id, host_id, title, status, mode, started_at, last_heartbeat_at) values
  ('d0000000-0000-0000-0000-0000000000d0', 'b2000000-0000-0000-0000-000000000002', 'room', 'live', 'audio', now(), now());
-- a normal ACTIVE Store frame (to prove it is left alone) and an INACTIVE one
insert into public.store_items (id, category, name, emoji, price_coins, duration_days, asset_url, status) values
  ('a1000000-0000-0000-0000-0000000000a1', 'frame', 'Shop Frame', 'f', 100, 7, 'https://x.example/shop-frame.svga', 'active'),
  ('a2000000-0000-0000-0000-0000000000a2', 'frame', 'Off Frame',  'f', 100, 7, 'https://x.example/off-frame.svga',  'inactive');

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
  ('F2', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/frame2.svga'),
  ('CAR', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/car.mp4'),
  ('ROOM', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/room.png'),
  ('WALK', 'https://abc123.supabase.co/storage/v1/object/public/gift-assets/vip/walkin.svga');

-- ---------------------------------------------------------------- 1. the Master saves a product whose benefits use their own pictures
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
insert into ctx select 'p1', public.admin_save_vip_product(null, 'Royal', 'All pictures', null, 1000, 30, 'active', 1, jsonb_build_array(
  jsonb_build_object('kind', 'avatar_frame',      'image_url', (select v from ctx where k = 'F1'),   'use_picture', true),
  jsonb_build_object('kind', 'vehicle',           'image_url', (select v from ctx where k = 'CAR'),  'use_picture', true),
  jsonb_build_object('kind', 'theme',             'image_url', (select v from ctx where k = 'ROOM'), 'use_picture', true),
  jsonb_build_object('kind', 'join_entry_effect', 'image_url', (select v from ctx where k = 'WALK'), 'use_picture', true, 'title', 'Royal walk-in'),
  jsonb_build_object('kind', 'comment_box')))::text;
reset role;
create temp table link as select b.kind, b.link_item_id from public.vip_product_benefits b where b.product_id = (select v::uuid from ctx where k = 'p1');
grant all on link to authenticated;

insert into r(check_name, ok) select '1 four vip_only Store items were made, one per use_picture benefit, in the right category and with the benefit''s picture',
  (select count(*) from link l join public.store_items i on i.id = l.link_item_id where i.status = 'vip_only') = 4
  and (select i.category from link l join public.store_items i on i.id = l.link_item_id where l.kind = 'avatar_frame') = 'frame'
  and (select i.category from link l join public.store_items i on i.id = l.link_item_id where l.kind = 'vehicle') = 'vehicle'
  and (select i.category from link l join public.store_items i on i.id = l.link_item_id where l.kind = 'theme') = 'room_skin'
  and (select i.category from link l join public.store_items i on i.id = l.link_item_id where l.kind = 'join_entry_effect') = 'entry_effect'
  and (select i.asset_url from link l join public.store_items i on i.id = l.link_item_id where l.kind = 'avatar_frame') = (select v from ctx where k = 'F1')
  and (select i.name from link l join public.store_items i on i.id = l.link_item_id where l.kind = 'join_entry_effect') = 'Royal walk-in'
  and (select i.name from link l join public.store_items i on i.id = l.link_item_id where l.kind = 'avatar_frame') = 'VIP · Royal · Avatar Frame'
  and (select link_item_id from link where kind = 'comment_box') is null;

-- ---------------------------------------------------------------- 2. not on sale
insert into r(check_name, ok) select '2 they are NOT in the Store list (the app lists status active only, old apps too) and purchase_store_item refuses them',
  (select count(*) from public.store_items i join link l on l.link_item_id = i.id where i.status = 'active') = 0
  and pg_temp.refused(format($q$select public.purchase_store_item(%L)$q$, (select link_item_id from link where kind = 'avatar_frame')), 'Item not found');

-- ---------------------------------------------------------------- 3. a purchase gives AND puts them on; they are SHOWN
set role authenticated;
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'p1'));
reset role;
insert into r(check_name, ok) select '3 the purchase put all four on, with no action from the buyer',
  (select count(*) from public.user_items u join link l on l.link_item_id = u.item_id
    where u.profile_id = 'b1000000-0000-0000-0000-000000000001' and u.equipped and u.expires_at > now()) = 4;
insert into r(check_name, ok) select '4 the buyer''s profile shows the VIP frame made from the picture (profiles.frame_url)',
  (select frame_url from public.profiles where id = 'b1000000-0000-0000-0000-000000000001') = (select v from ctx where k = 'F1');
set role authenticated;
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
select public.join_live_stream('d0000000-0000-0000-0000-0000000000d0');
reset role;
insert into r(check_name, ok) select '5 joining a live carries the entry effect and the vehicle made from the pictures (what everybody in the room plays)',
  (select entry_item_ids::text[] @> array[(select link_item_id::text from link where kind = 'vehicle'), (select link_item_id::text from link where kind = 'join_entry_effect')]
     from public.live_chat_messages where live_stream_id = 'd0000000-0000-0000-0000-0000000000d0'
      and sender_id = 'b1000000-0000-0000-0000-000000000001' and kind = 'system' order by created_at desc limit 1);
set role authenticated;
select set_config('request.jwt.claim.sub', 'b2000000-0000-0000-0000-000000000002', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'p1'));
reset role;
insert into r(check_name, ok) select '6 a host who buys it has the room skin made from the picture as their room background',
  public.equipped_room_skin('b2000000-0000-0000-0000-000000000002') = (select link_item_id from link where kind = 'theme');

-- ---------------------------------------------------------------- 4. saving again changes the benefit's own item IN PLACE
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
select public.admin_save_vip_product((select v::uuid from ctx where k = 'p1'), 'Royal', 'All pictures', null, 1000, 30, 'active', 1, jsonb_build_array(
  jsonb_build_object('kind', 'avatar_frame',      'image_url', (select v from ctx where k = 'F2'),   'use_picture', true, 'link_item_id', (select link_item_id from link where kind = 'avatar_frame')),
  jsonb_build_object('kind', 'vehicle',           'image_url', (select v from ctx where k = 'CAR'),  'use_picture', true, 'link_item_id', (select link_item_id from link where kind = 'vehicle')),
  jsonb_build_object('kind', 'theme',             'image_url', (select v from ctx where k = 'ROOM'), 'use_picture', true, 'link_item_id', (select link_item_id from link where kind = 'theme')),
  jsonb_build_object('kind', 'join_entry_effect', 'image_url', (select v from ctx where k = 'WALK'), 'use_picture', true, 'link_item_id', (select link_item_id from link where kind = 'join_entry_effect'), 'title', 'Royal walk-in'),
  jsonb_build_object('kind', 'comment_box')));
reset role;
insert into r(check_name, ok) select '7 the same four items are still the benefits'' links (no duplicates were made) and the frame item has the NEW picture',
  (select count(*) from public.vip_product_benefits b join link l on l.link_item_id = b.link_item_id where b.product_id = (select v::uuid from ctx where k = 'p1')) = 4
  and (select count(*) from public.store_items where status = 'vip_only') = 4
  and (select asset_url from public.store_items where id = (select link_item_id from link where kind = 'avatar_frame')) = (select v from ctx where k = 'F2');
insert into r(check_name, ok) select '8 the owner''s profile now shows the new frame picture (everybody who owns it sees it)',
  (select frame_url from public.profiles where id = 'b1000000-0000-0000-0000-000000000001') = (select v from ctx where k = 'F2');

-- ---------------------------------------------------------------- 5. use_picture over a normal Store link leaves the shop item alone
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
insert into ctx select 'p2', public.admin_save_vip_product(null, 'Shop', null, null, 500, 10, 'active', 2, jsonb_build_array(
  jsonb_build_object('kind', 'avatar_frame', 'image_url', (select v from ctx where k = 'F1'), 'use_picture', true, 'link_item_id', 'a1000000-0000-0000-0000-0000000000a1')))::text;
reset role;
insert into r(check_name, ok) select '9 a use_picture over a normal Store link makes a NEW vip_only item and leaves the shop frame untouched (still active, same picture)',
  (select status from public.store_items where id = 'a1000000-0000-0000-0000-0000000000a1') = 'active'
  and (select asset_url from public.store_items where id = 'a1000000-0000-0000-0000-0000000000a1') = 'https://x.example/shop-frame.svga'
  and (select i.status from public.vip_product_benefits b join public.store_items i on i.id = b.link_item_id where b.product_id = (select v::uuid from ctx where k = 'p2')) = 'vip_only';

-- ---------------------------------------------------------------- 6. refusals
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
insert into r(check_name, ok) select '10 use_picture on a kind that cannot have an item is refused',
  pg_temp.refused(format($q$select public.admin_save_vip_product(null, 'X', null, null, 10, 5, 'active', 0, jsonb_build_array(jsonb_build_object('kind', 'anti_kick', 'image_url', %L, 'use_picture', true)))$q$, (select v from ctx where k = 'F1')),
                  'Only Entry Effect, Join Entry Effect, Vehicle, Avatar Frame and Theme');
insert into r(check_name, ok) select '11 use_picture with no picture is refused',
  pg_temp.refused($q$select public.admin_save_vip_product(null, 'X', null, null, 10, 5, 'active', 0, jsonb_build_array(jsonb_build_object('kind', 'vehicle', 'use_picture', true)))$q$, 'Add the picture of "vehicle" first');
insert into r(check_name, ok) select '12 two entry effects made from two pictures are refused (a person wears one at a time)',
  pg_temp.refused(format($q$select public.admin_save_vip_product(null, 'X', null, null, 10, 5, 'active', 0, jsonb_build_array(
      jsonb_build_object('kind', 'entry_effect', 'image_url', %L, 'use_picture', true), jsonb_build_object('kind', 'join_entry_effect', 'image_url', %L, 'use_picture', true)))$q$,
      (select v from ctx where k = 'F1'), (select v from ctx where k = 'WALK')), 'wears only one at a time');
select set_config('request.jwt.claim.sub', 'b9000000-0000-0000-0000-000000000009', false);
insert into r(check_name, ok) select '13 a person who is not staff cannot save a product (nor make items through it)',
  pg_temp.refused(format($q$select public.admin_save_vip_product(null, 'X', null, null, 10, 5, 'active', 0, jsonb_build_array(jsonb_build_object('kind', 'avatar_frame', 'image_url', %L, 'use_picture', true)))$q$, (select v from ctx where k = 'F1')),
                  'Only a Master or Super Admin');
reset role;
insert into r(check_name, ok) select '14 nothing was made by the refused saves (still the 4 + 1 vip_only items)', (select count(*) from public.store_items where status = 'vip_only') = 5;

-- ---------------------------------------------------------------- 7. the old meanings are intact
insert into public.user_items (profile_id, item_id, expires_at, equipped) values ('b9000000-0000-0000-0000-000000000009', 'a2000000-0000-0000-0000-0000000000a2', now() + interval '5 days', true);
insert into r(check_name, ok) select '15 an INACTIVE frame is still not shown (switched off means switched off), an active one still is',
  (select frame_url from public.profiles where id = 'b9000000-0000-0000-0000-000000000009') is null;
insert into public.user_items (profile_id, item_id, expires_at, equipped) values ('b9000000-0000-0000-0000-000000000009', 'a1000000-0000-0000-0000-0000000000a1', now() + interval '5 days', true);
insert into r(check_name, ok) select '16 ... and the shop frame (active) is shown', (select frame_url from public.profiles where id = 'b9000000-0000-0000-0000-000000000009') = 'https://x.example/shop-frame.svga';
insert into r(check_name, ok) select '17 the status check accepts only active, inactive and vip_only',
  pg_temp.refused($q$update public.store_items set status = 'hidden' where id = 'a1000000-0000-0000-0000-0000000000a1'$q$, 'store_items_status_check');

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED' else count(*) filter (where not ok) || ' FAILED' end as result from r;
