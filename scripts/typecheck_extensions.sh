#!/bin/bash
# Type-checks the app extensions against the iOS frameworks shipped for Mac
# Catalyst (FamilyControls, DeviceActivity, ManagedSettings) without Xcode.
# CI compiles them for real devices; this catches mistakes locally first.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
SDK=$(xcrun --show-sdk-path)
ARCH=$(uname -m)
FW="$SDK/System/iOSSupport/System/Library/Frameworks"
OV=""
W="Packages/ExuviaKit/.build/toolchain-workarounds/overlay.yaml"
if [ -f "$W" ]; then OV="-vfsoverlay $W"; fi
OUT=$(mktemp)
STATUS=0
for f in Extensions/*/*.swift; do
  if xcrun swiftc -typecheck -target "$ARCH-apple-ios17.0-macabi" -sdk "$SDK" -Fsystem "$FW" -I "$SDK/System/iOSSupport/usr/lib/swift" -Xcc -iframework -Xcc "$FW" $OV "$f" > "$OUT" 2>&1; then
    echo "OK  $f"
  else
    echo "ERR $f"; grep -E "error" "$OUT" | head -10; STATUS=1
  fi
done
rm -f "$OUT"
exit $STATUS
