#!/usr/bin/env bash
# Build a STAGING test APK: it talks to the staging Supabase project, never to production, and shows an
# orange STAGING ribbon on every screen.
#
#   scripts/staging/build_apk.sh
#
# Reads ~/sabalive-secrets/staging.env (outside the repo; see docs/STAGING.md):
#   STAGING_URL=https://xxxxxxxx.supabase.co
#   STAGING_PUBLISHABLE_KEY=sb_publishable_...
# The app itself also refuses to start if a staging build points at production (AppEnvironment.validate).
set -euo pipefail
cd "$(dirname "$0")/../.."

ENV_FILE="${STAGING_ENV_FILE:-$HOME/sabalive-secrets/staging.env}"
[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE. See docs/STAGING.md."; exit 2; }
set -a; . "$ENV_FILE"; set +a
: "${STAGING_URL:?STAGING_URL missing in $ENV_FILE}" "${STAGING_PUBLISHABLE_KEY:?STAGING_PUBLISHABLE_KEY missing in $ENV_FILE}"

PROD_URL=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE 'https://[a-z0-9]+\.supabase\.co')
if [ "$STAGING_URL" = "$PROD_URL" ]; then echo "STAGING_URL is the production address. Refusing."; exit 2; fi

VERSION=$(grep -E '^version:' pubspec.yaml | awk '{print $2}')
flutter clean >/dev/null
# STAGING_AGORA_APP_ID (optional, in staging.env): the App ID of the separate staging Agora project. Without it the
# build keeps production's App ID, but staging's agora-token has no credentials, so no live video can start.
AGORA_ARG=""
[ -n "${STAGING_AGORA_APP_ID:-}" ] && AGORA_ARG="--dart-define=AGORA_APP_ID=$STAGING_AGORA_APP_ID"
# RTC_PROVIDER=livekit: the lives this staging build starts run on MS cloud (the hosted LiveKit server) instead of Agora; a live is on ONE provider and viewers read which from the
# room, so a staging build still watches an Agora room. Set STAGING_RTC_PROVIDER=agora in the environment to build a staging APK that starts Agora lives.
RTC_ARG="--dart-define=RTC_PROVIDER=${STAGING_RTC_PROVIDER:-livekit}"
# STAGING_TARGET_PLATFORM (optional): build for ONE phone type to get a much smaller file, e.g. STAGING_TARGET_PLATFORM=android-arm64 (nearly every phone of the last ten years).
# The universal APK (all phone types) is about 450 MB; the arm64 one is a fraction of that. Allowed: android-arm64, android-arm, android-x64.
PLATFORM_ARG=""
SUFFIX=""
if [ -n "${STAGING_TARGET_PLATFORM:-}" ]; then
  case "$STAGING_TARGET_PLATFORM" in
    android-arm64|android-arm|android-x64) ;;
    *) echo "STAGING_TARGET_PLATFORM must be android-arm64, android-arm or android-x64 (got $STAGING_TARGET_PLATFORM)."; exit 2 ;;
  esac
  PLATFORM_ARG="--target-platform $STAGING_TARGET_PLATFORM"
  SUFFIX="-${STAGING_TARGET_PLATFORM#android-}"
  # Flutter's flag filters only Flutter's own libraries: tell Gradle (android/app/build.gradle.kts, property abiOnly) to drop the other phone types of EVERY library
  case "$STAGING_TARGET_PLATFORM" in
    android-arm64) export ORG_GRADLE_PROJECT_abiOnly=arm64-v8a ;;
    android-arm)   export ORG_GRADLE_PROJECT_abiOnly=armeabi-v7a ;;
    android-x64)   export ORG_GRADLE_PROJECT_abiOnly=x86_64 ;;
  esac
fi
flutter build apk --release \
  --dart-define=SABALIVE_ENV=staging $RTC_ARG \
  --dart-define=SUPABASE_URL="$STAGING_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$STAGING_PUBLISHABLE_KEY" $AGORA_ARG $PLATFORM_ARG

OUT="${SABALIVE_RELEASES_DIR:-$HOME/sabalive-releases}/sabalive-staging-$VERSION$SUFFIX.apk"
mkdir -p "$(dirname "$OUT")"
cp build/app/outputs/flutter-apk/app-release.apk "$OUT"
echo "STAGING APK: $OUT"
echo "It uses the same package name as the Play app, so a phone with the Play version must uninstall it first (or use another phone)."
