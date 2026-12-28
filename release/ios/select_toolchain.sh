#!/usr/bin/env bash
# Pin production and explicitly selected Xcode 27 checks to the installed stable release.
# https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md
set -euo pipefail

son_toolchain_error() {
    printf '%s\n' "$*" >&2
    return 1
}

son_verify_xcode27() {
    local machine="$1" xcode="$2" device_sdk="$3" simulator_sdk="$4"
    [[ "$machine" == arm64 ]] || {
        son_toolchain_error "Xcode 27.2 requires the Apple silicon xcode-27 runner."
        return 1
    }
    [[ "$xcode" == $'Xcode 27.2\nBuild version 27B52' ]] || {
        son_toolchain_error "Expected stable Xcode 27.2 (27B52); no toolchain fallback is permitted."
        return 1
    }
    [[ "$device_sdk" == 27.2 && "$simulator_sdk" == 27.2 ]] || {
        son_toolchain_error "Expected both iPhoneOS and iPhoneSimulator SDK 27.2."
        return 1
    }
}

son_select_toolchain() {
    local choice="${1:-}" operation="${2:-}"
    case "$choice" in
        arm64|intel|xcode27) ;;
        *) son_toolchain_error "Choose arm64, intel or xcode27."; return 1 ;;
    esac
    case "$operation" in
        simulator|iphone-ui|local-store|device-archive|testflight|app-store) ;;
        *) son_toolchain_error "Unexpected Apple build operation."; return 1 ;;
    esac
    if [[ "$operation" == app-store && "$choice" != xcode27 ]]; then
        son_toolchain_error "Production app-store uploads require mac_host=xcode27."
        return 1
    fi
    if [[ "$choice" != xcode27 ]]; then
        printf 'Legacy %s test toolchain retained for %s.\n' "$choice" "$operation"
        return
    fi

    local selected=/Applications/Xcode_27.2.app/Contents/Developer
    [[ "$(uname -m)" == arm64 && -d "$selected" ]] || {
        son_toolchain_error "The installed stable Xcode 27.2 on Apple silicon is required; no download or fallback."
        return 1
    }
    export DEVELOPER_DIR="$selected"
    local xcode device_sdk simulator_sdk
    xcode="$(xcodebuild -version)"
    device_sdk="$(xcrun --sdk iphoneos --show-sdk-version)"
    simulator_sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"
    son_verify_xcode27 "$(uname -m)" "$xcode" "$device_sdk" "$simulator_sdk" || return 1

    # Subsequent Actions steps, including native adapters, inherit this exact installation.
    if [[ -n "${GITHUB_ENV:-}" ]]; then
        printf 'DEVELOPER_DIR=%s\n' "$DEVELOPER_DIR" >> "$GITHUB_ENV"
    fi
    printf '%s\niPhoneOS SDK %s\niPhoneSimulator SDK %s\nArchitecture arm64\n' \
        "$xcode" "$device_sdk" "$simulator_sdk"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    son_select_toolchain "$@"
fi
