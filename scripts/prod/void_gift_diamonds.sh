#!/usr/bin/env bash
# Take back the DIAMONDS of every gift that certain SENDERS sent in a time window, WITHOUT refunding the senders' coins (their coins stay spent).
# Made for the game winners of 2026-11-14 (owner: "get rid of diamonds ... update panel data as well", then "No refund: coins stay spent").
#
#   scripts/prod/void_gift_diamonds.sh --senders 100361,101158,... --from "2026-11-14 08:20:46.900621+00" --to "2026-11-14 09:40:00+00"       # PLAN ONLY: counts, who loses what, blockers
#   VOID_CONFIRM=<number of gifts in the plan> ... --apply                # saves everything first, then does it in ONE transaction
#   scripts/prod/void_gift_diamonds.sh --undo ~/sabalive-backups/void-gifts-<stamp>.json                                                  # puts exactly that apply back
#
# What a gift's removal does (everything the revert_user_gifts tool does, except the coins):
#   receiver: loses the diamonds, loses the charm XP, the gift_received ledger row is gone
#   sender:   KEEPS the coins spent (nothing is refunded, the gift_sent ledger row stays, so the wallet still equals its ledger), loses the wealth XP
#   both:     combined XP and the levels they give are recalculated; the gift row is gone (rankings, Salary and the diamond reset no longer count it); the live's gift total goes down
# Only gifts whose SENDER is in --senders count; gifts from anyone else in the window are never touched. One transaction; any blocker or error and nothing is kept.
# A BLOCKER: no gifts, a gift_received ledger row that does not match a gift exactly, a receiver who no longer holds the diamonds (a wallet cannot go below 0), XP that would go below 0.
# No backup gate (owner, 2026-11-14: "no need to backup anything"): the pack file the apply saves FIRST is the way back. Production: only run --apply when the owner says so.
set -uo pipefail
cd "$(dirname "$0")/../.."    # sabalive/
. scripts/lib/supabase_login.sh
command -v supabase >/dev/null || { echo "supabase CLI not found"; exit 2; }
command -v jq >/dev/null || { echo "jq not found"; exit 2; }
command -v python3 >/dev/null || { echo "python3 not found"; exit 2; }
die() { echo "STOP: $1" >&2; exit 1; }
sb() { supabase ${SUPABASE_WORKDIR:+--workdir "$SUPABASE_WORKDIR"} "$@"; }

MODE=plan; FROM=""; TO=""; PACK=""; SENDERS=""
TS_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?\+00$'
while [ $# -gt 0 ]; do
  case "$1" in
    --senders) SENDERS="${2:-}"; shift 2;;
    --from) FROM="${2:-}"; shift 2;;
    --to) TO="${2:-}"; shift 2;;
    --apply) MODE=apply; shift;;
    --undo) MODE=undo; PACK="${2:-}"; shift 2;;
    *) die "unknown option: $1";;
  esac
done
if [ "$MODE" != "undo" ]; then
  [[ "$SENDERS" =~ ^[0-9]{3,12}(,[0-9]{3,12})*$ ]] || die "--senders needs User IDs (digits) separated by commas"
  [[ "$FROM" =~ $TS_RE ]] && [[ "$TO" =~ $TS_RE ]] || die "--from and --to are required, like \"2026-11-14 08:20:46+00\" (UTC)"
fi
LINKED=$(cat "${SUPABASE_WORKDIR:-.}/supabase/.temp/project-ref" 2>/dev/null || echo unknown)
PROD_REF=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
[ "$LINKED" != "unknown" ] || [ -n "${VOID_PRINT_SQL:-}" ] || die "no linked project"
IS_PROD=0; [ "$LINKED" = "$PROD_REF" ] && IS_PROD=1
[ -n "${VOID_PRINT_SQL:-}" ] || echo "Void gift diamonds  |  project $LINKED $([ $IS_PROD -eq 1 ] && echo '(PRODUCTION)' || echo '(not production)')  |  mode: $MODE"

