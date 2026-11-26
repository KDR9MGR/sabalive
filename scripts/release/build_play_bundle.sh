#!/usr/bin/env bash
# Build the signed Play bundle (.aab) and check it really is a production build.
#
#   scripts/release/build_play_bundle.sh                 # build + verify + save a copy
#   scripts/release/build_play_bundle.sh --apk           # the same, but a release .apk to install on a phone
#   scripts/release/build_play_bundle.sh --verify-only FILE.aab|FILE.apk     # just check an existing file
#
# It does NOT change the version: set `version:` in pubspec.yaml yourself first (the +N must be higher
# than the last upload). It refuses to build with staging flags in the environment, and after building it
# checks that
#   - the bundle is signed with the release key in signer.sha256 (Gradle quietly falls back to the DEBUG key
#     when the keystore file is missing, which Play rejects),
#   - the only Supabase address compiled into the app is the production one (never a staging build).
# VIP: "coming soon" in both the Play bundle (.aab) and the --apk (owner, 2026-11-20; it was open in the --apk from 2026-11-15).
# The result is saved as ~/sabalive-releases/sabalive-<version>-release.aab (or .apk; an existing file is never overwritten).
# The .apk is signed with the same (upload) key as the bundle: a phone that has the app from Google Play (signed by Google's
# app-signing key) refuses it until that app is uninstalled. Never upload the .apk to Play.
set -euo pipefail
cd "$(dirname "$0")/../.."    # sabalive/

PROD_URL=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE 'https://[a-z0-9]+\.supabase\.co')
EXPECTED_SIGNER=$(tr -d ' \n' < scripts/release/signer.sha256)
DEST_DIR="${SABALIVE_RELEASES_DIR:-$HOME/sabalive-releases}"

