#!/usr/bin/env bash
# The echo A/B switch on STAGING only (never production): which microphone processing the MS cloud lives use on the NEXT start of the app.
#
#   scripts/staging/echo_flag.sh status   # shows what staging says now
#   scripts/staging/echo_flag.sh new      # software echo cancellation (Fix A, the default: both keys are removed)
#   scripts/staging/echo_flag.sh call     # call audio mode with the built-in canceller on (Fix B: rtc_call_audio_mode = true)
#   scripts/staging/echo_flag.sh old      # the phone's built-in processing as before, media mode (rtc_hardware_audio_processing = true)
#
# The app reads the flags ONCE, when the first live of that app run starts, and WebRTC can not be set up twice in one run: after changing it, FORCE-CLOSE the app on both phones
# (swipe it away) before the next test live. Source: lib/services/webrtc_audio_options.dart, docs in CLAUDE.md "Echo Fix A" and "Echo Fix B". An app build without fix B ignores `call`.
set -uo pipefail
cd "$(dirname "$0")/../.."
. scripts/lib/supabase_login.sh
command -v supabase >/dev/null || { echo "supabase CLI not found"; exit 2; }
command -v jq >/dev/null || { echo "jq not found (brew install jq)"; exit 2; }
WORKDIR="${SUPABASE_WORKDIR:-$HOME/.sabalive-staging-workdir}"
REF=$(cat "$WORKDIR/supabase/.temp/project-ref" 2>/dev/null || echo unknown)
PROD=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
if [ "$REF" = "$PROD" ] || [ "$REF" = "unknown" ]; then echo "The staging link is missing or is the production project ($REF). Refusing."; exit 2; fi
q() { supabase --workdir "$WORKDIR" db query --linked -o json "$1" 2>/dev/null | jq -r 'if type=="array" then . else .rows end | .[0].v // "?"'; }
case "${1:-status}" in
  new) q "update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) - 'rtc_hardware_audio_processing' - 'rtc_call_audio_mode' where id returning 'removed' as v" >/dev/null ;;
  call) q "update public.app_config set feature_flags = (coalesce(feature_flags, '{}'::jsonb) - 'rtc_hardware_audio_processing') || '{\"rtc_call_audio_mode\": true}'::jsonb where id returning 'set' as v" >/dev/null ;;
  old) q "update public.app_config set feature_flags = (coalesce(feature_flags, '{}'::jsonb) - 'rtc_call_audio_mode') || '{\"rtc_hardware_audio_processing\": true}'::jsonb where id returning 'set' as v" >/dev/null ;;
  status) ;;
  *) echo "Usage: echo_flag.sh status | new | call | old"; exit 2 ;;
esac
# "<hardware flag>/<call flag>", each true, false or null (not set)
V=$(q "select coalesce(feature_flags -> 'rtc_hardware_audio_processing', 'null'::jsonb)::text || '/' || coalesce(feature_flags -> 'rtc_call_audio_mode', 'null'::jsonb)::text as v from public.app_config where id")
HW="${V%%/*}"; CALL="${V##*/}"
case "$V" in
  */true) echo "STAGING ($REF): rtc_call_audio_mode = true -> FIX B (call audio mode, built-in echo canceller on; wins over the other switch). Force-close the apps before the next live." ;;
  true/*) echo "STAGING ($REF): rtc_hardware_audio_processing = true -> OLD behaviour (media mode, built-in echo canceller). Force-close the apps before the next live." ;;
  null/null|false/null|null/false|false/false) echo "STAGING ($REF): neither switch is on -> FIX A (software echo cancellation, the default). Force-close the apps before the next live." ;;
  *) echo "STAGING ($REF): rtc_hardware_audio_processing = $HW, rtc_call_audio_mode = $CALL (could not read)" ;;
esac