# ---------------------------------------------------------------- SQL
read -r -d '' PLAN_SQL <<'SQL'
with t as (select id, display_id from public.profiles where display_id in (__SENDERS__) and not coalesce(is_ghost, false)),
g as (
  select gt.id, gt.sender_id, gt.receiver_id, gt.coins, gt.created_at, gt.live_stream_id
    from public.gift_transactions gt
   where gt.created_at >= timestamptz '__FROM__' and gt.created_at < timestamptz '__TO__' and gt.sender_id in (select id from t)
),
rk as (select receiver_id as profile_id, coins as amount, created_at, count(*) as n from g group by 1, 2, 3),
lr as (
  select l.id, row_number() over (partition by l.profile_id, l.amount, l.created_at order by l.id) as rn, k.n
    from public.wallet_ledger l
    join rk k on k.profile_id = l.profile_id and k.amount = l.amount and k.created_at = l.created_at
   where l.kind = 'gift_received' and l.currency = 'diamonds'
),
xpd as (select pid, sum(coins) as xp from (select sender_id as pid, coins from g union all select receiver_id, coins from g where receiver_id <> sender_id) x group by pid),
acc as (
  select pid, sum(diamonds_out) as diamonds_out, sum(wealth) as wealth, sum(charm) as charm
    from (select sender_id as pid, 0 as diamonds_out, coins as wealth, 0 as charm from g union all select receiver_id, coins, 0, coins from g) x group by pid
),
detail as (
  select p.display_id, a.diamonds_out, coalesce(x.xp, 0) as xp, a.wealth, a.charm,
         w.coins as coins_now, w.diamonds as diamonds_now, p.xp as xp_now, p.wealth_xp as wealth_xp_now, p.charm_xp as charm_xp_now
    from acc a join public.profiles p on p.id = a.pid join public.wallets w on w.profile_id = a.pid left join xpd x on x.pid = a.pid
),
blockers as (
  select 'no gifts from these senders in this window' as why where not exists (select 1 from g)
  union all select 'gift_received ledger rows found ' || (select count(*) from lr where rn <= n) || ', gifts ' || (select count(*) from g)
    where (select count(*) from lr where rn <= n) <> (select count(*) from g)
  union all select 'a person in these gifts has no wallet or profile' where (select count(*) from acc) <> (select count(*) from detail)
  union all select 'account ' || display_id || ' holds ' || diamonds_now || ' diamonds, needs ' || diamonds_out from detail where diamonds_now < diamonds_out
  union all select 'account ' || display_id || ' has too little XP (' || xp_now || ' / ' || wealth_xp_now || ' / ' || charm_xp_now || ' against ' || xp || ' / ' || wealth || ' / ' || charm || ')'
    from detail where xp_now < xp or wealth_xp_now < wealth or charm_xp_now < charm
)
select jsonb_build_object(
  'senders_found', (select count(*) from t),
  'gifts', (select count(*) from g),
  'coins', (select coalesce(sum(coins), 0) from g),
  'first_gift_at', (select min(created_at) from g), 'last_gift_at', (select max(created_at) from g),
  'ledger_received_matched', (select count(*) from lr where rn <= n),
  'streams', (select count(distinct live_stream_id) from g),
  'other_gifts_in_window_not_touched', (select count(*) from public.gift_transactions gt where gt.created_at >= timestamptz '__FROM__' and gt.created_at < timestamptz '__TO__' and gt.sender_id not in (select id from t)),
  'gifts_after_window_not_touched', (select count(*) from public.gift_transactions gt where gt.created_at >= timestamptz '__TO__' and gt.sender_id in (select id from t)),
  'accounts', (select coalesce(jsonb_agg(jsonb_build_object('user_id', display_id, 'diamonds_out', diamonds_out, 'diamonds_now', diamonds_now, 'wealth_xp_out', wealth, 'charm_xp_out', charm, 'coins_now', coins_now)
        order by diamonds_out desc, wealth desc, display_id), '[]'::jsonb) from detail),
  'blockers', (select coalesce(jsonb_agg(why), '[]'::jsonb) from blockers)
) as plan;
SQL

