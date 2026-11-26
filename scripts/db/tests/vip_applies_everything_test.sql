-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/vip_applies_everything_test.sql
-- Proves, end to end on a scratch database, the owner's rule (2026-11-09 / 11-14): "once a user buys a VIP product, everything it has is applied to that user right away".
-- One product links an avatar frame, a join entry effect (an ENTRY EFFECT Store item), a vehicle and a room theme (room skin); a buyer who already wears a frame, an entry effect and a vehicle
-- of their own buys it; then, WITHOUT the buyer touching anything:
--   * every linked item is in their Bag and put on (what they wore in those categories comes off but stays in the Bag),
--   * their profile shows the VIP frame (profiles.frame_url, which every screen draws),
--   * joining a live carries the VIP entry effect and vehicle in the join row (what other phones play),
--   * a host with the VIP room theme has it as the background of their live (equipped_room_skin),
--   * the benefits that work by themselves (chat bubble, double XP) are readable by every signed-in person, and buying again adds days without a second set of items,
--   * once the days are over, none of it is shown any more.
-- Every line ends in ok = t; the last line says ALL PASSED or how many failed.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('b1000000-0000-0000-0000-000000000001', 'buyer@x'), ('b2000000-0000-0000-0000-000000000002', 'host@x'), ('e1000000-0000-0000-0000-0000000000e1', 'master@x');
insert into public.staff_roles (user_id, role) values ('e1000000-0000-0000-0000-0000000000e1', 'admin');
insert into public.wallet_ledger (profile_id, kind, currency, amount, note) values
  ('b1000000-0000-0000-0000-000000000001', 'grant', 'coins', 50000000, 'test'),
  ('b2000000-0000-0000-0000-000000000002', 'grant', 'coins', 50000000, 'test');

-- the Store: VIP-linked items (active, with artwork) and the buyer's own things in the same categories
insert into public.store_items (id, category, name, emoji, price_coins, duration_days, asset_url) values
  ('f1000000-0000-0000-0000-0000000000f1', 'frame',        'VIP Frame',       'f', 100, 7, 'https://x.example/vip-frame.svga'),
  ('f2000000-0000-0000-0000-0000000000f2', 'entry_effect', 'VIP Walk-in',     'e', 100, 7, 'https://x.example/vip-entry.svga'),
  ('f3000000-0000-0000-0000-0000000000f3', 'vehicle',      'VIP Car',         'v', 100, 7, 'https://x.example/vip-car.svga'),
  ('f4000000-0000-0000-0000-0000000000f4', 'room_skin',    'VIP Room',        'r', 100, 7, 'https://x.example/vip-room.png'),
  ('c1000000-0000-0000-0000-0000000000c1', 'frame',        'Own Frame',       'f', 100, 7, 'https://x.example/own-frame.svga'),
  ('c2000000-0000-0000-0000-0000000000c2', 'entry_effect', 'Own Entry',       'e', 100, 7, 'https://x.example/own-entry.svga'),
  ('c3000000-0000-0000-0000-0000000000c3', 'vehicle',      'Own Car',         'v', 100, 7, 'https://x.example/own-car.svga');
insert into public.user_items (profile_id, item_id, expires_at, equipped) values
  ('b1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-0000000000c1', now() + interval '30 days', true),
  ('b1000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-0000000000c2', now() + interval '30 days', true),
  ('b1000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-0000000000c3', now() + interval '30 days', true);
-- a live of the host (a seat-less audio room is enough to join)
insert into public.live_streams (id, host_id, title, status, mode, started_at, last_heartbeat_at) values
  ('d0000000-0000-0000-0000-0000000000d0', 'b2000000-0000-0000-0000-000000000002', 'room', 'live', 'audio', now(), now());

create temp table r (n serial, check_name text, ok boolean);
grant all on r to authenticated, anon;
grant usage, select on sequence r_n_seq to authenticated, anon;
create temp table ctx (k text primary key, v text);
grant all on ctx to authenticated;

set role authenticated;
-- the Master makes the product: frame, JOIN entry effect (an entry effect item), vehicle, theme, plus the kinds that work by themselves
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
insert into ctx select 'vip', public.admin_save_vip_product(null, 'Royal', 'All of it', null, 1000, 30, 'active', 1, jsonb_build_array(
  jsonb_build_object('kind', 'identity'),
  jsonb_build_object('kind', 'avatar_frame',       'link_item_id', 'f1000000-0000-0000-0000-0000000000f1'),
  jsonb_build_object('kind', 'join_entry_effect',  'link_item_id', 'f2000000-0000-0000-0000-0000000000f2'),
  jsonb_build_object('kind', 'vehicle',            'link_item_id', 'f3000000-0000-0000-0000-0000000000f3'),
  jsonb_build_object('kind', 'theme',              'link_item_id', 'f4000000-0000-0000-0000-0000000000f4'),
  jsonb_build_object('kind', 'comment_box'),
  jsonb_build_object('kind', 'high_speed_upgrade')))::text;

