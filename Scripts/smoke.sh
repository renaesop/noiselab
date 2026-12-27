#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/simulator/Build/Products/Debug-iphonesimulator/NoiseLab.app"
bundle="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")"
device="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
phones = [d for runtime, group in devices.items() if ".iOS-" in runtime
          for d in group if d["name"].startswith("iPhone")]
preferred = [d for d in phones if d["name"] == "iPhone 17 Pro"] or [d for d in phones if d["name"].endswith(" Pro")]
print((preferred or phones)[-1]["udid"])')"
mkdir -p .build/screens
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
xcrun simctl status_bar "$device" override --time "9:41" --batteryLevel 100
trap 'xcrun simctl status_bar "$device" clear' EXIT
for language in zh-Hans zh-Hant en ja; do
  test -s "$app/$language.lproj/Localizable.strings"
  test -s "$app/$language.lproj/InfoPlist.strings"
  mkdir -p ".build/screens/$language" ".build/preview/$language"
  for page in level composition experiment history hotspots; do
    launch="$(xcrun simctl launch --terminate-running-process "$device" "$bundle" -AppleLanguages "($language)" -DemoPage "$page")"
    echo "$launch"
    pid="${launch##* }"
    # A cold MapKit session may show only the grid until the first tiles arrive.
    if [[ "$page" == hotspots && "$language" == zh-Hans ]]; then
      sleep 22
    else
      sleep 4
    fi
    kill -0 "$pid"
    xcrun simctl io "$device" screenshot ".build/screens/$language/$page.png"
    sips -Z 840 -s format jpeg -s formatOptions 87 ".build/screens/$language/$page.png" \
      --out ".build/preview/$language/$page.jpg" >/dev/null
  done
done
