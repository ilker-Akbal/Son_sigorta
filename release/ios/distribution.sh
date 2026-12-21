#!/usr/bin/env bash
# Source only in the isolated manual TestFlight job. All identity files remain
# in the ephemeral runner's private directory and are never uploaded as artifacts.
setup_distribution_identity() {
    set +x
    local dir="$SON_SIGORTA_SIGNING_DIR"
    local keychain="$dir/signing.keychain-db"
    local keychain_pass p12_pass profile_dir profile_id
    keychain_pass="$(openssl rand -hex 32)"
    p12_pass="$(openssl rand -hex 32)"
    printf '%s\n' "$SON_SIGORTA_DISTRIBUTION_KEY" > "$dir/distribution.pem"
    unset SON_SIGORTA_DISTRIBUTION_KEY
    openssl req -new -sha256 -key "$dir/distribution.pem" -subj "/CN=Son Sigorta Distribution" -out "$dir/distribution.csr"
    node release/ios/apple_status.mjs distribution
    openssl x509 -inform DER -in "$dir/distribution.cer" -out "$dir/distribution.crt"
    P12PASS="$p12_pass" /usr/bin/openssl pkcs12 -export -inkey "$dir/distribution.pem" -in "$dir/distribution.crt" \
        -out "$dir/signing.p12" -passout env:P12PASS
    security create-keychain -p "$keychain_pass" "$keychain"
    security set-keychain-settings -lut 2400 "$keychain"
    security unlock-keychain -p "$keychain_pass" "$keychain"
    security import "$dir/signing.p12" -k "$keychain" -P "$p12_pass" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keychain_pass" "$keychain" >/dev/null
    security list-keychains -d user -s "$keychain" "$HOME/Library/Keychains/login.keychain-db"
    security find-identity -v -p codesigning "$keychain" > "$dir/identity"
    grep -q 'Apple Distribution:' "$dir/identity" || { echo "Apple Distribution identity not available."; return 1; }
    security cms -D -i "$dir/distribution.mobileprovision" > "$dir/provision.plist"
    profile_id="$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$dir/provision.plist")"
    [[ "$profile_id" =~ ^[a-fA-F0-9-]{36}$ ]]
    profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    mkdir -p "$profile_dir"
    SON_SIGORTA_PROFILE_PATH="$profile_dir/$profile_id.mobileprovision"
    cp "$dir/distribution.mobileprovision" "$SON_SIGORTA_PROFILE_PATH"
    export SON_SIGORTA_PROFILE_UUID="$profile_id"
    rm -f -- "$dir/distribution.pem" "$dir/signing.p12"
}

cleanup_distribution_identity() {
    if [[ -n "${SON_SIGORTA_PROFILE_PATH:-}" ]]; then rm -f -- "$SON_SIGORTA_PROFILE_PATH"; fi
    if [[ "${SON_SIGORTA_SIGNING_DIR:-}" == "$RUNNER_TEMP"/sons-signing.???????? ]]; then
        security delete-keychain "$SON_SIGORTA_SIGNING_DIR/signing.keychain-db" >/dev/null 2>&1 || true
        rm -rf -- "$SON_SIGORTA_SIGNING_DIR"
    fi
}
