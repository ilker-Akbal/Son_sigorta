#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
scratch="${RUNNER_TEMP:?This script runs on the isolated Actions runner}/son-sigorta-ios"
output="$root/build/ios-acceptance"
evidence="$output/evidence"
store="$output/app-store"
tools="$scratch/tools"
support="$root/release/ios/runner_support.py"
godot="$tools/Godot.app/Contents/MacOS/Godot"
devices="$scratch/iphones.tsv"
harness="$scratch/harness"
bundle="com.sonsigorta.game"

mkdir -p "$evidence" "$scratch"
touch "$root/build/.gdignore"

inventory() {
    local sdk
    sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"
    {
        printf 'Commit %s\nRunner %s\n' "${GITHUB_SHA:?}" "${RUNNER_ARCH:-unknown}"
        sw_vers
        uname -m
        xcodebuild -version
        printf 'iOS device SDK %s\niOS simulator SDK %s\n' "$(xcrun --sdk iphoneos --show-sdk-version)" "$sdk"
        xcrun simctl list runtimes available
        xcrun simctl list devices available
    } | tee "$evidence/toolchain.txt"
    [[ "${sdk%%.*}" -ge 26 ]]
    xcrun simctl list devices available -j > "$scratch/devices.json"
    python3 "$support" devices "$scratch/devices.json" "$sdk" | tee "$devices" "$evidence/iphones.tsv"
}

fetch() {
    local url="$1" hash="$2" file="$3"
    curl --fail --silent --show-error --location --retry 3 --connect-timeout 30 "$url" --output "$file"
    printf '%s  %s\n' "$hash" "$file" | shasum -a 256 -c -
}

install_xcodegen() {
    mkdir -p "$tools"
    fetch "https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip" \
        ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53 "$tools/xcodegen.zip"
    ditto -x -k "$tools/xcodegen.zip" "$tools"
    rm -- "$tools/xcodegen.zip"
}

install_godot() {
    local engine templates base installed
    base="https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable"
    engine=Godot_v4.7.2-stable_macos.universal.zip
    templates=Godot_v4.7.2-stable_export_templates.tpz
    installed="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
    mkdir -p "$tools" "$installed"
    fetch "$base/$engine" c58a24e31d720be9d62f60cb5627c4e695fb72f21b0cfe1bc9ccaa9a3b3ba63e "$tools/$engine"
    fetch "$base/$templates" f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011 "$tools/$templates"
    ditto -x -k "$tools/$engine" "$tools"
    unzip -p "$tools/$templates" templates/ios.zip > "$installed/ios.zip"
    rm -- "$tools/$engine" "$tools/$templates"
    test "$("$godot" --version)" = 4.7.2.stable.official.ed1daf0bf
}

install_tools() {
    local installed library entry slices
    install_godot
    install_xcodegen
    installed="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
    {
        "$godot" --version
        "$tools/xcodegen/bin/xcodegen" --version
        for library in libgodot libgodot_camera; do
            entry="$(unzip -Z1 "$installed/ios.zip" | awk -v lib="$library" '$0 ~ (lib "\\.ios\\.release\\.xcframework/[^/]*/" lib "\\.a$") && /simulator/ {print}')"
            if [[ -z "$entry" ]]; then
                printf 'No release simulator slice for %s in the official template.\n' "$library" >&2
                exit 1
            fi
            unzip -p "$installed/ios.zip" "$entry" > "$tools/$library.a"
            slices="$(xcrun lipo -archs "$tools/$library.a")"
            printf '%s %s\n' "$entry" "$slices"
            # The official 4.7.2 template ships an x86_64 simulator binary.
            # build.sh supplies the same-revision arm64 slice when the export needs it.
            rm -- "$tools/$library.a"
        done
    } | tee "$evidence/godot-and-template.txt"
}

regressions() {
    local test
    if [[ "${SON_SIGORTA_UI_ONLY:-0}" == 1 ]]; then
        "$godot" --headless --path "$root" --editor --import --quit 2>&1 | tee "$evidence/import.log"
        "$godot" --headless --fixed-fps 60 --path "$root" --script res://tests/campaign_ui.gd \
            -- "--ios-fixtures=$scratch/fixtures" --shop-only 2>&1 | tee "$evidence/shop-fixture.log"
        test -s "$scratch/fixtures/market/slot-a.save"
        return
    fi
    python3 -B release/iap_catalog.py
    "$godot" --headless --path "$root" --editor --import --quit 2>&1 | tee "$evidence/import.log"
    "$godot" --headless --path "$root" --check-only --script res://release/ios/check_save.gd
    python3 -B -m unittest discover -s tests -p test_play_verifier.py -v 2>&1 | tee "$evidence/play-verifier.log"
    for test in phase1 phase2 phase3 phase4 phase5 iap shop_layout; do
        "$godot" --headless --fixed-fps 60 --path "$root" --script "res://tests/$test.gd" 2>&1 | tee "$evidence/$test.log"
    done
    "$godot" --headless --fixed-fps 60 --path "$root" --script res://tests/campaign_ui.gd \
        -- "--ios-fixtures=$scratch/fixtures" 2>&1 | tee "$evidence/campaign-ui.log"
}

