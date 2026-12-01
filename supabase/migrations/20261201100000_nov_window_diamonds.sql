-- Diamonds received on 1 DEC 2026 between 00:00 and 05:00 India time count as NOVEMBER (owner, 2026-12-01: "should be counted as nov ... salary and leaderboard", this month only).
-- The automatic reset ran at 05:00 on 1 Dec but a month there ends at midnight, so the diamonds that arrived in those five hours were counted as December and were NOT reset. This does two things,
-- once, for the diamonds only (gifts received and Lucky Box rewards: exactly what Salary, the diamond reset and the Lucky Box report count):
--   1. SUPPLEMENT: the same reset rule, for the window, added to the 2026-11 runs that already happened (same wallet cap: never more than the wallet holds, never diamonds that came after 05:00, a
--      ghost is left alone). Each is one 'grant_reversal' ledger row pointing at that November run, so the panel's Undo of that run gives everything back, supplement included; the run's totals grow by it.
--      Hosts get the same standard notice the 05:00 reset sent ("N diamonds were reclaimed from your wallet by an admin").
--   2. RE-DATE: those ledger rows are moved to 23:59:58 India time on 30 Nov (their order kept, 0.1 ms apart), so Salary, the Lucky Box report, the reset and every other report that groups by date
--      now read them as November. The original times are kept in diamond_window_fix_rows, which is what the down script restores from. Nothing but created_at of those rows changes (the ledger
--      triggers fire on INSERT only: no balance change, no notice). Coins, live hours and every other kind of credit are not touched; neither is gift_transactions (the leaderboards read that:
--      see 20261201110000).
-- Runs once (a log row stops a second run). Only EXISTING November runs get a supplement: a database that never ran the November reset gets only the re-dating.
-- Rollback: supabase/rollbacks/20261201100000_down.sql (puts every time back, gives the supplement back as grant rows, takes it off the run totals).
set local lock_timeout = '5s';

create table if not exists public.diamond_window_fix_rows (
  batch text not null,
  role text not null check (role in ('redated', 'supplement')),
  ledger_id uuid not null,               -- redated: the ledger row that was moved; supplement: the reversal row that was written
  profile_id uuid not null,
  amount bigint not null,                -- diamonds of the row (supplement: the diamonds taken)
  original_created_at timestamptz,       -- redated rows: when they really happened
  run_id uuid,                           -- supplement rows: the 2026-11 reset run they were added to
  created_at timestamptz not null default now(),
  primary key (batch, role, ledger_id)
);
alter table public.diamond_window_fix_rows enable row level security;
drop policy if exists "Master and Super Admin read the window fix log" on public.diamond_window_fix_rows;
create policy "Master and Super Admin read the window fix log"
  on public.diamond_window_fix_rows for select using (public.is_admin_or_above());
revoke all on public.diamond_window_fix_rows from anon, authenticated;
grant select on public.diamond_window_fix_rows to authenticated;

-- The one-off, kept as a function so it can be proved on a scratch database. Nobody can call it (run by this migration only); the down script drops it.
create or replace function public._apply_dec1_window_fix()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  c_batch constant text := 'dec1-0000-0500';
  c_period constant text := '2026-11';
  c_from constant timestamptz := timestamp '2026-12-01 00:00' at time zone 'Asia/Kolkata';
  c_to constant timestamptz := timestamp '2026-12-01 05:00' at time zone 'Asia/Kolkata';
  c_base constant timestamptz := timestamp '2026-11-30 23:59:58' at time zone 'Asia/Kolkata';
  s text;
  v_run uuid;
  v_label text;
  v_d bigint;
  v_w integer;
  v_moved integer := 0;
  v_gift_d bigint := 0;
  v_gift_w integer := 0;
  v_reward_d bigint := 0;
  v_reward_w integer := 0;
