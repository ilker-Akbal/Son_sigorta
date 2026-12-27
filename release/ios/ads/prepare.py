"""Compile the ads adapter for exactly one Apple target before Xcode linking."""
from hashlib import sha256
from pathlib import Path
import json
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


def tracking_strings(data, description):
    """Merge one key, preserving Godot's existing strings and their encoding."""
    key = "NSUserTrackingUsageDescription"
    try:
        values = plistlib.loads(data)
    except plistlib.InvalidFileException:
        encoding, prefix, payload = "utf-8", b"", data
        for marker, candidate in ((b"\xff\xfe", "utf-16-le"), (b"\xfe\xff", "utf-16-be"), (b"\xef\xbb\xbf", "utf-8")):
            if data.startswith(marker):
                encoding, prefix, payload = candidate, marker, data[len(marker):]
                break
        text = payload.decode(encoding)
        # Tokenize comments and quoted strings so a key in a comment or value
        # cannot be mistaken for a declaration. Godot emits OpenStep strings.
        tokens = [match for match in re.finditer(
            r'/\*.*?\*/|//[^\r\n]*|"(?:\\.|[^"\\])*"|[^\s=;{}]+|[=;{}]', text, re.S)
            if not match.group().startswith(("/*", "//"))]
        matches = [i for i, token in enumerate(tokens[:-1])
                   if token.group() in (key, '"' + key + '"') and tokens[i + 1].group() == "="]
        if len(matches) > 1:
            raise ValueError("Duplicate tracking usage description")
        entry = json.dumps(key) + " = " + json.dumps(description, ensure_ascii=False) + ";"
        if matches:
            i = matches[0]
            if i + 3 >= len(tokens) or tokens[i + 3].group() != ";":
                raise ValueError("Invalid tracking usage description entry")
            text = text[:tokens[i].start()] + entry + text[tokens[i + 3].end():]
        else:
            position = tokens[-1].start() if tokens and tokens[0].group() == "{" and tokens[-1].group() == "}" else len(text)
            text = text[:position] + "\n" + entry + "\n" + text[position:]
        return prefix + text.encode(encoding)
    if not isinstance(values, dict):
        raise ValueError("InfoPlist.strings must contain a dictionary")
    values[key] = description
    fmt = plistlib.FMT_BINARY if data.startswith(b"bplist00") else plistlib.FMT_XML
    return plistlib.dumps(values, fmt=fmt, sort_keys=False)


def localize_tracking_description(project):
    # Godot already exports InfoPlist.strings and its Resources connection.
    # Extend that variant group; a second group copies to the same app target.
    path = project / "SonSigorta.xcodeproj/project.pbxproj"
    text = path.read_text(encoding="utf-8")

    def field(body, name):
        match = re.search(r'\b' + re.escape(name) + r'\s*=\s*("[^"]*"|[^;]+);', body)
        return re.sub(r'/\*.*?\*/', '', match[1]).strip().strip('"') if match else None

    def ids(body, name):
        match = re.search(r'\b' + name + r'\s*=\s*\(([^)]*)\);', body, re.S)
        if not match:
            raise ValueError("Missing Xcode " + name)
        return re.findall(r'\b[A-F0-9]{24}\b', re.sub(r'/\*.*?\*/', '', match[1], flags=re.S))

    records = {match[1]: match for match in re.finditer(
        r'([A-F0-9]{24})\s*(?:/\*[^*]*\*/\s*)?=\s*\{([^{}]*)\};', text)
        if field(match[2], "isa")}
    groups = [match for match in records.values() if field(match[2], "isa") == "PBXVariantGroup"
              and field(match[2], "name") == "InfoPlist.strings"]
    phases = [match for match in records.values() if field(match[2], "isa") == "PBXResourcesBuildPhase"]
    if len(groups) != 1 or len(phases) != 1:
        raise ValueError("Expected Godot's single InfoPlist.strings group and app resources phase")
    group = groups[0]
    resources = [field(records[value][2], "fileRef") for value in ids(phases[0][2], "files")]
    if resources.count(group[1]) != 1:
        raise ValueError("InfoPlist.strings must have one Resources connection")
    if any(value != group[1] and value in records and
           (field(records[value][2], "path") or "").endswith("InfoPlist.strings") for value in resources):
        raise ValueError("Duplicate InfoPlist.strings resource outside Godot's variant group")

    locales = {}
    for identifier in ids(group[2], "children"):
        body = records[identifier][2]
        locale = field(body, "name")
        if not locale or locale in locales or field(body, "isa") != "PBXFileReference":
            raise ValueError("Invalid or duplicate InfoPlist.strings locale")
        if field(body, "sourceTree") != "<group>" or field(body, "path") != f"{locale}.lproj/InfoPlist.strings":
            raise ValueError("Unexpected Godot InfoPlist.strings locale path")
        locales[locale] = project / f"SonSigorta/{locale}.lproj/InfoPlist.strings"

    additions, children, outputs = [], [], []
    for locale, description in TRACKING_DESCRIPTIONS.items():
        output = locales.get(locale, project / f"SonSigorta/{locale}.lproj/InfoPlist.strings")
        if locale in locales and not output.is_file():
            raise ValueError("Missing referenced InfoPlist.strings: " + locale)
        if locale not in locales:
            identifier = sha256(("SonSigorta.ATT.locale." + locale).encode()).hexdigest()[:24].upper()
            if identifier in text:
                raise ValueError("ATT locale identifier collision")
            additions.append(f'\t\t{identifier} /* {locale} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = {locale}; path = {locale}.lproj/InfoPlist.strings; sourceTree = "<group>"; }};\n')
            children.append(f'\t\t\t\t{identifier} /* {locale} */,')
        outputs.append((output, tracking_strings(output.read_bytes() if output.exists() else b"", description)))
    if additions:
        marker = "/* End PBXFileReference section */"
        if text.count(marker) != 1:
            raise ValueError("Expected Godot's file reference section")
        child_list = re.search(r'\bchildren\s*=\s*\(([^)]*)\);', group[2], re.S)
        start, end = (group.start(2) + child_list.start(1), group.start(2) + child_list.end(1))
        content = child_list[1].rstrip() + "\n" + "\n".join(children) + "\n\t\t\t"
        text = text[:start] + content + text[end:]
        text = text.replace(marker, "".join(additions) + marker, 1)
    for output, data in outputs:
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(data)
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
