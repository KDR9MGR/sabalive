-- Leader API: a REFUSED call (wrong signature, a missing field) is now written to leader_events too (kind '<route>_refused', see supabase/functions/leader/protocol.ts), because a company
-- that says "your API does not work" could otherwise not be shown what reached us. Those rows come from anybody on the internet, so the log function keeps at most 300 of them in any 10
-- minutes (the rest are dropped); accepted calls are never dropped. Same name, arguments and return type as before (20261116100000); only the body is new.
-- Rollback: supabase/rollbacks/20261117100000_down.sql
set lock_timeout = '5s';

create or replace function public.leader_log_event(p_kind text, p_uid text, p_game_id text, p_order_id text, p_code integer, p_payload jsonb)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if p_kind like '%\_refused' and (select count(*) from public.leader_events where kind like '%\_refused' and created_at > now() - interval '10 minutes') >= 300 then
    return;
  end if;
  insert into public.leader_events (kind, uid, game_id, order_id, code, payload)
  values (left(coalesce(p_kind, 'unknown'), 60), left(p_uid, 40), left(p_game_id, 40), left(p_order_id, 120), p_code,
          case when p_payload is not null and length(p_payload::text) <= 8000 then p_payload else jsonb_build_object('truncated', true) end);
end;
$$;
revoke execute on function public.leader_log_event(text, text, text, text, integer, jsonb) from public, anon, authenticated;
grant execute on function public.leader_log_event(text, text, text, text, integer, jsonb) to service_role;

reset lock_timeout;
