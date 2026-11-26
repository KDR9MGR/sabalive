-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/leader_api_test.sql
-- Proves (20261116100000): the Leader switch defaults OFF and needs games_enabled; tokens (ghosts, a missing / too-young date of birth and a switched-off game are refused,
-- only a hash is stored); leader_user_info answers for the right token only; leader_apply_coin moves coins exactly once per orderId with the SUD limits (a bet needs the coins
-- and obeys max_bet and the daily limits, a win needs a bet and obeys the payout multiple, a repeat is 10003, a paused game still pays a win, reward types other than 2 are
-- refused and kept for a human, a wrong token claims nothing), writes the ledger kinds and the prefixed game id; leader_supply_order only LOGS (no coin moves, a repeat is
-- 10003, an order already handled by update_coin is a repeat); nothing is callable by anon / authenticated. Every line prints `ok` = t when it passes.
insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-0000000000a1', 'admin@x'),
  ('b1000000-0000-0000-0000-0000000000b2', 'p1@x'),
  ('b2000000-0000-0000-0000-0000000000b3', 'p2@x'),
  ('c1000000-0000-0000-0000-0000000000c4', 'young@x'),
  ('d1000000-0000-0000-0000-0000000000d5', 'ghost@x'),
  ('e1000000-0000-0000-0000-0000000000e6', 'super@x'),
  ('f1000000-0000-0000-0000-0000000000f7', 'nodob@x');
insert into public.staff_roles (user_id, role) values ('a1000000-0000-0000-0000-0000000000a1', 'admin'), ('e1000000-0000-0000-0000-0000000000e6', 'super_admin');
set session_replication_role = replica;
update public.profiles set is_ghost = true where id = 'd1000000-0000-0000-0000-0000000000d5';
set session_replication_role = origin;
update public.profiles set date_of_birth = '1990-01-01', name = 'Asha Rao', avatar_url = 'https://img.example.com/asha.png' where id = 'b1000000-0000-0000-0000-0000000000b2';
update public.profiles set date_of_birth = '1991-02-02', name = 'Bilal' where id = 'b2000000-0000-0000-0000-0000000000b3';
update public.profiles set date_of_birth = (current_date - interval '15 years')::date where id = 'c1000000-0000-0000-0000-0000000000c4';
update public.profiles set date_of_birth = '1992-03-03' where id in ('d1000000-0000-0000-0000-0000000000d5');
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, note) values
  ('b1000000-0000-0000-0000-0000000000b2', 'purchase', 'coins', 100000, 'coin_purchases', 'funds'),
  ('b2000000-0000-0000-0000-0000000000b3', 'purchase', 'coins', 500, 'coin_purchases', 'funds');

create or replace function pg_temp.set_flags(p_json text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-0000000000e6', false);
  update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) || p_json::jsonb where id;
  perform set_config('request.jwt.claim.sub', '', false);
end $$;
create or replace function pg_temp.coins(p_id text) returns bigint language sql as $$ select coins from public.wallets where profile_id = p_id::uuid; $$;
create or replace function pg_temp.code(p jsonb) returns integer language sql as $$ select coalesce((p ->> 'code')::int, -1); $$;

-- 1. the switch
select '1 the switch is off by default (expect f)' as check, not public._leader_enabled() = true as ok;
select pg_temp.set_flags('{"leader_games_enabled": true}');
select '1b the Leader switch alone is not enough without games_enabled (expect t)' as check, public._leader_enabled() = false as ok;
select pg_temp.set_flags('{"games_enabled": false}');
select '1c a token is refused while games are off' as check, (public.leader_issue_token('b1000000-0000-0000-0000-0000000000b2') ->> 'ok')::boolean = false as ok;
select pg_temp.set_flags('{"games_enabled": true}');
select '1d both on' as check, public._leader_enabled() as ok;

-- 2. tokens
create temp table t as
  select public.leader_issue_token('b1000000-0000-0000-0000-0000000000b2') as p1,
         public.leader_issue_token('b2000000-0000-0000-0000-0000000000b3') as p2;
select '2 a token is issued with a game uid from 10001 (expect t)' as check,
       (p1 ->> 'ok')::boolean and (p1 ->> 'uid')::bigint >= 10001 and length(p1 ->> 'token') >= 60 as ok from t;
