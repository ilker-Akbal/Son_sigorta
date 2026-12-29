#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
case "$mode" in
    simulator|simulator-build|device-archive|archive|testflight|app-store) ;;
    *) printf 'Usage: bash release/ios/build.sh simulator|simulator-build|device-archive|archive|testflight|app-store\n' >&2; exit 2 ;;
esac
[[ "$(uname -s)" == Darwin ]] || { printf 'macOS and Xcode are required.\n' >&2; exit 2; }

team="${SON_SIGORTA_APPLE_TEAM_ID:?Enter the Apple Team ID for Son Sigorta}"
[[ "$team" =~ ^[A-Z0-9]{10}$ ]] || { printf 'The Apple Team ID must have ten characters.\n' >&2; exit 2; }
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${SON_SIGORTA_GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
output="$root/build/idle-v3-2/ios"
stage="$(mktemp -d "${TMPDIR:-/tmp}/sons-idle.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT

if [[ "$mode" == app-store ]]; then
    : "${SON_SIGORTA_IOS_BUILD:?Choose an unused App Store Connect build number}"
fi
build_number="${SON_SIGORTA_IOS_BUILD:-5}"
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
    testflight|app-store)
        set +x
        [[ "$team" == "4WNJT722WH" ]] || { printf 'Distribution requires the Ilker Akbal team 4WNJT722WH.\n' >&2; exit 2; }
        : "${SON_SIGORTA_ASC_KEY_ID:?Missing App Store Connect Key ID}"
        : "${SON_SIGORTA_ASC_ISSUER_ID:?Missing App Store Connect Issuer ID}"
        : "${SON_SIGORTA_ASC_KEY_PATH:?Missing path to the App Store Connect private key}"
        [[ -s "$SON_SIGORTA_ASC_KEY_PATH" ]] || { printf 'App Store Connect key file is missing.\n' >&2; exit 2; }
        : "${SON_SIGORTA_PROFILE_UUID:?Expected the existing Son Sigorta App Store profile}"
        ;;
esac

redact_apple() {
    python3 -u -c '
import os, sys
values = [os.environ[name] for name in (
    "SON_SIGORTA_ASC_KEY_ID", "SON_SIGORTA_ASC_ISSUER_ID", "SON_SIGORTA_ASC_KEY_PATH"
) if os.environ.get(name)]
for line in sys.stdin:
    if any(field in line for field in ("Signing Identity:", "Provisioning Profile:", "Apple Development:", "Apple Distribution:")):
        continue
    for value in values:
        line = line.replace(value, "[REDACTED]")
    sys.stdout.write(line)
'
}

run_xcodebuild() {
    if [[ "$mode" == testflight || "$mode" == app-store ]]; then
        # Xcode echoes its invocation. Keep API identifiers and key paths out of logs.
        xcodebuild "$@" 2>&1 | redact_apple
    else
        xcodebuild "$@"
    fi
}

xcode_version="$(xcodebuild -version | awk 'NR == 1 {print $2}')"
ios_sdk="$(xcrun --sdk "$sdk" --show-sdk-version)"
[[ "${xcode_version%%.*}" -ge 26 && "${ios_sdk%%.*}" -ge 26 ]] || {
    printf 'Use Xcode 26 or later with iOS SDK 26 or later.\n' >&2
    exit 2
}
mkdir -p "$output"
xcode_dir="$(mktemp -d "$output/xcode-$mode.XXXXXXXX")"
cp -R "$root/art" "$root/data" "$root/addons" "$root/sim" "$root/ui" "$root/project.godot" "$root/export_presets.cfg" "$stage/"
grep -Fxq 'run/main_scene="res://ui/idle.tscn"' "$stage/project.godot"
grep -Fq 'res://ui/idle_screen.gd' "$stage/ui/idle.tscn"
grep -Fq 'com.sonsigorta.game.remove_ads' "$stage/data/iap_products.json"
plugin="$stage/ios/plugins/SonStoreKit"
if [[ "$sdk" == iphonesimulator && -n "${SON_SIGORTA_BUILT_SIM_STOREKIT:-}" ]]; then
    mkdir -p "$plugin"
    cp "$SON_SIGORTA_BUILT_SIM_STOREKIT/libSonStoreKit.a" "$SON_SIGORTA_BUILT_SIM_STOREKIT/SonStoreKit.gdip" "$plugin/"
