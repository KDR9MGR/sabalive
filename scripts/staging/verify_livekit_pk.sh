#!/usr/bin/env bash
# Checks PK battles on MS cloud (the hosted LiveKit server) on STAGING with real requests as fake accounts (never production, never real people):
# two fake hosts each open an audio room on 'livekit', invite / accept / begin a battle through the real functions, and then the tokens the `livekit-token` function gives for the
# battle's shared room "pk-<battleId>" are checked: the two hosts may publish, a seat guest of either room may publish, a stranger and a plain viewer may not, and the MS cloud
# server itself accepts the tokens. When the battle is over nobody may publish there. Creates two test rooms and one battle and removes / ends them again.
#
#   scripts/staging/verify_livekit_pk.sh
#
# Reads ~/sabalive-secrets/staging.env (STAGING_URL, STAGING_PUBLISHABLE_KEY, STAGING_TEST_PASSWORD). Prints PASS / FAIL per step; nothing secret is printed.
# This proves the SERVER side of PK on MS cloud (who may publish into the battle room). It does not prove the phones' hand-over between rooms: that needs two phones.
set -uo pipefail
cd "$(dirname "$0")/../.."
command -v curl >/dev/null || { echo "curl not found"; exit 2; }
command -v jq >/dev/null || { echo "jq not found (brew install jq)"; exit 2; }

ENV_FILE="${STAGING_ENV_FILE:-$HOME/sabalive-secrets/staging.env}"
[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE. See docs/STAGING.md."; exit 2; }
set -a; . "$ENV_FILE"; set +a
: "${STAGING_URL:?}" "${STAGING_PUBLISHABLE_KEY:?}" "${STAGING_TEST_PASSWORD:?}"
PROD=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE 'https://[a-z0-9]+\.supabase\.co')
[ "$STAGING_URL" != "$PROD" ] || { echo "STAGING_URL is the production address. Refusing."; exit 2; }
DOMAIN="staging.sabalive.test"
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

FAILED=0
pass() { printf '  PASS  %s\n' "$1"; }
fail() { printf '  FAIL  %s%s\n' "$1" "${2:+  <- $2}"; FAILED=$((FAILED + 1)); }
check() { if [ "$2" = "true" ]; then pass "$1"; else fail "$1" "${3:-}"; fi; }

