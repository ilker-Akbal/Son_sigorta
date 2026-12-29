"""Package the two statically linked SDK manifests and check the actual .app."""
from hashlib import sha256
from pathlib import Path
import plistlib
import re
import sys

MANIFEST = "PrivacyInfo.xcprivacy"
SDKS = ("GoogleMobileAds", "UserMessagingPlatform")
PREFIX = "com.sonsigorta.game."


def bundle(name):
    return "SonSigorta" + name + "Privacy.bundle"


def read_manifest(path):
    # TN3181 / TN3182. Never invent a host, turn off tracking, or edit an SDK
    # to work around validation. Changes to the reviewed sources need a review.
    data = plistlib.loads(path.read_bytes())
    if not isinstance(data, dict):
        raise ValueError(f"{path}: invalid privacy manifest")
    tracking = data.get("NSPrivacyTracking", False)
    domains = data.get("NSPrivacyTrackingDomains")
    if type(tracking) is not bool:
        raise ValueError(f"{path}: NSPrivacyTracking must be a boolean")
    if tracking:
        if not isinstance(domains, list) or not domains or not all(
                isinstance(host, str) and host.strip() for host in domains):
            raise ValueError(f"{path}: ITMS-91064: tracking requires nonempty tracking domains")
        raise ValueError(f"{path}: review new tracking domains before packaging")
    if "NSPrivacyTrackingDomains" in data:
        raise ValueError(f"{path}: ITMS-91064: unexpected domains without tracking")
    if not data.get("NSPrivacyAccessedAPITypes"):
        raise ValueError(f"{path}: required-reason API declarations missing")
    return data


def source_manifests(project, frameworks):
    sources = {Path(MANIFEST): project / MANIFEST}
    app = read_manifest(sources[Path(MANIFEST)])
    if any(row.get("NSPrivacyCollectedDataTypeTracking")
           for row in app.get("NSPrivacyCollectedDataTypes", [])):
        raise ValueError("Review new app-owned tracking before packaging")
    if sorted(f.name for f in frameworks) != sorted(n + ".framework" for n in SDKS):
        raise ValueError("Expected exactly the Google Mobile Ads and UMP frameworks")
    for framework in frameworks:
        source = framework / MANIFEST
        data = read_manifest(source)
        if framework.stem == "GoogleMobileAds" and not any(
                row.get("NSPrivacyCollectedDataType") == "NSPrivacyCollectedDataTypeDeviceID"
                and row.get("NSPrivacyCollectedDataTypeTracking") is True
                for row in data.get("NSPrivacyCollectedDataTypes", [])):
            raise ValueError("Google DeviceID tracking declaration missing")
        sources[Path(bundle(framework.stem)) / MANIFEST] = source
    return sources


def install_privacy_bundles(project, frameworks):
    # Godot already registers the root manifest. Give each SDK's original file
    # its own namespace in Copy Bundle Resources, before Xcode signs the app.
    sources = source_manifests(project, frameworks)
    pbx = project / "SonSigorta.xcodeproj/project.pbxproj"
    text = pbx.read_text(encoding="utf-8")
    records, resources = [], []
    for name in SDKS:
        folder = bundle(name)
        ref, build = [sha256((folder + role).encode()).hexdigest()[:24].upper()
                      for role in ("ref", "build")]
        if any(token in text for token in (folder, ref, build)):
            raise ValueError(f"Duplicate Xcode privacy resource: {folder}")
        records.extend([
            f'\t\t{ref} = {{isa = PBXFileReference; lastKnownFileType = wrapper.cfbundle; '
            f'path = "{folder}"; sourceTree = SOURCE_ROOT; }};',
            f'\t\t{build} = {{isa = PBXBuildFile; fileRef = {ref}; }};'
        ])
        resources.append(f"\n\t\t\t\t{build},")
    text, count = re.subn(r"\bobjects\s*=\s*\{", lambda m: m[0] + "\n" + "\n".join(records), text)
    if count != 1:
        raise ValueError("Expected one Xcode objects dictionary")
    text, count = re.subn(r"\bisa\s*=\s*PBXResourcesBuildPhase\s*;[^}]*?\bfiles\s*=\s*\(",
                          lambda m: m[0] + "".join(resources), text)
    if count != 1:
        raise ValueError("Expected one Godot app resources phase")
    for name in SDKS:
        folder = project / bundle(name)
        folder.mkdir()
        (folder / MANIFEST).write_bytes(sources[Path(folder.name) / MANIFEST].read_bytes())
        (folder / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": PREFIX + name + "Privacy", "CFBundlePackageType": "BNDL",
            "CFBundleVersion": "1",
        }))
    pbx.write_text(text, encoding="utf-8")


def verify_app(project, app):
    # Compare with the inputs from the checksum-pinned SDK archives. Xcode may
    # re-encode plists, so compare parsed declarations instead of XML layout.
    actual = {}
    for file in sorted(app.rglob("*.xcprivacy")):
        actual[file.relative_to(app)] = read_manifest(file)
    expected = source_manifests(project, [project / "AdSDK" / (s + ".framework") for s in SDKS])
    if actual.keys() != expected.keys():
        raise ValueError(f"{app}: missing or unexpected privacy manifests: {actual.keys() ^ expected.keys()}")
    for relative, source in expected.items():
        if actual[relative] != read_manifest(source):
            raise ValueError(f"{app / relative}: privacy declarations changed")
    for name in SDKS:
        info = plistlib.loads((app / bundle(name) / "Info.plist").read_bytes())
        if (info.get("CFBundleIdentifier") != PREFIX + name + "Privacy"
                or info.get("CFBundlePackageType") != "BNDL"):
            raise ValueError(f"Incorrect privacy bundle for {name}")
    print("Verified app, GoogleMobileAds and UserMessagingPlatform manifests, including DeviceID tracking.")


if __name__ == "__main__":
    verify_app(Path(sys.argv[1]), Path(sys.argv[2]))
