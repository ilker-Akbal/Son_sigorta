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
TRACKING_DESCRIPTIONS = {
    "en": "Your device identifier is used by advertising partners to deliver and measure ads. You can keep playing without allowing tracking.",
    "tr": "Cihaz kimliğin, reklam ortakları tarafından reklamları sunmak ve ölçmek için kullanılır. İzin vermesen de oynamaya devam edebilirsin.",
}


def localize_tracking_description(project):
    # Xcode copies a localized InfoPlist.strings variant group into the app
    # before signing. Keep these resources separate from Godot's generated text.
    path = project / "SonSigorta.xcodeproj/project.pbxproj"
    text = path.read_text(encoding="utf-8")
    identifiers = {name: sha256(("SonSigorta.ATT." + name).encode()).hexdigest()[:24].upper()
                   for name in ("build", "group", "en", "tr")}
    for locale, description in TRACKING_DESCRIPTIONS.items():
        output = project / f"SonSigorta/Privacy/{locale}.lproj/InfoPlist.strings"
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(plistlib.dumps({"NSUserTrackingUsageDescription": description}))
    marker = "/* Son Sigorta ATT localization */"
    if marker in text:
        return
    if any(identifier in text for identifier in identifiers.values()):
        raise ValueError("ATT resource identifier collision")
    resources = list(re.finditer(r"isa = PBXResourcesBuildPhase;[\s\S]*?files = \(\s*", text))
    if len(resources) != 1 or text.count("objects = {") != 1:
        raise ValueError("Expected one app resources phase for ATT localization")
    position = resources[0].end()
    text = text[:position] + identifiers["build"] + " " + marker + ",\n\t\t\t\t" + text[position:]
    objects = [
        f'\t\t{identifiers["build"]} = {{isa = PBXBuildFile; fileRef = {identifiers["group"]}; }};',
        f'\t\t{identifiers["group"]} = {{isa = PBXVariantGroup; children = ({identifiers["en"]}, {identifiers["tr"]},); name = InfoPlist.strings; sourceTree = "<group>"; }};',
    ]
    for locale in TRACKING_DESCRIPTIONS:
        objects.append(f'\t\t{identifiers[locale]} = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = {locale}; path = "SonSigorta/Privacy/{locale}.lproj/InfoPlist.strings"; sourceTree = SOURCE_ROOT; }};')
    text = text.replace("objects = {", "objects = {\n" + "\n".join(objects), 1)
    path.write_text(text, encoding="utf-8")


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
    # Authorized ATT users can supply IDFA to Google's advertising SDK. Keep
    # the app-level declaration consistent with the retained DeviceID record.
    privacy["NSPrivacyTracking"] = True
    manifest_path.write_bytes(plistlib.dumps(privacy))
    path = project / "SonSigorta/SonSigorta-Info.plist"
    info = plistlib.loads(path.read_bytes())
    # https://developers.google.com/admob/ios/quick-start
    ids = (HERE / "SKAdNetworkIDs.txt").read_text().splitlines()
    if "cstr6suwn9.skadnetwork" not in ids or any(not re.fullmatch(r"[a-z0-9]{10}\.skadnetwork", value) for value in ids):
        raise ValueError("Invalid SKAdNetwork list")
    info.update(GADApplicationIdentifier=APP_ID, GADDelayAppMeasurementInit=True,
                NSUserTrackingUsageDescription=TRACKING_DESCRIPTIONS["en"],
                SonAdChannel="production" if production else "google-test",
                SKAdNetworkItems=[{"SKAdNetworkIdentifier": value} for value in ids])
    info["CFBundleLocalizations"] = sorted(set(info.get("CFBundleLocalizations", [])) | set(TRACKING_DESCRIPTIONS))
    path.write_bytes(plistlib.dumps(info))
    localize_tracking_description(project)


def compile_adapter(project, sdk, mode):
    simulator = sdk == "iphonesimulator"
    production = mode in ("archive", "app-store")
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