read -r -d '' APPLY_SQL <<'SQL'
begin;
set local lock_timeout = '5s';
set local statement_timeout = '120s';
set local session_replication_role = replica;

create temp table _t on commit drop as select id from public.profiles where display_id in (__SENDERS__) and not coalesce(is_ghost, false);
create temp table _g on commit drop as
  select gt.id, gt.sender_id, gt.receiver_id, gt.coins, gt.created_at, gt.live_stream_id
    from public.gift_transactions gt
   where gt.created_at >= timestamptz '__FROM__' and gt.created_at < timestamptz '__TO__' and gt.sender_id in (select id from _t);
do $$
begin
  if (select count(*) from _g) <> __N_GIFTS__ then
    raise exception 'void_gift_diamonds: % gifts now, the plan had __N_GIFTS__. Nothing was changed.', (select count(*) from _g);
  end if;
end $$;

-- the gift_received ledger row of every gift (person + amount + moment; identical rows are interchangeable, so the first n of each are taken)
create temp table _lr on commit drop as
  select id from (
    select l.id, row_number() over (partition by l.profile_id, l.amount, l.created_at order by l.id) as rn, k.n
      from public.wallet_ledger l
      join (select receiver_id as profile_id, coins as amount, created_at, count(*) as n from _g group by 1, 2, 3) k
        on k.profile_id = l.profile_id and k.amount = l.amount and k.created_at = l.created_at
     where l.kind = 'gift_received' and l.currency = 'diamonds') s
   where rn <= n;

-- what each person loses; xp is the combined xp (a gift counts once for the sender and once for the receiver, once if they are the same person)
create temp table _acc on commit drop as
  select a.pid, a.diamonds_out, coalesce(x.xp, 0) as xp, a.wealth, a.charm
    from (select pid, sum(diamonds_out) as diamonds_out, sum(wealth) as wealth, sum(charm) as charm
            from (select sender_id as pid, 0 as diamonds_out, coins as wealth, 0 as charm from _g union all select receiver_id, coins, 0, coins from _g) y group by pid) a
    left join (select pid, sum(coins) as xp from (select sender_id as pid, coins from _g union all select receiver_id, coins from _g where receiver_id <> sender_id) z group by pid) x on x.pid = a.pid;

do $$
declare v text;
begin
  if (select count(*) from _lr) <> (select count(*) from _g) then
    raise exception 'void_gift_diamonds: % gift_received ledger rows match % gifts. Nothing was changed.', (select count(*) from _lr), (select count(*) from _g);
  end if;
  if (select count(*) from _acc a join public.wallets w on w.profile_id = a.pid join public.profiles p on p.id = a.pid) <> (select count(*) from _acc) then
    raise exception 'void_gift_diamonds: a person in these gifts has no wallet or profile. Nothing was changed.';
  end if;
  perform 1 from public.wallets w where w.profile_id in (select pid from _acc) order by w.profile_id for update;
  perform 1 from public.profiles p where p.id in (select pid from _acc) order by p.id for update;
  select string_agg('account ' || p.display_id || ' holds ' || w.diamonds || ' diamonds, needs ' || a.diamonds_out, '; ') into v
    from _acc a join public.wallets w on w.profile_id = a.pid join public.profiles p on p.id = a.pid where w.diamonds < a.diamonds_out;
  if v is not null then raise exception 'void_gift_diamonds: %. Nothing was changed.', v; end if;
  select string_agg('account ' || p.display_id || ' has too little XP', '; ') into v
    from _acc a join public.profiles p on p.id = a.pid where p.xp < a.xp or p.wealth_xp < a.wealth or p.charm_xp < a.charm;
  if v is not null then raise exception 'void_gift_diamonds: %. Nothing was changed.', v; end if;
