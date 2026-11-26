#!/usr/bin/env bash
# One-time Leader games setup on PRODUCTION: sets the secret LEADER_API_KEY and deploys the `leader` Edge Function. RUN IT YOURSELF, in your own terminal:
#
#   scripts/prod/setup_leader.sh              # asks for the key (a HIDDEN prompt), then deploys
#   scripts/prod/setup_leader.sh --check      # only checks that it could run (account, project, function folder, whether the secret exists) and asks for nothing
#   scripts/prod/setup_leader.sh --deploy-only   # the secret is ALREADY in Supabase (set in the dashboard, any capitals): just deploy the function and check it
#
# The key is the value both sides put at the end of the text they md5 (docs/LEADER_GAMES.md): a NEW random value of your own, at least 16 letters / digits (no spaces), different from the
# staging key. Make one in a terminal with:  LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 32 ; echo   and keep it in your password manager: the vendor needs the same value from you (send it
# to them privately, never in a chat that is shared). It is NEVER printed here, never put on a command line (so `ps` cannot show it), never written to a file other than a temporary
# 600-mode one that is deleted when the script ends, and goes nowhere except Supabase's secret store for this project.
#
# It refuses to run unless the link folder is really production, asks you to type `production` before it changes anything, and afterwards checks that the function answers.
# Until the secret is set the function answers every call with HTTP 500 "not configured" and accepts nothing. What this does NOT do: send the key or the address to the vendor, switch the games
# on (`leader_games_enabled`), or add the game rows (scripts/prod/leader_sync_games.sh).
set -euo pipefail
cd "$(dirname "$0")/../.."    # sabalive/
. scripts/lib/supabase_login.sh   # the sabalive account token from ~/sabalive-secrets/supabase.env, so a wrong stored login cannot redirect this

say() { printf '%s\n' "$*"; }
die() { printf 'STOP: %s\n' "$*"; exit 1; }
command -v supabase >/dev/null || die "supabase CLI not found"
command -v curl >/dev/null || die "curl not found"

CHECK=0; [ "${1:-}" = "--check" ] && CHECK=1
DEPLOY_ONLY=0; [ "${1:-}" = "--deploy-only" ] && DEPLOY_ONLY=1
[ -z "${SUPABASE_WORKDIR:-}" ] || die "SUPABASE_WORKDIR is set (another project's link folder): unset it, this script is for production only"
PROD_REF=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
LINKED=$(cat supabase/.temp/project-ref 2>/dev/null || echo "")
[ -n "$PROD_REF" ] && [ "$LINKED" = "$PROD_REF" ] || die "this folder is linked to '${LINKED:-nothing}', not production ($PROD_REF)"
[ -f supabase/functions/leader/index.ts ] || die "supabase/functions/leader/index.ts is missing"
BASE="https://$PROD_REF.supabase.co/functions/v1/leader"

say "Project: $PROD_REF (production)"
say "The address to give the vendor (their \"domain name\"):  $BASE"
say "  routes: $BASE/login   $BASE/update_coin   $BASE/supply_order"
NAMES=$(supabase secrets list 2>/dev/null | awk -F'|' 'NR>2 {gsub(/^ +| +$/,"",$1); print toupper($1)}')
have() { printf '%s\n' "$NAMES" | grep -qx "$1"; }
have LEADER_API_KEY && HAVE=1 || HAVE=0
say "Secret LEADER_API_KEY on this project (ignoring capitals): $([ "$HAVE" -eq 1 ] && echo ok || echo MISSING)"
if [ "$CHECK" -eq 1 ]; then
  [ "$HAVE" -eq 1 ] && say "It is there: run  $0 --deploy-only  to deploy the function." || say "Missing: run this script without options to be asked for it (or add it in the Supabase dashboard > Edge Functions > Secrets)."
  say "CHECK OK: nothing was changed."; exit 0
fi

if [ "$DEPLOY_ONLY" -eq 1 ]; then
  [ "$HAVE" -eq 1 ] || die "LEADER_API_KEY is not on this project. Add it in the Supabase dashboard (Edge Functions > Secrets), or run this script without options to be asked for it."
  read -r -p "Type  production  to deploy the leader function on $PROD_REF with the secret that is already there: " GO
  [ "$GO" = "production" ] || die "not confirmed, nothing was changed"
else
  say
  read -r -s -p "LEADER_API_KEY (hidden, at least 16 letters / digits): " KEY; echo
  [[ "$KEY" =~ ^[A-Za-z0-9_-]{16,}$ ]] || die "the key looks wrong (letters, digits, - and _ only, at least 16, no spaces)"
  if [ -f "$HOME/sabalive-secrets/leader-staging.env" ] && grep -qF -- "$KEY" "$HOME/sabalive-secrets/leader-staging.env"; then die "this is the STAGING key: production needs its own"; fi
  say "Got it ($((${#KEY})) characters; not shown)."
  read -r -p "Type  production  to set the secret and deploy the leader function on $PROD_REF: " GO
  [ "$GO" = "production" ] || die "not confirmed, nothing was changed"
  TMP=$(mktemp); chmod 600 "$TMP"; trap 'rm -f "$TMP"' EXIT
  printf 'LEADER_API_KEY=%s\n' "$KEY" > "$TMP"
  unset KEY
  supabase secrets set --env-file "$TMP" >/dev/null 2>&1 || die "setting the secret failed (run  supabase secrets list  to see what is there)"
  rm -f "$TMP"
  say "Secret set (name: LEADER_API_KEY)."
fi

supabase functions deploy leader --no-verify-jwt --use-api 2>&1 | grep -E "Deployed|rror" | head -3 || true

# an unsigned, empty call: a configured function answers HTTP 200 with an errorCode (their signature / parameter refusal), an unconfigured one answers HTTP 500 "not configured"
sleep 4
OUT=$(curl -s -m 20 -o /tmp/leader_check.$$ -w '%{http_code}' -X POST "$BASE/login" -H 'Content-Type: application/json' -d '{}' || echo 000)
BODY=$(cat /tmp/leader_check.$$ 2>/dev/null || true); rm -f /tmp/leader_check.$$
if [ "$OUT" = "200" ] && printf '%s' "$BODY" | grep -q '"errorCode"'; then
  say "CHECK OK: the leader function is live and configured (HTTP 200, answers in the vendor's format, refuses an unsigned call)."
  say "Next: give the vendor the address above and the key (privately). The games stay hidden in the app until leader_games_enabled is turned on."
else
  say "CHECK FAILED: HTTP $OUT. The function may still be starting: run  $0 --check  in a minute, or look at the function's logs in the Supabase dashboard."
  exit 1
fi
