-- Master panel "Go Live": start an AUDIO live as well as a video live (owner, 2026-11-30).
-- admin_start_live (20261129100000) only makes video lives. This adds admin_start_live_v2(host, title, mode) that makes either: 'video' (exactly what admin_start_live makes) or
-- 'audio' (an audio room: mode 'audio' and the 8 seats an app-started audio room opens with; the panel sends only its microphone). Everything else is the same as admin_start_live:
-- the same checks, the ordinary live_streams row on MS cloud every phone can read, the host's uid, the staff_live_sessions record, the followers' "is live" notice.
--
-- Only ADDS one function with a NEW name. admin_start_live is left exactly as it is, so the panel that is on production today keeps working until it is updated.
-- Rollback: supabase/rollbacks/20261130100000_down.sql (drops the new function; an audio live that is running stays an ordinary live row).
set local lock_timeout = '5s';

create or replace function public.admin_start_live_v2(p_host uuid, p_title text, p_mode text default 'video')
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  v_title text := btrim(coalesce(p_title, ''));
  v_mode text := lower(btrim(coalesce(p_mode, '')));
  v_id uuid;
  v_hash bigint := 2166136261;      -- 0x811C9DC5
  v_text text;
  i integer;
begin
  if not coalesce(public.is_admin_or_above(), false) then
    raise exception 'Only a Master or Super Admin can start a live from the panel';
  end if;
  if v_mode not in ('video', 'audio') then
    raise exception 'Choose a video live or an audio live';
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

  -- the same uid every phone works out from the account id (lib/services/livekit_session.dart liveKitUidOf)
  v_text := lower(btrim(p_host::text));
  for i in 1..char_length(v_text) loop
    v_hash := ((v_hash # ascii(substr(v_text, i, 1))::bigint) * 16777619) & 4294967295;
  end loop;
  if v_hash = 0 then v_hash := 1; end if;

  -- the same insert a phone makes (its triggers run: a banned account is refused, followers are told, the first live makes the account a host).
  -- An audio room opens with two rows of 4 seats, as an app-started one does; a video live keeps the column's default.
  if v_mode = 'audio' then
    insert into public.live_streams (host_id, title, category, mode, rtc_provider, host_agora_uid, seat_count)
    values (p_host, v_title, 'Chatting', 'audio', 'livekit', v_hash, 8)
    returning id into v_id;
  else
    insert into public.live_streams (host_id, title, category, mode, rtc_provider, host_agora_uid)
    values (p_host, v_title, 'Chatting', 'video', 'livekit', v_hash)
    returning id into v_id;
  end if;

  insert into public.staff_live_sessions (stream_id, started_by) values (v_id, auth.uid());
  return v_id;
end;
$$;
revoke execute on function public.admin_start_live_v2(uuid, text, text) from public, anon;
grant execute on function public.admin_start_live_v2(uuid, text, text) to authenticated;