else
    store_mode=default
    if [[ "$mode" == testflight || "$mode" == app-store || "$mode" == device-archive || "$mode" == archive ]]; then
        # This flag enables native iphoneos checkout; it does not select a
        # StoreKit environment. Apple selects Sandbox/TestFlight/production.
        # Local StoreKit configuration is compiled only for simulator tests.
        store_mode=testflight
    fi
    python3 "$root/release/ios/storekit/build.py" "$plugin" "$sdk" "$store_mode"
fi
SON_SIGORTA_APPLE_TEAM_ID="$team" python3 - "$stage/export_presets.cfg" "$build_number" <<'PY'
import configparser
import os
import re
import sys
from pathlib import Path

preset = Path(sys.argv[1])
text = preset.read_text(encoding="utf-8")
config = configparser.ConfigParser(interpolation=None, strict=True)
config.read_string(text)
ios = [section for section in config.sections()
       if re.fullmatch(r"preset\.\d+", section) and config[section].get("platform") == '"iOS"']
if len(ios) != 1 or config[ios[0]].get("name") != '"iOS RC2"':
    raise SystemExit("Expected one iOS RC2 export preset.")
options = ios[0] + ".options"
if (config[options].get("application/bundle_identifier") != '"com.sonsigorta.game"'
        or config[options].get("plugins/SonStoreKit") != "true"):
    raise SystemExit("The iOS preset must retain the Son Sigorta identity and StoreKit plugin.")
section = re.search(r"^\[" + re.escape(options) + r"\]\n(.*?)(?=^\[|\Z)", text, re.M | re.S)
if section is None:
    raise SystemExit("Missing iOS export options.")
body = section[1]
team = os.environ["SON_SIGORTA_APPLE_TEAM_ID"]
for pattern, replacement in (
    (r'^application/app_store_team_id=""$', f'application/app_store_team_id="{team}"'),
    (r'^application/version="[1-9][0-9]{0,3}"$', f'application/version="{sys.argv[2]}"'),
):
    body, count = re.subn(pattern, lambda _: replacement, body, flags=re.M)
    if count != 1:
        raise SystemExit("Expected one empty team and one build number inside the iOS preset.")
preset.write_text(text[:section.start(1)] + body + text[section.end(1):], encoding="utf-8")
PY

"$godot" --headless --path "$stage" --editor --import --quit 2>&1 | tee "$xcode_dir/import.log"
"$godot" --headless --path "$stage" --export-release 'iOS RC2' "$xcode_dir/SonSigorta.ipa" 2>&1 | tee "$xcode_dir/export.log"
project="$xcode_dir/SonSigorta.xcodeproj"
test -d "$project"
python3 -m unittest discover -s "$root/release/ios/ads" -p 'test_*.py'
python3 "$root/release/ios/ads/prepare.py" "$xcode_dir" "$sdk" "$mode"
bundle_id="com.sonsigorta.game"
link_map="$xcode_dir/SonSigorta-LinkMap.txt"
link_settings=(LD_GENERATE_MAP_FILE=YES "LD_MAP_FILE_PATH=$link_map")
# The static SDK slices must match the Xcode destination. Preserve the Godot
# linker flags, including its own native plugin and Swift compatibility flags.
ads_flags='$(inherited) -ObjC -F"$(PROJECT_DIR)/AdSDK" "$(PROJECT_DIR)/AdSDK/AdsBridge.o" -framework GoogleMobileAds -framework UserMessagingPlatform -lsqlite3 -lz'
for framework in AdSupport AppTrackingTransparency AudioToolbox AVFoundation CFNetwork CoreGraphics CoreMedia CoreTelephony CoreVideo Foundation JavaScriptCore MediaPlayer MessageUI MobileCoreServices Network QuartzCore SafariServices Security StoreKit SystemConfiguration UIKit WebKit; do
    ads_flags="$ads_flags -framework $framework"
done
link_settings+=("OTHER_LDFLAGS=$ads_flags")

