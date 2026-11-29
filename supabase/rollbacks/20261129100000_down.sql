-- Down script for supabase/migrations/20261129100000_staff_live_and_featured.sql
-- Applied BY HAND only. Removes "Go live from the panel" and "Featured lives": the five functions, the staff_live_sessions table and live_streams.featured_rank.
--
-- Cannot be undone by this script: a live that was started from the panel keeps being an ordinary live row (it ends by itself within 90 s of the panel closing, or the host
-- ends it); the record of WHO started it (staff_live_sessions) and every featured order are deleted. Nothing an app uses is touched, so the apps keep working either way.
begin;
set local lock_timeout = '5s';

drop function if exists public.admin_set_live_featured(uuid, integer);
drop function if exists public.staff_live_publish_host(uuid);
drop function if exists public.admin_heartbeat_live(uuid);
drop function if exists public.admin_start_live(uuid, text);
drop table if exists public.staff_live_sessions;
alter table public.live_streams drop column if exists featured_rank;

commit;
