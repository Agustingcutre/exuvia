#!/usr/bin/env bash
# Runs `swift <command>` for Packages/ExuviaKit, working around two known defects of
# some standalone Command Line Tools installs (no Xcode). Nothing outside the
# repository is modified: workarounds live in Packages/ExuviaKit/.build/toolchain-workarounds.
#
#  1. Stale `*.private.swiftinterface` files in .../usr/lib/swift/pm/ManifestAPI make every
#     Package.swift fail to link. We copy the PM libraries without the private interfaces
#     and point SwiftPM at them (SWIFTPM_CUSTOM_LIBS_DIR).
#  2. A duplicated `usr/include/swift/module.modulemap` (also present as bridging.modulemap)
#     breaks `import Foundation` ("redefinition of module 'SwiftBridging'"). A VFS overlay
#     hides the duplicate for this build only.
#
# With a full Xcode installation neither problem exists and the script just calls swift.
#
# Usage: scripts/swiftpm.sh build | test | run ExuviaSnapshots [args]
#        scripts/swiftpm.sh catalyst   — compiles ExuviaKit for Mac Catalyst, which type-checks the
#                                         `#if os(iOS)` code (FamilyControls, UIKit) without an iOS SDK.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/Packages/ExuviaKit"
WORK="$PKG/.build/toolchain-workarounds"
mkdir -p "$WORK"

DEV_DIR="$(xcode-select -p 2>/dev/null || echo /Library/Developer/CommandLineTools)"
TOOLCHAIN_USR="$DEV_DIR/usr"
[ -d "$DEV_DIR/Toolchains/XcodeDefault.xctoolchain/usr" ] && TOOLCHAIN_USR="$DEV_DIR/Toolchains/XcodeDefault.xctoolchain/usr"

EXTRA=()

# 1. Manifest API private interfaces
PM="$TOOLCHAIN_USR/lib/swift/pm"
if ls "$PM"/ManifestAPI/PackageDescription.swiftmodule/*.private.swiftinterface >/dev/null 2>&1; then
  if [ ! -d "$WORK/pmlibs/ManifestAPI" ]; then
    rm -rf "$WORK/pmlibs" && mkdir -p "$WORK/pmlibs"
    cp -R "$PM"/. "$WORK/pmlibs/"
    find "$WORK/pmlibs" -name "*.private.swiftinterface" -delete
  fi
  export SWIFTPM_CUSTOM_LIBS_DIR="$WORK/pmlibs"
fi

# 2. Duplicated SwiftBridging module map
INC="$TOOLCHAIN_USR/include/swift"
if [ -f "$INC/module.modulemap" ] && [ -f "$INC/bridging.modulemap" ] && grep -q "module SwiftBridging" "$INC/module.modulemap"; then
  : > "$WORK/empty.modulemap"
  cat > "$WORK/overlay.yaml" <<EOF
{ "version": 0, "case-sensitive": "false", "roots": [ { "type": "directory", "name": "$INC",
  "contents": [ { "type": "file", "name": "module.modulemap", "external-contents": "$WORK/empty.modulemap" } ] } ] }
EOF
  EXTRA+=(-Xswiftc -vfsoverlay -Xswiftc "$WORK/overlay.yaml")
fi

cd "$PKG"
CMD="$1"; shift
if [ "$CMD" = "catalyst" ]; then
  SDK="$(xcrun --show-sdk-path)"
  ARCH="$(uname -m)"
  exec swift build "${EXTRA[@]+"${EXTRA[@]}"}" --triple "$ARCH-apple-ios17.0-macabi" --build-path .build/catalyst --target ExuviaFeatures \
    -Xswiftc -Fsystem -Xswiftc "$SDK/System/iOSSupport/System/Library/Frameworks" \
    -Xswiftc -I -Xswiftc "$SDK/System/iOSSupport/usr/lib/swift" \
    -Xcc -iframework -Xcc "$SDK/System/iOSSupport/System/Library/Frameworks" "$@"
fi
exec swift "$CMD" "${EXTRA[@]+"${EXTRA[@]}"}" "$@"
