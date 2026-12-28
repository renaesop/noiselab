#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/simulator/Build/Products/Debug-iphonesimulator/NoiseLab.app"
bundle="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")"
display="${1:-medium}"
device="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
suffix = {"large": " Pro Max", "medium": " Pro"}[sys.argv[1]]
phones = [d for runtime, group in devices.items() if ".iOS-" in runtime
          for d in group if d["name"].startswith("iPhone ") and d["name"].endswith(suffix)]
if not phones:
    sys.exit("No matching iPhone simulator for " + sys.argv[1])
phone = max(phones, key=lambda d: int(d["name"].split()[1]))
print("Capturing", phone["name"], file=sys.stderr)
print(phone["udid"])' "$display")"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  printf 'device=%s\n' "$device" >> "$GITHUB_OUTPUT"
fi
mkdir -p .build/screens
xcrun swiftc -O Scripts/Screenshots.swift -o .build/check-capture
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
    capture=".build/screens/$language/$page.png"
    for attempt in 1 2 3 4; do
      kill -0 "$pid"
      xcrun simctl io "$device" screenshot "$capture"
      if .build/check-capture --check "$capture"; then break; fi
      if [[ $attempt == 4 ]]; then
        echo "No rendered UI for $language/$page after $attempt captures" >&2
        exit 1
      fi
      echo "Waiting for $language/$page to render"
      sleep 4
    done
    sips -Z 840 -s format jpeg -s formatOptions 87 "$capture" \
      --out ".build/preview/$language/$page.jpg" >/dev/null
  done
done
