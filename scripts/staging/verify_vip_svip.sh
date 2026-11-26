#!/usr/bin/env bash
# Checks the VIP tier and "an item added to a product reaches its owners" (migration 20261116110000) on STAGING through the same REST calls the panel and the app make, signed in as the
# fake Master and a fake user (never production, never real people). It creates ONE test SVIP product (1 coin), buys it as the fake user, adds a vehicle picture to it and checks the owner
# has it on, reads the products the way the app does (with the tier), and then removes everything it made.
#
#   scripts/staging/verify_vip_svip.sh      (needs the migration on staging first: scripts/staging/db_push.sh --apply)
set -uo pipefail
cd "$(dirname "$0")/../.."
. scripts/lib/supabase_login.sh
command -v curl >/dev/null || { echo "curl not found"; exit 2; }
command -v jq >/dev/null || { echo "jq not found (brew install jq)"; exit 2; }

ENV_FILE="${STAGING_ENV_FILE:-$HOME/sabalive-secrets/staging.env}"
[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE. See docs/STAGING.md."; exit 2; }
set -a; . "$ENV_FILE"; set +a
: "${STAGING_URL:?}" "${STAGING_PUBLISHABLE_KEY:?}" "${STAGING_TEST_PASSWORD:?}"
PROD=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE 'https://[a-z0-9]+\.supabase\.co')
[ "$STAGING_URL" != "$PROD" ] || { echo "STAGING_URL is the production address. Refusing."; exit 2; }
WORKDIR="${SUPABASE_WORKDIR:-$HOME/.sabalive-staging-workdir}"
DOMAIN="staging.sabalive.test"