if [[ "$sdk" == iphonesimulator ]]; then
    python3 "$root/release/ios/simulator_engine.py" "$xcode_dir" "${SON_SIGORTA_SIM_ENGINE_CACHE:-$stage/simulator-libs}"
    # Godot emits the device's VALID_ARCHS even for a simulator build. Build one
    # native simulator slice, then use the selected phone's UDID for installation.
    sim_arch="$(uname -m)"
    xcodebuild -project "$project" -scheme SonSigorta -configuration Release \
        -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath "$xcode_dir/DerivedData" \
        ARCHS="$sim_arch" VALID_ARCHS="$sim_arch" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO "${link_settings[@]}" build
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
        testflight|app-store)
            # Carry the app's provisioned identity and entitlements into export.
            archive_settings+=(CODE_SIGN_STYLE=Manual CODE_SIGNING_ALLOWED=YES
                "CODE_SIGN_IDENTITY=Apple Distribution" "PROVISIONING_PROFILE_SPECIFIER=$SON_SIGORTA_PROFILE_UUID")
            ;;
    esac
    run_xcodebuild -project "$project" -scheme SonSigorta -configuration Release \
        -destination 'generic/platform=iOS' -archivePath "$archive" \
        "${archive_settings[@]}" "${link_settings[@]}" archive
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
python3 "$root/release/ios/ads/privacy.py" "$xcode_dir" "$app"
[[ "$(plist_value GADApplicationIdentifier)" == 'ca-app-pub-6107626869594815~5321381801' ]]
if [[ "$mode" == archive || "$mode" == app-store ]]; then
    [[ "$(plist_value SonAdChannel)" == production ]]
else
    [[ "$(plist_value SonAdChannel)" == google-test ]]
fi
test -s "$app/SonSigorta.pck"
LC_ALL=C grep -aFq 'ui/idle.tscn' "$app/SonSigorta.pck"
LC_ALL=C grep -aFq 'data/iap_products.json' "$app/SonSigorta.pck"
printf 'Idle scene, catalogue and AdMob %s verified.\n' "$(plist_value SonAdChannel)"
executable="$app/$(plist_value CFBundleExecutable)"
lipo -archs "$executable"
# Release executables may be stripped. Check live linker symbols, excluding the
# separate dead-stripped section, and the executable's actual StoreKit dependency.
LC_ALL=C awk '/^# Symbols:/{live=1; next} /^# Dead Stripped Symbols:/{live=0} live{print}' \
    "$link_map" > "$stage/linked-symbols.txt"
for symbol in __Z18register_son_storev _son_store_command _son_store_drain _son_ads_start _son_ads_show _son_ads_events _son_ads_ack; do
    LC_ALL=C grep -aEq "[[:space:]]${symbol}$" "$stage/linked-symbols.txt" || {
        printf 'Missing native bridge symbol: %s\n' "$symbol" >&2
        exit 1
    }
done
xcrun otool -L "$executable" > "$xcode_dir/linked-frameworks.txt"
grep -F '/StoreKit.framework/StoreKit' "$xcode_dir/linked-frameworks.txt"
printf '%s\n' 'Verified the native SonStoreKit bridge and StoreKit framework in the app.'

if [[ "$sdk" == iphoneos ]]; then
    if find "$app" \( -name '*.storekit' -o -name '*.save' -o -name '*.p8' -o -name '*StoreKitTest*' \) -print -quit | grep -q .; then
        printf 'Unexpected simulator or private file in the device app.\n' >&2
        exit 1
    fi
    if grep -Fq 'StoreKitTest.framework' "$xcode_dir/linked-frameworks.txt"; then
        printf 'Unexpected test framework in the device app.\n' >&2
        exit 1
    fi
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
    testflight|app-store)
        codesign --verify --deep --strict "$app"
        codesign -dv --verbose=4 "$app" 2>&1 | grep -Fxq "TeamIdentifier=$team"
        printf '%s\n' 'Verified provisioned Son Sigorta archive signature.'
        options="$stage/Distribution.plist"
        python3 - "$options" "$team" "$SON_SIGORTA_PROFILE_UUID" <<'PYOPTIONS'
