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
export SON_SIGORTA_TEST_SAVE_DIR="$scratch/isolated-profile"
touch "$root/build/.gdignore"

select_phone() {
    local selected
    case "${QA_DEVICE:-}" in
        pro-previews|pro-ump-diagnostic) selected=iphone-17-pro ;;
        pro-max*) selected=iphone-17-pro-max ;;
        *) return ;;
    esac
    awk -F '\t' -v selected="$selected" '$1==selected' "$devices" > "$scratch/selected.tsv"
    if [[ ! -s "$scratch/selected.tsv" ]]; then
        echo "::error::Required capture device is unavailable: $selected" >&2
        return 1
    fi
    cp "$scratch/selected.tsv" "$devices"
}

preview_scope() {
    [[ "${QA_DEVICE:-}" == pro-previews || "${QA_DEVICE:-}" == pro-max-previews ]]
}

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
    if [[ "${GITHUB_JOB:-}" == iphone ]]; then
        select_phone
        python3 "$support" warm "$(awk -F '\t' 'NR==1 {print $3}' "$devices")" "$scratch/warm-first.log"
    fi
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
    local engine templates base installed downloads template_sha
    base="https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable"
    engine=Godot_v4.7.2-stable_macos.universal.zip
    templates=Godot_v4.7.2-stable_export_templates.tpz
    installed="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
    downloads="$scratch/verified-godot"
    template_sha=fd3280d10dc75356dded006f6f8813f40a5aebd32d128592b781256d8ffbdff4
    mkdir -p "$tools" "$installed" "$downloads"
    if [[ ! -f "$downloads/$engine" ]]; then
        fetch "$base/$engine" c58a24e31d720be9d62f60cb5627c4e695fb72f21b0cfe1bc9ccaa9a3b3ba63e "$downloads/$engine"
    fi
    if [[ ! -f "$downloads/ios.zip" ]]; then
        fetch "$base/$templates" f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011 "$tools/$templates"
        unzip -p "$tools/$templates" templates/ios.zip > "$downloads/ios.zip"
        rm -- "$tools/$templates"
    fi
    # Never execute cached data until both pinned archives verify. Keep only
    # the iOS slice and the universal editor. Never cache a project or key.
    printf '%s  %s\n' c58a24e31d720be9d62f60cb5627c4e695fb72f21b0cfe1bc9ccaa9a3b3ba63e "$downloads/$engine" \
        "$template_sha" "$downloads/ios.zip" | shasum -a 256 -c -
    ditto -x -k "$downloads/$engine" "$tools"
    cp "$downloads/ios.zip" "$installed/ios.zip"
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
    python3 -B release/iap_catalog.py
    "$godot" --headless --path "$root" --editor --import --quit 2>&1 | tee "$evidence/import.log"
    "$godot" --headless --path "$root" --check-only --script res://release/ios/check_save.gd
    "$godot" --headless --path "$root" --check-only --script res://ui/idle_screen.gd
    for language in tr en; do
        "$godot" --headless --path "$root" --script res://release/ios/check_save.gd \
            -- "$scratch/fixtures/$language" "$language" 2>&1 | tee "$evidence/fixture-$language.log"
    done
}

boot_phone() {
    local phone="$1"
    python3 "$support" boot "$phone" 2>&1 | tee "$evidence/$phone-boot.log"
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
    python3 - "$(cat "$scratch/xctestrun.txt")" "$1" <<'PY'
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
with test_config.open("wb") as stream:
    plistlib.dump(contents, stream)
PY
}

check_offline_launch() {
    local phone="$1" label="$2" width="$3" height="$4" app="$5" results="$6" file
    xcrun simctl uninstall "$phone" "$bundle"
    xcrun simctl install "$phone" "$app"
    file="$(xcrun simctl get_app_container "$phone" "$bundle" data)/Library/Caches/son-ads-events.txt"
    if ui_test "$phone" "$label" testUnavailableNetwork; then
        pngs "$label" testUnavailableNetwork "$width" "$height" "$results" offline-play offline-shop
    else
        acceptance_failure=true
    fi
    cp "$file" "$results/ads-offline.txt"
    cat "$results/ads-offline.txt"
    if ! grep -qx "UMP transport offline" "$file" ||
       ! grep -q "^UMP update failed " "$file" ||
       ! grep -qx "UMP canRequestAds=0" "$file" ||
       grep -Eq "^(ATT request|GMA |request |ready |banner ready|UMP canRequestAds=1)" "$file"; then
        echo "::error::Missing isolated network failure or unexpected request before eligibility"
        acceptance_failure=true
    fi
}

