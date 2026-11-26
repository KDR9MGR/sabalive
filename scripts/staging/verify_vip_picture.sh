#!/usr/bin/env bash
# Checks "a VIP benefit uses its OWN picture" (migration 20261114120000, Store item status 'vip_only') on STAGING through the same REST calls the panel and the app make, signed in as the
# fake Master, a fake host and a fake user (never production, never real people). It creates ONE test product (1 coin) whose frame / vehicle / join entry effect / room theme are made from
# pictures, buys it, joins a throw-away live, changes the frame picture, and then removes everything it made (the product, its items, the live).
#
#   scripts/staging/verify_vip_picture.sh
#
# Reads ~/sabalive-secrets/staging.env (STAGING_URL, STAGING_PUBLISHABLE_KEY, STAGING_TEST_PASSWORD). Prints PASS / FAIL per step; nothing secret is printed.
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

login() {   # name -> access token
  curl -s -m 20 -X POST "$STAGING_URL/auth/v1/token?grant_type=password" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H 'Content-Type: application/json' \
    -d "{\"email\":\"$1@$DOMAIN\",\"password\":\"$STAGING_TEST_PASSWORD\"}" | jq -r '.access_token // empty'
}
uid() { curl -s -m 20 "$STAGING_URL/auth/v1/user" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $1" | jq -r '.id'; }
api() {     # token method path [json body]   (the answer is the response body; a refusal is a JSON object with .message)
  local tok="$1" method="$2" path="$3" body="${4:-}"
  curl -s -m 30 -X "$method" "$STAGING_URL/rest/v1/$path" -H "apikey: $STAGING_PUBLISHABLE_KEY" -H "Authorization: Bearer $tok" \
    -H 'Content-Type: application/json' -H 'Prefer: return=representation' ${body:+-d "$body"}
}

echo "VIP picture items check on STAGING ($STAGING_URL)  $(date -u +%Y-%m-%d\ %H:%M:%S) UTC"
MASTER=$(login master); USER=$(login user1); HOST=$(login host1)
for who in "$MASTER:the fake Master" "$USER:a fake user" "$HOST:a fake host"; do
  [ -n "${who%%:*}" ] && pass "signed in as ${who#*:}" || { fail "sign in as ${who#*:}"; exit 1; }
done
USER_ID=$(uid "$USER"); HOST_ID=$(uid "$HOST")
PIC="$STAGING_URL/storage/v1/object/public/gift-assets/vip/zz-verify"
BENEFITS=$(jq -nc --arg p "$PIC" '[
  {kind:"avatar_frame",      image_url:($p + "-frame.png"), use_picture:true},
  {kind:"vehicle",           image_url:($p + "-car.png"),   use_picture:true},
  {kind:"join_entry_effect", image_url:($p + "-walk.png"),  use_picture:true, title:"zz walk-in"},
  {kind:"theme",             image_url:($p + "-room.png"),  use_picture:true},
  {kind:"comment_box"}]')

PID=""; SID=""; ITEMS=""
cleanup() {
  [ -n "$SID" ] && { api "$HOST" PATCH "live_streams?id=eq.$SID" '{"status":"ended"}' >/dev/null; api "$HOST" DELETE "live_streams?id=eq.$SID" >/dev/null; }
  [ -n "$PID" ] && api "$MASTER" POST rpc/admin_delete_vip_product "{\"p_id\":\"$PID\"}" >/dev/null
  [ -n "$ITEMS" ] && api "$MASTER" DELETE "store_items?id=in.($ITEMS)" >/dev/null
}
trap cleanup EXIT

# 1. the Master saves the product: the pictures become Store items
PID=$(api "$MASTER" POST rpc/admin_save_vip_product "$(jq -nc --argjson b "$BENEFITS" '{p_id:null,p_name:"zz-verify picture VIP",p_tagline:"staging check",p_badge_url:null,p_price:1,p_days:30,p_status:"active",p_sort:99,p_benefits:$b}')" | jq -r 'if type=="string" then . else empty end')
check "the Master saved a product whose frame / vehicle / join entry effect / theme use their own pictures" "$([ -n "$PID" ] && echo true || echo false)"
[ -n "$PID" ] || { echo "RESULT: $FAILED FAILED"; exit 1; }

# 2. the panel's list read, WITH the new item-status embed it relies on
R=$(api "$MASTER" GET "vip_products?select=id,vip_product_benefits(id,kind,title,image_url,link_item_id,sort_order,store_items(status))&id=eq.$PID")
check "the panel's list read (with store_items(status) embedded) shows four linked benefits that are vip_only items" \
  "$(echo "$R" | jq -r '(.[0].vip_product_benefits | map(select(.link_item_id != null and .store_items.status == "vip_only")) | length) == 4')" "$R"
ITEMS=$(echo "$R" | jq -r '[.[0].vip_product_benefits[] | select(.link_item_id != null) | .link_item_id] | join(",")')
FRAME=$(echo "$R" | jq -r '.[0].vip_product_benefits[] | select(.kind=="avatar_frame") | .link_item_id')
CAR=$(echo "$R" | jq -r '.[0].vip_product_benefits[] | select(.kind=="vehicle") | .link_item_id')
WALK=$(echo "$R" | jq -r '.[0].vip_product_benefits[] | select(.kind=="join_entry_effect") | .link_item_id')
ROOM=$(echo "$R" | jq -r '.[0].vip_product_benefits[] | select(.kind=="theme") | .link_item_id')
R=$(api "$MASTER" GET "store_items?select=id,category,asset_url,name&id=in.($FRAME,$CAR,$WALK,$ROOM)")
check "the items have the right categories, the pictures and a name" \
  "$(echo "$R" | jq -r --arg p "$PIC" '(map(.category) | sort) == ["entry_effect","frame","room_skin","vehicle"] and all(.[]; (.asset_url | startswith($p))) and (map(select(.name == "zz walk-in")) | length) == 1')" "$R"

# 3. not on sale
R=$(api "$MASTER" GET "store_items?select=id&category=eq.frame&status=neq.vip_only&id=eq.$FRAME")
check "the panel's Store list (status not vip_only) leaves them out" "$(echo "$R" | jq -r 'length == 0')" "$R"
R=$(api "$USER" GET "store_items?select=id&status=eq.active&id=in.($FRAME,$CAR,$WALK,$ROOM)")
check "the app's Store list (status active) leaves them out (old apps too)" "$(echo "$R" | jq -r 'length == 0')" "$R"
R=$(api "$USER" GET "store_items?select=id,asset_url&id=eq.$FRAME")
check "...but anybody can still read one by id (to draw what somebody wears)" "$(echo "$R" | jq -r 'length == 1')" "$R"
R=$(api "$USER" POST rpc/purchase_store_item "{\"p_item_id\":\"$FRAME\"}")
check "a user cannot buy one from the Store" "$(echo "$R" | jq -r '(.message // "") | test("Item not found")')" "$R"

# 4. a purchase gives AND puts on all four; the profile shows the frame
R=$(api "$USER" POST rpc/purchase_vip_product "{\"p_product_id\":\"$PID\"}")
check "the user bought the product" "$(echo "$R" | jq -r --arg p "$PID" '.product_id == $p')" "$R"
R=$(api "$USER" GET "user_items?select=item_id,equipped&profile_id=eq.$USER_ID&item_id=in.($FRAME,$CAR,$WALK,$ROOM)")
check "all four items are in the Bag and PUT ON" "$(echo "$R" | jq -r 'length == 4 and all(.[]; .equipped == true)')" "$R"
R=$(api "$USER" GET "profiles?select=frame_url&id=eq.$USER_ID")
check "the profile shows the frame made from the picture (profiles.frame_url)" "$(echo "$R" | jq -r --arg p "$PIC-frame.png" '.[0].frame_url == $p')" "$R"

# 5. joining a live carries the entry effect and the vehicle (the real join_live_stream, in a throw-away live)
SID=$(api "$HOST" POST live_streams "{\"host_id\":\"$HOST_ID\",\"title\":\"zz-verify picture VIP\",\"category\":\"Chatting\",\"mode\":\"audio\",\"seat_count\":8}" | jq -r '.[0].id // empty')
check "a throw-away live was created" "$([ -n "$SID" ] && echo true || echo false)"
if [ -n "$SID" ]; then
  api "$USER" POST rpc/join_live_stream "{\"p_stream_id\":\"$SID\"}" >/dev/null
  R=$(api "$USER" GET "live_chat_messages?select=entry_item_ids&live_stream_id=eq.$SID&sender_id=eq.$USER_ID&kind=eq.system&order=created_at.desc&limit=1")
  check "the join row carries the vehicle and the join entry effect made from the pictures" \
    "$(echo "$R" | jq -r --arg c "$CAR" --arg w "$WALK" '(.[0].entry_item_ids // []) as $e | ($e | index($c)) != null and ($e | index($w)) != null')" "$R"
fi

# 6. saving again with the benefit's own item changes it in place
BEN2=$(api "$MASTER" GET "vip_product_benefits?select=kind,title,image_url,link_item_id&product_id=eq.$PID&order=sort_order" | jq -c --arg p "$PIC" \
  'map(if .link_item_id != null then . + {use_picture:true} else . end) | map(if .kind == "avatar_frame" then .image_url = ($p + "-frame2.png") else . end)')
R=$(api "$MASTER" POST rpc/admin_save_vip_product "$(jq -nc --arg id "$PID" --argjson b "$BEN2" '{p_id:$id,p_name:"zz-verify picture VIP",p_tagline:"staging check",p_badge_url:null,p_price:1,p_days:30,p_status:"active",p_sort:99,p_benefits:$b}')")
check "saving again with the same items worked" "$(echo "$R" | jq -r 'type == "string"')" "$R"
R=$(api "$MASTER" GET "store_items?select=id&id=in.($FRAME,$CAR,$WALK,$ROOM)")
check "still the same four items (no duplicates)" "$(echo "$R" | jq -r 'length == 4')" "$R"
R=$(api "$MASTER" GET "store_items?select=asset_url&id=eq.$FRAME")
check "the frame item has the new picture" "$(echo "$R" | jq -r --arg p "$PIC-frame2.png" '.[0].asset_url == $p')" "$R"
R=$(api "$USER" GET "profiles?select=frame_url&id=eq.$USER_ID")
check "and the owner's profile shows the new picture" "$(echo "$R" | jq -r --arg p "$PIC-frame2.png" '.[0].frame_url == $p')" "$R"

# 7. the refusals
R=$(api "$MASTER" POST rpc/admin_save_vip_product "$(jq -nc --arg p "$PIC-x.png" '{p_id:null,p_name:"zz-verify bad",p_tagline:null,p_badge_url:null,p_price:1,p_days:1,p_status:"active",p_sort:0,p_benefits:[{kind:"anti_kick",image_url:$p,use_picture:true}]}')")
check "use_picture on a kind that cannot have an item is refused" "$(echo "$R" | jq -r '(.message // "") | test("Only Entry Effect")')" "$R"
R=$(api "$MASTER" POST rpc/admin_save_vip_product '{"p_id":null,"p_name":"zz-verify bad","p_tagline":null,"p_badge_url":null,"p_price":1,"p_days":1,"p_status":"active","p_sort":0,"p_benefits":[{"kind":"vehicle","use_picture":true}]}')
check "use_picture with no picture is refused" "$(echo "$R" | jq -r '(.message // "") | test("Add the picture")')" "$R"
R=$(api "$USER" POST rpc/admin_save_vip_product "$(jq -nc --arg p "$PIC-x.png" '{p_id:null,p_name:"zz-verify bad",p_tagline:null,p_badge_url:null,p_price:1,p_days:1,p_status:"active",p_sort:0,p_benefits:[{kind:"vehicle",image_url:$p,use_picture:true}]}')")
check "a plain user cannot make items this way" "$(echo "$R" | jq -r '(.message // "") | test("Only a Master or Super Admin")')" "$R"

# 8. clean up (also runs if a step above stopped the script), then prove nothing is left. The user takes the frame off first: deleting a Store item cascades to the Bag rows, and the
# trigger that refreshes profiles.frame_url can no longer see the deleted item (old behaviour for any Store frame), which would leave a stale frame address on the profile
api "$USER" POST rpc/set_item_equipped "{\"p_item_id\":\"$FRAME\",\"p_equipped\":false}" >/dev/null
trap - EXIT
cleanup
LEFT=$(api "$MASTER" GET "store_items?select=id&id=in.($FRAME,$CAR,$WALK,$ROOM)" | jq -r 'length')
check "the test items are gone" "$([ "$LEFT" = "0" ] && echo true || echo false)" "$LEFT"
LEFT=$(api "$MASTER" GET "vip_products?select=id&name=eq.zz-verify%20picture%20VIP" | jq -r 'length')
check "the test product is gone" "$([ "$LEFT" = "0" ] && echo true || echo false)" "$LEFT"
R=$(api "$USER" GET "profiles?select=frame_url&id=eq.$USER_ID")
check "and the user's profile frame is back to none" "$(echo "$R" | jq -r '.[0].frame_url == null')" "$R"

echo
if [ "$FAILED" -eq 0 ]; then echo "RESULT: ALL PASSED"; else echo "RESULT: $FAILED FAILED"; exit 1; fi
