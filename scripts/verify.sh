#!/usr/bin/env bash
# One-command verification available without Xcode:
#   1. UI strings complete in EN and ES
#   2. Unit tests (ExuviaCore)
#   3. ExuviaKit builds for macOS (snapshot host)
#   4. ExuviaKit builds for Mac Catalyst (type-checks the iOS-only code paths)
#   5. Snapshot renderer runs (EN dark) — PNGs in Packages/ExuviaKit/snapshots-tmp
# With Xcode installed, also run: xcodegen generate && xcodebuild test -scheme Exuvia -destination 'platform=iOS Simulator,name=iPhone 16'
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
step() { printf '\n== %s\n' "$1"; }
step "Strings";   python3 scripts/check_strings.py
step "Tests";     scripts/swiftpm.sh test
step "Build";     scripts/swiftpm.sh build
step "Catalyst";  scripts/swiftpm.sh catalyst
step "Extensions"; scripts/typecheck_extensions.sh
step "Snapshots"; Packages/ExuviaKit/.build/debug/ExuviaSnapshots "$ROOT/Packages/ExuviaKit/snapshots-tmp" --quick
printf '\nAll checks passed.\n'