play_phone() {
    local label="$1" phone="$2" width="$3" height="$4" app="$5" container language method
    local captures="$store/$label"
    local results="$evidence/$label"
    mkdir -p "$results"
    boot_phone "$phone"
    if ! preview_scope; then
        # Separate, clean installations. A failure in one language must still
        # leave diagnostics for the other. No consent/ATT state is pre-granted.
        local languages=(en tr)
        if [[ "${QA_DEVICE:-}" == pro-ump-diagnostic ]]; then languages=(tr); fi
        for language in "${languages[@]}"; do
            method=testEnglishConsent
            if [[ "$language" == tr ]]; then method=testFreshIdle; fi
            xcrun simctl uninstall "$phone" "$bundle" >/dev/null 2>&1 || true
            xcrun simctl install "$phone" "$app"
            xcrun simctl privacy "$phone" reset all "$bundle"
            container="$(xcrun simctl get_app_container "$phone" "$bundle" data)"
            trace_file="$container/Library/Caches/son-ads-events.txt"
            [[ ! -e "$trace_file" ]] || { echo "::error::Expected a fresh application container"; return 1; }
            local scope="$results/$language"
            mkdir -p "$scope"
            if ui_test "$phone" "$label" "$method"; then
                pngs "$label" "$method" "$width" "$height" "$scope" ump-consent-before-refusal ump-after-tap test-banner
                if grep -Fq "Tapped the native ATT refusal" "$evidence/$label-$method.log"; then
                    pngs "$label" "$method" "$width" "$height" "$scope" att-before-refusal
                fi
                if [[ "$language" == en ]]; then
                    pngs "$label" "$method" "$width" "$height" "$scope" foreground-en settings-en privacy-options-en settings-return-en
                fi
            else
                xcrun simctl io "$phone" screenshot "$scope/fresh-failed.png" || true
                acceptance_failure=true
            fi
            if [[ -e "$trace_file" ]]; then
                cp "$trace_file" "$scope/ads.txt"
                cat "$scope/ads.txt"
                python3 release/ios/check_consent.py "$scope/ads.txt" "$language" || acceptance_failure=true
                if [[ "$language" == en ]] && ! grep -q '^UMP options closed' "$scope/ads.txt"; then
                    echo "::error::No completion of user-requested privacy options"
                    acceptance_failure=true
                fi
            else
                echo "::error::Missing native $language trace"
                acceptance_failure=true
            fi
        done
        if [[ "${QA_DEVICE:-}" == pro-ump-diagnostic ]]; then
            check_offline_launch "$phone" "$label" "$width" "$height" "$app" "$results"
            [[ "$acceptance_failure" == false ]] || return 1
            return 0
        fi
        [[ "$acceptance_failure" == false ]] || return 1
    else
        xcrun simctl install "$phone" "$app"
        container="$(xcrun simctl get_app_container "$phone" "$bundle" data)"
        trace_file="$container/Library/Caches/son-ads-events.txt"
        method=testPreviewSeed
        echo "Store preview only. Published UMP refusal is a separate full acceptance check." >> "$GITHUB_STEP_SUMMARY"
        if ! ui_test "$phone" "$label" "$method"; then
            if [[ -e "$trace_file" ]]; then
                cp "$trace_file" "$results/ads-fresh-failed.txt" || true
            fi
            xcrun simctl io "$phone" screenshot "$results/fresh-failed.png" || true
            xcrun simctl spawn "$phone" log show --last 3m --style compact \
                --predicate 'process == "SonSigorta" AND (eventMessage CONTAINS "SCRIPT ERROR" OR eventMessage CONTAINS "ERROR:")' \
                2>/dev/null | tail -25 || true
            return 1
        fi
    fi
    save_proof "$phone" connected | tee "$results/connected.txt"
    pngs "$label" "$method" "$width" "$height" "$results" fresh-tr connected-tr
    if preview_scope; then
        echo "Preview run only. The fresh connection initialized a disposable save. Resume and reward not retested."
    else
        ui_test "$phone" "$label" testResumeIdle
        save_proof "$phone" resumed | tee "$results/resumed.txt"
        pngs "$label" testResumeIdle "$width" "$height" "$results" resumed-tr
        # The rewarded demo is never requested on a production build. Only a
        # callback acknowledged by an actual V3.2 save counts as delivery.
        if [[ -e "$trace_file" ]]; then
            cp "$trace_file" "$results/ads-before-relaunch.txt"
        fi
        if [[ -e "$trace_file" ]] && grep -Fq "reward offline" "$trace_file"; then
            pngs "$label" testResumeIdle "$width" "$height" "$results" native-presentation native-after
            # XCTest terminates even if the SDK is still in front of the paused
            # game. Reopen the same app container and let the native reward mailbox
            # replay, without touching an ad, a close control or the save files.
            if ! grep -q '^acknowledged' "$trace_file"; then
                echo "Reopening the interrupted offline offer on the original profile."
                xcrun simctl launch "$phone" "$bundle"
                local end=$((SECONDS + 150))
                until grep -q '^acknowledged' "$trace_file" || (( SECONDS >= end )); do sleep 2; done
                cp "$trace_file" "$results/ads-replayed.txt"
                xcrun simctl terminate "$phone" "$bundle" || true
            fi
            if ! save_proof "$phone" reward | tee "$results/reward.txt"; then
                reward_failure=true
                echo "::error::Offline callback received, but the isolated save did not claim it exactly once."
            fi
        fi
    fi
    if [[ "$label" == iphone-17-pro ]]; then
        local next_phone
        next_phone="$(awk -F '\t' '$1=="iphone-17-pro-max" {print $3}' "$devices")"
        if [[ -n "$next_phone" ]]; then
            python3 "$support" warm "$next_phone" "$scratch/warm-max.log"
        fi
    fi
    if preview_scope; then
        for language in tr en; do
            method="testPreview${language}"
            xcrun simctl terminate "$phone" "$bundle" >/dev/null 2>&1 || true
            python3 "$support" fixture "$container" "$scratch/fixtures/$language" | tee -a "$results/fixtures.txt"
            cp "$trace_file" "$results/ads.txt" 2>/dev/null || true
            if ! ui_test "$phone" "$label" "$method"; then
                cp "$trace_file" "$results/ads.txt" 2>/dev/null || true
                return 1
            fi
            pngs "$label" "$method" "$width" "$height" "$results" "$language-away" "$language-offer" "$language-upgrade" "$language-shop"
            pngs "$label" "$method" "$width" "$height" "$captures/$language" "$language-cinar" "$language-plans"
            if grep -Fq "All six localized products captured without purchasing" "$evidence/$label-$method.log"; then
                pngs "$label" "$method" "$width" "$height" "$output/products/$label/$language" "$language-shop" \
                    "$language-iap-remove-ads" "$language-iap-cash250" "$language-iap-cash750" \
                    "$language-iap-cash2000" "$language-iap-theme-copper" "$language-iap-theme-night"
            fi
        done
    fi
    if [[ -e "$trace_file" ]]; then
        cp "$trace_file" "$results/ads.txt"
        cat "$results/ads.txt"
        python3 - "$results/ads.txt" <<'PY'
from pathlib import Path
import sys

consent = False
tracking_decided = False
starts = 0
for number, line in enumerate(Path(sys.argv[1]).read_text().splitlines(), 1):
    if line.startswith("UMP canRequestAds="):
        consent = line == "UMP canRequestAds=1"
    if line.startswith("ATT settled "):
        tracking_decided = line in ("ATT settled authorized", "ATT settled denied", "ATT settled restricted")
    if line == "GMA start" or line == "banner ready" or line.startswith("ready "):
        if not consent or not tracking_decided:
            raise SystemExit(f"Ad SDK event before UMP and ATT decisions at trace line {number}: {line}")
    if line == "GMA start":
        starts += 1
print(f"Ad permission ordering checked: {starts} SDK starts after resolved UMP and ATT.")
if not starts:
    print("No SDK start observed; permission ordering alone does not verify ad availability.")
PY
        if ! preview_scope && ! grep -q "^acknowledged" "$results/ads.txt"; then
            echo "::error::No committed official rewarded ad on $label. Review SDK availability."
            return 1
        fi
    else
        echo "::error::No native ad bridge trace"
        return 1
    fi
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
    select_phone
    local label model phone runtime width height app exported reward_failure=false acceptance_failure=false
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
    if [[ -d "$output/products" ]]; then
        (cd "$output/products" && find . -name '*.png' -exec shasum -a 256 {} + | sort -k 2 > SHA256SUMS.txt)
    fi
    [[ "$reward_failure" == false ]] || return 1
    if [[ "${QA_DEVICE:-}" == pro-ump-diagnostic ]]; then
        echo 'Diagnostic only. Turkish cold start and UMP transport failure on Pro.' >> "$GITHUB_STEP_SUMMARY"
    elif preview_scope; then
        echo 'Preview only. Fresh connection and TR/EN captures completed. No resume or reward replay.' >> "$GITHUB_STEP_SUMMARY"
    else
        echo 'Idle app launch, resume and capture completed. Inspect ad, store and fixture evidence separately.' >> "$GITHUB_STEP_SUMMARY"
    fi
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