boot_phone() {
    local phone="$1"
    python3 "$support" boot "$phone"
    if ! xcrun simctl status_bar "$phone" override --time 9:41 --batteryLevel 100; then
        printf '%s\n' 'Simulator status bar override was unavailable. Continuing with the device status bar.'
    fi
}

ui_test() {
    local phone="$1" label="$2" method="$3" result attachments
    result="$scratch/$label-$method.xcresult"
    attachments="$scratch/$label-$method-attachments"
    if ! xcodebuild test-without-building -xctestrun "$(cat "$scratch/xctestrun.txt")" \
        -destination "id=$phone" -parallel-testing-enabled NO \
        "-only-testing:AcceptanceUITests/AcceptanceTests/$method" \
        -resultBundlePath "$result" 2>&1 | tee "$evidence/$label-$method.log"; then
        if [[ -d "$result" ]]; then
            ditto -c -k --keepParent "$result" "$evidence/$label-$method-failed.xcresult.zip" || true
            xcrun xcresulttool export attachments --path "$result" \
                --output-path "$evidence/$label-$method-failed-attachments" || true
        fi
        return 1
    fi
    xcrun xcresulttool export attachments --path "$result" --output-path "$attachments"
}

pngs() {
    local label="$1" test="$2" width="$3" height="$4" destination="$5"
    shift 5
    python3 "$support" capture "$scratch/$label-$test-attachments" "$destination" "$tools/opaque_png" \
        "$width" "$height" "$@" | tee -a "$evidence/$label-pngs.txt"
}

prepare_harness() {
    mkdir -p "$harness"
    cp "$root/release/ios/acceptance/"* "$harness/"
    cp "$root/release/ios/storekit/StoreBridge.swift" "$root/data/iap_products.json" "$harness/"
    python3 "$root/release/ios/storekit/local_fixture.py" "$harness/iap_products.json" "$harness/LocalProducts.storekit"
    (cd "$harness" && "$tools/xcodegen/bin/xcodegen" generate)
}

probe() {
    local label model phone runtime width height project xctestrun
    IFS=$'\t' read -r label model phone runtime width height < "$devices"
    prepare_harness
    project="$harness/SonSigortaAcceptance.xcodeproj"
    xcrun swiftc "$root/release/ios/opaque_png.swift" -o "$tools/opaque_png"
    xcodebuild build-for-testing -project "$project" -scheme Acceptance -configuration Debug \
        -destination "id=$phone" -derivedDataPath "$harness/DerivedData" \
        ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- 2>&1 | tee "$evidence/harness-build.log"
    xctestrun="$(find "$harness/DerivedData/Build/Products" -maxdepth 1 -name '*.xctestrun' -print)"
    test -f "$xctestrun"
    printf '%s\n' "$xctestrun" > "$scratch/xctestrun.txt"
    if [[ "${SON_SIGORTA_UI_ONLY:-0}" == 1 ]]; then return; fi
    boot_phone "$phone" 2>&1 | tee "$evidence/$label-boot.log"
    ui_test "$phone" "$label" testHarnessProbe
    pngs "$label" testHarnessProbe "$width" "$height" "$evidence/preflight" probe-touch
}