import plistlib
import sys
options = dict(method="app-store-connect", destination="export", signingStyle="manual",
               teamID=sys.argv[2], manageAppVersionAndBuildNumber=False,
               signingCertificate="Apple Distribution", provisioningProfiles={"com.sonsigorta.game": sys.argv[3]})
with open(sys.argv[1], "wb") as stream:
    plistlib.dump(options, stream)
PYOPTIONS
        run_xcodebuild -exportArchive -archivePath "$archive" -exportPath "$xcode_dir/export" \
            -exportOptionsPlist "$options"
        ipa="$xcode_dir/export/SonSigorta.ipa"
        test -s "$ipa"
        ditto -x -k "$ipa" "$stage/verify"
        signed="$stage/verify/Payload/SonSigorta.app"
        codesign --verify --deep --strict "$signed"
        python3 "$root/release/ios/ads/privacy.py" "$xcode_dir" "$signed"
        codesign -dv --verbose=4 "$signed" 2> "$stage/signature.txt"
        codesign -d --entitlements :- "$signed" > "$stage/signed-entitlements.plist" 2>/dev/null
        grep -Fxq "TeamIdentifier=$team" "$stage/signature.txt"
        grep -Eq '^Authority=(Apple Distribution|iPhone Distribution):' "$stage/signature.txt"
        security cms -D -i "$signed/embedded.mobileprovision" > "$stage/profile.plist"
        python3 - "$signed" "$stage/profile.plist" "$team" "$build_number" "$(plist_value SonAdChannel)" <<'PY'
import plistlib, sys
from pathlib import Path
app, profile, team, number, ad_channel = sys.argv[1:]
info = plistlib.loads((Path(app) / "Info.plist").read_bytes())
provision = plistlib.loads(Path(profile).read_bytes())
entitlements = provision["Entitlements"]
signed = plistlib.loads(Path(profile).with_name("signed-entitlements.plist").read_bytes())
if (signed.get("application-identifier") != team + ".com.sonsigorta.game"
        or signed.get("com.apple.developer.team-identifier") != team or signed.get("get-task-allow")
        or not signed.get("beta-reports-active")):
    raise SystemExit("Unexpected distribution entitlements on the main executable.")
if (info["CFBundleIdentifier"] != "com.sonsigorta.game" or info["CFBundleVersion"] != number
        or info["CFBundleShortVersionString"] != "1.0.0" or info["DTPlatformName"] != "iphoneos"
        or provision["TeamIdentifier"] != [team] or provision.get("ProvisionedDevices")
        or provision.get("ProvisionsAllDevices") or entitlements.get("get-task-allow", False)
        or entitlements["application-identifier"] != team + ".com.sonsigorta.game"
        or not entitlements.get("beta-reports-active") or info.get("SonAdChannel") != ad_channel):
    raise SystemExit("Unexpected team, version, identity or distribution profile.")
print("Verified Apple Distribution signature and App Store profile for Son Sigorta 1.0.0 (" + number + "), ads: " + ad_channel + ".")
PY
        export API_PRIVATE_KEYS_DIR="$stage/private_keys"
        mkdir -m 700 "$API_PRIVATE_KEYS_DIR"
        ln -s "$SON_SIGORTA_ASC_KEY_PATH" "$API_PRIVATE_KEYS_DIR/AuthKey_${SON_SIGORTA_ASC_KEY_ID}.p8"
        printf '%s\n' 'Validating the signed IPA with App Store Connect.'
        xcrun altool --validate-app -t ios -f "$ipa" --apiKey "$SON_SIGORTA_ASC_KEY_ID" \
            --apiIssuer "$SON_SIGORTA_ASC_ISSUER_ID" 2>&1 | redact_apple
        printf '%s\n' 'Uploading verified Son Sigorta IPA to App Store Connect.'
        xcrun altool --upload-app -t ios -f "$ipa" --apiKey "$SON_SIGORTA_ASC_KEY_ID" \
            --apiIssuer "$SON_SIGORTA_ASC_ISSUER_ID" 2>&1 | redact_apple
        ;;
esac
printf '%s\n' "$xcode_dir"
