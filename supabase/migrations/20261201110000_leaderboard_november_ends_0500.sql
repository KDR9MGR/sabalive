-- Leaderboards: NOVEMBER 2026 ends at 05:00 India time on 1 Dec (owner, 2026-12-01: the diamonds that came 00:00 to 05:00 that morning belong to November "and this should reflect on the leaderboard
-- as well"; this month only). Every monthly board and the panel's "Last month" window read the month's boundary through ist_period_start('month') / ist_period_bounds('month', n)
-- (20261101120000: the 1st at 00:10 India time). For the month starting 2026-12-01 that boundary is now 05:00 instead of 00:10; every other month keeps 00:10. Daily and weekly boards are not touched.
--   * ist_month_boundary(first day)         the boundary of the month that starts on that date: 05:00 for 2026-12-01, 00:10 for any other.
--   * ist_period_start_at / ist_period_bounds_at(..., instant)   the same two functions for any instant (so they can be proved at exact moments); day and week are the old arithmetic, unchanged.
--   * ist_period_start / ist_period_bounds   keep their names, arguments and results; they ask the _at versions about now().
-- Nothing is stored. The nine ranking functions and admin_leaderboard are NOT replaced: they read the two functions above. From 5 Jan the exception is dead code and can stay.
-- Effect right now: the December monthly boards start counting at 05:00 on 1 Dec (the gifts of 00:10-05:00 leave them), "Last month" (November) ends at 05:00.
-- Additive: three new functions and two replaced one-liners. Rollback: supabase/rollbacks/20261201110000_down.sql (back to 00:10 for every month).
set local lock_timeout = '5s';

create or replace function public.ist_month_boundary(p_first date)
returns timestamptz
language sql immutable set search_path = public
as $$
  select (p_first::timestamp + case when p_first = date '2026-12-01' then interval '5 hours' else interval '10 minutes' end) at time zone 'Asia/Kolkata';
$$;
revoke execute on function public.ist_month_boundary(date) from public, anon, authenticated;

-- the start of the period that contains p_at
create or replace function public.ist_period_start_at(p_unit text, p_at timestamptz)
returns timestamptz
language plpgsql stable set search_path = public
as $$
declare
  v_first date;
  v_b timestamptz;
begin
  if p_unit = 'month' then
    v_first := date_trunc('month', p_at at time zone 'Asia/Kolkata')::date;
    v_b := public.ist_month_boundary(v_first);
    if p_at < v_b then                                  -- before this month's boundary the previous month is still running
      v_first := (v_first - interval '1 month')::date;
      v_b := public.ist_month_boundary(v_first);
    end if;
    return v_b;
  end if;
  return (date_trunc(p_unit, (p_at - interval '10 minutes') at time zone 'Asia/Kolkata') + interval '10 minutes') at time zone 'Asia/Kolkata';
end;
$$;
revoke execute on function public.ist_period_start_at(text, timestamptz) from public, anon, authenticated;

-- the window of the period that contains p_at (p_back = 0) or the ones before it
create or replace function public.ist_period_bounds_at(p_unit text, p_at timestamptz, p_back integer default 0)
returns table (starts_at timestamptz, ends_at timestamptz)
language plpgsql stable set search_path = public
as $$
declare
  v_step interval;
  v_local timestamp;
  v_first date;
begin
  v_step := case p_unit when 'day' then interval '1 day' when 'week' then interval '1 week' when 'month' then interval '1 month' end;
  if v_step is null then
    raise exception 'Unknown period %', p_unit;
  end if;
  if p_unit = 'month' then
    v_first := (date_trunc('month', public.ist_period_start_at('month', p_at) at time zone 'Asia/Kolkata'))::date;   -- the 1st of the month that is running
    v_first := (v_first - greatest(coalesce(p_back, 0), 0) * interval '1 month')::date;
    starts_at := public.ist_month_boundary(v_first);
    ends_at := public.ist_month_boundary((v_first + interval '1 month')::date);
    return next;
    return;
  end if;
  v_local := date_trunc(p_unit, (p_at - interval '10 minutes') at time zone 'Asia/Kolkata') + interval '10 minutes' - greatest(coalesce(p_back, 0), 0) * v_step;
  starts_at := v_local at time zone 'Asia/Kolkata';
  ends_at := (v_local + v_step) at time zone 'Asia/Kolkata';
  return next;
end;
$$;
revoke execute on function public.ist_period_bounds_at(text, timestamptz, integer) from public, anon, authenticated;

-- the two functions every ranking reads: same names, arguments and results as before
create or replace function public.ist_period_start(p_unit text)
returns timestamptz
language sql stable set search_path = public
as $$
  select public.ist_period_start_at(p_unit, now());
$$;
revoke execute on function public.ist_period_start(text) from public, anon, authenticated;

create or replace function public.ist_period_bounds(p_unit text, p_back integer default 0)
returns table (starts_at timestamptz, ends_at timestamptz)
language sql stable set search_path = public
as $$
  select * from public.ist_period_bounds_at(p_unit, now(), p_back);
$$;
revoke execute on function public.ist_period_bounds(text, integer) from public, anon, authenticated;
