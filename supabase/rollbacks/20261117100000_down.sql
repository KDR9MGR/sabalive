-- Down script for supabase/migrations/20261117100000_leader_refused_log_cap.sql: puts back the plain SQL body of leader_log_event (20261116100000), without the cap on refused calls.
-- Rows already written stay. Safe to run twice.
begin;
set local lock_timeout = '5s';

create or replace function public.leader_log_event(p_kind text, p_uid text, p_game_id text, p_order_id text, p_code integer, p_payload jsonb)
returns void
language sql security definer set search_path = public as $$
  insert into public.leader_events (kind, uid, game_id, order_id, code, payload)
  values (left(coalesce(p_kind, 'unknown'), 60), left(p_uid, 40), left(p_game_id, 40), left(p_order_id, 120), p_code,
          case when p_payload is not null and length(p_payload::text) <= 8000 then p_payload else jsonb_build_object('truncated', true) end);
$$;
revoke execute on function public.leader_log_event(text, text, text, text, integer, jsonb) from public, anon, authenticated;
grant execute on function public.leader_log_event(text, text, text, text, integer, jsonb) to service_role;

commit;
