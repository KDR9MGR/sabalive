#!/usr/bin/env bash
# Calls the `leader` function on STAGING (never production) the way the game company's servers will: signed requests with the key from ~/sabalive-secrets/leader-staging.env
# (made by scripts/staging/leader_setup.sh). PASS / FAIL per step. It plays with the staging test player's coins (play money): the bets and wins net out, and every order id is new.
set -uo pipefail
cd "$(dirname "$0")/../.."
command -v curl >/dev/null || { echo "curl not found"; exit 2; }
command -v jq >/dev/null || { echo "jq not found (brew install jq)"; exit 2; }
command -v openssl >/dev/null || { echo "openssl not found"; exit 2; }
LF="${LEADER_ENV_FILE:-$HOME/sabalive-secrets/leader-staging.env}"
[ -f "$LF" ] || { echo "Missing $LF: run scripts/staging/leader_setup.sh first."; exit 2; }
set -a; . "$LF"; set +a
: "${LEADER_API_KEY:?}" "${LEADER_TEST_TOKEN:?}" "${LEADER_TEST_UID:?}" "${LEADER_BASE_URL:?}"
PROD=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
case "$LEADER_BASE_URL" in *"$PROD"*) echo "That is the production address. Refusing."; exit 2;; esac

GAME="9001"; ROUND="r$(date +%s)"; STAMP="v$(date +%s)"
md5() { printf %s "$1" | openssl md5 | awk '{print $NF}'; }
post() { curl -s -m 30 -X POST "$LEADER_BASE_URL/$1" -H 'Content-Type: application/json' -d "$2"; }
FAILED=0
check() { # name, got, want
  if [ "$2" = "$3" ]; then printf '  PASS  %s\n' "$1"; else printf '  FAIL  %s  (got %s, wanted %s)\n' "$1" "$2" "$3"; FAILED=$((FAILED + 1)); fi
}
login() { # token sign-override
  local tok="${1:-$LEADER_TEST_TOKEN}" sign; sign="${2:-$(md5 "$GAME$LEADER_TEST_UID$tok${LEADER_ROOM:-}$LEADER_API_KEY")}"
  post login "{\"gameId\":\"$GAME\",\"uid\":\"$LEADER_TEST_UID\",\"token\":\"$tok\",\"roomId\":\"${LEADER_ROOM:-}\",\"sign\":\"$sign\"}"
}
coin() { # order type amount reward [token]
  local o="$1" t="$2" c="$3" rw="$4" tok="${5:-$LEADER_TEST_TOKEN}" sign
  sign=$(md5 "$o$GAME$ROUND$LEADER_TEST_UID$c$t$rw$tok${LEADER_ROOM:-}$LEADER_API_KEY")
  post update_coin "{\"orderId\":\"$o\",\"gameId\":\"$GAME\",\"roundId\":\"$ROUND\",\"uid\":\"$LEADER_TEST_UID\",\"coin\":$c,\"type\":$t,\"rewardType\":$rw,\"token\":\"$tok\",\"winId\":\"\",\"roomId\":\"${LEADER_ROOM:-}\",\"sign\":\"$sign\"}"
}
supply() { # order amount
  local o="$1" c="$2" sign; sign=$(md5 "$o$GAME$ROUND$LEADER_TEST_UID${c}2${LEADER_ROOM:-}$LEADER_API_KEY")
  post supply_order "{\"orderId\":\"$o\",\"gameId\":\"$GAME\",\"roundId\":\"$ROUND\",\"uid\":\"$LEADER_TEST_UID\",\"coin\":$c,\"rewardType\":2,\"winId\":\"\",\"roomId\":\"${LEADER_ROOM:-}\",\"sign\":\"$sign\"}"
}

echo "Leader API check on STAGING  $LEADER_BASE_URL  $(date -u +%Y-%m-%d\ %H:%M:%S) UTC"
R=$(login); check "login: errorCode 0" "$(echo "$R" | jq -r .errorCode)" 0
check "login: uid, nickname, https avatar or empty, numeric coin" "$(echo "$R" | jq -r '(.data.uid == "'"$LEADER_TEST_UID"'") and (.data.nickname|length>0) and (.data.coin|type=="number")')" true
C0=$(echo "$R" | jq -r '.data.coin')
check "login with a wrong signature is 10004" "$(login "" "00000000000000000000000000000000" | jq -r .errorCode)" 10004
check "login with a wrong token is 10001" "$(login "not-a-token" | jq -r .errorCode)" 10001
check "a request with a missing field is 4005" "$(post login "{\"gameId\":\"$GAME\",\"uid\":\"$LEADER_TEST_UID\"}" | jq -r .errorCode)" 4005
check "an unknown route is refused" "$(curl -s -o /dev/null -w '%{http_code}' -X POST "$LEADER_BASE_URL/nope" -H 'Content-Type: application/json' -d '{}')" 404
check "GET is refused" "$(curl -s -o /dev/null -w '%{http_code}' "$LEADER_BASE_URL/login")" 405

R=$(coin "$STAMP-bet" 1 100 2); check "update_coin: a bet of 100 is accepted" "$(echo "$R" | jq -r .errorCode)" 0
check "the bet took 100 coins" "$(echo "$R" | jq -r '.data.coin')" "$((C0 - 100))"
R=$(coin "$STAMP-bet" 1 100 2); check "the same orderId again is 10003" "$(echo "$R" | jq -r .errorCode)" 10003
check "…and takes nothing more" "$(login | jq -r '.data.coin')" "$((C0 - 100))"
R=$(coin "$STAMP-win" 2 250 2); check "update_coin: a win of 250 after the bet is accepted" "$(echo "$R" | jq -r .errorCode)" 0
check "the win paid 250" "$(echo "$R" | jq -r '.data.coin')" "$((C0 + 150))"
check "a wrong signature on update_coin is 10004 and moves nothing" "$(post update_coin "{\"orderId\":\"$STAMP-forge\",\"gameId\":\"$GAME\",\"roundId\":\"$ROUND\",\"uid\":\"$LEADER_TEST_UID\",\"coin\":5,\"type\":2,\"rewardType\":2,\"token\":\"$LEADER_TEST_TOKEN\",\"winId\":\"\",\"sign\":\"deadbeefdeadbeefdeadbeefdeadbeef\"}" | jq -r .errorCode)" 10004
check "update_coin with a wrong token is 10001" "$(coin "$STAMP-badtok" 1 5 2 "not-a-token" | jq -r .errorCode)" 10001
check "a reward of another kind (rewardType 3) is refused 4005" "$(coin "$STAMP-reward" 2 10 3 | jq -r .errorCode)" 4005
check "a win with no bet on that game is refused 10002" "$(GAME_SAVE=$GAME; GAME=9002; coin "$STAMP-nobet" 2 10 2 | jq -r .errorCode)" 10002
check "a bet far above the limit is refused (not 0)" "$(coin "$STAMP-huge" 1 999999999 2 | jq -r '.errorCode != 0')" true
check "none of those refusals moved coins" "$(login | jq -r '.data.coin')" "$((C0 + 150))"

R=$(supply "$STAMP-sup" 777); check "supply_order is accepted (logged only)" "$(echo "$R" | jq -r .errorCode)" 0
check "supply_order moved no coins" "$(echo "$R" | jq -r '.data.coin')" "$((C0 + 150))"
check "the same supply order again is 10003" "$(supply "$STAMP-sup" 777 | jq -r .errorCode)" 10003

echo
if [ "$FAILED" -eq 0 ]; then echo "RESULT: ALL PASSED"; else echo "RESULT: $FAILED FAILED"; exit 1; fi