select '2b only a HASH of the token is stored' as check,
       not exists (select 1 from public.leader_sessions where token_hash = (select p1 ->> 'token' from t))
       and exists (select 1 from public.leader_sessions where token_hash = encode(sha256(convert_to((select p1 ->> 'token' from t), 'UTF8')), 'hex')) as ok;
select '2c a second token for the same person keeps the same uid' as check,
       (public.leader_issue_token('b1000000-0000-0000-0000-0000000000b2') ->> 'uid') = (select p1 ->> 'uid' from t) as ok;
select '2d refused: a ghost, no date of birth, too young, an unknown account (expect t, t, t, t)' as check,
       (public.leader_issue_token('d1000000-0000-0000-0000-0000000000d5') ->> 'ok')::boolean = false as ghost,
       (public.leader_issue_token('f1000000-0000-0000-0000-0000000000f7') ->> 'ok')::boolean = false as no_dob,
       (public.leader_issue_token('c1000000-0000-0000-0000-0000000000c4') ->> 'ok')::boolean = false as young,
       (public.leader_issue_token('99999999-0000-0000-0000-000000000000') ->> 'ok')::boolean = false as unknown;
create temp table u as select (p1 ->> 'uid') as uid1, (p1 ->> 'token') as tok1, (p2 ->> 'uid') as uid2, (p2 ->> 'token') as tok2 from t;

-- 3. login
select '3 login answers the name, picture and coins (expect t)' as check,
       (r ->> 'ok')::boolean and r ->> 'nickname' = 'Asha Rao' and r ->> 'avatar' = 'https://img.example.com/asha.png' and (r ->> 'coin')::bigint = 100000 and r ->> 'uid' = uid1 as ok
  from (select public.leader_user_info(uid1, tok1) as r, uid1 from u) x;
select '3b the wrong token, another player''s token, no token: 10001 (expect t, t, t)' as check,
       pg_temp.code(public.leader_user_info(uid1, 'nope')) = 10001 as wrong,
       pg_temp.code(public.leader_user_info(uid1, tok2)) = 10001 as other_player,
       pg_temp.code(public.leader_user_info(uid1, '')) = 10001 as empty from u;
select '3c an unknown or malformed uid is 4005 (expect t, t, t)' as check,
       pg_temp.code(public.leader_user_info('99999999', tok1)) = 4005 as unknown,
       pg_temp.code(public.leader_user_info('abc', tok1)) = 4005 as letters,
       pg_temp.code(public.leader_user_info(null, tok1)) = 4005 as nul from u;
update public.leader_sessions set expires_at = now() - interval '1 minute' where token_hash = encode(sha256(convert_to((select tok2 from u), 'UTF8')), 'hex');
select '3d an expired token is 10001' as check, pg_temp.code(public.leader_user_info(uid2, tok2)) = 10001 as ok from u;

-- 4. update_coin
update public.game_config set max_bet = 10000, daily_loss_limit = 0, daily_win_limit = 0, max_payout_multiple = 10 where id;
select '4 a bet takes the coins (expect 90000)' as check, (r ->> 'coin')::bigint = 90000 and (r ->> 'ok')::boolean and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = 90000 as ok
  from (select public.leader_apply_coin(uid1, tok1, 'bet-1', '101', 'round-1', 10000, 1, 1, '', '') as r from u) x;
select '4b the same orderId again is 10003 and takes nothing more' as check,
       pg_temp.code(r) = 10003 and (r ->> 'coin')::bigint = 90000 and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = 90000 as ok
  from (select public.leader_apply_coin(uid1, tok1, 'bet-1', '101', 'round-1', 10000, 1, 1, '', '') as r from u) x;
select '4c the audit row: game id is prefixed, order id prefixed, ok, a ledger row of kind game_bet' as check,
       (select game_id = 'leader:101' and game_type = 'leader:101' and status = 'ok' and type = 0 and balance_after = 90000 from public.game_transactions where transaction_id = 'leader:bet-1')
       and (select count(*) = 1 from public.wallet_ledger where kind = 'game_bet' and note = 'leader:101' and amount = -10000) as ok;
select '4d a win after the bet pays (expect 120000)' as check, (r ->> 'coin')::bigint = 120000 and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = 120000 as ok
  from (select public.leader_apply_coin(uid1, tok1, 'win-1', '101', 'round-1', 30000, 2, 2, '1', '') as r from u) x;
