#!/bin/bash
# Build with an Apple account already signed into Xcode. Only --upload sends a build.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  --upload) destination=upload ;;
  --export) destination=export ;;
  *) echo 'Usage: TEAM_ID=XXXXXXXXXX Scripts/distribute.sh --export|--upload' >&2; exit 2 ;;
esac
if [[ ! "${TEAM_ID:-}" =~ ^[A-Z0-9]{10}$ ]]; then
  echo 'Set TEAM_ID to the signing team for your App Store Connect record.' >&2
  exit 2
fi
if ! xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
  echo 'Full Xcode and an iOS SDK are required for distribution.' >&2
  exit 1
fi
Scripts/check.sh
folder="$(mktemp -d "$PWD/.build/distribution.XXXXXX")"
archive="$folder/NoiseLab.xcarchive"
xcodebuild -project NoiseLab.xcodeproj -scheme NoiseLab -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$archive" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM_ID" archive
python3 Scripts/localizations.py "$archive/Products/Applications/NoiseLab.app"

# Keep credentials in Xcode's keychain. This file only specifies export behavior.
cat > "$folder/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>$destination</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$TEAM_ID</string>
<key>uploadSymbols</key><true/>
<key>manageAppVersionAndBuildNumber</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$folder/export" \
  -exportOptionsPlist "$folder/ExportOptions.plist" -allowProvisioningUpdates