local_store() {
    local label model phone runtime width height compatible
    IFS=$'\t' read -r label model phone runtime width height < "$devices"
    compatible="$scratch/storekit-phones.tsv"
    # FB22237318 prevents command-line StoreKitTest on affected simulator runtimes.
    if [[ "$runtime" == 26.[345]* && -d /Applications/Xcode_26.2.app/Contents/Developer ]] \
            && python3 "$support" devices "$scratch/devices.json" 26.2 > "$compatible" \
            && grep -Fq $'\t26.2\t' "$compatible"; then
        export DEVELOPER_DIR=/Applications/Xcode_26.2.app/Contents/Developer
        IFS=$'\t' read -r label model phone runtime width height < "$compatible"
    fi
    install_xcodegen
    prepare_harness
    { xcodebuild -version; printf 'iPhone 17 Pro, iOS %s, SDK %s\n' "$runtime" "$(xcrun --sdk iphonesimulator --show-sdk-version)"; } \
        | tee "$evidence/storekit-$runtime-environment.txt"
    boot_phone "$phone"
    xcodebuild test -project "$harness/SonSigortaAcceptance.xcodeproj" -scheme StoreProof \
        -destination "id=$phone" -derivedDataPath "$scratch/storekit-$runtime" -parallel-testing-enabled NO \
        CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- \
        -resultBundlePath "$scratch/storekit-$runtime.xcresult" 2>&1 | tee "$evidence/storekit-$runtime.log"
}

save_proof() {
    local phone="$1" phase="$2" container directory
    container="$(xcrun simctl get_app_container "$phone" "$bundle" data)"
    directory="$(python3 "$support" save-directory "$container")"
    "$godot" --headless --path "$root" --script res://release/ios/check_save.gd -- "$directory" "$phase"
}

configure_ui_target() {
    python3 - "$(cat "$scratch/xctestrun.txt")" "$1" "${2:-}" <<'PY'
import json
import plistlib
from pathlib import Path
import sys

test_config = Path(sys.argv[1])
contents = plistlib.loads(test_config.read_bytes())
if "TestConfigurations" in contents:
    targets = [target for config in contents["TestConfigurations"] for target in config["TestTargets"]]
else:
    # Xcode uses the top-level target layout when the scheme has no test plan.
    targets = [target for target in contents.values() if isinstance(target, dict) and "TestBundlePath" in target]
if not targets:
    raise SystemExit("No test targets found in the generated .xctestrun file")
for target in targets:
    if sys.argv[2]:
        # SKTestSession in UI tests controls the app under test. The tiny probe
        # host is not the Godot application making Product.products requests.
        target["UITargetAppPath"] = sys.argv[2]
        target["UITargetAppBundleIdentifier"] = "com.sonsigorta.game"
    if sys.argv[3]:
        record = next(json.loads(line) for line in Path(sys.argv[3]).read_text().splitlines() if line.startswith("{"))
        target.setdefault("EnvironmentVariables", {})["SON_SIGORTA_SAVED_PROGRESS"] = str(record["bread_progress"])
with test_config.open("wb") as stream:
    plistlib.dump(contents, stream)
PY
}

play_phone() {
    local label="$1" phone="$2" width="$3" height="$4" app="$5"
    local container
    local captures="$store/$label"
    local results="$evidence/$label"
    mkdir -p "$results"
    boot_phone "$phone"
    xcrun simctl install "$phone" "$app"
    if [[ "${SON_SIGORTA_VERIFIED_GAMEPLAY:-none}" == both ||
          ( "${SON_SIGORTA_VERIFIED_GAMEPLAY:-none}" == pro && "$label" == iphone-17-pro ) ]]; then
        ui_test "$phone" "$label" testCreateShopSaveDirectory
        printf '%s\n' "Using prior main-game evidence for $label. Running the shop only."
    else
        ui_test "$phone" "$label" testFreshTurkishAndSave
        save_proof "$phone" active | tee "$results/saved-active-v4.txt"
        configure_ui_target "$app" "$results/saved-active-v4.txt"
        pngs "$label" testFreshTurkishAndSave "$width" "$height" "$results" menu-tr active-paused-tr
        pngs "$label" testFreshTurkishAndSave "$width" "$height" "$captures/tr-TR" tr-01-cinar

        ui_test "$phone" "$label" testResumeAndFirstPayment
        save_proof "$phone" paid | tee "$results/first-payment-v4.txt"
        python3 "$support" confirm-resume "$results/saved-active-v4.txt" "$results/first-payment-v4.txt" \
            | tee "$results/resumed-order.txt"
        pngs "$label" testResumeAndFirstPayment "$width" "$height" "$results" after-continue-tr first-100-tr

        # This test device belongs to the ephemeral hosted runner.
        xcrun simctl uninstall "$phone" "$bundle"
        xcrun simctl install "$phone" "$app"
        ui_test "$phone" "$label" testFreshEnglish
        pngs "$label" testFreshEnglish "$width" "$height" "$captures/en-US" en-01-cinar
    fi

    container="$(xcrun simctl get_app_container "$phone" "$bundle" data)"
    xcrun simctl terminate "$phone" "$bundle" >/dev/null 2>&1 || true
    python3 "$support" fixture "$container" "$scratch/fixtures/market" | tee "$results/shop-fixture.txt"
    if ! ui_test "$phone" "$label" testOptionalShop; then
        xcrun simctl spawn "$phone" log show --last 3m --style compact \
            --predicate 'process == "SonSigorta" AND (eventMessage CONTAINS "SCRIPT ERROR" OR eventMessage CONTAINS "ERROR:")' \
            2>/dev/null | tail -25 || true
        return 1
    fi
    pngs "$label" testOptionalShop "$width" "$height" "$results" shop-tr shop-en-large
    for language in tr en; do
        pngs "$label" testOptionalShop "$width" "$height" "$output/products/$label/$language" \
            "$language-cash250" "$language-cash750" "$language-cash2000" "$language-theme_copper" "$language-theme_night"
    done
    if [[ "${SON_SIGORTA_UI_ONLY:-0}" == 1 ]]; then return; fi
    capture_fixture() {
        local district="$1" test="$2" order="$3"
        xcrun simctl terminate "$phone" "$bundle" >/dev/null 2>&1 || true
        python3 "$support" fixture "$container" "$scratch/fixtures/$district" | tee -a "$results/fixture-scenes.txt"
        ui_test "$phone" "$label" "$test"
        pngs "$label" "$test" "$width" "$height" "$captures/tr-TR" "tr-$order-$district"
        pngs "$label" "$test" "$width" "$height" "$captures/en-US" "en-$order-$district"
    }
    capture_fixture market testPreparedMarket 02
    pngs "$label" testPreparedMarket "$width" "$height" "$results" en-large-feeder-plan en-large-return
    capture_fixture pier testPreparedHarbor 03
    capture_fixture industry testPreparedIndustry 04
}

