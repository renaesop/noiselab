#!/bin/bash
# The screenshot job starts the app 20 times. Run UI tests independently
# on a fresh simulator with no saved readings, permissions, or launch state.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
runtime="$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
ios = [r for r in json.load(sys.stdin)["runtimes"]
       if r["isAvailable"] and ".iOS-" in r["identifier"]]
print(max(ios, key=lambda r: tuple(map(int, r["version"].split("."))))["identifier"])')"
device="$(xcrun simctl create 'NoiseLab UI' com.apple.CoreSimulator.SimDeviceType.iPhone-15 "$runtime")"
cleanup_simulator() {
  xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
  xcrun simctl delete "$device"
}
trap cleanup_simulator EXIT
echo "Booting iPhone 15 on $runtime"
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
