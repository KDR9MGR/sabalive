-- "Leader" game API (a third game provider next to Tulasi and SUD; their integration document is docs.leadercc.com, section "Server").
-- Their game servers call OUR server: ask who a player is (login), change the player's game coins (update_coin) and report orders we may have missed (supply_order).
-- Everything here is ADDITIVE: new tables and new functions only, nothing existing is changed, so old app versions are untouched.
--
--   leader_sessions        a login token per player (stored as a hash): the app mints one when a player opens a game, the game server sends it back with every call
--   leader_events          a short log of every call (14 days)
--   leader_supply_orders   the orders their server says we missed: LOGGED ONLY, no coins move (their own advice; a person reviews them and reissues by hand)
--   _leader_enabled()      the switch: games_enabled AND feature_flags.leader_games_enabled (default OFF)
--   leader_issue_token     service role: a token for a player (ghosts, switch off, a missing or too-young date of birth are refused)
--   leader_user_info       service role: the player's name, picture and coins (their "login" call)
--   leader_apply_coin      service role: consume (a bet) / obtain (a win) coins, once per orderId, with the Tulasi / SUD limits (game_config)
--   leader_supply_order    service role: log a supplementary order
--
-- Money rules are the SUD ones (sud_apply_score), written to the same audit table (game_transactions, transaction id 'leader:<orderId>') and the same ledger kinds
-- game_bet / game_win (note 'leader:<game id>'), so the existing monitoring reports cover them. The player is known to them by game_players.game_uid (a number
-- from 10001, the same one Tulasi uses), never by the account's uuid.
-- Their error codes: 0 ok, 4004 not enough game coins, 4005 a parameter or rule refusal, 10001 token missing / expired, 10002 account risk control (a limit, a paused
-- game, a ghost), 10003 repeated order.
-- Rollback: supabase/rollbacks/20261116100000_down.sql

-- ---------------------------------------------------------------------------
-- 1. the switch (default OFF; the master games_enabled switch must be on too)
-- ---------------------------------------------------------------------------
create or replace function public._leader_enabled()
returns boolean language sql stable security definer set search_path = public as $$
  select public._games_enabled()
     and coalesce((select feature_flags -> 'leader_games_enabled' = 'true'::jsonb from public.app_config where id), false);
$$;
revoke execute on function public._leader_enabled() from public, anon, authenticated;
grant execute on function public._leader_enabled() to service_role;