game() {
    local team="${SON_SIGORTA_APPLE_TEAM_ID:-}"
    if [[ -z "$team" ]]; then
        printf '%s\n' '::error::Configure repository variable SON_SIGORTA_APPLE_TEAM_ID with the real Apple Team ID for Son Sigorta.'
        printf '%s\n' 'iPhone game acceptance blocked. Missing repository variable SON_SIGORTA_APPLE_TEAM_ID.' >> "$GITHUB_STEP_SUMMARY"
        exit 2
    fi
    if [[ ! "$team" =~ ^[A-Z0-9]{10}$ ]]; then
        printf '%s\n' '::error::SON_SIGORTA_APPLE_TEAM_ID must contain a ten-character Apple Team ID.'
        exit 2
    fi
    printf '::add-mask::%s\n' "$team"
    local label model phone runtime width height app exported
    IFS=$'\t' read -r label model phone runtime width height < "$devices"
    SON_SIGORTA_GODOT="$godot" SON_SIGORTA_SIMULATOR_UDID="$phone" \
        bash release/ios/build.sh simulator-build 2>&1 | tee "$evidence/godot-xcode-build.log"
    exported="$(tail -n 1 "$evidence/godot-xcode-build.log")"
    app="$exported/DerivedData/Build/Products/Release-iphonesimulator/SonSigorta.app"
    test -d "$app"
    codesign --force --deep --sign - "$app"
    configure_ui_target "$app"
    if find "$app" -type f \( -name '*.save' -o -name '*.v3' -o -name '*.mobileprovision' \) | grep .; then
        printf '%s\n' 'Unexpected embedded test or signing data.' >&2
        exit 1
    fi
    {
        xcrun lipo -archs "$app/SonSigorta"
        xcrun vtool -show-build "$app/SonSigorta"
    } | tee "$evidence/app-architecture.txt"
    while IFS=$'\t' read -r label model phone runtime width height; do
        play_phone "$label" "$phone" "$width" "$height" "$app"
        xcrun simctl shutdown "$phone"
    done < "$devices"
    if [[ -d "$store" ]]; then
        (cd "$store" && find . -name '*.png' -exec shasum -a 256 {} + | sort -k 2 > SHA256SUMS.txt)
    fi
    printf '%s\n' 'Son Sigorta game acceptance and App Store captures passed.' >> "$GITHUB_STEP_SUMMARY"
}

case "${1:-}" in
    inventory) inventory ;;
    godot-tools) install_godot ;;
    tools) install_tools ;;
    godot) regressions ;;
    probe) probe ;;
    local-store) local_store ;;
    game) game ;;
    *) printf 'Usage: %s inventory|tools|godot-tools|godot|probe|local-store|game\n' "$0" >&2; exit 2 ;;
esac