-- ---------------------------------------------------------------- the buyer buys
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'vip'));

insert into r(check_name, ok) select '1 every linked item is in the Bag and PUT ON, with no action from the buyer',
  (select count(*) from public.user_items u where u.profile_id = 'b1000000-0000-0000-0000-000000000001' and u.equipped
      and u.item_id in ('f1000000-0000-0000-0000-0000000000f1', 'f2000000-0000-0000-0000-0000000000f2', 'f3000000-0000-0000-0000-0000000000f3', 'f4000000-0000-0000-0000-0000000000f4')
      and u.expires_at > now()) = 4;

insert into r(check_name, ok) select '2 what the buyer wore in those categories comes off but stays in the Bag (they can put it back)',
  (select count(*) from public.user_items u where u.profile_id = 'b1000000-0000-0000-0000-000000000001' and not u.equipped
      and u.item_id in ('c1000000-0000-0000-0000-0000000000c1', 'c2000000-0000-0000-0000-0000000000c2', 'c3000000-0000-0000-0000-0000000000c3')) = 3;

insert into r(check_name, ok) select '3 the profile shows the VIP frame (profiles.frame_url, the column every screen draws)',
  (select frame_url from public.profiles where id = 'b1000000-0000-0000-0000-000000000001') = 'https://x.example/vip-frame.svga';

-- ---------------------------------------------------------------- joining a live carries the VIP entry effect and vehicle
select public.join_live_stream('d0000000-0000-0000-0000-0000000000d0');
insert into r(check_name, ok) select '4 the join row carries the VIP entry effect and the VIP vehicle (what other phones play), not the buyer''s own',
  (select entry_item_ids::text[] @> array['f2000000-0000-0000-0000-0000000000f2', 'f3000000-0000-0000-0000-0000000000f3']
          and not (entry_item_ids::text[] && array['c2000000-0000-0000-0000-0000000000c2', 'c3000000-0000-0000-0000-0000000000c3'])
     from public.live_chat_messages where live_stream_id = 'd0000000-0000-0000-0000-0000000000d0'
      and sender_id = 'b1000000-0000-0000-0000-000000000001' and kind = 'system' order by created_at desc limit 1);

-- ---------------------------------------------------------------- the benefits that work by themselves are readable by every signed-in person
reset role;
set role authenticated;
select set_config('request.jwt.claim.sub', 'b2000000-0000-0000-0000-000000000002', false);  -- ANOTHER signed-in person (the host): the app draws the bubble for everyone in the room
insert into r(check_name, ok) select '5 another signed-in person can read that the buyer owns the product and its benefits (the app draws the bubble from this)',
  (select count(*) from public.user_vip v join public.vip_product_benefits b on b.product_id = v.product_id
    where v.profile_id = 'b1000000-0000-0000-0000-000000000001' and v.expires_at > now() and b.kind in ('comment_box', 'high_speed_upgrade')) = 2;
reset role;

-- ---------------------------------------------------------------- a host with the VIP room theme
set role authenticated;
select set_config('request.jwt.claim.sub', 'b2000000-0000-0000-0000-000000000002', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'vip'));
reset role;
insert into r(check_name, ok) select '6 a host who buys it has the VIP room theme as their room background',
  public.equipped_room_skin('b2000000-0000-0000-0000-000000000002') = 'f4000000-0000-0000-0000-0000000000f4';

-- ---------------------------------------------------------------- buying again adds days, not a second set of items
set role authenticated;
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'vip'));
reset role;
insert into r(check_name, ok) select '7 buying again adds days (60 in all) and keeps one copy of each item',
  (select expires_at > now() + interval '59 days' from public.user_vip where profile_id = 'b1000000-0000-0000-0000-000000000001')
  and (select count(*) from public.user_items where profile_id = 'b1000000-0000-0000-0000-000000000001' and item_id = 'f1000000-0000-0000-0000-0000000000f1') = 1;

