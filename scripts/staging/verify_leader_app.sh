#!/usr/bin/env bash
# Checks the Leader games APP side (migration 20261117110000) on STAGING (never production) through the same REST calls the app makes, signed in as the fake player user6:
# the game list the app reads, the launch call (`leader_start_game`), the token it gives working on the company-facing `leader` function (login), the refusals (anon, switch off) and
# that the switch is put back. Play money only.
#
#   scripts/staging/verify_leader_app.sh      (needs scripts/staging/db_push.sh --apply, scripts/staging/leader_setup.sh and scripts/staging/leader_sync_games.sh first)
set -uo pipefail
cd "$(dirname "$0")/../.."
. scripts/lib/supabase_login.sh
for c in curl jq openssl; do command -v "$c" >/dev/null || { echo "$c not found"; exit 2; }; done

ENV_FILE="${STAGING_ENV_FILE:-$HOME/sabalive-secrets/staging.env}"
LF="${LEADER_ENV_FILE:-$HOME/sabalive-secrets/leader-staging.env}"
[ -f "$ENV_FILE" ] && [ -f "$LF" ] || { echo "Missing $ENV_FILE or $LF. See docs/STAGING.md and docs/LEADER_GAMES.md."; exit 2; }
set -a; . "$ENV_FILE"; . "$LF"; set +a
: "${STAGING_URL:?}" "${STAGING_PUBLISHABLE_KEY:?}" "${STAGING_TEST_PASSWORD:?}" "${LEADER_API_KEY:?}" "${LEADER_BASE_URL:?}"
PROD=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE 'https://[a-z0-9]+\.supabase\.co')
[ "$STAGING_URL" != "$PROD" ] || { echo "STAGING_URL is the production address. Refusing."; exit 2; }
case "$LEADER_BASE_URL" in *"${PROD#https://}"*) echo "LEADER_BASE_URL is production. Refusing."; exit 2;; esac
WORKDIR="${SUPABASE_WORKDIR:-$HOME/.sabalive-staging-workdir}"
DOMAIN="staging.sabalive.test"

FAILED=0
pass() { printf '  PASS  %s\n' "$1"; }
fail() { printf '  FAIL  %s%s\n' "$1" "${2:+  <- $2}"; FAILED=$((FAILED + 1)); }
check() { if [ "$2" = "true" ]; then pass "$1"; else fail "$1" "${3:-}"; fi; }
md5() { printf %s "$1" | openssl md5 | awk '{print $NF}'; }
login() { curl -s -m 20 -X POST "$STAGING_URL/auth/v1/token?grant_type=password" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H 'Content-Type: application/json' -d "{\"email\":\"$1@$DOMAIN\",\"password\":\"$STAGING_TEST_PASSWORD\"}" | jq -r '.access_token // empty'; }
rest() { local tok="$1" method="$2" path="$3" body="${4:-}"; curl -s -m 30 -X "$method" "$STAGING_URL/rest/v1/$path" -H "apikey: $STAGING_PUBLISHABLE_KEY" ${tok:+-H "Authorization: Bearer $tok"} -H 'Content-Type: application/json' ${body:+-d "$body"}; }
sql() { supabase --workdir "$WORKDIR" db query --linked -o json "$1" 2>/dev/null | sed -n '/^{/,/^}/p' | jq -c '.rows[0] // {}'; }
leader_login() { # uid token
  local sign; sign=$(md5 "9${1}${2}0${LEADER_API_KEY}")
  curl -s -m 30 -X POST "$LEADER_BASE_URL/login" -H 'Content-Type: application/json' -d "{\"gameId\":\"9\",\"uid\":\"$1\",\"token\":\"$2\",\"roomId\":\"0\",\"sign\":\"$sign\"}"
}

echo "Leader app-side check on STAGING ($STAGING_URL)  $(date -u +%Y-%m-%d\ %H:%M:%S) UTC"
PLAYER=$(login user6)
[ -n "$PLAYER" ] && pass "signed in as the fake player user6" || { fail "sign in as the fake player"; exit 1; }
ON=$(sql "select (feature_flags -> 'leader_games_enabled')::text as v from public.app_config where id" | jq -r '.v')
restore() { [ "$ON" = "true" ] && sql "update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{\"leader_games_enabled\": true}'::jsonb where id" >/dev/null; }
trap restore EXIT
[ "$ON" = "true" ] || { fail "the Leader switch is on in staging (run scripts/staging/leader_setup.sh)"; exit 1; }

# the list the app reads
LIST=$(rest "$PLAYER" GET "leader_games?select=id,provider_game_id,name,hd_url,full_url,half_url&status=eq.1&hidden=eq.false&order=sort_order.asc,id.asc")
check "the player reads the list (8 games, ids from 2,000,000)" "$(echo "$LIST" | jq -r 'length == 8 and (map(.id) | min >= 2000000)')" "$(echo "$LIST" | head -c 160)"
check "every address is https on a company domain" "$(echo "$LIST" | jq -r 'all(.[]; ([.hd_url, .full_url, .half_url] | map(select(. != null)) | length > 0 and all(.[]; test("^https://([a-z0-9-]+\\.)*(leadercc\\.com|quantum-nexus\\.net|cloudfront\\.net)/"))))')"
check "no one signed in reads nothing" "$(rest "" GET "leader_games?select=id" | jq -r 'if type == "array" then length == 0 else true end')"
check "a player cannot write the list" "$(rest "$PLAYER" POST leader_games '{"provider_game_id":"666","name":"x","hd_url":"https://x.leadercc.com/a"}' | jq -r 'type == "object" and (.code // "") != ""')"

# the launch
L=$(rest "$PLAYER" POST rpc/leader_start_game '{}')
check "leader_start_game: ok, a token and a game uid" "$(echo "$L" | jq -r '.ok == true and (.token | length >= 60) and ((.uid | tonumber) >= 10001)')" "$(echo "$L" | jq -c 'del(.token)' | head -c 160)"
TOKEN=$(echo "$L" | jq -r '.token // empty'); UID_=$(echo "$L" | jq -r '.uid // empty')
R=$(leader_login "$UID_" "$TOKEN")
check "the company's login accepts that token: errorCode 0, name, https avatar, coins" "$(echo "$R" | jq -r '.errorCode == 0 and (.data.nickname | length > 0) and (.data.avatar | startswith("https://")) and (.data.coin | type == "number")')" "$(echo "$R" | jq -c 'del(.data.avatar)' | head -c 200)"
check "the same uid with a wrong token is 10001" "$(leader_login "$UID_" "not-a-token" | jq -r '.errorCode == 10001')"
check "a second launch gives the same uid and another token" "$(rest "$PLAYER" POST rpc/leader_start_game '{}' | jq -r --arg u "$UID_" --arg t "$TOKEN" '.ok == true and .uid == $u and .token != $t')"
check "anon cannot launch" "$(rest "" POST rpc/leader_start_game '{}' | jq -r '(.code // "") != "" or .ok == false')"

# the switch
sql "update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{\"leader_games_enabled\": false}'::jsonb where id" >/dev/null
check "with the Leader switch off the launch is refused" "$(rest "$PLAYER" POST rpc/leader_start_game '{}' | jq -r '.ok == false')"
restore
check "…and with it back on the launch works again" "$(rest "$PLAYER" POST rpc/leader_start_game '{}' | jq -r '.ok == true')"

echo
[ "$FAILED" -eq 0 ] && echo "ALL PASSED" || { echo "$FAILED FAILED"; exit 1; }