select '4e a win paid twice by a repeat is impossible (10003, balance unchanged)' as check,
       pg_temp.code(r) = 10003 and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = 120000 as ok
  from (select public.leader_apply_coin(uid1, tok1, 'win-1', '101', 'round-1', 30000, 2, 2, '1', '') as r from u) x;
create temp table r4f as select public.leader_apply_coin(uid1, tok1, 'win-big', '101', 'round-1', 100001, 2, 2, '', '') as r from u;
select '4f a win above max_payout_multiple x bets (10 x 10000) is refused 10002, kept as rejected, no coins' as check,
       pg_temp.code(r) = 10002 and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = 120000
       and (select status = 'rejected' and reason = 'win above the payout limit' from public.game_transactions where transaction_id = 'leader:win-big') as ok from r4f;
select '4g a win on a game that was never bet on is refused 10002' as check,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, 'win-nobet', '202', 'round-9', 10, 2, 2, '', '')) = 10002 as ok from u;
select '4h a bet above max_bet is refused 10002' as check,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, 'bet-huge', '101', 'round-2', 10001, 1, 1, '', '')) = 10002 and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = 120000 as ok from u;
select '4i not enough coins is 4004 (player 2 has 500)' as check,
       pg_temp.code(public.leader_apply_coin(uid2, (select (public.leader_issue_token('b2000000-0000-0000-0000-0000000000b3') ->> 'token')), 'bet-poor', '101', 'round-3', 501, 1, 1, '', '')) = 4004 as ok from u;
create temp table r4j as select public.leader_apply_coin(uid1, tok1, 'reward-1', '101', 'round-1', 10, 2, 3, '', '') as r from u;
select '4j a piggy-bank style reward (rewardType 3) is refused 4005, kept as rejected, moved nothing' as check,
       pg_temp.code(r) = 4005 and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = 120000
       and (select status = 'rejected' and reason like '%reward%' from public.game_transactions where transaction_id = 'leader:reward-1') as ok from r4j;
select '4k a wrong token claims no order at all (10001, no row)' as check,
       pg_temp.code(public.leader_apply_coin(uid1, 'forged', 'bet-forged', '101', 'round-4', 5, 1, 1, '', '')) = 10001
       and not exists (select 1 from public.game_transactions where transaction_id = 'leader:bet-forged') as ok from u;
select '4l invalid parameters are 4005 (empty order id, type 3, a zero bet, a negative amount)' as check,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, '', '101', 'r', 5, 1, 1, '', '')) = 4005 as no_order,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, 'x1', '101', 'r', 5, 3, 1, '', '')) = 4005 as bad_type,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, 'x2', '101', 'r', 0, 1, 1, '', '')) = 4005 as zero_bet,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, 'x3', '101', 'r', -5, 2, 2, '', '')) = 4005 as negative from u;
-- the daily limits: player 1 is 20000 up over the last 24 h (bet 10000, won 30000)
update public.game_config set daily_win_limit = 15000 where id;
select '4m the daily WIN limit (15000) stops a player who is 20000 up from betting more (10002)' as check,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, 'bet-winlimit', '101', 'round-5', 100, 1, 1, '', '')) = 10002 as ok from u;
update public.game_config set daily_win_limit = 0, daily_loss_limit = 300 where id;
create temp table u2 as select (p ->> 'uid') as uid2, (p ->> 'token') as tok2 from (select public.leader_issue_token('b2000000-0000-0000-0000-0000000000b3') as p) x;
select '4n the daily LOSS limit (300) refuses a 400 bet from a player who has lost nothing yet (10002), and allows 300' as check,
       pg_temp.code(public.leader_apply_coin(uid2, tok2, 'bet-loss-1', '101', 'round-8', 400, 1, 1, '', '')) = 10002 as refused_400,
       (public.leader_apply_coin(uid2, tok2, 'bet-loss-2', '101', 'round-8', 300, 1, 1, '', '') ->> 'ok')::boolean as allowed_300 from u2;
