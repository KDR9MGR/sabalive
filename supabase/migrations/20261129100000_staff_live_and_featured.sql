-- Master panel: "Go live" as a host account, and FEATURED lives (owner, 2026-11-29).
--   1. A Master / Super Admin starts a REAL live from the browser's camera and microphone for a host account they choose. It is an ordinary row of live_streams
--      (video, MS cloud / LiveKit), so every phone lists it, joins it, chats and gifts in it like any other live. Who started it is kept in staff_live_sessions,
--      a table only staff can read (it is deliberately NOT a column of live_streams: every app reads that table with select *).
--   2. A Master / Super Admin can FEATURE a running live (any live, started by a phone or by the panel): live_streams.featured_rank (1 = the very top). A new app
--      build lists featured lives first, in rank order, then the rest by viewers as before. An older app ignores the column and keeps sorting by viewers.
--
-- Only ADDS: one nullable column (no default, so no table rewrite), one new table, five new functions. Nothing an app calls is renamed, dropped or changed.
-- live_streams is busy (a heartbeat every 30 s per live): the ALTER needs a moment of exclusive lock, so lock_timeout makes it give up instead of queueing
-- the heartbeats behind it, and the migration can simply be run again.
-- Not given to apps: an app can read featured_rank but cannot write it (live_streams has column-level update grants and this column is not on the list).
-- Rollback: supabase/rollbacks/20261129100000_down.sql.
set local lock_timeout = '5s';

alter table public.live_streams add column if not exists featured_rank integer;

create table if not exists public.staff_live_sessions (
  stream_id uuid primary key references public.live_streams (id) on delete cascade,
  started_by uuid not null,
  created_at timestamptz not null default now()
);
alter table public.staff_live_sessions enable row level security;
drop policy if exists "Master and Super Admin read staff lives" on public.staff_live_sessions;
create policy "Master and Super Admin read staff lives"
  on public.staff_live_sessions for select using (public.is_admin_or_above());
-- written only by admin_start_live below
revoke all on public.staff_live_sessions from anon, authenticated;
grant select on public.staff_live_sessions to authenticated;

-- ---------------------------------------------------------------------------------------------------------------------------------------------
-- Start a live for a host account. Returns the new live's id.
-- The host's "uid" is the stable number every phone works out from the account id (lib/services/livekit_session.dart liveKitUidOf: FNV-1a over the lower-cased
-- id's bytes, zero kept free), because the live screens read it from live_streams.host_agora_uid to know who the host is.
create or replace function public.admin_start_live(p_host uuid, p_title text)
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  v_title text := btrim(coalesce(p_title, ''));
  v_id uuid;
  v_hash bigint := 2166136261;      -- 0x811C9DC5
  v_text text;
  i integer;
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can start a live from the panel';
  end if;
  if p_host is null or not exists (select 1 from public.profiles where id = p_host) then
    raise exception 'Choose the host account that goes live';
  end if;
  if char_length(v_title) < 1 or char_length(v_title) > 80 then
    raise exception 'Give the live a title (1 to 80 characters)';
  end if;
  if coalesce(public.is_ghost(p_host), false) then
    raise exception 'A monitoring (ghost) account cannot go live';
  end if;
  if exists (select 1 from public.staff_roles where user_id = p_host) then
    raise exception 'A staff account cannot go live (the app refuses staff accounts)';
  end if;
  if exists (select 1 from public.live_streams where host_id = p_host and status = 'live') then
    raise exception 'This account is already live';
  end if;

  v_text := lower(btrim(p_host::text));
  for i in 1..char_length(v_text) loop
    v_hash := ((v_hash # ascii(substr(v_text, i, 1))::bigint) * 16777619) & 4294967295;
  end loop;
  if v_hash = 0 then v_hash := 1; end if;

  -- the same insert a phone makes (its triggers run: a banned account is refused, followers are told, the first live makes the account a host)
  insert into public.live_streams (host_id, title, category, mode, rtc_provider, host_agora_uid)
  values (p_host, v_title, 'Chatting', 'video', 'livekit', v_hash)
  returning id into v_id;

  insert into public.staff_live_sessions (stream_id, started_by) values (v_id, auth.uid());
  return v_id;
end;
$$;
revoke execute on function public.admin_start_live(uuid, text) from public, anon;
grant execute on function public.admin_start_live(uuid, text) to authenticated;

-- Keeps a panel live from being ended by end_stale_live_streams (90 s without a beat): the panel calls it every 20 s while it broadcasts.
create or replace function public.admin_heartbeat_live(p_stream uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can do this';
  end if;
  update public.live_streams s
     set last_heartbeat_at = now()
   where s.id = p_stream and s.status = 'live'
     and exists (select 1 from public.staff_live_sessions q where q.stream_id = s.id);
end;
$$;
revoke execute on function public.admin_heartbeat_live(uuid) from public, anon;
grant execute on function public.admin_heartbeat_live(uuid) to authenticated;

-- Which host account does the panel broadcast as in this live? The `staff-live-token` Edge Function asks this before it signs a publisher token: only a staff-started,
-- still-running live answers, and only to a Master / Super Admin; everything else is refused. Returns the host's account id.
create or replace function public.staff_live_publish_host(p_stream uuid)
returns uuid
language plpgsql stable security definer set search_path = public
as $$
declare
  v_host uuid;
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can broadcast from the panel';
  end if;
  select s.host_id into v_host
    from public.live_streams s
    join public.staff_live_sessions q on q.stream_id = s.id
   where s.id = p_stream and s.status = 'live';
  if v_host is null then
    raise exception 'This is not a running live started from the panel';
  end if;
  return v_host;
end;
$$;
revoke execute on function public.staff_live_publish_host(uuid) from public, anon;
grant execute on function public.staff_live_publish_host(uuid) to authenticated;

-- Feature a running live (rank 1 = the top of the list) or take it off the list (rank null). Any running live can be featured, whoever started it.
create or replace function public.admin_set_live_featured(p_stream uuid, p_rank integer)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can feature a live';
  end if;
  if p_rank is not null and (p_rank < 1 or p_rank > 999) then
    raise exception 'The order is a number from 1 (the very top) to 999';
  end if;
  if p_rank is null then
    update public.live_streams set featured_rank = null where id = p_stream and featured_rank is not null;
    return;
  end if;
  update public.live_streams set featured_rank = p_rank where id = p_stream and status = 'live';
  if not found then
    raise exception 'That live is not running any more';
  end if;
end;
$$;
revoke execute on function public.admin_set_live_featured(uuid, integer) from public, anon;
grant execute on function public.admin_set_live_featured(uuid, integer) to authenticated;