-- ---------------------------------------------------------------- when the days are over, none of it shows
update public.user_vip set expires_at = now() - interval '1 minute' where profile_id = 'b1000000-0000-0000-0000-000000000001';
update public.user_items set expires_at = now() - interval '1 minute' where profile_id = 'b1000000-0000-0000-0000-000000000001' and item_id in
  ('f1000000-0000-0000-0000-0000000000f1', 'f2000000-0000-0000-0000-0000000000f2', 'f3000000-0000-0000-0000-0000000000f3', 'f4000000-0000-0000-0000-0000000000f4');
insert into r(check_name, ok) select '8 after the end date the VIP frame is gone from the profile', public.compute_frame_url('b1000000-0000-0000-0000-000000000001') is null
  or public.compute_frame_url('b1000000-0000-0000-0000-000000000001') <> 'https://x.example/vip-frame.svga';


-- ---------------------------------------------------------------- THE PRODUCTION SHAPE (read on 2026-11-14): 'VIP 1' has ALL 19 kinds ticked and ONLY Entry Effect linked to a Store item
-- (GOLD CAR); the frame / vehicle / theme / join entry effect are ticked but not linked. A buyer who already wears their own entry effect buys it.
reset role;
insert into auth.users (id, email) values ('b3000000-0000-0000-0000-000000000003', 'buyer2@x');
insert into public.wallet_ledger (profile_id, kind, currency, amount, note) values ('b3000000-0000-0000-0000-000000000003', 'grant', 'coins', 50000000, 'test');
insert into public.store_items (id, category, name, emoji, price_coins, duration_days, asset_url) values
  ('f5000000-0000-0000-0000-0000000000f5', 'entry_effect', 'GOLD CAR', 'g', 100, 7, 'https://x.example/gold-car.svga');
insert into public.user_items (profile_id, item_id, expires_at, equipped) values
  ('b3000000-0000-0000-0000-000000000003', 'c2000000-0000-0000-0000-0000000000c2', now() + interval '30 days', true);   -- their own entry effect, on
set role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
insert into ctx select 'vip1prod', public.admin_save_vip_product(null, 'VIP 1', null, null, 100000, 30, 'active', 5, (
  select jsonb_agg(case when k = 'entry_effect' then jsonb_build_object('kind', k, 'link_item_id', 'f5000000-0000-0000-0000-0000000000f5') else jsonb_build_object('kind', k) end)
    from unnest(array['identity','entry_effect','vehicle','avatar_frame','join_entry_effect','comment_box','special_gift','theme','hide_country','short_profile_decoration',
                      'special_global_gift_effect','colourful_user_name','video_call_frame','high_speed_upgrade','higher_rank','daily_check_in','guardian','anti_kick','anti_ban']) as k))::text;
select set_config('request.jwt.claim.sub', 'b3000000-0000-0000-0000-000000000003', false);
select public.purchase_vip_product((select v::uuid from ctx where k = 'vip1prod'));
reset role;
insert into r(check_name, ok) select '9 production shape: the ONE linked item (GOLD CAR) is given and PUT ON, replacing the entry effect the buyer wore (which stays in the Bag)',
  (select equipped from public.user_items where profile_id = 'b3000000-0000-0000-0000-000000000003' and item_id = 'f5000000-0000-0000-0000-0000000000f5') = true
  and (select equipped from public.user_items where profile_id = 'b3000000-0000-0000-0000-000000000003' and item_id = 'c2000000-0000-0000-0000-0000000000c2') = false;
insert into r(check_name, ok) select '10 production shape: nothing else is given, because nothing else is linked (no frame, no vehicle, no theme): profiles.frame_url stays empty',
  (select count(*) from public.user_items where profile_id = 'b3000000-0000-0000-0000-000000000003' and item_id <> 'c2000000-0000-0000-0000-0000000000c2' and item_id <> 'f5000000-0000-0000-0000-0000000000f5') = 0
  and (select frame_url from public.profiles where id = 'b3000000-0000-0000-0000-000000000003') is null;
set role authenticated;
select set_config('request.jwt.claim.sub', 'b3000000-0000-0000-0000-000000000003', false);
select public.join_live_stream('d0000000-0000-0000-0000-0000000000d0');
reset role;
insert into r(check_name, ok) select '11 production shape: joining a live carries GOLD CAR in the join row (what everybody in the room plays)',
  (select entry_item_ids::text[] = array['f5000000-0000-0000-0000-0000000000f5']
     from public.live_chat_messages where live_stream_id = 'd0000000-0000-0000-0000-0000000000d0'
      and sender_id = 'b3000000-0000-0000-0000-000000000003' and kind = 'system' order by created_at desc limit 1);

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then 'ALL PASSED' else count(*) filter (where not ok) || ' FAILED' end as result from r;