verify_bundle() {
  local aab="$1" ok=0
  [ -f "$aab" ] || { echo "No such file: $aab"; return 1; }
  echo "Verifying $aab"

  local signer fp
  if [[ "$aab" == *.apk ]]; then
    # an .apk is signed with APK Signature Scheme v2/v3 only (no JAR signature), which keytool cannot read: use apksigner
    local apksigner out
    apksigner=$(ls -d "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)
    [ -n "$apksigner" ] || { echo "  FAIL  apksigner not found (Android SDK build-tools)"; ok=1; }
    out=$([ -n "$apksigner" ] && "$apksigner" verify --print-certs "$aab" 2>/dev/null || true)
    signer=$(echo "$out" | grep -m1 'certificate DN:' | sed 's/.*DN: //')
    fp=$(echo "$out" | grep -m1 'SHA-256 digest:' | sed 's/.*digest: *//')
  else
    signer=$(keytool -printcert -jarfile "$aab" 2>/dev/null | grep -m1 'Owner:' | sed 's/^Owner: //')
    fp=$(keytool -printcert -jarfile "$aab" 2>/dev/null | grep -m1 'SHA256:' | sed 's/.*SHA256: *//')
  fi
  # compare ignoring case and colons (keytool prints 36:F5:..., apksigner prints 36f5...)
  local fp_n expected_n
  fp_n=$(printf %s "$fp" | tr -d ': \n' | tr 'A-F' 'a-f'); expected_n=$(printf %s "$EXPECTED_SIGNER" | tr -d ': \n' | tr 'A-F' 'a-f')
  if [ -n "$fp_n" ] && [ "$fp_n" = "$expected_n" ]; then echo "  PASS  signed with the release key ($signer)"
  else echo "  FAIL  signer is '$signer' ($fp), expected the release key $EXPECTED_SIGNER. Is /Users/abdulrazak/sabalive-secrets/android/key.properties present?"; ok=1; fi

  local tmp urls
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  unzip -q -o "$aab" 'base/lib/*/libapp.so' 'lib/*/libapp.so' -d "$tmp" 2>/dev/null || true   # .aab and .apk keep it in different places
  urls=$(for f in "$tmp"/base/lib/*/libapp.so "$tmp"/lib/*/libapp.so; do [ -f "$f" ] && strings -a "$f"; done | grep -oE 'https://[a-z0-9]+\.supabase\.co' | sort -u)
  if [ "$urls" = "$PROD_URL" ]; then echo "  PASS  the only Supabase address inside the app is production ($PROD_URL)"
  elif [ -z "$urls" ]; then echo "  FAIL  could not find any Supabase address inside the app (is this an app bundle?)"; ok=1
  else echo "  FAIL  the app contains other Supabase addresses: $(echo $urls | tr '\n' ' ')"; ok=1; fi
  return $ok
}

if [ "${1:-}" = "--verify-only" ]; then
  verify_bundle "${2:?give the .aab or .apk to check}" && echo "RESULT: OK" || { echo "RESULT: FAILED"; exit 1; }
  exit 0
fi

# --- build -------------------------------------------------------------------------------------------
if [ -n "${SABALIVE_ENV:-}${SUPABASE_URL:-}${SUPABASE_PUBLISHABLE_KEY:-}${RTC_PROVIDER:-}" ]; then
  echo "Refusing: SABALIVE_ENV / SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY / RTC_PROVIDER is set in your shell. A Play build must use none."; exit 2
fi
VERSION=$(grep -E '^version:' pubspec.yaml | awk '{print $2}')
KIND=aab; [ "${1:-}" = "--apk" ] && KIND=apk
DEST="$DEST_DIR/sabalive-$VERSION-release.$KIND"
mkdir -p "$DEST_DIR"
if [ -e "$DEST" ] && [ "${FORCE:-}" != "1" ]; then
  echo "Refusing: $DEST already exists (that version was built before). Bump the +N in pubspec.yaml, or FORCE=1 to overwrite."; exit 2
fi
echo "Building $VERSION"
echo "Note: close other Flutter / IDE windows first. On a machine with little memory the shrinker (R8) fails."
if git diff --quiet && git diff --cached --quiet; then echo "  git: working tree clean"; else echo "  WARNING: uncommitted changes will be in this build"; fi

# `flutter clean` first: a stale generated plugin file (left behind by `flutter test` / `analyze`, which
# include dev-only plugins) makes the release compile fail with "package ... does not exist".
flutter clean >/dev/null
# VIP: "coming soon" in the Play bundle (owner, 2026-11-15) and, since 2026-11-20 ("make vip coming soon in app despite server backend switch"), in the phone .apk too
# (FeatureFlags.vipComingSoon reads the VIP_COMING_SOON define; no define = coming soon as well; only VIP_COMING_SOON=false opens VIP).
# Leader games: the build can hold them back (FeatureFlags.leaderComingSoon reads the LEADER_COMING_SOON define; true = no Leader game is listed or opened whatever the server switch says; no define = the switch
# decides). Owner, 2026-11-20 (the +25 bundle): "games are working in this build and can be taken care of via panel and backend": so BOTH builds pass false and the panel's "Leader games" switch (Release controls)
# is the control. To ship a Play bundle that keeps them "coming soon", pass LEADER_COMING_SOON=true in the bundle branch below.
if [ "$KIND" = apk ]; then
  echo "  VIP: COMING SOON in this .apk (owner, 2026-11-20; to open VIP in an .apk pass VIP_COMING_SOON=false here)"
  echo "  Leader games: follow the server switch in this .apk"
  flutter build apk --release --dart-define=VIP_COMING_SOON=true --dart-define=LEADER_COMING_SOON=false
  AAB="build/app/outputs/flutter-apk/app-release.apk"
else
  echo "  VIP: COMING SOON in this Play bundle"
  echo "  Leader games: follow the server switch / the panel in this Play bundle"
  flutter build appbundle --release --dart-define=VIP_COMING_SOON=true --dart-define=LEADER_COMING_SOON=false
  AAB="build/app/outputs/bundle/release/app-release.aab"
fi
[ -f "$AAB" ] || { echo "Build produced no $KIND"; exit 1; }

if verify_bundle "$AAB"; then
  cp "$AAB" "$DEST"
  echo
  echo "RESULT: OK"
  echo "  $DEST"
  echo "  size   $(du -h "$DEST" | cut -f1)"
  echo "  sha256 $(shasum -a 256 "$DEST" | cut -d' ' -f1)"
  echo "  version $VERSION  (the +N is the Play versionCode; it must be higher than the last upload)"
else
  echo "RESULT: FAILED. Do not upload this bundle."; exit 1
fi
