-- A VIP product can give its OWN picture as the item the buyer wears (owner, 2026-11-14: "not just Store, once it is bought via the VIP product auto equip it right away";
-- production's VIP 1 has an Avatar Frame picture uploaded inside the product and NO Store frame linked, so a buyer got no frame).
--
-- How: a third Store item status, 'vip_only'. A vip_only item is a real Store item (frame / entry effect / vehicle / room skin) that
--   * is NOT on sale: the app's Store tab lists only status = 'active' (old apps too) and purchase_store_item only sells status = 'active' (unchanged here),
--   * is given and put on by a VIP purchase exactly like any linked item (vip_grant_items does not look at the status),
--   * IS shown when somebody wears it: the three server functions that decide what is shown (the profile frame, the entry effect / vehicle in the join row, the room skin) now
--     count 'vip_only' as well as 'active'. 'inactive' still means "switched off: nobody shows it", as before.
-- admin_save_vip_product (the panel's save, Master / Super Admin only; no app calls it) makes and updates these items itself, in the same transaction as the product: a benefit with
-- "use_picture": true makes a vip_only item from the benefit's uploaded picture (or, when the benefit already points at its own vip_only item, changes that item's picture and name IN
-- PLACE, so everybody who owns it sees the new picture). Nothing else changes: same names, arguments and return types, so nothing an old app calls is touched.
--
-- Risk: join_live_stream runs on every join. Its body is the newest one (20261004100000) with ONE condition widened; the store_items status check is widened (a tiny table).
-- A plain SET, not SET LOCAL: `supabase db push` runs the statements of a migration outside a transaction block, where SET LOCAL does nothing (the CLI warns "SET LOCAL can only be used in
-- transaction blocks" and the timeout stays 0); a session SET works either way, and is reset at the end.
set lock_timeout = '5s';

-- ------------------------------------------------------------------------------------------------------------------------------ 1. the new status
do $$
declare c record;
begin
  for c in select conname from pg_constraint
            where conrelid = 'public.store_items'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%status%' loop
    execute format('alter table public.store_items drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.store_items add constraint store_items_status_check check (status in ('active', 'inactive', 'vip_only'));

-- ------------------------------------------------------------------------------------------------------------------------------ 2. what is shown counts vip_only too
create or replace function public.compute_frame_url(p_profile uuid)
returns text
language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select si.asset_url
       from public.user_items ui
       join public.store_items si on si.id = ui.item_id
      where ui.profile_id = p_profile
        and ui.equipped
        and ui.expires_at > now()
        and si.category = 'frame'
        and si.status in ('active', 'vip_only')
        and si.asset_url is not null
      order by ui.purchased_at desc
      limit 1),
    (select f.icon_url
       from public.user_frames uf
       join public.frames f on f.id = uf.frame_id
      where uf.profile_id = p_profile
        and uf.equipped
        and f.status = 'active'
        and f.icon_url is not null
      limit 1)
  );
$$;
revoke execute on function public.compute_frame_url(uuid) from public;

create or replace function public.equipped_room_skin(p_host uuid)
returns uuid
language sql stable security definer set search_path = public
as $$
  select ui.item_id
    from public.user_items ui
    join public.store_items si on si.id = ui.item_id
   where ui.profile_id = p_host
     and ui.equipped
     and ui.expires_at > now()
     and si.status in ('active', 'vip_only')
     and si.category = 'room_skin'
   limit 1;
$$;
revoke execute on function public.equipped_room_skin(uuid) from public;

create or replace function public.join_live_stream(p_stream_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_entry uuid[];
  v_level_image text;
begin
  if auth.uid() is null then
    raise exception 'Must be signed in to join a live stream';
  end if;

  if public.is_ghost(auth.uid()) then
    -- no viewer row (so not listed, not counted), no "joined" line, no entry effect
    insert into public.ghost_watch_log (watcher_id, via, live_stream_id, host_id)
    select auth.uid(), 'app', s.id, s.host_id from public.live_streams s where s.id = p_stream_id;
    update public.ghost_accounts set last_watched_at = now() where profile_id = auth.uid();
    return;
  end if;

  update public.live_stream_viewers
  set left_at = now()
  where live_stream_id = p_stream_id and viewer_id = auth.uid() and left_at is null;
  insert into public.live_stream_viewers (live_stream_id, viewer_id)
  values (p_stream_id, auth.uid());

  select array_agg(ui.item_id order by case si.category when 'vehicle' then 0 else 1 end)
    into v_entry
    from public.user_items ui
    join public.store_items si on si.id = ui.item_id
   where ui.profile_id = auth.uid()
     and ui.equipped
     and ui.expires_at > now()
     and si.status in ('active', 'vip_only')
     and si.category in ('entry_effect', 'vehicle');

  -- the highest level image the user has reached, in either track (wealth wins a tie)
  select tl.image_url into v_level_image
    from public.track_levels tl
    join public.profiles p on p.id = auth.uid()
   where tl.image_url is not null
     and tl.level <= case tl.track when 'wealth' then p.wealth_level else p.charm_level end
   order by tl.level desc, case tl.track when 'wealth' then 0 else 1 end
   limit 1;

  insert into public.live_chat_messages (live_stream_id, sender_id, body, kind, entry_item_ids, level_image_url)
  values (p_stream_id, auth.uid(), 'joined the live stream', 'system', v_entry, v_level_image);
end;
$$;

-- ------------------------------------------------------------------------------------------------------------------------------ 3. the panel's save makes the items
-- p_benefits is a JSON array of { kind, title, image_url, link_item_id, use_picture } in the order to show; it REPLACES the product's benefits. use_picture (optional, default false)
-- is only for Entry Effect, Join Entry Effect, Vehicle, Avatar Frame and Theme and needs the benefit's picture: the benefit then gives a vip_only Store item made from that picture
-- (link_item_id, when it is the benefit's own vip_only item of the same kind, is updated in place; any other link is left alone and a new item is made). Returns the product id.
create or replace function public.admin_save_vip_product(
  p_id uuid, p_name text, p_tagline text, p_badge_url text, p_price integer, p_days integer,
  p_status text, p_sort integer, p_benefits jsonb default '[]'::jsonb)
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_tagline text := nullif(btrim(coalesce(p_tagline, '')), '');
  v_badge text := nullif(btrim(coalesce(p_badge_url, '')), '');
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
  v_entry_pictures integer := 0;
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can manage VIP products';
  end if;
  if char_length(v_name) < 1 or char_length(v_name) > 40 then raise exception 'A VIP name is 1 to 40 characters'; end if;
  if v_tagline is not null and char_length(v_tagline) > 120 then raise exception 'The short line is 120 characters at most'; end if;
  if p_price is null or p_price < 1 then raise exception 'The price must be at least 1 coin'; end if;
  if p_days is null or p_days < 1 or p_days > 3650 then raise exception 'The days must be between 1 and 3650'; end if;
  if p_status is null or p_status not in ('active', 'inactive') then raise exception 'Status must be active or inactive'; end if;
  if v_badge is not null and (char_length(v_badge) > 600 or v_badge !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/') then
    raise exception 'The badge must be a file uploaded from the panel';
  end if;
  if jsonb_typeof(v_benefits) <> 'array' then raise exception 'The benefits must be a list'; end if;
  if jsonb_array_length(v_benefits) > 40 then raise exception 'A VIP can have at most 40 benefits'; end if;

  -- check every benefit before anything is written
  for v_b in select * from jsonb_array_elements(v_benefits) loop
    v_kind := lower(btrim(coalesce(v_b ->> 'kind', '')));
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
      if v_kind not in ('entry_effect', 'join_entry_effect', 'vehicle', 'avatar_frame', 'theme') then
        raise exception 'Only Entry Effect, Join Entry Effect, Vehicle, Avatar Frame and Theme can use their picture as an item';
      end if;
      if v_image is null then raise exception 'Add the picture of "%" first, or pick a Store item', v_kind; end if;
      if v_kind in ('entry_effect', 'join_entry_effect') then v_entry_pictures := v_entry_pictures + 1; end if;
    end if;
  end loop;
  -- a person wears one entry effect at a time: two entry effects made from two pictures would fight
  if v_entry_pictures > 1 then
    raise exception 'Entry Effect and Join Entry Effect both give an entry effect, and a person wears only one at a time: use the picture for one of them';
  end if;

  if p_id is null then
    insert into public.vip_products (name, tagline, badge_url, price_coins, duration_days, status, sort_order, created_by)
      values (v_name, v_tagline, v_badge, p_price, p_days, p_status, coalesce(p_sort, 0), auth.uid())
      returning id into v_id;
  else
    update public.vip_products
       set name = v_name, tagline = v_tagline, badge_url = v_badge, price_coins = p_price, duration_days = p_days,
           status = p_status, sort_order = coalesce(p_sort, 0), updated_at = now()
     where id = p_id
     returning id into v_id;
    if v_id is null then raise exception 'That VIP product no longer exists'; end if;
    delete from public.vip_product_benefits where product_id = v_id;
  end if;

  for v_b in select * from jsonb_array_elements(v_benefits) loop
    v_kind := lower(btrim(v_b ->> 'kind'));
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
    v_n := v_n + 1;
  end loop;

  insert into public.audit_logs (actor_id, action, target, severity)
    values (auth.uid(), case when p_id is null then 'vip_product.create' else 'vip_product.update' end,
            v_id::text || ' ' || v_name || ' (' || p_price || ' coins, ' || p_days || ' days, ' || v_n || ' benefits)', 'info');
  return v_id;
end;
$$;
revoke execute on function public.admin_save_vip_product(uuid, text, text, text, integer, integer, text, integer, jsonb) from public, anon;
grant execute on function public.admin_save_vip_product(uuid, text, text, text, integer, integer, text, integer, jsonb) to authenticated;

reset lock_timeout;
