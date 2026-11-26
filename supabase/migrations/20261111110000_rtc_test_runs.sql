-- The panel's "Stream Test" page (owner, 2026-11-11: "a test section over the panel for the live performance test of both servers"). A staff member runs the same synthetic test on
-- Agora and on MS cloud (LiveKit) from a browser (a laptop, or a phone's browser on mobile data) and the page shows the two side by side; this table keeps each run so results from
-- different people, places and networks can be compared later.
--
-- WHAT THIS ADDS (all new, nothing existing is touched; the apps never read or write it):
--   table rtc_test_runs                 one row per provider per run: provider, label ("Mumbai office wifi"), network type, duration, ok / error, metrics (json)
--   save_rtc_test_runs(p_runs jsonb)    saves 1 to 20 runs at once (one test session = one batch_id), staff with the Live Monitor permission only
--   delete_rtc_test_batch(p_batch)      removes one session's rows (the person who saved them, or a Super Admin)
-- WHO: exactly who may use the Live Monitor, i.e. staff_can_ghost_watch() (a Super Admin; a Master only when granted monitor_lives). Reading is the same rule; nobody can write
-- to the table directly. Rollback: supabase/rollbacks/20261111110000_down.sql.
set local lock_timeout = '5s';

create table if not exists public.rtc_test_runs (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  created_by uuid references public.profiles(id) on delete set null,   -- who ran it (the panel shows the name)
  batch_id uuid not null,
  provider text not null check (provider in ('agora', 'livekit')),
  label text check (label is null or char_length(label) <= 80),
  network_type text check (network_type is null or char_length(network_type) <= 20),
  user_agent text check (user_agent is null or char_length(user_agent) <= 300),
  duration_s integer not null check (duration_s between 5 and 600),
  with_video boolean not null default true,
  ok boolean not null default true,
  error text check (error is null or char_length(error) <= 300),
  metrics jsonb not null default '{}'::jsonb check (pg_column_size(metrics) <= 20000)
);
create index if not exists rtc_test_runs_created_idx on public.rtc_test_runs (created_at desc);
create index if not exists rtc_test_runs_batch_idx on public.rtc_test_runs (batch_id);

alter table public.rtc_test_runs enable row level security;
revoke all on table public.rtc_test_runs from anon, authenticated;
grant select on table public.rtc_test_runs to authenticated;
drop policy if exists "Live Monitor staff read rtc test runs" on public.rtc_test_runs;
-- (select ...) so the check runs once for the query, not once per row
create policy "Live Monitor staff read rtc test runs" on public.rtc_test_runs for select to authenticated using ((select public.staff_can_ghost_watch()));

create or replace function public.save_rtc_test_runs(p_runs jsonb)
returns integer
language plpgsql security definer set search_path = public
as $$
declare
  v jsonb;
  v_n integer := 0;
begin
  if not coalesce(public.staff_can_ghost_watch(), false) then
    raise exception 'Only staff with Live Monitor access can save stream tests' using errcode = '42501';
  end if;
  if p_runs is null or jsonb_typeof(p_runs) <> 'array' or jsonb_array_length(p_runs) not between 1 and 20 then
    raise exception 'Send 1 to 20 runs' using errcode = '22023';
  end if;
  for v in select * from jsonb_array_elements(p_runs) loop
    insert into public.rtc_test_runs (created_by, batch_id, provider, label, network_type, user_agent, duration_s, with_video, ok, error, metrics)
    values (
      auth.uid(),
      (v ->> 'batch_id')::uuid,
      v ->> 'provider',
      nullif(left(trim(coalesce(v ->> 'label', '')), 80), ''),
      nullif(left(coalesce(v ->> 'network_type', ''), 20), ''),
      nullif(left(coalesce(v ->> 'user_agent', ''), 300), ''),
      (v ->> 'duration_s')::integer,
      coalesce((v ->> 'with_video')::boolean, true),
      coalesce((v ->> 'ok')::boolean, true),
      nullif(left(coalesce(v ->> 'error', ''), 300), ''),
      case when jsonb_typeof(v -> 'metrics') = 'object' then v -> 'metrics' else '{}'::jsonb end
    );
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke execute on function public.save_rtc_test_runs(jsonb) from public, anon;
grant execute on function public.save_rtc_test_runs(jsonb) to authenticated;

create or replace function public.delete_rtc_test_batch(p_batch uuid)
returns integer
language plpgsql security definer set search_path = public
as $$
declare
  v_n integer;
begin
  if not coalesce(public.staff_can_ghost_watch(), false) then
    raise exception 'Only staff with Live Monitor access can remove stream tests' using errcode = '42501';
  end if;
  delete from public.rtc_test_runs
   where batch_id = p_batch
     and (created_by = auth.uid() or public.current_staff_role() = 'super_admin');
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
revoke execute on function public.delete_rtc_test_batch(uuid) from public, anon;
grant execute on function public.delete_rtc_test_batch(uuid) to authenticated;
