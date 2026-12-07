#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
case "$mode" in
    simulator|simulator-build|device-archive|archive|testflight) ;;
    *) printf 'Usage: bash release/ios/build.sh simulator|simulator-build|device-archive|archive|testflight\n' >&2; exit 2 ;;
esac
[[ "$(uname -s)" == Darwin ]] || { printf 'macOS and Xcode are required.\n' >&2; exit 2; }

team="${SON_SIGORTA_APPLE_TEAM_ID:?Enter the Apple Team ID for Son Sigorta}"
[[ "$team" =~ ^[A-Z0-9]{10}$ ]] || { printf 'The Apple Team ID must have ten characters.\n' >&2; exit 2; }
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${SON_SIGORTA_GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
output="$root/build/releases/1.0.0-RC1/ios"
stage="$(mktemp -d "${TMPDIR:-/tmp}/sons-rc1.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT

build_number="${SON_SIGORTA_IOS_BUILD:-1}"
[[ "$build_number" =~ ^[1-9][0-9]{0,3}$ ]] || { printf 'Expected an iOS build number from 1 through 9999.\n' >&2; exit 2; }

sdk=iphoneos
case "$mode" in
    simulator|simulator-build)
        sdk=iphonesimulator
        device="${SON_SIGORTA_SIMULATOR_UDID:?Select an iPhone simulator with xcrun simctl list devices available}"
        ;;
    archive)
        options="${SON_SIGORTA_EXPORT_OPTIONS_PLIST:?Set the absolute path to the Son Sigorta ExportOptions.plist}"
        plutil -lint "$options"
        ;;
    testflight)
        [[ "$team" == "4WNJT722WH" ]] || { printf 'TestFlight requires the Ilker Akbal team 4WNJT722WH.\n' >&2; exit 2; }
        : "${SON_SIGORTA_ASC_KEY_ID:?Missing App Store Connect Key ID}"
        : "${SON_SIGORTA_ASC_ISSUER_ID:?Missing App Store Connect Issuer ID}"
        : "${SON_SIGORTA_ASC_KEY_PATH:?Missing path to the App Store Connect private key}"
        [[ -s "$SON_SIGORTA_ASC_KEY_PATH" ]] || { printf 'App Store Connect key file is missing.\n' >&2; exit 2; }
        apple_auth=(-allowProvisioningUpdates -authenticationKeyPath "$SON_SIGORTA_ASC_KEY_PATH"
            -authenticationKeyID "$SON_SIGORTA_ASC_KEY_ID" -authenticationKeyIssuerID "$SON_SIGORTA_ASC_ISSUER_ID")
        ;;
esac
xcode_version="$(xcodebuild -version | awk 'NR == 1 {print $2}')"
ios_sdk="$(xcrun --sdk "$sdk" --show-sdk-version)"
[[ "${xcode_version%%.*}" -ge 26 && "${ios_sdk%%.*}" -ge 26 ]] || {
    printf 'Use Xcode 26 or later with iOS SDK 26 or later.\n' >&2
    exit 2
}
mkdir -p "$output"
xcode_dir="$(mktemp -d "$output/xcode-$mode.XXXXXXXX")"
cp -R "$root/art" "$root/data" "$root/sim" "$root/ui" "$root/main.tscn" "$root/project.godot" "$root/export_presets.cfg" "$stage/"
SON_SIGORTA_APPLE_TEAM_ID="$team" python3 - "$stage/export_presets.cfg" "$build_number" <<'PY'
import os
import sys
from pathlib import Path

preset = Path(sys.argv[1])
text = preset.read_text(encoding="utf-8")
placeholder = 'application/app_store_team_id=""'
if text.count(placeholder) != 1:
    raise SystemExit("Expected a single empty Son Sigorta Apple Team ID.")
team = os.environ["SON_SIGORTA_APPLE_TEAM_ID"]
text = text.replace(placeholder, f'application/app_store_team_id="{team}"')
version = 'application/version="1"'
if text.count(version) != 1:
    raise SystemExit("Expected a single iOS build number in the project preset.")
preset.write_text(text.replace(version, f'application/version="{sys.argv[2]}"'), encoding="utf-8")
PY

"$godot" --headless --path "$stage" --editor --import --quit 2>&1 | tee "$xcode_dir/import.log"
"$godot" --headless --path "$stage" --export-release 'iOS RC1' "$xcode_dir/SonSigorta.ipa" 2>&1 | tee "$xcode_dir/export.log"
project="$xcode_dir/SonSigorta.xcodeproj"
test -d "$project"
bundle_id="com.sonsigorta.game"