end $$;

-- everything about to go, kept for the undo (the script has also saved it to a file BEFORE this ran)
create temp table _pack on commit drop as
  select jsonb_build_object(
    'senders', '__SENDERS__', 'from', '__FROM__', 'to', '__TO__',
    'gifts', (select coalesce(jsonb_agg(to_jsonb(gt) order by gt.created_at, gt.id), '[]'::jsonb) from public.gift_transactions gt where gt.id in (select id from _g)),
    'ledger', (select coalesce(jsonb_agg(to_jsonb(l) order by l.created_at, l.id), '[]'::jsonb) from public.wallet_ledger l where l.id in (select id from _lr)),
    'deltas', (select coalesce(jsonb_agg(to_jsonb(a)), '[]'::jsonb) from _acc a),
    'streams', (select coalesce(jsonb_agg(jsonb_build_object('live_stream_id', live_stream_id, 'coins', c)), '[]'::jsonb)
                  from (select live_stream_id, sum(coins) as c from _g where live_stream_id is not null group by live_stream_id) s)
  ) as p;

delete from public.wallet_ledger where id in (select id from _lr);
delete from public.gift_transactions where id in (select id from _g);

-- diamonds only: NO coins go back to anyone
update public.wallets w set diamonds = w.diamonds - a.diamonds_out, updated_at = now() from _acc a where w.profile_id = a.pid and a.diamonds_out > 0;