begin
  if now() < c_to then
    raise exception 'The 00:00 to 05:00 window of 1 Dec 2026 has not ended yet';
  end if;
  perform pg_advisory_xact_lock(hashtext('diamond_reset'));
  if exists (select 1 from public.diamond_window_fix_rows where batch = c_batch) then
    return jsonb_build_object('done', false, 'why', 'already done');
  end if;

  -- 1. the supplement, gifting first and then reward (the second sees the wallets after the first)
  foreach s in array array['gift', 'reward'] loop
    select r.id into v_run from public.diamond_reset_runs r where r.period = c_period and r.source = s and r.undone_at is null;
    if v_run is null then
      continue;
    end if;
    v_label := case s when 'gift' then 'gifting' else 'reward' end;
    perform 1 from public.wallets wl
      where wl.profile_id in (
        select l.profile_id from public.wallet_ledger l
         where l.currency = 'diamonds' and l.amount > 0 and l.created_at >= c_from and l.created_at < c_to
           and ((s = 'gift' and l.kind = 'gift_received') or (s = 'reward' and l.kind = 'grant' and l.note = 'lucky_box')))
      order by wl.profile_id for update;
    with src as (
      select l.profile_id as pid, sum(l.amount)::bigint as d
        from public.wallet_ledger l
       where l.currency = 'diamonds' and l.amount > 0 and l.created_at >= c_from and l.created_at < c_to
         and ((s = 'gift' and l.kind = 'gift_received')
           or (s = 'reward' and l.kind = 'grant' and l.note = 'lucky_box'
               and not exists (select 1 from public.wallet_ledger x
                                where x.reference_table = 'wallet_ledger' and x.reference_id = l.id and x.kind = 'grant_reversal')))
       group by l.profile_id
    ), later as (
      select l.profile_id as pid, sum(l.amount)::bigint as d
        from public.wallet_ledger l
       where l.currency = 'diamonds' and l.amount > 0 and l.created_at >= c_to
         and l.reference_table is distinct from 'diamond_reset_runs'
         and l.profile_id in (select pid from src)
       group by l.profile_id
    ), plan as (
      select sr.pid, least(sr.d, greatest(0, w.diamonds - coalesce(la.d, 0)))::bigint as amount
        from src sr
        join public.wallets w on w.profile_id = sr.pid
        join public.profiles p on p.id = sr.pid and not coalesce(p.is_ghost, false)
        left join later la on la.pid = sr.pid
       where sr.d > 0 and w.diamonds > 0 and least(sr.d, greatest(0, w.diamonds - coalesce(la.d, 0))) > 0
    ), ins as (
      insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, reference_id, note)
        select pl.pid, 'grant_reversal', 'diamonds', -pl.amount, 'diamond_reset_runs', v_run,
               'Diamond reset ' || c_period || ' (' || v_label || ' diamonds, 1 Dec 00:00-05:00 added)'
          from plan pl
        returning id, profile_id, amount
    ), logged as (
      insert into public.diamond_window_fix_rows (batch, role, ledger_id, profile_id, amount, run_id)
        select c_batch, 'supplement', ins.id, ins.profile_id, -ins.amount, v_run from ins
        returning amount
    )
    select count(*), coalesce(sum(amount), 0) into v_w, v_d from logged;
    if v_w > 0 then
      update public.diamond_reset_runs r
         set diamonds = r.diamonds + v_d,
             wallets = (select count(distinct l.profile_id) from public.wallet_ledger l
                         where l.reference_table = 'diamond_reset_runs' and l.reference_id = v_run and l.kind = 'grant_reversal' and l.currency = 'diamonds')
       where r.id = v_run;
    end if;
    if s = 'gift' then v_gift_d := v_d; v_gift_w := v_w; else v_reward_d := v_d; v_reward_w := v_w; end if;
  end loop;

  -- 2. the re-dating (the same rows, the same two kinds): to just before midnight on 30 Nov, in their original order
  with w as (
    select l.id, l.profile_id, l.amount, l.created_at as orig, row_number() over (order by l.created_at, l.id) as n
      from public.wallet_ledger l
     where l.currency = 'diamonds' and l.amount > 0 and l.created_at >= c_from and l.created_at < c_to
       and (l.kind = 'gift_received' or (l.kind = 'grant' and l.note = 'lucky_box'))
  ), upd as (
    update public.wallet_ledger l
       set created_at = c_base + w.n * interval '100 microseconds'
      from w where l.id = w.id
    returning l.id, w.profile_id, w.amount, w.orig
  ), logged as (
    insert into public.diamond_window_fix_rows (batch, role, ledger_id, profile_id, amount, original_created_at)
      select c_batch, 'redated', upd.id, upd.profile_id, upd.amount, upd.orig from upd
    returning 1
  )
  select count(*) into v_moved from logged;

  -- a log row must exist even when there was nothing to do, so that the function does not run twice
  if not exists (select 1 from public.diamond_window_fix_rows where batch = c_batch) then
    insert into public.diamond_window_fix_rows (batch, role, ledger_id, profile_id, amount) values (c_batch, 'redated', gen_random_uuid(), gen_random_uuid(), 0);
  end if;

  insert into public.audit_logs (actor_id, action, target, severity)
    values (null, 'diamonds.window_fix',
            '1 Dec 00:00-05:00 IST counted as November: ' || v_moved || ' diamond rows re-dated; supplement gifting ' || v_gift_d || ' diamonds from ' || v_gift_w
            || ' wallets, reward ' || v_reward_d || ' from ' || v_reward_w || ' wallets', 'critical');
  return jsonb_build_object('done', true, 'redated', v_moved, 'gift_diamonds', v_gift_d, 'gift_wallets', v_gift_w, 'reward_diamonds', v_reward_d, 'reward_wallets', v_reward_w);
end;
$$;
revoke execute on function public._apply_dec1_window_fix() from public, anon, authenticated;

select public._apply_dec1_window_fix();
