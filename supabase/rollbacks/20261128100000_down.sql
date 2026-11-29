-- Down script for supabase/migrations/20261128100000_salary_month_summary_fast.sql
-- Applied BY HAND only. Puts the previous salary_month_summary() back (the loop that runs salary_report() once per month: exact copy from migration 20261022100000)
-- and drops the partial index on the reversal rows. The Salary page then works as before, including its timeouts once the ledger is big. salary_report() was never changed.
begin;
set local lock_timeout = '5s';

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
  v_cur date := date_trunc('month', now() at time zone 'Asia/Kolkata')::date;
  v_d date;
  i integer;
begin
  if public.current_staff_role() is null then
    raise exception 'Staff only';
  end if;
  for i in 0 .. v_n - 1 loop
    v_d := (v_cur - make_interval(months => i))::date;
    return query
    select to_char(v_d, 'YYYY-MM'), to_char(v_d, 'Mon YYYY'), (i > 0),
           (count(*) filter (where r.diamonds_earned > 0))::int,
           coalesce(sum(r.diamonds_earned), 0)::bigint,
           (count(*) filter (where r.slab_id is not null and r.blocked_reason is null))::int,
           coalesce(sum(r.payment_usd) filter (where r.slab_id is not null and r.blocked_reason is null), 0)::numeric,
           (count(r.payslip_id))::int,
           coalesce(sum(sp.net_amount), 0)::numeric,
           coalesce(sum(sp.net_amount) filter (where sp.status = 'paid'), 0)::numeric,
           coalesce(sum(r.diamonds_rewards), 0)::bigint
      from public.salary_report(to_char(v_d, 'YYYY-MM'), p_agency) r
      left join public.salary_payments sp on sp.id = r.payslip_id;
  end loop;
end;
$$;
revoke execute on function public.salary_month_summary(integer, uuid) from public, anon;
grant execute on function public.salary_month_summary(integer, uuid) to authenticated;

drop index if exists public.wallet_ledger_reversal_idx;
commit;