-- the levels follow the XP exactly as the award triggers work them out (combined: level_thresholds; wealth / charm: the panel's track_levels, level 1 when none is reached)
update public.profiles p set
  xp = p.xp - a.xp,
  level = coalesce((select max(level) from public.level_thresholds where xp_required <= p.xp - a.xp), 1),
  wealth_xp = p.wealth_xp - a.wealth,
  wealth_level = coalesce((select max(level) from public.track_levels where track = 'wealth' and xp_required <= p.wealth_xp - a.wealth), 1),
  charm_xp = p.charm_xp - a.charm,
  charm_level = coalesce((select max(level) from public.track_levels where track = 'charm' and xp_required <= p.charm_xp - a.charm), 1)
 from _acc a where p.id = a.pid;

update public.live_streams s set gift_coin_total = greatest(s.gift_coin_total - x.c, 0)
  from (select live_stream_id, sum(coins) as c from _g where live_stream_id is not null group by live_stream_id) x where s.id = x.live_stream_id;

insert into public.audit_logs (actor_id, action, target, severity)
  select null, 'gifts.diamonds_voided',
         (select count(*) from _g) || ' gifts (' || (select sum(coins) from _g) || ' coins) sent by User IDs __SENDERS__ between __FROM__ and __TO__: diamonds, XP and gift rows removed, coins NOT refunded, '
           || (select count(*) from _acc) || ' accounts changed', 'critical';

select jsonb_build_object('gifts_voided', (select count(*) from _g), 'coins', (select sum(coins) from _g), 'accounts_changed', (select count(*) from _acc),
                          'ledger_rows_removed', (select count(*) from _lr), 'diamonds_taken', (select sum(diamonds_out) from _acc)) as report;
commit;
SQL

read -r -d '' UNDO_SQL <<'SQL'
begin;
set local lock_timeout = '5s';
set local statement_timeout = '120s';
set local session_replication_role = replica;
create temp table _p on commit drop as select $pack$__PACK__$pack$::jsonb as p;
do $$
begin
  if (select jsonb_array_length(p -> 'gifts') from _p) = 0 then raise exception 'void_gift_diamonds undo: the pack has no gifts. Nothing was changed.'; end if;
  if exists (select 1 from public.gift_transactions where id in (select (e ->> 'id')::uuid from _p, jsonb_array_elements(p -> 'gifts') e)) then
    raise exception 'void_gift_diamonds undo: some of these gifts are already back. Nothing was changed.'; end if;
  if exists (select 1 from public.wallet_ledger where id in (select (e ->> 'id')::uuid from _p, jsonb_array_elements(p -> 'ledger') e)) then
    raise exception 'void_gift_diamonds undo: some of these ledger rows are already back. Nothing was changed.'; end if;
end $$;
create temp table _d on commit drop as
  select (e ->> 'pid')::uuid as pid, (e ->> 'diamonds_out')::bigint as diamonds_out, (e ->> 'xp')::bigint as xp, (e ->> 'wealth')::bigint as wealth, (e ->> 'charm')::bigint as charm
    from _p, jsonb_array_elements(p -> 'deltas') e;
do $$
begin
  perform 1 from public.wallets w where w.profile_id in (select pid from _d) order by w.profile_id for update;
  perform 1 from public.profiles p where p.id in (select pid from _d) order by p.id for update;
end $$;
insert into public.gift_transactions select * from jsonb_populate_recordset(null::public.gift_transactions, (select p -> 'gifts' from _p));
insert into public.wallet_ledger select * from jsonb_populate_recordset(null::public.wallet_ledger, (select p -> 'ledger' from _p));
update public.wallets w set diamonds = w.diamonds + d.diamonds_out, updated_at = now() from _d d where w.profile_id = d.pid and d.diamonds_out > 0;
update public.profiles p set
  xp = p.xp + d.xp,
  level = coalesce((select max(level) from public.level_thresholds where xp_required <= p.xp + d.xp), 1),
  wealth_xp = p.wealth_xp + d.wealth,
  wealth_level = coalesce((select max(level) from public.track_levels where track = 'wealth' and xp_required <= p.wealth_xp + d.wealth), 1),
  charm_xp = p.charm_xp + d.charm,
  charm_level = coalesce((select max(level) from public.track_levels where track = 'charm' and xp_required <= p.charm_xp + d.charm), 1)
 from _d d where p.id = d.pid;
update public.live_streams s set gift_coin_total = s.gift_coin_total + x.c
  from (select (e ->> 'live_stream_id')::uuid as id, (e ->> 'coins')::bigint as c from _p, jsonb_array_elements(p -> 'streams') e) x where s.id = x.id;
insert into public.audit_logs (actor_id, action, target, severity)
  select null, 'gifts.diamonds_void_undone', jsonb_array_length(p -> 'gifts') || ' gifts put back (senders ' || (p ->> 'senders') || ', window ' || (p ->> 'from') || ' to ' || (p ->> 'to') || ')', 'critical' from _p;
select jsonb_build_object('gifts_restored', (select jsonb_array_length(p -> 'gifts') from _p), 'ledger_rows_restored', (select jsonb_array_length(p -> 'ledger') from _p),
                          'accounts_changed', (select count(*) from _d)) as report;
commit;
SQL

# ---------------------------------------------------------------- helpers
run_sql() {  # $1 = sql text, placeholders already filled
  local tmp; tmp=$(mktemp); chmod 600 "$tmp"; printf '%s\n' "$1" > "$tmp"
  sb db query --linked -o json -f "$tmp"; local rc=$?
  rm -f "$tmp"; return $rc
}
fill() { python3 -c '
import sys
sql = sys.stdin.read()
for pair in sys.argv[1:]:
    k, v = pair.split("=", 1)
    sql = sql.replace("__" + k + "__", v)
sys.stdout.write(sql)' "$@"; }
pick() {  # value of the first key named $1 in the CLI's JSON (the CLI may print lines around it)
  python3 -c '
import json, sys
key = sys.argv[1]
text = sys.stdin.read()
try:
    obj, _ = json.JSONDecoder().raw_decode(text[text.index("{"):])
except Exception:
    sys.exit(0)
def find(o):
    if isinstance(o, dict):
        if key in o:
            return o[key]
        for v in o.values():
            r = find(v)
            if r is not None:
                return r
    elif isinstance(o, list):
        for v in o:
            r = find(v)
            if r is not None:
                return r
r = find(obj)
if r is not None:
    print(json.dumps(r))' "$1"
}
make_pack_sql() {  # $1 = the filled apply SQL -> the same selection and checks, then only the pack is read and everything is rolled back
  printf '%s' "$1" | python3 -c '
import sys
s = sys.stdin.read()
a = s.index("-- everything about to go")
b = s.index("delete from public.wallet_ledger")
head = s[:a].replace("set local session_replication_role = replica;\n", "")
sys.stdout.write(head + s[a:b] + "select p as pack from _pack;\nrollback;\n")'
}
get_plan() {
  local out p
  out=$(run_sql "$(printf '%s' "$PLAN_SQL" | fill "SENDERS=$SENDERS" "FROM=$FROM" "TO=$TO")" 2>&1) || { echo "$out" | tail -5 >&2; die "could not read the database"; }
  p=$(printf '%s' "$out" | pick plan); [ -n "$p" ] && [ "$p" != "null" ] || { echo "$out" | tail -5 >&2; die "no answer from the database"; }
  printf '%s' "$p"
}
show_plan() {
  jq -r '"  senders found ......... \(.senders_found)\n  gifts to void ........ \(.gifts)  (\(.coins) coins = \(.coins) diamonds), first \(.first_gift_at), last \(.last_gift_at), in \(.streams) lives\n  ledger rows matched .. \(.ledger_received_matched)\n  NOT touched: gifts from other people in the window \(.other_gifts_in_window_not_touched); gifts by these senders after --to \(.gifts_after_window_not_touched)"' <<<"$1"
  echo "  accounts (User ID: diamonds taken | diamonds held now | wealth XP out | charm XP out | coins now):"
  jq -r '.accounts[] | "    \(.user_id): -\(.diamonds_out) | holds \(.diamonds_now) | -\(.wealth_xp_out) | -\(.charm_xp_out) | \(.coins_now)"' <<<"$1"
  local nb; nb=$(jq '.blockers | length' <<<"$1")
  if [ "$nb" -gt 0 ]; then echo "  BLOCKERS ($nb):"; jq -r '.blockers[] | "    - " + .' <<<"$1"; else echo "  no blockers"; fi
}

if [ -n "${VOID_PRINT_SQL:-}" ]; then   # prints the filled SQL and exits; used by scripts/db/tests/void_gift_diamonds_test.sql
  case "$VOID_PRINT_SQL" in
    plan) printf '%s' "$PLAN_SQL" | fill "SENDERS=$SENDERS" "FROM=$FROM" "TO=$TO";;
    apply) printf '%s' "$APPLY_SQL" | fill "SENDERS=$SENDERS" "FROM=$FROM" "TO=$TO" "N_GIFTS=${VOID_N:?set VOID_N}";;
    pack) make_pack_sql "$(printf '%s' "$APPLY_SQL" | fill "SENDERS=$SENDERS" "FROM=$FROM" "TO=$TO" "N_GIFTS=${VOID_N:?set VOID_N}")";;
    undo) python3 -c 'import sys; sys.stdout.write(sys.stdin.read().replace("__PACK__", open(sys.argv[1]).read().strip()))' "$PACK" <<<"$UNDO_SQL";;
  esac
  exit 0
