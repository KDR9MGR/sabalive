-- VIP: a product has a TIER (VIP or SVIP), "Join Entry Effect" is gone, and an item added to a product reaches the people who already own it
-- (owner, 2026-11-16: "in VIP create a section SVIP, a tab to switch VIP / SVIP"; "Entry Effect only, remove Join Entry Effect from both app and panel"; "the room entry effect does not
-- need to come from the Store, same for the other VIP items" -- the picture uploaded in the product IS the item, put on the moment the VIP is bought).
--
-- Everything is ADDITIVE; no existing function, column or table is changed or removed, so every old app and the panel that is live today keep working:
--   * vip_products.tier  text not null default 'vip' (check: 'vip' or 'svip'). Every existing product is a VIP. The app reads it with a fallback, the panel too.
--   * admin_save_vip_product_v2  = the 20261114120000 admin_save_vip_product (same checks, same "use_picture" items) PLUS
--       - p_tier (the product's tier),
--       - a benefit of kind 'join_entry_effect' is NOT saved any more (the kind was removed; an old row on a product disappears at its next save),
--       - an item that is NEW to the product (a link or a picture-made item the product did not have before) is given to everybody who owns the product right now, until their VIP
--         ends, and put on (the same as a purchase does). An item that was already part of the product is left alone: saving a product to change its price does not put anything back
--         on somebody who took it off.
--     The old admin_save_vip_product stays (the panel that is live today calls it); the new panel calls v2.
--   * _vip_grant_one(user, item, expires)  one item's half of vip_grant_items (service use only).
-- Rollback: supabase/rollbacks/20261116110000_down.sql
set lock_timeout = '5s';

-- ------------------------------------------------------------------------------------------------------------------------------ 1. the tier
alter table public.vip_products add column if not exists tier text not null default 'vip';
do $$
begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.vip_products'::regclass and conname = 'vip_products_tier_check') then
    alter table public.vip_products add constraint vip_products_tier_check check (tier in ('vip', 'svip'));
  end if;
end $$;

-- ------------------------------------------------------------------------------------------------------------------------------ 2. one item to one person
create or replace function public._vip_grant_one(p_user uuid, p_item uuid, p_expires timestamptz)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_row uuid;
  v_cat text;
begin
  select i.category into v_cat from public.store_items i where i.id = p_item and i.category <> 'vip';
  if v_cat is null then return; end if;
  -- an unexpired copy keeps whichever end date is later; otherwise a fresh copy starts now
  select u.id into v_row from public.user_items u
   where u.profile_id = p_user and u.item_id = p_item and u.expires_at > now()
   order by u.expires_at desc limit 1;
  if found then
    update public.user_items set expires_at = greatest(expires_at, p_expires) where id = v_row;
  else
    insert into public.user_items (profile_id, item_id, expires_at, equipped) values (p_user, p_item, p_expires, false) returning id into v_row;
  end if;
  -- put it on right away, as a purchase does: whatever the person wore in that category comes off (they keep it and can put it back from the Bag)
  update public.user_items u set equipped = false
   where u.profile_id = p_user and u.equipped and u.id <> v_row
     and u.item_id in (select s.id from public.store_items s where s.category = v_cat);
  update public.user_items set equipped = true where id = v_row;
end;
$$;
revoke execute on function public._vip_grant_one(uuid, uuid, timestamptz) from public, anon, authenticated;

-- ------------------------------------------------------------------------------------------------------------------------------ 3. the panel's save, with a tier
create or replace function public.admin_save_vip_product_v2(
  p_id uuid, p_name text, p_tagline text, p_badge_url text, p_price integer, p_days integer,
  p_status text, p_sort integer, p_benefits jsonb default '[]'::jsonb, p_tier text default 'vip')
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_tagline text := nullif(btrim(coalesce(p_tagline, '')), '');
  v_badge text := nullif(btrim(coalesce(p_badge_url, '')), '');
  v_tier text := lower(btrim(coalesce(p_tier, 'vip')));
  v_benefits jsonb := coalesce(p_benefits, '[]'::jsonb);
  v_id uuid;
  v_b jsonb;
  v_n integer := 0;
  v_kind text;
  v_title text;
  v_image text;
  v_link uuid;
  v_seen text[] := '{}';
  v_use boolean;
  v_cat text;
  v_iname text;
  v_old uuid[] := '{}';
  v_new uuid[] := '{}';
  v_item uuid;
  v_owner record;
  v_given integer := 0;
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can manage VIP products';
  end if;
  if char_length(v_name) < 1 or char_length(v_name) > 40 then raise exception 'A VIP name is 1 to 40 characters'; end if;
  if v_tagline is not null and char_length(v_tagline) > 120 then raise exception 'The short line is 120 characters at most'; end if;
  if p_price is null or p_price < 1 then raise exception 'The price must be at least 1 coin'; end if;
  if p_days is null or p_days < 1 or p_days > 3650 then raise exception 'The days must be between 1 and 3650'; end if;
  if p_status is null or p_status not in ('active', 'inactive') then raise exception 'Status must be active or inactive'; end if;
  if v_tier not in ('vip', 'svip') then raise exception 'The tier must be VIP or SVIP'; end if;
  if v_badge is not null and (char_length(v_badge) > 600 or v_badge !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/') then
    raise exception 'The badge must be a file uploaded from the panel';
  end if;
  if jsonb_typeof(v_benefits) <> 'array' then raise exception 'The benefits must be a list'; end if;
  if jsonb_array_length(v_benefits) > 40 then raise exception 'A VIP can have at most 40 benefits'; end if;

  -- check every benefit before anything is written
  for v_b in select * from jsonb_array_elements(v_benefits) loop
    v_kind := lower(btrim(coalesce(v_b ->> 'kind', '')));
    if v_kind = 'join_entry_effect' then continue; end if;   -- removed kind: not saved
    v_title := nullif(btrim(coalesce(v_b ->> 'title', '')), '');
    v_image := nullif(btrim(coalesce(v_b ->> 'image_url', '')), '');
    if v_kind !~ '^[a-z][a-z0-9_]{1,39}$' then raise exception 'A benefit has no valid kind'; end if;
    if v_kind = 'custom' and v_title is null then raise exception 'A custom benefit needs a title'; end if;
    if v_title is not null and char_length(v_title) > 40 then raise exception 'A benefit title is 40 characters at most'; end if;
    if v_kind <> 'custom' then
      if v_kind = any(v_seen) then raise exception 'The benefit "%" is in the list twice', v_kind; end if;
      v_seen := v_seen || v_kind;
    end if;
    if v_image is not null and (char_length(v_image) > 600 or v_image !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/') then
      raise exception 'A benefit picture must be a file uploaded from the panel';
    end if;
    v_link := nullif(btrim(coalesce(v_b ->> 'link_item_id', '')), '')::uuid;
    if v_link is not null and not exists (select 1 from public.store_items i where i.id = v_link and i.category <> 'vip') then
      raise exception 'A linked Store item no longer exists (Lucky IDs cannot be linked)';
    end if;
    v_use := coalesce(nullif(btrim(coalesce(v_b ->> 'use_picture', '')), '')::boolean, false);
    if v_use then
      if v_kind not in ('entry_effect', 'vehicle', 'avatar_frame', 'theme') then
        raise exception 'Only Entry Effect, Vehicle, Avatar Frame and Theme can use their picture as an item';
      end if;
      if v_image is null then raise exception 'Add the picture of "%" first, or pick a Store item', v_kind; end if;
    end if;
  end loop;

  if p_id is null then
    insert into public.vip_products (name, tagline, badge_url, price_coins, duration_days, status, sort_order, tier, created_by)
      values (v_name, v_tagline, v_badge, p_price, p_days, p_status, coalesce(p_sort, 0), v_tier, auth.uid())
      returning id into v_id;
  else
    -- the items the product already had: only an item that is NEW to it is given to the people who own it
    select coalesce(array_agg(distinct b.link_item_id) filter (where b.link_item_id is not null), '{}') into v_old
      from public.vip_product_benefits b where b.product_id = p_id;
    update public.vip_products
       set name = v_name, tagline = v_tagline, badge_url = v_badge, price_coins = p_price, duration_days = p_days,
           status = p_status, sort_order = coalesce(p_sort, 0), tier = v_tier, updated_at = now()
     where id = p_id
     returning id into v_id;
    if v_id is null then raise exception 'That VIP product no longer exists'; end if;
    delete from public.vip_product_benefits where product_id = v_id;
  end if;

  for v_b in select * from jsonb_array_elements(v_benefits) loop
    v_kind := lower(btrim(v_b ->> 'kind'));
    if v_kind = 'join_entry_effect' then continue; end if;
    v_title := nullif(btrim(coalesce(v_b ->> 'title', '')), '');
    v_image := nullif(btrim(coalesce(v_b ->> 'image_url', '')), '');
    v_link := nullif(btrim(coalesce(v_b ->> 'link_item_id', '')), '')::uuid;
    v_use := coalesce(nullif(btrim(coalesce(v_b ->> 'use_picture', '')), '')::boolean, false);
    if v_use then
      -- the benefit's own picture becomes a Store item that is not on sale (vip_only): given and put on by the purchase
      v_cat := case v_kind when 'avatar_frame' then 'frame' when 'vehicle' then 'vehicle' when 'theme' then 'room_skin' else 'entry_effect' end;
      v_iname := left(coalesce(v_title, 'VIP · ' || v_name || ' · ' || initcap(replace(v_kind, '_', ' '))), 60);
      if v_link is not null and exists (select 1 from public.store_items i where i.id = v_link and i.status = 'vip_only' and i.category = v_cat) then
        -- the benefit's own item: the new picture reaches everybody who owns it
        update public.store_items set name = v_iname, asset_url = v_image, duration_days = p_days where id = v_link;
      else
        insert into public.store_items (category, name, emoji, price_coins, duration_days, status, sort_order, asset_url)
          values (v_cat, v_iname, case v_cat when 'frame' then '🖼️' when 'vehicle' then '🚗' when 'room_skin' then '🎨' else '✨' end, 0, p_days, 'vip_only', 0, v_image)
          returning id into v_link;
      end if;
    end if;
    insert into public.vip_product_benefits (product_id, kind, title, image_url, link_item_id, sort_order)
      values (v_id, v_kind, v_title, v_image, v_link, v_n);
    if v_link is not null and not (v_link = any(v_old)) and not (v_link = any(v_new)) then v_new := v_new || v_link; end if;
    v_n := v_n + 1;
  end loop;

  -- an item added to a product that people already own: they get it now, until their own VIP ends, and it is put on
  if p_id is not null and coalesce(array_length(v_new, 1), 0) > 0 then
    for v_owner in select uv.profile_id, uv.expires_at from public.user_vip uv where uv.product_id = v_id and uv.expires_at > now() loop
      foreach v_item in array v_new loop
        perform public._vip_grant_one(v_owner.profile_id, v_item, v_owner.expires_at);
        v_given := v_given + 1;
      end loop;
    end loop;
  end if;

  insert into public.audit_logs (actor_id, action, target, severity)
    values (auth.uid(), case when p_id is null then 'vip_product.create' else 'vip_product.update' end,
            v_id::text || ' ' || v_name || ' [' || v_tier || '] (' || p_price || ' coins, ' || p_days || ' days, ' || v_n || ' benefits'
              || case when v_given > 0 then ', ' || v_given || ' items given to current owners' else '' end || ')', 'info');
  return v_id;
end;
$$;
revoke execute on function public.admin_save_vip_product_v2(uuid, text, text, text, integer, integer, text, integer, jsonb, text) from public, anon;
grant execute on function public.admin_save_vip_product_v2(uuid, text, text, text, integer, integer, text, integer, jsonb, text) to authenticated;

reset lock_timeout;
