-- Down script for supabase/migrations/20261201100000_nov_window_diamonds.sql
-- Applied BY HAND only. Puts the 1 Dec 00:00-05:00 India-time diamonds back as they were:
--   1. every re-dated ledger row gets its real created_at back (from diamond_window_fix_rows);
--   2. the supplementary reset is given back: one positive 'grant' row per supplement row (what the panel's Undo does), only for a November run that has not been undone since
--      (an Undo of that run already gave the supplement back), and the amounts come off that run's totals;
--   3. the log table and the one-off function are dropped.
-- Cannot be undone by this script: a host who withdrew or spent the diamonds in between simply holds what the "give back" rows add (the same as any Undo). Safe to run twice.
begin;
set local lock_timeout = '5s';

do $$
begin
  if to_regclass('public.diamond_window_fix_rows') is null then
    return;
  end if;
  perform pg_advisory_xact_lock(hashtext('diamond_reset'));

  -- 1. times back
  update public.wallet_ledger l
     set created_at = f.original_created_at
    from public.diamond_window_fix_rows f
   where f.role = 'redated' and f.ledger_id = l.id and f.original_created_at is not null;

  -- 2. the supplement back, and off the run totals
  insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, reference_id, note)
    select f.profile_id, 'grant', 'diamonds', f.amount, 'diamond_reset_runs', f.run_id, 'Diamond reset 2026-11 (1 Dec 00:00-05:00 added) undone'
      from public.diamond_window_fix_rows f
      join public.diamond_reset_runs r on r.id = f.run_id and r.undone_at is null
     where f.role = 'supplement';

  update public.diamond_reset_runs r
     set diamonds = r.diamonds - x.d,
         wallets = (select count(distinct l.profile_id) from public.wallet_ledger l
                     where l.reference_table = 'diamond_reset_runs' and l.reference_id = r.id and l.kind = 'grant_reversal' and l.currency = 'diamonds'
                       and l.id not in (select f2.ledger_id from public.diamond_window_fix_rows f2 where f2.role = 'supplement'))
    from (select f.run_id, sum(f.amount) as d
            from public.diamond_window_fix_rows f
            join public.diamond_reset_runs r2 on r2.id = f.run_id and r2.undone_at is null
           where f.role = 'supplement' group by f.run_id) x
   where r.id = x.run_id;

  insert into public.audit_logs (actor_id, action, target, severity)
    values (null, 'diamonds.window_fix_undone', '1 Dec 00:00-05:00 IST window fix rolled back: times restored, supplement given back', 'critical');
end;
$$;

drop function if exists public._apply_dec1_window_fix();
drop table if exists public.diamond_window_fix_rows;

commit;
