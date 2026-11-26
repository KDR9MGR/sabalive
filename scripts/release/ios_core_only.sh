#!/usr/bin/env bash
# The QUICK ROLLBACK for the iPhone core-only build (docs/IOS_CORE_ONLY.md).
#
#   scripts/release/ios_core_only.sh status     # is the iPhone core-only switch on or off?
#   scripts/release/ios_core_only.sh off        # ROLLBACK: the iPhone app goes back to exactly what it was before core-only
#   scripts/release/ios_core_only.sh on         # core-only again
#
# It changes ONE line, `iosCoreOnlySwitch`, in lib/config/feature_flags.dart. It touches nothing else, builds nothing, commits nothing and never reaches the server.
# Android does not read the switch (it is core-only only on an iPhone / iPad), so the Play app is the same either way.
# After `off` or `on`: build iOS again (and raise the iOS build number in Xcode for the upload: ios/Runner.xcodeproj, CURRENT_PROJECT_VERSION).
set -euo pipefail
cd "$(dirname "$0")/../.."    # sabalive/

FILE=lib/config/feature_flags.dart
PATTERN='static const bool iosCoreOnlySwitch = (true|false);'

current() {
  grep -oE "$PATTERN" "$FILE" | grep -oE 'true|false' || true
}

now=$(current)
[ -n "$now" ] || { echo "Could not find 'iosCoreOnlySwitch' in $FILE. Has the file changed? Edit it by hand (docs/IOS_CORE_ONLY.md)."; exit 2; }

say() { [ "$1" = "true" ] && echo "iPhone core-only switch: ON  (the iPhone app is audio / video / PK lives only)" || echo "iPhone core-only switch: OFF (the iPhone app is the full app as before core-only)"; }

case "${1:-status}" in
  status)
    say "$now"
    ;;
  off|on)
    want=false; [ "$1" = "on" ] && want=true
    if [ "$now" = "$want" ]; then
      say "$now"; echo "(already $1, nothing changed)"; exit 0
    fi
    tmp=$(mktemp)
    sed -E "s/static const bool iosCoreOnlySwitch = (true|false);/static const bool iosCoreOnlySwitch = $want;/" "$FILE" > "$tmp"
    cat "$tmp" > "$FILE"; rm -f "$tmp"
    after=$(current)
    [ "$after" = "$want" ] || { echo "FAILED: the switch is still $after"; exit 1; }
    say "$after"
    echo "Changed one line in $FILE. Next: build iOS again, raise the iOS build number, upload."
    ;;
  *)
    echo "usage: $0 status|off|on"; exit 2
    ;;
esac
