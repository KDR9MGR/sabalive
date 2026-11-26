#!/usr/bin/env bash
# Clear every GAME record created in a time window, and NOTHING else: wallets are NOT touched (nobody gets coins back or loses any).
#
#   scripts/prod/clear_game_records.sh --from "2026-11-14 08:20:46.900621+00" --to "2026-11-14 09:20:46.900621+00"          # PLAN: counts only, writes nothing
#   CLEAR_CONFIRM=<number of game bets/wins the plan shows> ... --apply        # saves every row to a private file, then deletes them in ONE transaction
#   scripts/prod/clear_game_records.sh --undo ~/sabalive-backups/game-clear-<stamp>.json                                     # puts exactly those rows back (wallets still untouched)
#
# What is deleted (created_at in [from, to)): game_transactions (Tulasi + SUD bets/wins, accepted and refused), the wallet_ledger rows of kind game_bet / game_win that belong to them
# (by reference_id), game_sessions (launch tokens: a game open right now loses its token), game_plays, game_win_notices, sud_events.
# Triggers are off for the transaction (`session_replication_role = replica`: it ends with it), and the wallet trigger only fires on ledger INSERT anyway, so wallets stay as they are.
# The apply checks every count against the pack it just saved and rolls everything back on a difference. An audit_logs row ('game.records_cleared', critical) is written.
# Owner's decision, 2026-11-14: "Everything, wallets untouched", no backup. Production: only run --apply when the owner says so (CLAUDE.md > Production safety).
set -uo pipefail
cd "$(dirname "$0")/../.."    # sabalive/
. scripts/lib/supabase_login.sh
command -v supabase >/dev/null || { echo "supabase CLI not found"; exit 2; }
command -v jq >/dev/null || { echo "jq not found"; exit 2; }
command -v python3 >/dev/null || { echo "python3 not found"; exit 2; }
die() { echo "STOP: $1" >&2; exit 1; }
sb() { supabase ${SUPABASE_WORKDIR:+--workdir "$SUPABASE_WORKDIR"} "$@"; }

MODE=plan; FROM=""; TO=""; PACK=""
TS_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?\+00$'
while [ $# -gt 0 ]; do
  case "$1" in
    --from) FROM="${2:-}"; shift 2;;
    --to) TO="${2:-}"; shift 2;;
    --apply) MODE=apply; shift;;
    --undo) MODE=undo; PACK="${2:-}"; shift 2;;
    *) die "unknown option: $1";;
  esac
done
if [ "$MODE" != "undo" ]; then
  [[ "$FROM" =~ $TS_RE ]] && [[ "$TO" =~ $TS_RE ]] || die "--from and --to are required, like \"2026-11-14 08:20:46+00\" (UTC)"
fi
LINKED=$(cat "${SUPABASE_WORKDIR:-.}/supabase/.temp/project-ref" 2>/dev/null || echo unknown)
PROD_REF=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
[ "$LINKED" != "unknown" ] || die "no linked project"
IS_PROD=0; [ "$LINKED" = "$PROD_REF" ] && IS_PROD=1
echo "Clear game records  |  project $LINKED $([ $IS_PROD -eq 1 ] && echo '(PRODUCTION)' || echo '(not production)')  |  mode: $MODE"

# ---------------------------------------------------------------- SQL
read -r -d '' EXPORT_SQL <<'SQL'
with w as (select timestamptz '__FROM__' as f, timestamptz '__TO__' as t),
gt as (select g.* from public.game_transactions g, w where g.created_at >= w.f and g.created_at < w.t)
select jsonb_build_object(
  'from', '__FROM__', 'to', '__TO__',
  'game_transactions', (select coalesce(jsonb_agg(to_jsonb(g) order by g.created_at, g.id), '[]'::jsonb) from gt g),
  'wallet_ledger', (select coalesce(jsonb_agg(to_jsonb(l) order by l.created_at, l.id), '[]'::jsonb) from public.wallet_ledger l
                     where l.reference_table = 'game_transactions' and l.reference_id in (select id from gt) and l.kind in ('game_bet', 'game_win')),
  'game_sessions', (select coalesce(jsonb_agg(to_jsonb(s) order by s.created_at), '[]'::jsonb) from public.game_sessions s, w where s.created_at >= w.f and s.created_at < w.t),
  'game_plays', (select coalesce(jsonb_agg(to_jsonb(p) order by p.id), '[]'::jsonb) from public.game_plays p, w where p.created_at >= w.f and p.created_at < w.t),
  'game_win_notices', (select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at), '[]'::jsonb) from public.game_win_notices n, w where n.created_at >= w.f and n.created_at < w.t),
  'sud_events', (select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at), '[]'::jsonb) from public.sud_events e, w where e.created_at >= w.f and e.created_at < w.t),
  'stray_ledger_rows', (select count(*) from public.wallet_ledger l, w where l.kind in ('game_bet', 'game_win') and l.created_at >= w.f and l.created_at < w.t
                         and not (l.reference_table = 'game_transactions' and l.reference_id in (select id from gt))),
  'rows_after_window', (select count(*) from public.game_transactions g, w where g.created_at >= w.t)
) as pack;
SQL

