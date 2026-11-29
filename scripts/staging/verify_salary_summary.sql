-- Checks migration 20261128100000 (Salary -> Monthly report -> "By month" no longer times out) on STAGING with the real database, then rolls back.
-- Run through scripts/staging/verify_salary_summary.sh. It builds its own agency, hosts, gifts, a Lucky Box reward that is pulled back and a payslip inside the transaction, and compares
-- salary_month_summary() with the same numbers worked out from salary_report() month by month (what the old version did). Safe: ends in ROLLBACK.
begin;

create temp table res (n serial, step text, ok boolean, info text);
grant all on res to public;
grant all on res_n_seq to public;

do $$
declare
  a1 uuid := gen_random_uuid(); h1 uuid := gen_random_uuid(); h2 uuid := gen_random_uuid();
  master uuid := (select user_id from public.staff_roles where role = 'admin' order by user_id limit 1);
  win1 uuid := gen_random_uuid(); win2 uuid := gen_random_uuid();
  last_m date := (date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '1 month')::date;
  at10 timestamptz := ((last_m + 9) + time '12:00') at time zone 'Asia/Kolkata';
  bad int; n_rows int; d1 bigint; d2 bigint; px text;
begin
  if master is null then
    insert into res(step, ok, info) values ('setup: a Master exists on staging', false, 'run scripts/staging/bootstrap.sh');
    return;
  end if;
  perform set_config('request.jwt.claim.sub', master::text, true);
  insert into auth.users (id, aud, role, email, raw_user_meta_data) values
    (h1, 'authenticated', 'authenticated', 'zz-smoke-sal-h1@staging.sabalive.test', '{"name":"ZZ Salary One","username":"zz_sal_h1"}'),
    (h2, 'authenticated', 'authenticated', 'zz-smoke-sal-h2@staging.sabalive.test', '{"name":"ZZ Salary Two","username":"zz_sal_h2"}');
  insert into public.agencies (id, name) values (a1, 'ZZ salary agency');
  insert into public.host_profiles (profile_id, agency_id, status) values (h1, a1, 'active'), (h2, a1, 'active');
  insert into public.salary_slabs (name, min_diamonds, payment_usd) values ('ZZ slab', 1000, 50);
  insert into public.wallet_ledger (profile_id, kind, currency, amount, note, created_at) values
    (h1, 'gift_received', 'diamonds', 400000, 'zz', at10), (h2, 'gift_received', 'diamonds', 90000, 'zz', at10);
  insert into public.wallet_ledger (id, profile_id, kind, currency, amount, note, reference_id, created_at) values
    (win1, h1, 'grant', 'diamonds', 7000, 'lucky_box', gen_random_uuid(), at10), (win2, h1, 'grant', 'diamonds', 9000, 'lucky_box', gen_random_uuid(), at10);
  insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, reference_id, note) values (h1, 'grant_reversal', 'diamonds', -9000, 'wallet_ledger', win2, 'zz pulled back');
  px := to_char(last_m, 'Mon YYYY');
  insert into public.salary_payments (payee_id, role, agency_id, period, base_amount, status) values (h1, 'host', a1, px, 50, 'paid');

  -- the oracle: what the old summary computed, month by month, from salary_report()
  create temp table orc on commit drop as
  select to_char(d, 'YYYY-MM') as month, to_char(d, 'Mon YYYY') as period, (d < date_trunc('month', now() at time zone 'Asia/Kolkata')) as month_ended, a.*
    from generate_series(date_trunc('month', now() at time zone 'Asia/Kolkata') - interval '11 months', date_trunc('month', now() at time zone 'Asia/Kolkata'), interval '1 month') d
    cross join lateral (
      select (count(*) filter (where r.diamonds_earned > 0))::int as hosts_earning, coalesce(sum(r.diamonds_earned), 0)::bigint as diamonds_earned,
             (count(*) filter (where r.slab_id is not null and r.blocked_reason is null))::int as hosts_with_slab,
             coalesce(sum(r.payment_usd) filter (where r.slab_id is not null and r.blocked_reason is null), 0)::numeric as payment_total,
             (count(r.payslip_id))::int as payslips, coalesce(sum(sp.net_amount), 0)::numeric as payslips_usd,
             coalesce(sum(sp.net_amount) filter (where sp.status = 'paid'), 0)::numeric as paid_usd, coalesce(sum(r.diamonds_rewards), 0)::bigint as diamonds_rewards
        from public.salary_report(to_char(d, 'YYYY-MM')) r left join public.salary_payments sp on sp.id = r.payslip_id) a;
  create temp table got on commit drop as select * from public.salary_month_summary(12);

  select count(*) into n_rows from got;
  insert into res(step, ok, info) values ('1 twelve months come back (expect 12)', n_rows = 12, n_rows::text);
  select count(*) into bad from (select * from orc except select * from got) q;
  insert into res(step, ok, info) values ('2 nothing the report says is missing from the summary (expect 0 rows)', bad = 0, bad::text);
  select count(*) into bad from (select * from got except select * from orc) q;
  insert into res(step, ok, info) values ('3 nothing the summary says is missing from the report (expect 0 rows)', bad = 0, bad::text);
  select diamonds_earned, diamonds_rewards into d1, d2 from got where month = to_char(last_m, 'YYYY-MM');
  insert into res(step, ok, info) values ('4 last month holds the fixture: 400000 + 90000 gift diamonds at least, and the pulled-back 9000 left out of rewards (so 7000 at least, not 16000 more than the report)',
                                          d1 >= 490000 and d2 >= 7000 and d2 = (select diamonds_rewards from orc where month = to_char(last_m, 'YYYY-MM')), d1 || ' / ' || d2);
  insert into res(step, ok, info) values ('5 the payslip is counted and paid (expect paid_usd >= 50)',
                                          (select paid_usd >= 50 and payslips >= 1 from got where month = to_char(last_m, 'YYYY-MM')), (select paid_usd::text from got where month = to_char(last_m, 'YYYY-MM')));
  insert into res(step, ok, info) values ('6 the partial index on reversal rows exists', exists (select 1 from pg_indexes where indexname = 'wallet_ledger_reversal_idx'), null);
  insert into res(step, ok, info) values ('7 anon cannot call it, authenticated can',
                                          not has_function_privilege('anon', 'public.salary_month_summary(integer, uuid)', 'execute') and has_function_privilege('authenticated', 'public.salary_month_summary(integer, uuid)', 'execute'), null);
end
$$;

select n, step, ok, info from res order by n;

rollback;