FAILED=0
pass() { printf '  PASS  %s\n' "$1"; }
fail() { printf '  FAIL  %s%s\n' "$1" "${2:+  <- $2}"; FAILED=$((FAILED + 1)); }
check() { if [ "$2" = "true" ]; then pass "$1"; else fail "$1" "${3:-}"; fi; }
login() { curl -s -m 20 -X POST "$STAGING_URL/auth/v1/token?grant_type=password" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H 'Content-Type: application/json' -d "{\"email\":\"$1@$DOMAIN\",\"password\":\"$STAGING_TEST_PASSWORD\"}" | jq -r '.access_token // empty'; }
uid() { curl -s -m 20 "$STAGING_URL/auth/v1/user" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $1" | jq -r '.id'; }
api() { local tok="$1" method="$2" path="$3" body="${4:-}"; curl -s -m 30 -X "$method" "$STAGING_URL/rest/v1/$path" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' -H 'Prefer: return=representation' ${body:+-d "$body"}; }
sql() { supabase --workdir "$WORKDIR" db query --linked -o json "$1" 2>/dev/null | sed -n '/^{/,/^}/p' | jq -c '.rows[0] // {}'; }

echo "VIP tier / owner items check on STAGING ($STAGING_URL)  $(date -u +%Y-%m-%d\ %H:%M:%S) UTC"
MASTER=$(login master); USER=$(login user3)
[ -n "$MASTER" ] && pass "signed in as the fake Master" || { fail "sign in as the fake Master"; exit 1; }
[ -n "$USER" ] && pass "signed in as a fake user" || { fail "sign in as a fake user"; exit 1; }
USER_ID=$(uid "$USER")
PIC="$STAGING_URL/storage/v1/object/public/gift-assets/vip/zz-svip"

PID=""
cleanup() {
  [ -n "$PID" ] && api "$MASTER" POST rpc/admin_delete_vip_product "{\"p_id\":\"$PID\"}" >/dev/null
  # the test items and what they gave (staging only): by the name the checks gave them
  sql "delete from public.user_items where item_id in (select id from public.store_items where status = 'vip_only' and name like 'VIP · zz-verify svip%'); delete from public.store_items where status = 'vip_only' and name like 'VIP · zz-verify svip%'; select 1 as done" >/dev/null
}
trap cleanup EXIT

B1=$(jq -nc --arg p "$PIC" '[{kind:"entry_effect",image_url:($p+"-walk.png"),use_picture:true},{kind:"join_entry_effect",image_url:($p+"-old.png"),use_picture:true},{kind:"comment_box"}]')
PID=$(api "$MASTER" POST rpc/admin_save_vip_product_v2 "$(jq -nc --argjson b "$B1" '{p_id:null,p_name:"zz-verify svip",p_tagline:"staging check",p_badge_url:null,p_price:1,p_days:30,p_status:"active",p_sort:99,p_benefits:$b,p_tier:"svip"}')" | jq -r 'if type=="string" then . else empty end')
check "the Master saved an SVIP product through admin_save_vip_product_v2" "$([ -n "$PID" ] && echo true || echo false)"
[ -n "$PID" ] || { echo "RESULT: $FAILED FAILED (is the migration on staging?)"; exit 1; }

R=$(api "$MASTER" GET "vip_products?select=id,tier,vip_product_benefits(kind,link_item_id,store_items(status,category))&id=eq.$PID")
check "it is an SVIP, with two benefits (the removed Join Entry Effect was dropped) and the entry effect is a vip_only item" \
  "$(echo "$R" | jq -r '.[0].tier == "svip" and (.[0].vip_product_benefits | length) == 2 and ([.[0].vip_product_benefits[] | select(.kind=="entry_effect")][0].store_items | .status == "vip_only" and .category == "entry_effect")')" "$R"

R=$(api "$USER" GET "vip_products?select=id,tier&id=eq.$PID")
check "the app's read (as a plain user, with the tier column) sees it as an SVIP" "$(echo "$R" | jq -r '.[0].tier == "svip"')" "$R"

api "$USER" POST rpc/purchase_vip_product "{\"p_product_id\":\"$PID\"}" >/dev/null
R=$(api "$USER" GET "user_items?select=equipped,store_items(category,status)&profile_id=eq.$USER_ID&store_items.status=eq.vip_only")
check "the buyer has the entry effect, put on" "$(echo "$R" | jq -r '[.[] | select(.store_items != null and .store_items.category=="entry_effect" and .equipped)] | length == 1')" "$R"

# the Master adds a vehicle picture to the product the user already owns
B2=$(jq -nc --arg p "$PIC" --argjson cur "$(api "$MASTER" GET "vip_product_benefits?select=kind,link_item_id&product_id=eq.$PID&kind=eq.entry_effect")" '[{kind:"entry_effect",image_url:($p+"-walk.png"),use_picture:true,link_item_id:$cur[0].link_item_id},{kind:"vehicle",image_url:($p+"-car.png"),use_picture:true},{kind:"comment_box"}]')
api "$MASTER" POST rpc/admin_save_vip_product_v2 "$(jq -nc --arg id "$PID" --argjson b "$B2" '{p_id:$id,p_name:"zz-verify svip",p_tagline:"staging check",p_badge_url:null,p_price:1,p_days:30,p_status:"active",p_sort:99,p_benefits:$b,p_tier:"svip"}')" >/dev/null
R=$(api "$USER" GET "user_items?select=equipped,expires_at,store_items(category,status)&profile_id=eq.$USER_ID&store_items.status=eq.vip_only")
check "the vehicle added AFTER the purchase reached the owner and is on" "$(echo "$R" | jq -r '[.[] | select(.store_items != null and .store_items.category=="vehicle" and .equipped)] | length == 1')" "$R"
check "the entry effect they already had is still there, not duplicated" "$(echo "$R" | jq -r '[.[] | select(.store_items != null and .store_items.category=="entry_effect")] | length == 1')" "$R"

OLD=$(api "$MASTER" POST rpc/admin_save_vip_product '{"p_id":null,"p_name":"zz-verify old save","p_tagline":null,"p_badge_url":null,"p_price":1,"p_days":1,"p_status":"inactive","p_sort":99,"p_benefits":[]}' | jq -r 'if type=="string" then . else empty end')
check "the OLD save (the panel that is live today) still works and makes a VIP" "$([ -n "$OLD" ] && [ "$(api "$MASTER" GET "vip_products?select=tier&id=eq.$OLD" | jq -r '.[0].tier')" = vip ] && echo true || echo false)"
[ -n "$OLD" ] && api "$MASTER" POST rpc/admin_delete_vip_product "{\"p_id\":\"$OLD\"}" >/dev/null

echo
if [ "$FAILED" -eq 0 ]; then echo "RESULT: ALL PASSED"; else echo "RESULT: $FAILED FAILED"; exit 1; fi
