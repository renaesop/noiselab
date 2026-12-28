#!/bin/bash
# The screenshot job starts the app 20 times. Run UI tests independently
# on a fresh simulator with no saved readings, permissions, or launch state.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
device="$(Scripts/create-simulator.sh medium)"
cleanup_simulator() {
  xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
  xcrun simctl delete "$device"
}
trap cleanup_simulator EXIT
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
