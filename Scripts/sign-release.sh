#!/bin/bash
# Run only on an ephemeral GitHub-hosted macOS runner.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]
: "${SIGNING_P12:?}" "${SIGNING_PASSWORD:?}" "${APP_STORE_PROFILE:?}" "${RUNNER_TEMP:?}"

bundle=io.github.renaesop.noiselab
folder="$(mktemp -d "$RUNNER_TEMP/noiselab-signing.XXXXXX")"
archive="$RUNNER_TEMP/noiselab.xcarchive"
out="$RUNNER_TEMP/noiselab-export"
keychain="$folder/ci.keychain-db"
profile=""
cleanup() {
  security delete-keychain "$keychain" 2>/dev/null || true
  if [[ -n "$profile" ]]; then rm -f "$profile"; fi
  rm -rf "$folder"
}
trap cleanup EXIT

printf '%s' "$APP_STORE_PROFILE" | base64 -D > "$folder/App.mobileprovision"
printf '%s' "$SIGNING_P12" | base64 -D > "$folder/identity.p12"
unset SIGNING_P12 APP_STORE_PROFILE
security cms -D -i "$folder/App.mobileprovision" > "$folder/profile.plist"
read_profile() { /usr/libexec/PlistBuddy -c "Print :$1" "$folder/profile.plist"; }
team="$(read_profile TeamIdentifier:0)"
uuid="$(read_profile UUID)"
name="$(read_profile Name)"
[[ "$team" =~ ^[A-Z0-9]{10}$ && "$uuid" =~ ^[0-9a-fA-F-]{36}$ ]]
echo "::add-mask::$team"
echo "::add-mask::$uuid"
[[ "$(read_profile Entitlements:application-identifier)" == "$team.$bundle" ]]
[[ "$(read_profile Entitlements:get-task-allow)" == false ]]
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profiles"
profile="$profiles/$uuid.mobileprovision"
cp "$folder/App.mobileprovision" "$profile"

password="$(openssl rand -hex 24)"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 1800 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$folder/identity.p12" -k "$keychain" -P "$SIGNING_PASSWORD" \
  -T /usr/bin/codesign -T /usr/bin/security >/dev/null
unset SIGNING_PASSWORD
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
unset password
security list-keychains -d user -s "$keychain" "$HOME/Library/Keychains/login.keychain-db"
security find-identity -v -p codesigning "$keychain" | grep -q 'Apple Distribution:'

xcodebuild -quiet -project NoiseLab.xcodeproj -scheme NoiseLab -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$archive" \
  DEVELOPMENT_TEAM="$team" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="Apple Distribution" PROVISIONING_PROFILE_SPECIFIER="$name" archive

# Export with the same profile. No Apple account or automatic certificate changes.
export_options="$folder/ExportOptions.plist"
python3 - "$team" "$bundle" "$uuid" "$export_options" <<'PY'
import plistlib, sys
team, bundle, uuid, path = sys.argv[1:]
with open(path, "wb") as file:
    plistlib.dump(dict(method="app-store-connect", destination="export", teamID=team,
                       signingStyle="manual", signingCertificate="Apple Distribution",
                       provisioningProfiles={bundle:uuid}, manageAppVersionAndBuildNumber=False),
                  file)
PY
xcodebuild -quiet -exportArchive -archivePath "$archive" -exportPath "$out" \
  -exportOptionsPlist "$export_options"
ditto -x -k "$out/NoiseLab.ipa" "$folder/ipa"
app="$folder/ipa/Payload/NoiseLab.app"
codesign --verify --deep --strict "$app"
codesign -d --xml --entitlements - "$app" > "$folder/entitlements.plist" 2>/dev/null
[[ "$(/usr/libexec/PlistBuddy -c 'Print :application-identifier' "$folder/entitlements.plist")" == "$team.$bundle" ]]
python3 - "$folder/entitlements.plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as file:
    actual = plistlib.load(file)
with open("NoiseLab/NoiseLab.entitlements", "rb") as file:
    expected = plistlib.load(file)
for key, value in expected.items():
    if actual.get(key) != value:
        raise SystemExit("Unexpected distribution entitlement: " + key)
print("Verified WeatherKit and iCloud Drive entitlements in signed IPA")
PY
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" == "$bundle" ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Info.plist")" == "$BUILD_NUMBER" ]]
plutil -lint "$app/PrivacyInfo.xcprivacy"
python3 Scripts/localizations.py "$app"
echo "Verified signed NoiseLab build $BUILD_NUMBER for App Store Connect."
