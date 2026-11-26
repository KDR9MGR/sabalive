-- Down script for supabase/migrations/20261116110000_vip_tier_and_owner_items.sql (VIP tier, admin_save_vip_product_v2, _vip_grant_one).
-- Applied BY HAND only, when that migration has to be undone. Everything it added is new, so nothing old is affected: the panel that is live today calls the old
-- admin_save_vip_product, which stays.
--
-- Cannot be undone by this script: the tier of every product is lost with the column (an SVIP product becomes a plain VIP product again), and the items v2 already gave to
-- people who owned a product stay in their Bag until their own end date. Run it only after the panel stops calling v2 (a newer panel would show a "needs the database update"
-- message when it saves an SVIP, and fall back to the old save for a VIP).
begin;
set local lock_timeout = '5s';

drop function if exists public.admin_save_vip_product_v2(uuid, text, text, text, integer, integer, text, integer, jsonb, text);
drop function if exists public._vip_grant_one(uuid, uuid, timestamptz);
alter table public.vip_products drop constraint if exists vip_products_tier_check;
alter table public.vip_products drop column if exists tier;

commit;