read -r -d '' APPLY_SQL <<'SQL'
begin;
set local lock_timeout = '5s';
set local statement_timeout = '120s';
set local session_replication_role = replica;
create temp table _g on commit drop as
  select id from public.game_transactions where created_at >= timestamptz '__FROM__' and created_at < timestamptz '__TO__';
create temp table _rep (k text, n bigint) on commit drop;
do $$
declare n bigint;
begin
  delete from public.wallet_ledger where reference_table = 'game_transactions' and reference_id in (select id from _g) and kind in ('game_bet', 'game_win');
  get diagnostics n = row_count; insert into _rep values ('wallet_ledger', n);
  if n <> __N_LEDGER__ then raise exception 'wallet_ledger: % rows, the pack had __N_LEDGER__: nothing was changed', n; end if;

  delete from public.game_transactions where id in (select id from _g);
  get diagnostics n = row_count; insert into _rep values ('game_transactions', n);
  if n <> __N_TX__ then raise exception 'game_transactions: % rows, the pack had __N_TX__: nothing was changed', n; end if;

  delete from public.game_sessions where created_at >= timestamptz '__FROM__' and created_at < timestamptz '__TO__';
  get diagnostics n = row_count; insert into _rep values ('game_sessions', n);
  if n <> __N_SESSIONS__ then raise exception 'game_sessions: % rows, the pack had __N_SESSIONS__: nothing was changed', n; end if;

  delete from public.game_plays where created_at >= timestamptz '__FROM__' and created_at < timestamptz '__TO__';
  get diagnostics n = row_count; insert into _rep values ('game_plays', n);
  if n <> __N_PLAYS__ then raise exception 'game_plays: % rows, the pack had __N_PLAYS__: nothing was changed', n; end if;

  delete from public.game_win_notices where created_at >= timestamptz '__FROM__' and created_at < timestamptz '__TO__';
  get diagnostics n = row_count; insert into _rep values ('game_win_notices', n);
  if n <> __N_NOTICES__ then raise exception 'game_win_notices: % rows, the pack had __N_NOTICES__: nothing was changed', n; end if;

  delete from public.sud_events where created_at >= timestamptz '__FROM__' and created_at < timestamptz '__TO__';
  get diagnostics n = row_count; insert into _rep values ('sud_events', n);
  if n <> __N_SUD__ then raise exception 'sud_events: % rows, the pack had __N_SUD__: nothing was changed', n; end if;

  insert into public.audit_logs (actor_id, action, target, severity)
  values (null, 'game.records_cleared',
          '__N_TX__ game bets/wins, __N_LEDGER__ ledger rows, __N_SESSIONS__ launches, __N_PLAYS__ plays, __N_NOTICES__ notices between __FROM__ and __TO__ deleted; wallets untouched', 'critical');
end $$;
select jsonb_object_agg(k, n) as report from _rep;
commit;
SQL

read -r -d '' UNDO_SQL <<'SQL'
begin;
set local lock_timeout = '5s';
set local statement_timeout = '120s';
set local session_replication_role = replica;
create temp table _p on commit drop as select $pack$__PACK__$pack$::jsonb as p;
insert into public.game_transactions select * from jsonb_populate_recordset(null::public.game_transactions, (select p -> 'game_transactions' from _p));
insert into public.wallet_ledger select * from jsonb_populate_recordset(null::public.wallet_ledger, (select p -> 'wallet_ledger' from _p));
insert into public.game_sessions select * from jsonb_populate_recordset(null::public.game_sessions, (select p -> 'game_sessions' from _p));
insert into public.game_plays overriding system value select * from jsonb_populate_recordset(null::public.game_plays, (select p -> 'game_plays' from _p));
insert into public.game_win_notices select * from jsonb_populate_recordset(null::public.game_win_notices, (select p -> 'game_win_notices' from _p));
insert into public.sud_events select * from jsonb_populate_recordset(null::public.sud_events, (select p -> 'sud_events' from _p));
insert into public.audit_logs (actor_id, action, target, severity) values (null, 'game.records_restored', 'game records of one window put back from a pack; wallets untouched', 'critical');
commit;
SQL

