#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
case "$mode" in
    simulator|simulator-build|archive) ;;
    *) printf 'Usage: bash release/ios/build.sh simulator|simulator-build|archive\n' >&2; exit 2 ;;
esac
[[ "$(uname -s)" == Darwin ]] || { printf 'macOS and Xcode are required.\n' >&2; exit 2; }

team="${SON_SIGORTA_APPLE_TEAM_ID:?Enter the Apple Team ID for Son Sigorta}"
[[ "$team" =~ ^[A-Z0-9]{10}$ ]] || { printf 'The Apple Team ID must have ten characters.\n' >&2; exit 2; }
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${SON_SIGORTA_GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
output="$root/build/releases/1.0.0-RC2/ios"
stage="$(mktemp -d "${TMPDIR:-/tmp}/sons-rc2.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT

sdk=iphoneos
if [[ "$mode" != archive ]]; then
    sdk=iphonesimulator
    device="${SON_SIGORTA_SIMULATOR_UDID:?Select an iPhone simulator with xcrun simctl list devices available}"
else
    options="${SON_SIGORTA_EXPORT_OPTIONS_PLIST:?Set the absolute path to the Son Sigorta ExportOptions.plist}"
    plutil -lint "$options"
fi
xcode_version="$(xcodebuild -version | awk 'NR == 1 {print $2}')"
ios_sdk="$(xcrun --sdk "$sdk" --show-sdk-version)"
[[ "${xcode_version%%.*}" -ge 26 && "${ios_sdk%%.*}" -ge 26 ]] || {
    printf 'Use Xcode 26 or later with iOS SDK 26 or later.\n' >&2
    exit 2
}
mkdir -p "$output"
xcode_dir="$(mktemp -d "$output/xcode-$mode.XXXXXXXX")"
cp -R "$root/art" "$root/data" "$root/addons" "$root/sim" "$root/ui" "$root/main.tscn" "$root/project.godot" "$root/export_presets.cfg" "$stage/"
plugin="$stage/ios/plugins/SonStoreKit"
if [[ "$sdk" == iphonesimulator && -n "${SON_SIGORTA_BUILT_SIM_STOREKIT:-}" ]]; then
    mkdir -p "$plugin"
    cp "$SON_SIGORTA_BUILT_SIM_STOREKIT/libSonStoreKit.a" "$SON_SIGORTA_BUILT_SIM_STOREKIT/SonStoreKit.gdip" "$plugin/"
else
    python3 "$root/release/ios/storekit/build.py" "$plugin" "$sdk"
fi
SON_SIGORTA_APPLE_TEAM_ID="$team" python3 - "$stage/export_presets.cfg" <<'PY'
import os
import sys
from pathlib import Path

preset = Path(sys.argv[1])
text = preset.read_text(encoding="utf-8")
placeholder = 'application/app_store_team_id=""'
if text.count(placeholder) != 1:
    raise SystemExit("Expected a single empty Son Sigorta Apple Team ID.")
team = os.environ["SON_SIGORTA_APPLE_TEAM_ID"]
preset.write_text(text.replace(placeholder, f'application/app_store_team_id="{team}"'), encoding="utf-8")
PY

"$godot" --headless --path "$stage" --editor --import --quit 2>&1 | tee "$xcode_dir/import.log"
"$godot" --headless --path "$stage" --export-release 'iOS RC2' "$xcode_dir/SonSigorta.ipa" 2>&1 | tee "$xcode_dir/export.log"
project="$xcode_dir/SonSigorta.xcodeproj"
test -d "$project"
bundle_id="com.sonsigorta.game"

if [[ "$mode" != archive ]]; then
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
    xcodebuild -project "$project" -scheme SonSigorta -configuration Release \
        -destination 'generic/platform=iOS' -archivePath "$archive" \
        "DEVELOPMENT_TEAM=$team" archive
    app="$archive/Products/Applications/SonSigorta.app"
    codesign --verify --deep --strict "$app"
    xcodebuild -exportArchive -archivePath "$archive" -exportPath "$xcode_dir/export" -exportOptionsPlist "$options"
    find "$xcode_dir/export" -name '*.ipa' -exec shasum -a 256 {} \;
fi

plist="$app/Info.plist"
plist_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }
[[ "$(plist_value CFBundleIdentifier)" == "$bundle_id" ]]
[[ "$(plist_value CFBundleShortVersionString)" == 1.0.0 ]]
[[ "$(plist_value CFBundleVersion)" == 2 ]]
[[ "$(plist_value UIDeviceFamily:0)" == 1 ]]
test -z "$(plist_value UIDeviceFamily:1 2>/dev/null || true)"
plutil -lint "$app/PrivacyInfo.xcprivacy"
lipo -archs "$app/$(plist_value CFBundleExecutable)"
printf '%s\n' "$xcode_dir"