if [[ "$sdk" == iphonesimulator ]]; then
    python3 "$root/release/ios/simulator_engine.py" "$xcode_dir" "${SON_SIGORTA_SIM_ENGINE_CACHE:-$stage/simulator-libs}"
    xcodebuild -project "$project" -scheme SonSigorta -configuration Release \
        -sdk iphonesimulator -destination "id=$device" -derivedDataPath "$xcode_dir/DerivedData" \
        ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build
    app="$xcode_dir/DerivedData/Build/Products/Release-iphonesimulator/SonSigorta.app"
    if [[ "$mode" == simulator ]]; then
        xcrun simctl bootstatus "$device" -b
        xcrun simctl install "$device" "$app"
        xcrun simctl launch "$device" "$bundle_id"
    fi
else
    archive="$xcode_dir/SonSigorta.xcarchive"
    archive_settings=("DEVELOPMENT_TEAM=$team")
    case "$mode" in
        device-archive) archive_settings+=(CODE_SIGNING_ALLOWED=NO) ;;
        testflight)
            # A device archive can be signed for distribution during export when
            # the app has no additional entitlements. If capabilities are added,
            # sign the archive first so Xcode carries them into distribution.
            entitlement_file="$xcode_dir/SonSigorta/SonSigorta.entitlements"
            has_entitlements="$(python3 -c 'import pathlib, plistlib, sys; print(bool(plistlib.loads(pathlib.Path(sys.argv[1]).read_bytes())))' "$entitlement_file")"
            if [[ "$has_entitlements" == True ]]; then
                archive_settings+=(CODE_SIGN_STYLE=Automatic "CODE_SIGN_IDENTITY=Apple Development" "${apple_auth[@]}")
            else
                archive_settings+=(CODE_SIGNING_ALLOWED=NO)
            fi
            ;;
    esac
    xcodebuild -project "$project" -scheme SonSigorta -configuration Release \
        -destination 'generic/platform=iOS' -archivePath "$archive" "${archive_settings[@]}" archive
    app="$archive/Products/Applications/SonSigorta.app"
fi

plist="$app/Info.plist"
plist_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }
[[ "$(plist_value CFBundleIdentifier)" == "$bundle_id" ]]
[[ "$(plist_value CFBundleShortVersionString)" == 1.0.0 ]]
[[ "$(plist_value CFBundleVersion)" == "$build_number" ]]
[[ "$(plist_value UIDeviceFamily:0)" == 1 ]]
test -z "$(plist_value UIDeviceFamily:1 2>/dev/null || true)"
plutil -lint "$app/PrivacyInfo.xcprivacy"
executable="$app/$(plist_value CFBundleExecutable)"
lipo -archs "$executable"
if [[ "$sdk" == iphoneos ]]; then
    [[ "$(lipo -archs "$executable")" == arm64 ]]
    [[ "$(plist_value DTPlatformName)" == iphoneos ]]
    [[ "$(plist_value CFBundleSupportedPlatforms:0)" == iPhoneOS ]]
    /usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleIdentifier" "$archive/Info.plist" | grep -Fx "$bundle_id"
    printf 'Verified iPhoneOS archive for %s version %s (%s), arm64.\n' "$bundle_id" "$(plist_value CFBundleShortVersionString)" "$build_number"
fi

case "$mode" in
    archive)
        codesign --verify --deep --strict "$app"
        xcodebuild -exportArchive -archivePath "$archive" -exportPath "$xcode_dir/export" -exportOptionsPlist "$options"
        find "$xcode_dir/export" -name '*.ipa' -exec shasum -a 256 {} \;
        ;;
    testflight)
        if [[ "$has_entitlements" == True ]]; then
            codesign --verify --deep --strict "$app"
            codesign -dv --verbose=4 "$app" 2>&1 | grep -Fx "TeamIdentifier=$team"
        fi
        options="$stage/TestFlight.plist"
        python3 - "$options" "$team" <<'PYOPTIONS'
import plistlib
import sys
with open(sys.argv[1], "wb") as stream:
    plistlib.dump(dict(method="app-store-connect", destination="upload", signingStyle="automatic",
                       teamID=sys.argv[2], manageAppVersionAndBuildNumber=False), stream)
PYOPTIONS
        xcodebuild -exportArchive -archivePath "$archive" -exportPath "$xcode_dir/export" \
            -exportOptionsPlist "$options" "${apple_auth[@]}"
        ;;
esac
printf '%s\n' "$xcode_dir"
