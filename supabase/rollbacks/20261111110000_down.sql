-- Down script for supabase/migrations/20261111110000_rtc_test_runs.sql: removes the panel's Stream Test results table and its two functions. Nothing else reads them (the apps never
-- touch this table), so this is safe at any time; the panel's Stream Test page then simply cannot save or list runs.
-- Cannot be undone by this script: the saved test runs themselves (they are dropped with the table).
begin;
set local lock_timeout = '5s';

drop function if exists public.delete_rtc_test_batch(uuid);
drop function if exists public.save_rtc_test_runs(jsonb);
drop table if exists public.rtc_test_runs;

commit;
