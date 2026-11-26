#!/usr/bin/env bash
# PRODUCTION: puts the ten Leader game icons (the nine of 20261121100000 and Deep sea fishing, 20261125100000) (assets/games/leader/*.webp, the same pictures the app carries) in the public storage bucket `gift-assets`, folder games/leader/, so that
# migration 20261121100000_leader_win_notice_game can point `leader_games.image_url` at them (the game-win strip draws the game's picture from that address).
#
#   scripts/prod/leader_upload_icons.sh                                 # DRY RUN: checks the nine files and prints what would be uploaded, changes nothing
#   LEADER_ICONS_CONFIRM=production scripts/prod/leader_upload_icons.sh --apply
#
# Uploads only these ten files (never overwrites a file that is already there unless it is byte-for-byte different: it then stops and says so), then checks that every public address answers
# 200 with an image type. Run it BEFORE applying the migration (scripts/prod/promote_step.sh 20261121100000, and 20261125100000 for Deep sea fishing). It changes no table.
set -euo pipefail
cd "$(dirname "$0")/../.."    # sabalive/
. scripts/lib/supabase_login.sh
command -v curl >/dev/null || { echo "curl not found"; exit 2; }

APPLY=0; [ "${1:-}" = "--apply" ] && APPLY=1
[ -z "${SUPABASE_WORKDIR:-}" ] || { echo "SUPABASE_WORKDIR is set (another project's link folder): unset it, this script is for production only"; exit 2; }
PROD_REF=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
LINKED=$(cat supabase/.temp/project-ref 2>/dev/null || echo "")
[ -n "$PROD_REF" ] && [ "$LINKED" = "$PROD_REF" ] || { echo "STOP: this folder is linked to '${LINKED:-nothing}', not production ($PROD_REF)"; exit 1; }

DIR=assets/games/leader
FILES="fruit_77_fiesta arab_nations_cup royal_battle fish_vi teen_patti yammy_slots fruit_party greedy_lion dragon_tiger_ii deep_sea_fishing"
BASE="https://$PROD_REF.supabase.co/storage/v1/object/public/gift-assets/games/leader"
for f in $FILES; do
  [ -f "$DIR/$f.webp" ] || { echo "STOP: $DIR/$f.webp is missing"; exit 1; }
  head -c 12 "$DIR/$f.webp" | grep -q "WEBP" || { echo "STOP: $DIR/$f.webp is not a webp file"; exit 1; }
done
echo "Project: $PROD_REF (production). Ten icons found in $DIR:"
for f in $FILES; do printf '  %-22s %6s bytes  ->  %s/%s.webp\n' "$f.webp" "$(wc -c < "$DIR/$f.webp" | tr -d ' ')" "$BASE" "$f"; done

if [ "$APPLY" -ne 1 ]; then
  echo "DRY RUN: nothing was uploaded. To upload: LEADER_ICONS_CONFIRM=production $0 --apply"
  exit 0
fi
[ "${LEADER_ICONS_CONFIRM:-}" = "production" ] || { echo "STOP: set LEADER_ICONS_CONFIRM=production to upload"; exit 1; }

TMPD=$(mktemp -d); trap 'rm -rf "$TMPD"' EXIT
for f in $FILES; do
  code=$(curl -s -m 30 -o "$TMPD/$f.cur" -w '%{http_code}' "$BASE/$f.webp" || echo 000)
  if [ "$code" = "200" ]; then
    if cmp -s "$TMPD/$f.cur" "$DIR/$f.webp"; then echo "  $f.webp is already there and identical: skipped"; continue; fi
    echo "STOP: $f.webp already exists in the bucket and is DIFFERENT from the one in the app. Nothing more was uploaded."; exit 1
  fi
  supabase storage cp --experimental --linked --content-type image/webp --cache-control 31536000 "$DIR/$f.webp" "ss:///gift-assets/games/leader/$f.webp" >/dev/null 2>&1 \
    || { echo "STOP: the upload of $f.webp failed"; exit 1; }
  echo "  uploaded $f.webp"
done

echo "Checking the public addresses..."
BAD=0
for f in $FILES; do
  out=$(curl -s -m 30 -o /dev/null -w '%{http_code} %{content_type}' "$BASE/$f.webp" || echo "000 -")
  case "$out" in "200 image/webp"*) ;; *) echo "  FAIL $f.webp: $out"; BAD=$((BAD + 1));; esac
done
[ "$BAD" -eq 0 ] && echo "UPLOAD OK: all ten icons answer 200 as image/webp. Next: scripts/prod/promote_step.sh <the picture migration> (dry run first)." || { echo "UPLOAD CHECK FAILED for $BAD file(s)"; exit 1; }