update public.game_config set daily_loss_limit = 0 where id;
-- paused: a bet is refused, a win is still paid
select pg_temp.set_flags('{"leader_games_enabled": false}');
select '4o a paused game refuses a bet (10002) but still pays a win for a bet made before' as check,
       pg_temp.code(public.leader_apply_coin(uid1, tok1, 'bet-paused', '101', 'round-6', 10, 1, 1, '', '')) = 10002
       and (public.leader_apply_coin(uid1, tok1, 'win-paused', '101', 'round-1', 20, 2, 2, '', '') ->> 'ok')::boolean as ok from u;
select pg_temp.set_flags('{"leader_games_enabled": true}');

-- 5. supply_order: logged only
create temp table r5 as select public.leader_supply_order(uid1, 'sup-1', '101', 'round-7', 777, 2, '', '') as r, pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') as before from u;
select '5 a supplementary order is logged (status logged, 777) and moves no coins' as check,
       (r ->> 'ok')::boolean and (r ->> 'coin')::bigint = before and pg_temp.coins('b1000000-0000-0000-0000-0000000000b2') = before
       and (select status = 'logged' and coin = 777 and profile_id = 'b1000000-0000-0000-0000-0000000000b2' from public.leader_supply_orders where order_id = 'sup-1') as ok from r5;
select '5b the same supply order again is 10003, one row' as check,
       pg_temp.code(public.leader_supply_order(uid1, 'sup-1', '101', 'round-7', 777, 2, '', '')) = 10003 and (select count(*) = 1 from public.leader_supply_orders) as ok from u;
select '5c an order update_coin already handled is a repeat, and is not logged again' as check,
       pg_temp.code(public.leader_supply_order(uid1, 'bet-1', '101', 'round-1', 10000, 2, '', '')) = 10003 and not exists (select 1 from public.leader_supply_orders where order_id = 'bet-1') as ok from u;
select '5d an unknown player or bad input is 4005' as check,
       pg_temp.code(public.leader_supply_order('99999999', 'sup-2', '101', 'r', 5, 2, '', '')) = 4005
       and pg_temp.code(public.leader_supply_order(uid1, '', '101', 'r', 5, 2, '', '')) = 4005 as ok from u;

-- 6. the event log and who may call what
select public.leader_log_event('login', '10001', '101', null, 0, '{"a": 1}'::jsonb);
select public.leader_log_event('big', '10001', '101', null, 0, jsonb_build_object('x', repeat('y', 9000)));
select '6 the event log keeps a small payload and replaces a huge one' as check,
       (select count(*) = 1 from public.leader_events where payload = '{"a": 1}'::jsonb)
       and (select count(*) = 1 from public.leader_events where payload = '{"truncated": true}'::jsonb) as ok;
set role authenticated;
select '6b an ordinary signed-in person cannot call any of the functions or read the tables (expect t x4)' as check,
       (select count(*) = 0 from public.leader_sessions) as sessions_hidden,
       (select count(*) = 0 from public.leader_supply_orders) as supply_hidden,
       (select count(*) = 0 from public.leader_events) as events_hidden,
       true as ok_end;
do $$ begin
  begin perform public.leader_apply_coin('1', 't', 'o', 'g', 'r', 1, 1, 1, '', ''); raise exception 'callable'; exception when insufficient_privilege then null; end;
  begin perform public.leader_user_info('1', 't'); raise exception 'callable'; exception when insufficient_privilege then null; end;
  begin perform public.leader_issue_token('b1000000-0000-0000-0000-0000000000b2'); raise exception 'callable'; exception when insufficient_privilege then null; end;
  begin perform public.leader_supply_order('1', 'o', 'g', 'r', 1); raise exception 'callable'; exception when insufficient_privilege then null; end;
end $$;
reset role;
set role anon;
do $$ begin
  begin perform public.leader_apply_coin('1', 't', 'o', 'g', 'r', 1, 1, 1, '', ''); raise exception 'callable'; exception when insufficient_privilege then null; end;
  begin perform public.leader_user_info('1', 't'); raise exception 'callable'; exception when insufficient_privilege then null; end;
end $$;
reset role;
select '6c authenticated and anon are refused (the blocks above raised nothing)' as check, true as ok;

-- 7. totals: coins in the wallets equal the ledger
select '7 every wallet equals its ledger' as check,
       not exists (select 1 from public.wallets w where w.coins <> coalesce((select sum(amount) from public.wallet_ledger l where l.profile_id = w.profile_id and l.currency = 'coins'), 0)) as ok;
