#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/NoiseLab.app
mkdir -p "$app/Contents/MacOS"
if [[ -z "${MACOS_SDK:-}" && "$(xcode-select -p)" == */CommandLineTools ]] && xcrun --sdk macosx26.5 --show-sdk-path &>/dev/null; then
  # Some Command Line Tools packages omit the SwiftUIMacros plugin for SDK 27.
  MACOS_SDK=macosx26.5
fi
sdk="$(xcrun --sdk "${MACOS_SDK:-macosx}" --show-sdk-path)"
swiftc -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macos14.0" \
  -sdk "$sdk" NoiseLab/{Core,Audio,Views}/*.swift NoiseLab/*.swift -o "$app/Contents/MacOS/NoiseLab"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.renaesop.noiselab.mac</string>
<key>CFBundleExecutable</key><string>NoiseLab</string>
<key>CFBundleName</key><string>NoiseLab</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSLocationWhenInUseUsageDescription</key><string>Optional location for saved readings, hotspots and weather.</string>
<key>NSMicrophoneUsageDescription</key><string>实时分析环境声，不保存录音。</string>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
cp -R NoiseLab/*.lproj "$app/Contents/Resources/"

codesign -s - --force "$app"
echo "open $app"
