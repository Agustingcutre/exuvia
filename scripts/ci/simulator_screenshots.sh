#!/usr/bin/env bash
# Installs the simulator build of EXUVIA, launches it in EN/ES × dark/light and
# saves real iOS screenshots of the first screen (a fresh install opens the
# onboarding). Fails if the app does not stay running after launch.
# Usage: scripts/ci/simulator_screenshots.sh <simulator-udid> <path/to/Exuvia.app> <output-dir>
set -euo pipefail
UDID="$1"; APP="$2"; OUT="$3"
BUNDLE_ID="app.exuvia.ios"
mkdir -p "$OUT"

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$UDID" "$APP"

for lang in en es; do
  for appearance in dark light; do
    xcrun simctl ui "$UDID" appearance "$appearance"
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
    # EXUVIA starts in dark (its main identity) whatever the system says, so the
    # app's own preference is passed too; launch arguments land in UserDefaults'
    # argument domain and are read as "exuvia.appearance".
    xcrun simctl launch "$UDID" "$BUNDLE_ID" -AppleLanguages "($lang)" -AppleLocale "$lang" -exuvia.appearance "$appearance"
    sleep 10   # splash + manifesto reveal
    # Read the whole list first: `launchctl list | grep -q` under pipefail fails
    # at random when grep exits early and launchctl dies of SIGPIPE.
    services="$(xcrun simctl spawn "$UDID" launchctl list 2>/dev/null || true)"
    if ! grep -q "$BUNDLE_ID" <<< "$services"; then
      echo "::error::EXUVIA is not running after launch ($lang, $appearance) — it probably crashed."
      xcrun simctl spawn "$UDID" log show --last 2m --predicate 'process == "Exuvia"' --style compact > "$OUT/crash-$lang-$appearance.log" 2>&1 || true
      exit 1
    fi
    xcrun simctl io "$UDID" screenshot "$OUT/ios-$lang-$appearance-launch.png"
    echo "Saved ios-$lang-$appearance-launch.png"
  done
done
