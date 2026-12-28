#!/bin/bash
# The screenshot job starts the app 20 times. Run UI tests independently
# on a fresh simulator with no saved readings, permissions, or launch state.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
# A runtime can be specific to one device family (e.g. iPhone Duo).
# Match a known compatible iPhone Pro model and runtime before creating a
# temporary device. Never reset, shut down or delete an existing simulator.
pair="$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
phones = [(int(match[1]), tuple(map(int, runtime.split(".iOS-")[-1].split("-"))),
           d["deviceTypeIdentifier"], runtime)
          for runtime, group in json.load(sys.stdin)["devices"].items()
          if re.search(r"[.]iOS-\d+(?:-\d+)*$", runtime)
          for d in group if (match := re.fullmatch(r"iPhone (\d+) Pro", d["name"]))]
if not phones:
    sys.exit("No compatible iPhone Pro simulator is installed")
print(*max(phones)[2:])')"
read -r model runtime <<< "$pair"
device="$(xcrun simctl create 'NoiseLab UI' "$model" "$runtime")"
cleanup_simulator() {
  xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
  xcrun simctl delete "$device"
}
trap cleanup_simulator EXIT
echo "Booting $model on $runtime"
xcrun simctl bootstatus "$device" -b
output="$(mktemp -d "$PWD/.build/ui-run.XXXXXX")"
echo "Testing navigation, history and silent interference"
xcodebuild -project NoiseLab.xcodeproj -scheme NoiseLab \
  -configuration Debug -destination "platform=iOS Simulator,id=$device" \
  -derivedDataPath .build/ui-tests -parallel-testing-enabled NO \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 240 \
  -resultBundlePath "$output/Tests.xcresult" test
xcrun xcresulttool get test-results summary --path "$output/Tests.xcresult" | python3 -c '
import json,sys
s=json.load(sys.stdin)
print({k:s[k] for k in ("result","totalTestCount","passedTests","failedTests","skippedTests")})
if s["result"] != "Passed" or s["passedTests"] < 7 or s["passedTests"] != s["totalTestCount"]:
    sys.exit("Expected all NoiseLab simulator UI tests to run and pass")'
