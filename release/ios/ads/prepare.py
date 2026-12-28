"""Compile the ads adapter for exactly one Apple target before Xcode linking."""
from hashlib import sha256
from pathlib import Path
import platform
import plistlib
import re
import subprocess
import sys
import zipfile

HERE = Path(__file__).resolve().parent
# https://github.com/googleads/swift-package-manager-google-mobile-ads/blob/13.13.0/Package.swift
# https://github.com/googleads/swift-package-manager-google-user-messaging-platform/blob/3.1.0/Package.swift
DEPENDENCIES = {
    "GoogleMobileAds": ("googlemobileadsios-spm-13.13.0", "9721b8258709181c07ccb886f1acb60d2675e56992f70ef0780161ef2cee555b"),
    "UserMessagingPlatform": ("googleusermessagingplatformios-spm-3.1.0", "90fe6bf3b0f4ce0d0199628c0871de58b6f673375148b98d52348aecc86db231"),
}
APP_ID = "ca-app-pub-6107626869594815~5321381801"


def fetch(name, destination, simulator):
    filename, expected = DEPENDENCIES[name]
    archive = destination / (filename + ".zip")
    if not archive.exists():
        url = f"https://dl.google.com/googleadmobadssdk/{expected[:16]}/{filename}.zip"
        subprocess.run(["curl", "--fail", "-sSL", "--retry", "3", "--connect-timeout", "30", url, "-o", archive], check=True)
    if sha256(archive.read_bytes()).hexdigest() != expected:
        raise ValueError("Incorrect SDK checksum for " + name)
    suffix = "ios-arm64_x86_64-simulator" if simulator else "ios-arm64"
    prefix = f"{name}.xcframework/{suffix}/"
    with zipfile.ZipFile(archive) as package:
        for item in package.namelist():
            if item.startswith(prefix) and not item.endswith("/"):
                target = destination / item.removeprefix(prefix)
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(package.read(item))
    print("Verified", filename, suffix)
    return destination / (name + ".framework")


def merge_manifest(root, manifest):
    # Xcode sees the static slices through -F. Preserve the signed SDK archives
    # untouched and include their declarations in the root privacy report.
    if manifest.get("NSPrivacyTracking") or manifest.get("NSPrivacyTrackingDomains"):
        raise ValueError("Review the tracking domains of the updated SDK")
    for group, key, array in (("NSPrivacyAccessedAPITypes", "NSPrivacyAccessedAPIType", "NSPrivacyAccessedAPITypeReasons"),
                              ("NSPrivacyCollectedDataTypes", "NSPrivacyCollectedDataType", "NSPrivacyCollectedDataTypePurposes")):
        items = root.setdefault(group, [])
        for entry in manifest.get(group, []):
            existing = next((row for row in items if row[key] == entry[key]), None)
            if not existing:
                items.append(entry)
                continue
            existing[array] = sorted(set(existing[array] + entry[array]))
            for field in ("NSPrivacyCollectedDataTypeLinked", "NSPrivacyCollectedDataTypeTracking"):
                if entry.get(field):
                    existing[field] = True


def configure(project, frameworks, production):
    manifest_path = project / "PrivacyInfo.xcprivacy"
    privacy = plistlib.loads(manifest_path.read_bytes())
    for framework in frameworks:
        merge_manifest(privacy, plistlib.loads((framework / "PrivacyInfo.xcprivacy").read_bytes()))
    # Preserve upstream declarations, including Google's DeviceID tracking
    # flag. Runtime restrictions are separate from SDK capability disclosures.
    # Stop for review if a new SDK starts declaring its own tracking domains.
    if not any(row.get("NSPrivacyCollectedDataTypeTracking") and
               row["NSPrivacyCollectedDataType"] == "NSPrivacyCollectedDataTypeDeviceID"
               for row in privacy["NSPrivacyCollectedDataTypes"]):
        raise ValueError("Google DeviceID declaration missing from the assembled manifest")
    manifest_path.write_bytes(plistlib.dumps(privacy))
    path = project / "SonSigorta/SonSigorta-Info.plist"
    info = plistlib.loads(path.read_bytes())
    # https://developers.google.com/admob/ios/quick-start
    ids = (HERE / "SKAdNetworkIDs.txt").read_text().splitlines()
    if "cstr6suwn9.skadnetwork" not in ids or any(not re.fullmatch(r"[a-z0-9]{10}\.skadnetwork", value) for value in ids):
        raise ValueError("Invalid SKAdNetwork list")
    info.update(GADApplicationIdentifier=APP_ID, GADDelayAppMeasurementInit=True,
                SonAdChannel="production" if production else "google-test",
                SKAdNetworkItems=[{"SKAdNetworkIdentifier": value} for value in ids])
    path.write_bytes(plistlib.dumps(info))


def compile_adapter(project, sdk, mode):
    simulator = sdk == "iphonesimulator"
    production = mode == "archive"
    if simulator and production:
        raise ValueError("Production Ads are restricted to distribution archives")
    dest = project / "AdSDK"
    dest.mkdir(exist_ok=True)
    frameworks = [fetch(name, dest, simulator) for name in DEPENDENCIES]
    configure(project, frameworks, production)
    arch = platform.machine() if simulator else "arm64"
    target = f"{arch}-apple-ios15.0" + ("-simulator" if simulator else "")
    flags = ["-DSON_PRODUCTION_ADS=1"] if production else []
    subprocess.run(["xcrun", "--sdk", sdk, "clang", "-target", target, "-Os", "-fobjc-arc", "-fmodules",
                    "-F", dest, *flags, "-c", HERE / "AdsBridge.m", "-o", dest / "AdsBridge.o"], check=True)
    print("Ads adapter", target, "production" if production else "official test units")


if __name__ == "__main__":
    compile_adapter(Path(sys.argv[1]), sys.argv[2], sys.argv[3])