# ---------------------------------------------------------------- helpers
run_sql() {  # $1 = sql text with __X__ placeholders already filled; prints the CLI output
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
# the CLI may print lines around the JSON: cut it out and print the value of the first key named $1
pick() {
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
counts() { jq -r '"  game bets/wins ........ \(.game_transactions | length)  (accepted \([.game_transactions[] | select(.status=="ok")] | length), refused \([.game_transactions[] | select(.status!="ok")] | length))\n  wallet ledger rows ... \(.wallet_ledger | length)  (coins net \([.wallet_ledger[].amount] | add // 0))\n  game launches ........ \(.game_sessions | length)\n  games opened (plays) . \(.game_plays | length)\n  win notices .......... \(.game_win_notices | length)\n  SUD events ........... \(.sud_events | length)\n  stray ledger rows .... \(.stray_ledger_rows)   (must be 0)\n  rows AFTER the window . \(.rows_after_window)  (game bets/wins newer than --to: left alone)"' <<<"$1"; }
get_pack() {
  local out p
  out=$(run_sql "$(printf '%s' "$EXPORT_SQL" | fill "FROM=$FROM" "TO=$TO")" 2>&1) || { echo "$out" | tail -5 >&2; die "could not read the database"; }
  p=$(printf '%s' "$out" | pick pack); [ -n "$p" ] && [ "$p" != "null" ] || { echo "$out" | tail -5 >&2; die "no answer from the database"; }
  printf '%s' "$p"
}

# ---------------------------------------------------------------- modes
if [ "$MODE" = "plan" ]; then
  P=$(get_pack) || exit 1
  echo "  window (UTC): $FROM to $TO"
  counts "$P"
  echo; echo "Nothing was changed."; exit 0
fi

if [ "$MODE" = "apply" ]; then
  P=$(get_pack) || exit 1
  echo "  window (UTC): $FROM to $TO"
  counts "$P"
  [ "$(jq '.stray_ledger_rows' <<<"$P")" = "0" ] || die "game ledger rows exist in the window that belong to no game bet/win in it: nothing was changed"
  NTX=$(jq '.game_transactions | length' <<<"$P")
  [ "$NTX" -gt 0 ] || die "no game records in this window"
  if [ -n "${CLEAR_CONFIRM:-}" ]; then CONFIRM="$CLEAR_CONFIRM"; else read -r -p "  Type the number of game bets/wins ($NTX) to go ahead: " CONFIRM; fi
  [ "$CONFIRM" = "$NTX" ] || die "not confirmed (the plan has $NTX game bets/wins), nothing was changed"
  STAMP=$(date -u +%Y%m%dT%H%M%SZ)
  DIR="${SABALIVE_BACKUP_DIR:-$HOME/sabalive-backups}"; mkdir -p "$DIR"; chmod 700 "$DIR" 2>/dev/null || true
  PACKOUT="$DIR/game-clear-$STAMP.json"
  ( umask 077; printf '%s' "$P" > "$PACKOUT" )
  [ "$(jq '.game_transactions | length' "$PACKOUT" 2>/dev/null)" = "$NTX" ] || die "could not save the rows first: nothing was changed"
  echo "  saved every row first: $PACKOUT (private)"
  SQL=$(printf '%s' "$APPLY_SQL" | fill "FROM=$FROM" "TO=$TO" \
    "N_TX=$NTX" "N_LEDGER=$(jq '.wallet_ledger | length' <<<"$P")" "N_SESSIONS=$(jq '.game_sessions | length' <<<"$P")" \
    "N_PLAYS=$(jq '.game_plays | length' <<<"$P")" "N_NOTICES=$(jq '.game_win_notices | length' <<<"$P")" "N_SUD=$(jq '.sud_events | length' <<<"$P")")
  OUT=$(run_sql "$SQL" 2>&1); RC=$?
  R=$(printf '%s' "$OUT" | pick report)
  if [ $RC -ne 0 ] || [ -z "$R" ] || [ "$R" = "null" ]; then echo "$OUT" | tail -8; die "it did not finish. It is one transaction, so nothing was kept. Run the plan again to check."; fi
  echo "  DONE  deleted: $(jq -c . <<<"$R")"
  AFTER=$(get_pack); echo "  plan again now: $(jq '.game_transactions | length' <<<"$AFTER") game bets/wins left in the window (expect 0), $(jq '.wallet_ledger | length' <<<"$AFTER") ledger rows"
  echo; echo "To put every row back:  $0 --undo \"$PACKOUT\""
  exit 0
fi

# undo
[ -f "$PACK" ] || die "--undo needs the pack file that --apply saved"
[ "$(jq '.game_transactions | length' "$PACK" 2>/dev/null)" -gt 0 ] 2>/dev/null || die "that file is not a pack"
if [ "$IS_PROD" -eq 1 ] && [ "${CLEAR_CONFIRM:-}" != "$(jq '.game_transactions | length' "$PACK")" ]; then die "set CLEAR_CONFIRM=<number of game bets/wins in the pack> to put them back on PRODUCTION"; fi
SQL=$(python3 -c '
import sys
sql = sys.stdin.read()
pack = open(sys.argv[1]).read().strip()
if "$pack$" in pack: sys.exit("the pack contains the quote marker")
sys.stdout.write(sql.replace("__PACK__", pack))' "$PACK" <<<"$UNDO_SQL") || die "could not build the undo"
OUT=$(run_sql "$SQL" 2>&1); RC=$?
if [ $RC -ne 0 ]; then echo "$OUT" | tail -8; die "it did not finish; nothing was kept"; fi
echo "  UNDONE  the rows of $PACK are back (wallets untouched)"
