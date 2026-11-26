-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/vip_tier_owner_items_rollback_test.sql
-- Proves supabase/rollbacks/20261116110000_down.sql: the tier column and v2 are gone, the old save still works, a second run is harmless, and the migration applies again.
insert into auth.users (id, email) values ('e1000000-0000-0000-0000-0000000000e1', 'master@x');
insert into public.staff_roles (user_id, role) values ('e1000000-0000-0000-0000-0000000000e1', 'admin');
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e1', false);
create temp table made as select public.admin_save_vip_product_v2(null, 'S', null, null, 10, 1, 'active', 0, '[]'::jsonb, 'svip') as id;
select '1 before: v2 makes an SVIP (expect svip)' as check, (select tier from public.vip_products where id = (select id from made)) as tier;

\i supabase/rollbacks/20261116110000_down.sql

select '2 the column and both functions are gone (expect 0, 0)' as check,
       (select count(*) from information_schema.columns where table_name = 'vip_products' and column_name = 'tier') as col,
       (select count(*) from pg_proc where proname in ('admin_save_vip_product_v2', '_vip_grant_one')) as fns;
create temp table made2 as select public.admin_save_vip_product(null, 'Old', null, null, 10, 1, 'active', 0, '[]'::jsonb) as id;
select '3 the old save still works (expect 1)' as check, (select count(*) from public.vip_products where id = (select id from made2)) as n;

\i supabase/rollbacks/20261116110000_down.sql
select '4 a second rollback is harmless (expect 0)' as check, count(*) as n from pg_proc where proname = 'admin_save_vip_product_v2';

\i supabase/migrations/20261116110000_vip_tier_and_owner_items.sql
create temp table made3 as select public.admin_save_vip_product_v2(null, 'T', null, null, 10, 1, 'active', 0, '[]'::jsonb) as id;
select '5 re-applied: v2 works again (expect vip)' as check, (select tier from public.vip_products where id = (select id from made3)) as tier;