fi

# ---------------------------------------------------------------- modes
if [ "$MODE" = "plan" ]; then
  P=$(get_plan) || exit 1
  echo "  window (UTC): $FROM to $TO"; show_plan "$P"
  echo; echo "Nothing was changed."; exit 0
fi

if [ "$MODE" = "apply" ]; then
  P=$(get_plan) || exit 1
  echo "  window (UTC): $FROM to $TO"; show_plan "$P"
  [ "$(jq '.blockers | length' <<<"$P")" -eq 0 ] || die "the plan has blockers: nothing was changed"
  N=$(jq '.gifts' <<<"$P")
  if [ -n "${VOID_CONFIRM:-}" ]; then CONFIRM="$VOID_CONFIRM"; else read -r -p "  Type the number of gifts ($N) to go ahead: " CONFIRM; fi
  [ "$CONFIRM" = "$N" ] || die "not confirmed (the plan has $N gifts), nothing was changed"
  # save everything FIRST: the same rows the transaction removes (gifts, their received-ledger rows, the per-person numbers), by a read-only run of the apply's own selection
  STAMP=$(date -u +%Y%m%dT%H%M%SZ)
  DIR="${SABALIVE_BACKUP_DIR:-$HOME/sabalive-backups}"; mkdir -p "$DIR"; chmod 700 "$DIR" 2>/dev/null || true
  PACKOUT="$DIR/void-gifts-$STAMP.json"
  SQL=$(printf '%s' "$APPLY_SQL" | fill "SENDERS=$SENDERS" "FROM=$FROM" "TO=$TO" "N_GIFTS=$N")
  # the pack comes out of the transaction's own report: run the transaction in a way that the pack is ALSO saved before commit can be lost is not possible over this CLI, so the pack is
  # taken by the read-only twin below first (identical selection), then the apply runs; its report must agree with the twin.
  PACK_SQL=$(make_pack_sql "$SQL")
  POUT=$(run_sql "$PACK_SQL" 2>&1) || { echo "$POUT" | tail -6; die "could not read the rows to save: nothing was changed"; }
  PK=$(printf '%s' "$POUT" | pick pack); [ -n "$PK" ] && [ "$PK" != "null" ] || { echo "$POUT" | tail -6; die "could not read the rows to save: nothing was changed"; }
  ( umask 077; printf '%s' "$PK" > "$PACKOUT" )
  [ "$(jq '.gifts | length' "$PACKOUT" 2>/dev/null)" = "$N" ] || die "the saved file does not hold the $N gifts: nothing was changed"
  echo "  saved every row first: $PACKOUT (private)"
  OUT=$(run_sql "$SQL" 2>&1); RC=$?
  R=$(printf '%s' "$OUT" | pick report)
  if [ $RC -ne 0 ] || [ -z "$R" ] || [ "$R" = "null" ]; then echo "$OUT" | tail -8; die "it did not finish. It is one transaction, so nothing was kept. Run the plan again to check."; fi
  echo "  DONE  $(jq -c . <<<"$R")"
  AFTER=$(get_plan); echo "  plan again now: $(jq '.gifts' <<<"$AFTER") gifts left in the window for these senders (expect 0)"
  echo; echo "To put it all back:  VOID_CONFIRM=$N $0 --undo \"$PACKOUT\""
  exit 0
fi

# undo
[ -f "$PACK" ] || die "--undo needs the pack file that --apply saved"
NP=$(jq '.gifts | length' "$PACK" 2>/dev/null); [ "${NP:-0}" -gt 0 ] 2>/dev/null || die "that file is not a pack"
if [ "$IS_PROD" -eq 1 ] && [ "${VOID_CONFIRM:-}" != "$NP" ]; then die "set VOID_CONFIRM=$NP (the number of gifts in the pack) to put them back on PRODUCTION"; fi
SQL=$(python3 -c '
import sys
sql = sys.stdin.read()
pack = open(sys.argv[1]).read().strip()
if "$pack$" in pack: sys.exit("the pack contains the quote marker")
sys.stdout.write(sql.replace("__PACK__", pack))' "$PACK" <<<"$UNDO_SQL") || die "could not build the undo"
OUT=$(run_sql "$SQL" 2>&1); RC=$?
R=$(printf '%s' "$OUT" | pick report)
if [ $RC -ne 0 ] || [ -z "$R" ] || [ "$R" = "null" ]; then echo "$OUT" | tail -8; die "it did not finish; nothing was kept"; fi
echo "  UNDONE  $(jq -c . <<<"$R")"