-- ---------------------------------------------------------------------------
-- 2. tokens
-- ---------------------------------------------------------------------------
create table if not exists public.leader_sessions (
  token_hash text primary key,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index if not exists leader_sessions_profile_idx on public.leader_sessions (profile_id);
create index if not exists leader_sessions_expires_idx on public.leader_sessions (expires_at);
alter table public.leader_sessions enable row level security;   -- no policy: only the functions below (service role) read or write it

-- A token for a player, valid p_hours (1..48). Returns { ok, token, uid, expires_at } or { ok false, msg }. The token is shown ONCE (only its hash is kept).
create or replace function public.leader_issue_token(p_profile uuid, p_hours integer default 8)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_cfg public.game_config%rowtype;
  v_dob date;
  v_ghost boolean;
  v_uid bigint;
  v_token text;
  v_hours integer := least(greatest(coalesce(p_hours, 8), 1), 48);
begin
  select coalesce(is_ghost, false), date_of_birth into v_ghost, v_dob from public.profiles where id = p_profile;
  if not found or v_ghost then
    return jsonb_build_object('ok', false, 'msg', 'This account cannot play games');
  end if;
  if not public._leader_enabled() then
    return jsonb_build_object('ok', false, 'msg', 'Games are not available right now');
  end if;
  select * into v_cfg from public.game_config where id;
  if v_dob is null then
    return jsonb_build_object('ok', false, 'msg', 'Add your date of birth in your profile to play games');
  end if;
  if date_part('year', age(current_date, v_dob)) < v_cfg.min_age then
    return jsonb_build_object('ok', false, 'msg', format('Games are for people aged %s or over', v_cfg.min_age));
  end if;

  insert into public.game_players (profile_id) values (p_profile) on conflict (profile_id) do nothing;
  select game_uid into v_uid from public.game_players where profile_id = p_profile;
  v_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');   -- 244 random bits
  insert into public.leader_sessions (token_hash, profile_id, expires_at)
  values (encode(sha256(convert_to(v_token, 'UTF8')), 'hex'), p_profile, now() + make_interval(hours => v_hours));
  -- old tokens do not pile up
  delete from public.leader_sessions where expires_at < now() - interval '1 day';
  return jsonb_build_object('ok', true, 'token', v_token, 'uid', v_uid::text, 'expires_at', now() + make_interval(hours => v_hours));
end;
$$;
revoke execute on function public.leader_issue_token(uuid, integer) from public, anon, authenticated;
grant execute on function public.leader_issue_token(uuid, integer) to service_role;

-- Who is this uid + token? { ok, code, msg, profile }. 4005 unknown uid, 10001 token missing / not theirs / expired, 10002 a ghost.
create or replace function public._leader_check(p_uid text, p_token text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_profile uuid;
  v_found boolean;
begin
  if p_uid is null or p_uid !~ '^[0-9]{1,18}$' then
    return jsonb_build_object('ok', false, 'code', 4005, 'msg', 'uid is invalid');
  end if;
  select profile_id into v_profile from public.game_players where game_uid = p_uid::bigint;
  if v_profile is null then
    return jsonb_build_object('ok', false, 'code', 4005, 'msg', 'user does not exist');
  end if;
  if p_token is null or length(p_token) = 0 or length(p_token) > 200 then
    return jsonb_build_object('ok', false, 'code', 10001, 'msg', 'token is missing');
  end if;
  select true into v_found from public.leader_sessions
   where token_hash = encode(sha256(convert_to(p_token, 'UTF8')), 'hex') and profile_id = v_profile and expires_at > now();
  if v_found is null then
    return jsonb_build_object('ok', false, 'code', 10001, 'msg', 'token expired');
  end if;
  if exists (select 1 from public.profiles where id = v_profile and coalesce(is_ghost, false)) then
    return jsonb_build_object('ok', false, 'code', 10002, 'msg', 'account risk control');
  end if;
  return jsonb_build_object('ok', true, 'code', 0, 'profile', v_profile::text);
end;
$$;
revoke execute on function public._leader_check(text, text) from public, anon, authenticated;
grant execute on function public._leader_check(text, text) to service_role;

-- ---------------------------------------------------------------------------
-- 3. the log of calls (14 days)
-- ---------------------------------------------------------------------------
create table if not exists public.leader_events (
  id bigint generated always as identity primary key,
  kind text not null,
  uid text,
  game_id text,
  order_id text,
  code integer,
  payload jsonb,
  created_at timestamptz not null default now()
);
create index if not exists leader_events_created_idx on public.leader_events (created_at desc);
alter table public.leader_events enable row level security;
drop policy if exists "Staff read leader events" on public.leader_events;
create policy "Staff read leader events" on public.leader_events for select using (public.is_admin_or_above());

create or replace function public.leader_log_event(p_kind text, p_uid text, p_game_id text, p_order_id text, p_code integer, p_payload jsonb)
returns void
language sql security definer set search_path = public as $$
  insert into public.leader_events (kind, uid, game_id, order_id, code, payload)
  values (left(coalesce(p_kind, 'unknown'), 60), left(p_uid, 40), left(p_game_id, 40), left(p_order_id, 120), p_code,
          case when p_payload is not null and length(p_payload::text) <= 8000 then p_payload else jsonb_build_object('truncated', true) end);
$$;
revoke execute on function public.leader_log_event(text, text, text, text, integer, jsonb) from public, anon, authenticated;
grant execute on function public.leader_log_event(text, text, text, text, integer, jsonb) to service_role;

do $$
begin
  perform cron.unschedule('prune-leader-events');
exception when others then null;
end $$;
select cron.schedule('prune-leader-events', '29 3 * * *', $cron$ delete from public.leader_events where created_at < now() - interval '14 days' $cron$);

-- ---------------------------------------------------------------------------
-- 4. login: the player's name, picture and coins
-- ---------------------------------------------------------------------------
create or replace function public.leader_user_info(p_uid text, p_token text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_chk jsonb := public._leader_check(p_uid, p_token);
  v_profile uuid;
  v_name text;
  v_avatar text;
  v_coins bigint;
begin
  if not (v_chk ->> 'ok')::boolean then
    return v_chk;
  end if;
  v_profile := (v_chk ->> 'profile')::uuid;
  select coalesce(nullif(btrim(p.name), ''), 'Player'), coalesce(p.avatar_url, ''), coalesce(w.coins, 0)
    into v_name, v_avatar, v_coins
    from public.profiles p left join public.wallets w on w.profile_id = p.id
   where p.id = v_profile;
  return jsonb_build_object('ok', true, 'code', 0, 'uid', p_uid, 'nickname', left(v_name, 60), 'avatar', v_avatar, 'coin', v_coins);
end;
$$;
revoke execute on function public.leader_user_info(text, text) from public, anon, authenticated;
grant execute on function public.leader_user_info(text, text) to service_role;

-- ---------------------------------------------------------------------------
-- 5. update_coin: p_type 1 = consume (a bet), 2 = obtain (a win). Returns { ok, code, msg, coin [, repeat] }.
-- The rules are SUD's (sud_apply_score), which are Tulasi's (game_apply_balance): exactly once per orderId, the wallet locked while it changes, a bet needs the coins and
-- obeys max_bet and the daily loss / win limits, a win only after a bet on that game (within 6 hours) and not above max_payout_multiple x those bets; anything else is kept
-- as 'rejected' for a human and moves no coins. Differences: a win is still paid while games are paused (a person must not lose a stake because a switch was flipped
-- mid-round), and only rewardType 2 ("normal") wins are accepted: their piggy bank / leaderboard / newcomer rewards (3..6) are not agreed with them, so they are
-- refused (and kept as rejected) instead of paid. A repeated orderId answers 10003 with the balance.
-- ---------------------------------------------------------------------------
create or replace function public.leader_apply_coin(
  p_uid text,
  p_token text,
  p_order_id text,
  p_game_id text,
  p_round_id text,
  p_coin bigint,
  p_type integer,
  p_reward_type integer default 2,
  p_win_id text default null,
  p_room_id text default null
) returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_chk jsonb;
  v_profile uuid;
  v_uid bigint;
  v_cfg public.game_config%rowtype;
  v_tx public.game_transactions%rowtype;
  v_claimed uuid;
  v_coins bigint;
  v_bets bigint;
  v_net bigint;
  v_balance bigint;
  v_reason text;
  v_code integer;
  v_type integer;
  v_tid text := 'leader:' || coalesce(p_order_id, '');
  v_gtype text := 'leader:' || coalesce(p_game_id, '');
begin
  if p_order_id is null or length(btrim(p_order_id)) = 0 or length(p_order_id) > 120
     or p_game_id is null or length(btrim(p_game_id)) = 0 or length(p_game_id) > 40
     or p_type is null or p_type not in (1, 2)
     or p_coin is null or p_coin < 0 or (p_type = 1 and p_coin = 0) then
    return jsonb_build_object('ok', false, 'code', 4005, 'msg', 'parameter error');
  end if;
  v_chk := public._leader_check(p_uid, p_token);
  if not (v_chk ->> 'ok')::boolean then
    return v_chk;
  end if;
  v_profile := (v_chk ->> 'profile')::uuid;
  select game_uid into v_uid from public.game_players where profile_id = v_profile;
  v_type := case when p_type = 1 then 0 else 1 end;   -- game_transactions: 0 = bet, 1 = win

  -- claim the order first: a repeat (or a parallel twin) waits here and then gets the stored answer
  insert into public.game_transactions (transaction_id, profile_id, game_uid, game_id, game_type, type, coin, remark, ext)
  -- game_id gets a prefix on purpose: a plain number would be read by the win-notice trigger and the game reports as a Tulasi game id (a wrong name / picture on the strip)
  values (v_tid, v_profile, v_uid, left('leader:' || p_game_id, 40), v_gtype, v_type, p_coin, left(p_round_id, 200), 'leader')
  on conflict (transaction_id) do nothing
  returning id into v_claimed;
  if v_claimed is null then
    select * into v_tx from public.game_transactions where transaction_id = v_tid;
    if v_tx.profile_id is distinct from v_profile then
      return jsonb_build_object('ok', false, 'code', 4005, 'msg', 'order belongs to someone else');
    end if;
    return jsonb_build_object('ok', false, 'code', 10003, 'msg', 'repeat order',
                              'coin', coalesce(v_tx.balance_after, (select coins from public.wallets where profile_id = v_profile)), 'repeat', true);
  end if;

  select coins into v_coins from public.wallets where profile_id = v_profile for update;   -- one change per person at a time
  select * into v_cfg from public.game_config where id;

  if v_coins is null then
    v_reason := 'no wallet'; v_code := 4005;
  elsif p_type = 1 then
    -- a bet
    if not public._leader_enabled() then
      v_reason := 'games are paused'; v_code := 10002;
    elsif v_cfg.max_bet > 0 and p_coin > v_cfg.max_bet then
      v_reason := 'bet above the limit'; v_code := 10002;
    elsif v_coins < p_coin then
      v_reason := 'insufficient balance'; v_code := 4004;
    else
      select coalesce(sum(case when type = 0 then coin else -coin end), 0) into v_net
        from public.game_transactions
       where profile_id = v_profile and status = 'ok' and created_at > now() - interval '24 hours';
      if v_cfg.daily_loss_limit > 0 and v_net + p_coin > v_cfg.daily_loss_limit then
        v_reason := 'daily limit reached'; v_code := 10002;
      elsif v_cfg.daily_win_limit > 0 and -v_net >= v_cfg.daily_win_limit then
        v_reason := 'daily limit reached'; v_code := 10002;
      end if;
    end if;
  elsif coalesce(p_reward_type, 2) <> 2 then
    v_reason := 'reward type is not accepted'; v_code := 4005;
  else
    -- a win: only after a bet on this game, and not out of proportion to what was bet
    select coalesce(sum(coin), 0) into v_bets
      from public.game_transactions
     where profile_id = v_profile and status = 'ok' and type = 0 and game_type = v_gtype and created_at > now() - interval '6 hours';
    if p_coin > 0 and v_bets = 0 then
      v_reason := 'win without a bet'; v_code := 10002;
    elsif p_coin > v_bets * v_cfg.max_payout_multiple then
      v_reason := 'win above the payout limit'; v_code := 10002;
    end if;
  end if;

  if v_reason is not null then
    update public.game_transactions set status = 'rejected', reason = v_reason, balance_after = v_coins where id = v_claimed;
    return jsonb_build_object('ok', false, 'code', v_code, 'msg', v_reason, 'coin', v_coins);
  end if;

  if p_coin > 0 then
    insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, reference_id, note)
    values (v_profile, case when p_type = 1 then 'game_bet' else 'game_win' end, 'coins',
            case when p_type = 1 then -p_coin else p_coin end, 'game_transactions', v_claimed, left(v_gtype, 60));
  end if;
  select coins into v_balance from public.wallets where profile_id = v_profile;
  update public.game_transactions set status = 'ok', reason = 'success', balance_after = v_balance where id = v_claimed;
  return jsonb_build_object('ok', true, 'code', 0, 'msg', 'success', 'coin', v_balance);
end;
$$;
revoke execute on function public.leader_apply_coin(text, text, text, text, text, bigint, integer, integer, text, text) from public, anon, authenticated;
grant execute on function public.leader_apply_coin(text, text, text, text, text, bigint, integer, integer, text, text) to service_role;

-- ---------------------------------------------------------------------------
-- 6. supply_order: orders their server says we missed. LOGGED ONLY: no coin moves (their document: "you can store the records in the database ... and return us the
-- success; then manually reissue it to the user after the background review"). A person reads the table and reissues by hand if it is right.
-- ---------------------------------------------------------------------------
create table if not exists public.leader_supply_orders (
  order_id text primary key,
  profile_id uuid references public.profiles (id) on delete set null,
  uid text not null,
  game_id text not null,
  round_id text,
  coin bigint not null,
  reward_type integer,
  win_id text,
  room_id text,
  status text not null default 'logged' check (status in ('logged', 'reissued', 'dismissed')),
  note text,
  created_at timestamptz not null default now()
);
create index if not exists leader_supply_orders_created_idx on public.leader_supply_orders (created_at desc);
alter table public.leader_supply_orders enable row level security;
drop policy if exists "Staff read leader supply orders" on public.leader_supply_orders;
create policy "Staff read leader supply orders" on public.leader_supply_orders for select using (public.is_admin_or_above());

create or replace function public.leader_supply_order(
  p_uid text,
  p_order_id text,
  p_game_id text,
  p_round_id text,
  p_coin bigint,
  p_reward_type integer default null,
  p_win_id text default null,
  p_room_id text default null
) returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_profile uuid;
  v_coins bigint;
  v_inserted text;
begin
  if p_order_id is null or length(btrim(p_order_id)) = 0 or length(p_order_id) > 120
     or p_game_id is null or length(btrim(p_game_id)) = 0 or length(p_game_id) > 40
     or p_coin is null or p_coin < 0 or p_uid is null or p_uid !~ '^[0-9]{1,18}$' then
    return jsonb_build_object('ok', false, 'code', 4005, 'msg', 'parameter error');
  end if;
  select profile_id into v_profile from public.game_players where game_uid = p_uid::bigint;
  if v_profile is null then
    return jsonb_build_object('ok', false, 'code', 4005, 'msg', 'user does not exist');
  end if;
  select coins into v_coins from public.wallets where profile_id = v_profile;
  -- an order we already handled through update_coin is a repeat too
  if exists (select 1 from public.game_transactions where transaction_id = 'leader:' || p_order_id) then
    return jsonb_build_object('ok', false, 'code', 10003, 'msg', 'repeat order', 'coin', coalesce(v_coins, 0), 'repeat', true);
  end if;
  insert into public.leader_supply_orders (order_id, profile_id, uid, game_id, round_id, coin, reward_type, win_id, room_id)
  values (p_order_id, v_profile, p_uid, left(p_game_id, 40), left(p_round_id, 200), p_coin, p_reward_type, left(p_win_id, 200), left(p_room_id, 120))
  on conflict (order_id) do nothing
  returning order_id into v_inserted;
  if v_inserted is null then
    return jsonb_build_object('ok', false, 'code', 10003, 'msg', 'repeat order', 'coin', coalesce(v_coins, 0), 'repeat', true);
  end if;
  return jsonb_build_object('ok', true, 'code', 0, 'msg', 'success', 'coin', coalesce(v_coins, 0));
end;
$$;
revoke execute on function public.leader_supply_order(text, text, text, text, bigint, integer, text, text) from public, anon, authenticated;
grant execute on function public.leader_supply_order(text, text, text, text, bigint, integer, text, text) to service_role;
