-- Salary page: "Couldn't load this data - canceling statement due to statement timeout" (owner's screenshot, 2026-11-28; Salary -> Monthly report -> By month).
--
-- WHY it timed out (measured on a scratch Postgres with 6.9 million ledger rows, 3,000 hosts, 300,000 live sessions; one month of salary_report = 2.6-3.7 s there):
--   1. salary_report() finds the Lucky Box rewards that were pulled back with
--        not exists (select 1 from wallet_ledger x where x.reference_table = 'wallet_ledger' and x.reference_id = l.id and x.kind = 'grant_reversal')
--      and NOTHING indexes that: Postgres read the WHOLE ledger to find the few hundred reversal rows, then compared every reward of the month with every
--      reversal one by one (17.6 million comparisons). That one step was 70 % of the month's time.
--   2. salary_month_summary() ran that whole per-host report once for each of 12 months, so one slow month became twelve (about 25 s, Supabase stops a
--      panel call at 8 s).
--
-- WHAT this changes (nothing the apps call; only the admin panel's Salary pages use these functions):
--   * a tiny partial index on the reversal rows: it holds ONLY 'grant_reversal' ledger rows, so it costs nothing on a normal gift / game / purchase insert and is a few kilobytes.
--     It makes the pulled-back check above instant for salary_report (about 8 times faster for that step) and for every other query that asks the same question.
--     Building it reads the ledger once and holds a short write lock on wallet_ledger while it does (about 1.6 s on 6.9 million rows): lock_timeout makes it give up
--     instead of queueing writers behind it if the table is busy at that moment, and the migration can simply be run again.
--   * salary_month_summary() is rewritten to read the ledger, the live sessions and the payslips ONCE for all months together instead of once per month. Same name,
--     same arguments, same output columns and the same rules as salary_report() (gift diamonds, Lucky Box net of pull-backs, live hours and days from the sessions'
--     start day in India time, the best active slab, blocked hosts, the payslip of the month, at most 2,000 hosts a month as the report shows), so the numbers match
--     the per-host table: scripts/db/tests/salary_month_summary_fast_test.sql proves it against the old loop-of-reports version for every month.
--   * salary_report() is NOT touched: "Assign Salary Payment" reads it to create payslips, so its rules and its text stay exactly as they are.
-- Rollback: supabase/rollbacks/20261128100000_down.sql (drops the index, puts the old summary back).
set local lock_timeout = '5s';

create index if not exists wallet_ledger_reversal_idx
  on public.wallet_ledger (reference_id) where kind = 'grant_reversal';

create or replace function public.salary_month_summary(p_months integer default 12, p_agency uuid default null)
returns table (
  month text,
  period text,
  month_ended boolean,
  hosts_earning integer,
  diamonds_earned bigint,
  hosts_with_slab integer,
  payment_total numeric,
  payslips integer,
  payslips_usd numeric,
  paid_usd numeric,
  diamonds_rewards bigint
)
language plpgsql stable security definer set search_path = public
as $$
#variable_conflict use_column
declare
  v_n integer := least(greatest(coalesce(p_months, 12), 1), 24);
  v_cur date := date_trunc('month', now() at time zone 'Asia/Kolkata')::date;   -- first day of the current India-time month
  v_first date;
  v_from timestamptz;
  v_to timestamptz;
begin
  if public.current_staff_role() is null then
    raise exception 'Staff only';
  end if;
  v_first := (v_cur - make_interval(months => v_n - 1))::date;
  v_from := v_first::timestamp at time zone 'Asia/Kolkata';
  v_to := (v_cur + interval '1 month')::timestamp at time zone 'Asia/Kolkata';

  return query
  with months as (
    select to_char(d::date, 'YYYY-MM') as mo_key, to_char(d::date, 'Mon YYYY') as mo_period, (d::date < v_cur) as mo_ended
      from generate_series(v_first::timestamp, v_cur::timestamp, interval '1 month') d
  ), hosts as (
    select h.profile_id as pid, h.status as hstatus
      from public.host_profiles h
      join public.profiles p on p.id = h.profile_id
     where not coalesce(p.is_ghost, false)
       and (p_agency is null or h.agency_id = p_agency)
       and public.manages_agency(h.agency_id)
  ), earned as (
    select l.profile_id as pid, to_char(l.created_at at time zone 'Asia/Kolkata', 'YYYY-MM') as mk, sum(l.amount)::bigint as d
      from public.wallet_ledger l
     where l.kind = 'gift_received' and l.currency = 'diamonds'
       and l.created_at >= v_from and l.created_at < v_to
       and l.profile_id in (select pid from hosts)
     group by 1, 2
  ), rewards as (
    -- Lucky Box payouts, a pulled-back one left out (the same rule as salary_report)
    select l.profile_id as pid, to_char(l.created_at at time zone 'Asia/Kolkata', 'YYYY-MM') as mk, sum(l.amount)::bigint as d
      from public.wallet_ledger l
     where l.note = 'lucky_box' and l.kind = 'grant' and l.currency = 'diamonds'
       and l.created_at >= v_from and l.created_at < v_to
       and l.profile_id in (select pid from hosts)
       and not exists (select 1 from public.wallet_ledger x
                        where x.reference_table = 'wallet_ledger' and x.reference_id = l.id and x.kind = 'grant_reversal')
     group by 1, 2
  ), per_day as (
    select s.host_id as pid, (s.started_at at time zone 'Asia/Kolkata')::date as d,
           sum(greatest(0, extract(epoch from (least(coalesce(s.ended_at, now()), s.last_heartbeat_at) - s.started_at)) / 60)) as mins
      from public.live_streams s
     where s.started_at >= v_from and s.started_at < v_to
       and s.host_id in (select pid from hosts)
     group by 1, 2
  ), live_tot as (
    select pd.pid, to_char(pd.d, 'YYYY-MM') as mk, round(sum(pd.mins) / 60.0, 1) as hrs, (count(*) filter (where pd.mins >= 60))::int as days
      from per_day pd group by 1, 2
  ), pay as (
    select sp.payee_id as pid, mo.mo_key as mk, sp.id, sp.status, sp.net_amount
      from public.salary_payments sp
      join months mo on mo.mo_period = sp.period
     where sp.payee_id in (select pid from hosts)
  ), keys as (
    select pid, mk from earned union select pid, mk from rewards union select pid, mk from live_tot union select pid, mk from pay
  ), rows as (
    select k.mk, k.pid,
           coalesce(e.d, 0) as earned, coalesce(rw.d, 0) as rewards, coalesce(lt.hrs, 0) as hrs, coalesce(lt.days, 0) as days,
           sl.id as slab_id, sl.payment_usd,
           py.id as payslip_id, py.status as payslip_status, py.net_amount,
           case
             when hs.hstatus <> 'active' then 'Host is ' || hs.hstatus
             when exists (select 1 from public.user_bans ub
                           where ub.user_id = k.pid and ub.kind = 'account' and ub.lifted_at is null
                             and (ub.ends_at is null or ub.ends_at > now())) then 'Account is banned'
           end as blocked,
           -- the report lists the 2,000 biggest earners of a month (earned, then name): the summary counts the same hosts
           row_number() over (partition by k.mk order by coalesce(e.d, 0) desc, pr.name) as rn
      from keys k
      join hosts hs on hs.pid = k.pid
      join public.profiles pr on pr.id = k.pid
      left join earned e on e.pid = k.pid and e.mk = k.mk
      left join rewards rw on rw.pid = k.pid and rw.mk = k.mk
      left join live_tot lt on lt.pid = k.pid and lt.mk = k.mk
      left join pay py on py.pid = k.pid and py.mk = k.mk
      left join lateral (
        select s.id, s.payment_usd from public.salary_slabs s
         where s.active and s.min_diamonds <= coalesce(e.d, 0) and s.min_live_hours <= coalesce(lt.hrs, 0) and s.min_live_days <= coalesce(lt.days, 0)
         order by s.payment_usd desc, s.min_diamonds desc limit 1) sl on true
     where coalesce(e.d, 0) > 0 or coalesce(rw.d, 0) > 0 or coalesce(lt.hrs, 0) > 0 or py.id is not null
  )
  select mo.mo_key, mo.mo_period, mo.mo_ended,
         (count(r.pid) filter (where r.earned > 0))::int,
         coalesce(sum(r.earned), 0)::bigint,
         (count(r.pid) filter (where r.slab_id is not null and r.blocked is null))::int,
         coalesce(sum(r.payment_usd) filter (where r.slab_id is not null and r.blocked is null), 0)::numeric,
         (count(r.payslip_id))::int,
         coalesce(sum(r.net_amount), 0)::numeric,
         coalesce(sum(r.net_amount) filter (where r.payslip_status = 'paid'), 0)::numeric,
         coalesce(sum(r.rewards), 0)::bigint
    from months mo
    left join rows r on r.mk = mo.mo_key and r.rn <= 2000
   group by mo.mo_key, mo.mo_period, mo.mo_ended
   order by mo.mo_key desc;
end;
$$;
revoke execute on function public.salary_month_summary(integer, uuid) from public, anon;
grant execute on function public.salary_month_summary(integer, uuid) to authenticated;
