-- Down script for supabase/migrations/20261116100000_leader_games_api.sql  ("Leader" game API: tokens, call log, supplementary orders, four service-role functions)
-- Applied BY HAND only, when that migration has to be undone. Everything it added is new, so nothing old is affected.
--
-- Cannot be undone by this script: the rows written since the push stay in game_transactions / wallet_ledger (the coin history of players who played a Leader game: that is
-- real money history and is NOT deleted here); the tables below (tokens, the call log, the logged supplementary orders) ARE dropped with their rows.
begin;
set local lock_timeout = '5s';

select cron.unschedule('prune-leader-events') where exists (select 1 from cron.job where jobname = 'prune-leader-events');

drop function if exists public.leader_supply_order(text, text, text, text, bigint, integer, text, text);
drop function if exists public.leader_apply_coin(text, text, text, text, text, bigint, integer, integer, text, text);
drop function if exists public.leader_user_info(text, text);
drop function if exists public.leader_log_event(text, text, text, text, integer, jsonb);
drop function if exists public._leader_check(text, text);
drop function if exists public.leader_issue_token(uuid, integer);
drop function if exists public._leader_enabled();

drop table if exists public.leader_supply_orders;
drop table if exists public.leader_events;
drop table if exists public.leader_sessions;

commit;