login() { curl -s -m 20 -X POST "$STAGING_URL/auth/v1/token?grant_type=password" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H 'Content-Type: application/json' -d "{\"email\":\"$1@$DOMAIN\",\"password\":\"$STAGING_TEST_PASSWORD\"}" | jq -r '.access_token // empty'; }
uid_of() { curl -s -m 20 "$STAGING_URL/auth/v1/user" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $1" | jq -r '.id'; }
rest() { local tok="$1" method="$2" path="$3" body="${4:-}"; curl -s -m 30 -X "$method" "$STAGING_URL/rest/v1/$path" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' -H 'Prefer: return=representation' ${body:+-d "$body"}; }
rpc() { local tok="$1" fn="$2" body="$3"; curl -s -m 30 -X POST "$STAGING_URL/rest/v1/rpc/$fn" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' -d "$body"; }
token() { local tok="$1" room="$2" role="$3"; curl -s -m 30 -o "$TMP" -w '%{http_code}' -X POST "$STAGING_URL/functions/v1/livekit-token" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' -d "{\"channelName\":\"$room\",\"role\":\"$role\"}"; }
grant_of() { jq -r '.token | split(".")[1] | gsub("-";"+") | gsub("_";"/") | . + ("=" * ((4 - (length % 4)) % 4)) | @base64d | fromjson | .video | "\(.room)|\(.canPublish)|\(.canSubscribe)|\(.hidden // false)"' "$TMP" 2>/dev/null; }

echo "MS cloud PK check on STAGING ($STAGING_URL)  $(date -u +%Y-%m-%d\ %H:%M:%S) UTC"
H1=$(login host1); H2=$(login host2); U1=$(login user1); U2=$(login user2)
for who in "$H1:host1" "$H2:host2" "$U1:user1" "$U2:user2"; do
  [ -n "${who%%:*}" ] && pass "signed in as the fake ${who##*:}" || { fail "sign in as the fake ${who##*:}"; echo "RESULT: $FAILED FAILED"; exit 1; }
done
H1_ID=$(uid_of "$H1"); H2_ID=$(uid_of "$H2")

mkroom() { rest "$1" POST live_streams "{\"host_id\":\"$2\",\"title\":\"$3\",\"category\":\"Chatting\",\"mode\":\"audio\",\"seat_count\":8,\"rtc_provider\":\"livekit\"}" | jq -r 'if type=="array" then .[0].id else empty end'; }
A=$(mkroom "$H1" "$H1_ID" "zz-verify pk A"); B=$(mkroom "$H2" "$H2_ID" "zz-verify pk B")
check "both hosts opened an audio room on livekit" "$([ -n "$A" ] && [ -n "$B" ] && echo true || echo false)" "A=$A B=$B"
[ -n "$A" ] && [ -n "$B" ] || { echo "RESULT: $FAILED FAILED"; exit 1; }

cleanup() {
  rpc "$H1" cancel_pk_battle "{\"p_battle_id\":\"${BID:-00000000-0000-0000-0000-000000000000}\"}" >/dev/null 2>&1
  for pair in "$H1:$A" "$H2:$B"; do rest "${pair%%:*}" PATCH "live_streams?id=eq.${pair##*:}" '{"status":"ended"}' >/dev/null; rest "${pair%%:*}" DELETE "live_streams?id=eq.${pair##*:}" >/dev/null; done
}

# a battle through the real functions: both hosts say they can answer, host1 invites host2's room, host2 accepts, the battle begins
rpc "$H1" pk_set_ready "{\"p_stream_id\":\"$A\",\"p_ready\":true}" >/dev/null; rpc "$H2" pk_set_ready "{\"p_stream_id\":\"$B\",\"p_ready\":true}" >/dev/null
R=$(rpc "$H1" pk_invite_v2 "{\"p_my_stream_id\":\"$A\",\"p_target_stream_id\":\"$B\",\"p_duration_seconds\":300}")
BID=$(echo "$R" | jq -r '.id // empty')
check "host1 invited host2's room (an invited battle, made by the PK layer)" "$([ -n "$BID" ] && echo true || echo false)" "$(echo "$R" | head -c 200)"
[ -n "$BID" ] || { cleanup; echo "RESULT: $FAILED FAILED"; exit 1; }
R=$(rpc "$H2" respond_to_pk_invite "{\"p_battle_id\":\"$BID\",\"p_accept\":true}")
check "host2 accepted" "$([ "$(echo "$R" | jq -r '.status // empty')" = "accepted" ] && echo true || echo false)" "$(echo "$R" | head -c 200)"
R=$(rpc "$H1" pk_begin_v2 "{\"p_battle_id\":\"$BID\"}")
ST=$(rest "$H1" GET "pk_battles?select=status,source&id=eq.$BID")
check "the battle is live and has a source (so seat guests may publish too)" "$([ "$(echo "$ST" | jq -r '.[0].status')" = "live" ] && [ "$(echo "$ST" | jq -r '.[0].source')" != "null" ] && echo true || echo false)" "$(echo "$ST" | head -c 200) / begin: $(echo "$R" | head -c 150)"

ROOM="pk-$BID"
# the two hosts
for pair in "$H1:host1" "$H2:host2"; do
  CODE=$(token "${pair%%:*}" "$ROOM" publisher); G=$(grant_of)
  check "${pair##*:} gets a publisher token for the battle room, for that room, may publish and subscribe" "$([ "$CODE" = "200" ] && [ "$G" = "$ROOM|true|true|false" ] && echo true || echo false)" "HTTP $CODE $G $(head -c 150 "$TMP")"
done
HTOKEN=$(jq -r '.token' "$TMP"); LKURL=$(jq -r '.url' "$TMP" | sed 's#^wss:#https:#; s#/$##')
V=$(curl -s -m 20 "$LKURL/rtc/validate?access_token=$HTOKEN")
check "the MS cloud server accepts a host's token for the battle room" "$([ "$V" = "success" ] && echo true || echo false)" "$V"

# a stranger and a plain viewer
CODE=$(token "$U2" "$ROOM" publisher)
check "a stranger (not a host, no seat) is refused a publisher token for the battle room (403)" "$([ "$CODE" = "403" ] && echo true || echo false)" "HTTP $CODE $(head -c 150 "$TMP")"
CODE=$(token "$U1" "$ROOM" subscriber); G=$(grant_of)
check "a viewer gets a subscriber token for the battle room that may NOT publish" "$([ "$CODE" = "200" ] && [ "$G" = "$ROOM|false|true|false" ] && echo true || echo false)" "HTTP $CODE $G"

# a seat guest of room A keeps talking in the battle room
rpc "$U1" claim_seat "{\"p_stream_id\":\"$A\",\"p_seat\":3}" >/dev/null
CODE=$(token "$U1" "$ROOM" publisher); G=$(grant_of)
check "a guest sitting on a seat of room A gets a publisher token for the battle room" "$([ "$CODE" = "200" ] && [ "$G" = "$ROOM|true|true|false" ] && echo true || echo false)" "HTTP $CODE $G $(head -c 150 "$TMP")"
V=$(curl -s -m 20 "$LKURL/rtc/validate?access_token=$(jq -r '.token' "$TMP")")
check "the MS cloud server accepts the seat guest's token" "$([ "$V" = "success" ] && echo true || echo false)" "$V"
rpc "$U1" release_seat "{\"p_stream_id\":\"$A\"}" >/dev/null
CODE=$(token "$U1" "$ROOM" publisher)
check "after giving the seat up the guest is refused again (403)" "$([ "$CODE" = "403" ] && echo true || echo false)" "HTTP $CODE"

# the battle is over: nobody may publish into its room any more
rpc "$H1" pk_give_up_v2 "{\"p_battle_id\":\"$BID\"}" >/dev/null
CODE=$(token "$H1" "$ROOM" publisher)
check "once the battle is over even a host is refused a publisher token for its room (403)" "$([ "$CODE" = "403" ] && echo true || echo false)" "HTTP $CODE"

cleanup
# a room that a battle pointed at cannot be deleted (the finished battle row keeps it), so it stays as an ENDED test row: that is fine, a live one is not
LEFT=$(rest "$H1" GET "live_streams?select=id&title=like.zz-verify%20pk%25&status=neq.ended" | jq -r 'if type=="array" then length else "?" end')
check "nothing is left running (both test rooms are ended; the battle is finished)" "$([ "$LEFT" = "0" ] && [ "$(rest "$H1" GET "pk_battles?select=status&id=eq.$BID" | jq -r '.[0].status')" = "finished" ] && echo true || echo false)" "still running: $LEFT"

echo
if [ "$FAILED" -eq 0 ]; then echo "RESULT: ALL PASSED"; else echo "RESULT: $FAILED FAILED"; exit 1; fi
