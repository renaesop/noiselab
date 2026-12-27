#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${MACOS_SDK:-}" && "$(xcode-select -p)" == */CommandLineTools ]] && xcrun --sdk macosx26.5 --show-sdk-path &>/dev/null; then
  # Some Command Line Tools packages omit the SwiftUIMacros plugin for SDK 27.
  MACOS_SDK=macosx26.5
fi
sdk="$(xcrun --sdk "${MACOS_SDK:-macosx}" --show-sdk-path)"
swiftc -typecheck -swift-version 5 -parse-as-library -target "$(uname -m)-apple-ios17.0-macabi" \
  -sdk "$sdk" -F "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -I "$sdk/System/iOSSupport/usr/include" NoiseLab/{Core,Audio,Views}/*.swift NoiseLab/*.swift
