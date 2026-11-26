#!/usr/bin/env bash
# Checks the VIP perks (migration 20261111100000_vip_xp_boost, and what the app reads for the bubble / card / coloured name / hidden flag) on STAGING through the real calls the app and
# panel make, as the fake Master and the fake users (never production, never real people).
# It makes ONE test product (1 coin, the five working benefits), user1 buys it, then real gifts through send_gift_v2 in a throw-away room prove the XP: a VIP's gift gives DOUBLE Wealth
# XP, a gift TO a VIP gives DOUBLE Charm XP, and two ordinary people get exactly the coins. Then it cleans up (room, product).
#
#   scripts/staging/verify_vip_xp_boost.sh
#
# Reads ~/sabalive-secrets/staging.env. The coins and XP are staging play money.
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

FAILED=0
pass() { printf '  PASS  %s\n' "$1"; }
fail() { printf '  FAIL  %s%s\n' "$1" "${2:+  <- $2}"; FAILED=$((FAILED + 1)); }
check() { if [ "$2" = "true" ]; then pass "$1"; else fail "$1" "${3:-}"; fi; }
login() { curl -s -m 20 -X POST "$STAGING_URL/auth/v1/token?grant_type=password" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H 'Content-Type: application/json' -d "{\"email\":\"$1@$DOMAIN\",\"password\":\"$STAGING_TEST_PASSWORD\"}" | jq -r '.access_token // empty'; }
uid_of() { curl -s -m 20 "$STAGING_URL/auth/v1/user" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $1" | jq -r '.id'; }
api() { local tok="$1" method="$2" path="$3" body="${4:-}"; curl -s -m 30 -X "$method" "$STAGING_URL/rest/v1/$path" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' -H 'Prefer: return=representation' ${body:+-d "$body"}; }
xp() { api "$1" GET "profiles?select=wealth_xp,charm_xp&id=eq.$2" | jq -r '.[0] | "\(.wealth_xp) \(.charm_xp)"'; }   # token id -> "wealth charm"

echo "VIP perks / XP check on STAGING ($STAGING_URL)  $(date -u +%Y-%m-%d\ %H:%M:%S) UTC"
MASTER=$(login master); HOST=$(login host1); VIP=$(login user1); PLAIN=$(login user2)
for who in MASTER HOST VIP PLAIN; do [ -n "${!who}" ] && pass "signed in as the fake $who" || { fail "sign in as the fake $who"; exit 1; }; done
HOST_ID=$(uid_of "$HOST"); VIP_ID=$(uid_of "$VIP"); PLAIN_ID=$(uid_of "$PLAIN")

# 0. the migration is there: the multiplier function exists but app users can not call it
R=$(curl -s -m 20 -X POST "$STAGING_URL/rest/v1/rpc/vip_xp_multiplier" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $VIP" -H 'Content-Type: application/json' -d "{\"p_profile\":\"$VIP_ID\"}")
check "the multiplier function is not callable by an app user (permission denied, not 'does not exist')" "$(echo "$R" | jq -r '((.message // "") | test("permission denied"))')" "$R"

# 1. a product with the five working benefits
BENEFITS='[{"kind":"comment_box"},{"kind":"short_profile_decoration"},{"kind":"colourful_user_name"},{"kind":"hide_country"},{"kind":"high_speed_upgrade"}]'
PID=$(api "$MASTER" POST rpc/admin_save_vip_product "$(jq -nc --argjson b "$BENEFITS" '{p_id:null,p_name:"zz-verify perks VIP",p_tagline:"staging check",p_badge_url:null,p_price:1,p_days:30,p_status:"active",p_sort:999,p_benefits:$b}')" | jq -r 'if type=="string" then . else empty end')
check "the Master created the test product" "$([ -n "$PID" ] && echo true || echo false)"
[ -n "$PID" ] || { echo "RESULT: $FAILED FAILED"; exit 1; }
cleanup() { api "$MASTER" POST rpc/admin_delete_vip_product "{\"p_id\":\"$PID\"}" >/dev/null; [ -n "${SID:-}" ] && { api "$HOST" PATCH "live_streams?id=eq.$SID" '{"status":"ended"}' >/dev/null; api "$HOST" DELETE "live_streams?id=eq.$SID" >/dev/null; }; }
trap cleanup EXIT

# 2. before buying: no perks for user1 as another person sees them
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
perks() { api "$PLAIN" GET "user_vip?select=profile_id,expires_at,vip_products!inner(price_coins,vip_product_benefits(kind,image_url))&profile_id=in.($VIP_ID)&expires_at=gt.$NOW"; }
R=$(perks); check "before buying, user1 has no VIP perks (the app's own read, as another person)" "$(echo "$R" | jq -r 'length == 0')" "$R"

# 3. buy it, then another person reads the perks exactly as the app does
R=$(api "$VIP" POST rpc/purchase_vip_product "{\"p_product_id\":\"$PID\"}")
check "user1 bought it" "$(echo "$R" | jq -r --arg p "$PID" '.product_id == $p')" "$R"
R=$(perks)
check "another person reads all five perks of user1 (bubble, profile card, coloured name, hidden country, XP boost)" \
  "$(echo "$R" | jq -r '[.[].vip_products.vip_product_benefits[].kind] | (index("comment_box") != null and index("short_profile_decoration") != null and index("colourful_user_name") != null and index("hide_country") != null and index("high_speed_upgrade") != null)')" "$R"

# 4. real gifts in a throw-away room: the cheapest gift, one unit
GIFT=$(api "$VIP" GET "gifts?select=id,price_coins&price_coins=gt.0&order=price_coins.asc&limit=1")
GID=$(echo "$GIFT" | jq -r '.[0].id // empty'); C=$(echo "$GIFT" | jq -r '.[0].price_coins // empty')
[ -n "$GID" ] && [ -n "$C" ] || { fail "staging has no gift to send"; exit 1; }
R=$(api "$HOST" POST live_streams "{\"host_id\":\"$HOST_ID\",\"title\":\"zz-verify vip xp\",\"category\":\"Chatting\",\"mode\":\"audio\",\"seat_count\":8}")
SID=$(echo "$R" | jq -r 'if type=="array" then .[0].id else empty end')
[ -n "$SID" ] || { fail "open a throw-away room" "$R"; exit 1; }
send() { curl -s -m 30 -X POST "$STAGING_URL/rest/v1/rpc/send_gift_v2" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $1" -H 'Content-Type: application/json' -d "{\"p_gift_id\":\"$GID\",\"p_receiver_id\":\"$2\",\"p_live_stream_id\":\"$SID\",\"p_quantity\":1}"; }

read -r VW VC <<<"$(xp "$VIP" "$VIP_ID")"; read -r PW PC <<<"$(xp "$PLAIN" "$PLAIN_ID")"; read -r HW HC <<<"$(xp "$HOST" "$HOST_ID")"
echo "  gift price: $C coin(s). Before: user1(VIP) wealth $VW charm $VC | user2 wealth $PW charm $PC | host1 wealth $HW charm $HC"

# 4a. the VIP sends to the host: the VIP's Wealth +2C, the host's Charm +C (the host has no VIP)
S=$(send "$VIP" "$HOST_ID"); sleep 1
read -r VW2 VC2 <<<"$(xp "$VIP" "$VIP_ID")"; read -r HW2 HC2 <<<"$(xp "$HOST" "$HOST_ID")"
check "the VIP sends a gift: their Wealth XP rises by DOUBLE ($((2*C)))" "$([ "$((VW2 - VW))" = "$((2*C))" ] && echo true || echo false)" "wealth $VW -> $VW2; send: $S"
check "the ordinary host who receives it gets exactly the coins ($C) as Charm XP" "$([ "$((HC2 - HC))" = "$C" ] && echo true || echo false)" "charm $HC -> $HC2"

# 4b. an ordinary person sends to the VIP: the VIP's Charm +2C, the sender's Wealth +C
S=$(send "$PLAIN" "$VIP_ID"); sleep 1
read -r VW3 VC3 <<<"$(xp "$VIP" "$VIP_ID")"; read -r PW2 PC2 <<<"$(xp "$PLAIN" "$PLAIN_ID")"
check "a gift TO the VIP gives them DOUBLE Charm XP ($((2*C)))" "$([ "$((VC3 - VC2))" = "$((2*C))" ] && echo true || echo false)" "charm $VC2 -> $VC3; send: $S"
check "the ordinary sender gets exactly the coins ($C) as Wealth XP" "$([ "$((PW2 - PW))" = "$C" ] && echo true || echo false)" "wealth $PW -> $PW2"

# 4c. two ordinary people: exactly the coins (the control)
S=$(send "$PLAIN" "$HOST_ID"); sleep 1
read -r PW3 PC3 <<<"$(xp "$PLAIN" "$PLAIN_ID")"; read -r HW3 HC3 <<<"$(xp "$HOST" "$HOST_ID")"
check "control: ordinary to ordinary is exactly the coins on both sides" "$([ "$((PW3 - PW2))" = "$C" ] && [ "$((HC3 - HC2))" = "$C" ] && echo true || echo false)" "wealth $PW2 -> $PW3, charm $HC2 -> $HC3; send: $S"

# 5. the product is deleted (user1's perks end with it), and the perks read is empty again
api "$MASTER" POST rpc/admin_delete_vip_product "{\"p_id\":\"$PID\"}" >/dev/null
R=$(perks); check "after the product is deleted user1 has no perks any more" "$(echo "$R" | jq -r 'length == 0')" "$R"
S=$(send "$VIP" "$HOST_ID"); sleep 1
read -r VW4 VC4 <<<"$(xp "$VIP" "$VIP_ID")"
check "and their next gift is plain again (Wealth +$C)" "$([ "$((VW4 - VW3))" = "$C" ] && echo true || echo false)" "wealth $VW3 -> $VW4; send: $S"

echo
if [ "$FAILED" -eq 0 ]; then echo "RESULT: ALL PASSED"; else echo "RESULT: $FAILED FAILED"; exit 1; fi
