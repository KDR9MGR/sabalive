-- Down script for supabase/migrations/20261201110000_leaderboard_november_ends_0500.sql
-- Applied BY HAND only. Every month's boundary is 00:10 India time again (November then ends at 00:10 on 1 Dec, as before): ist_period_start and ist_period_bounds are put back exactly as
-- 20261101120000 defined them and the three helper functions are dropped. Nothing is stored, so nothing else changes; the monthly boards read the old boundary at once. Safe to run twice.
begin;
set local lock_timeout = '5s';

create or replace function public.ist_period_start(p_unit text)
returns timestamptz
language sql stable set search_path = public
as $$
  select (date_trunc(p_unit, (now() - interval '10 minutes') at time zone 'Asia/Kolkata') + interval '10 minutes') at time zone 'Asia/Kolkata';
$$;
revoke execute on function public.ist_period_start(text) from public, anon, authenticated;

create or replace function public.ist_period_bounds(p_unit text, p_back integer default 0)
returns table (starts_at timestamptz, ends_at timestamptz)
language plpgsql stable set search_path = public
as $$
declare
  v_step interval;
  v_local timestamp;
begin
  v_step := case p_unit when 'day' then interval '1 day' when 'week' then interval '1 week' when 'month' then interval '1 month' end;
  if v_step is null then
    raise exception 'Unknown period %', p_unit;
  end if;
  v_local := date_trunc(p_unit, (now() - interval '10 minutes') at time zone 'Asia/Kolkata') + interval '10 minutes' - greatest(coalesce(p_back, 0), 0) * v_step;
  starts_at := v_local at time zone 'Asia/Kolkata';
  ends_at := (v_local + v_step) at time zone 'Asia/Kolkata';
  return next;
end;
$$;
revoke execute on function public.ist_period_bounds(text, integer) from public, anon, authenticated;

drop function if exists public.ist_period_bounds_at(text, timestamptz, integer);
drop function if exists public.ist_period_start_at(text, timestamptz);
drop function if exists public.ist_month_boundary(date);

commit;
