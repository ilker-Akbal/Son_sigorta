"""Check a Godot RC2 AAB using the official bundletool CLI."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from xml.etree import ElementTree as ET
from zipfile import ZipFile


def check(bundle, bundletool, debug):
    def tool(*args):
        return subprocess.check_output(["java", "-jar", bundletool, *args, "--bundle=" + str(bundle)])

    tool("validate")
    manifest = ET.fromstring(tool("dump", "manifest", "--module=base"))
    ns = "{http://schemas.android.com/apk/res/android}"
    app = manifest.find("application")
    assert manifest.get("package") == "com.sonsigorta.game"
    assert manifest.get(ns + "versionCode") == "7" and manifest.get(ns + "versionName") == "1.0.0"
    assert manifest.find("uses-sdk").get(ns + "targetSdkVersion") == "36"
    assert app.get(ns + "allowBackup") == "false"
    assert (app.get(ns + "debuggable") == "true") == debug
    permissions = [node.get(ns + "name") for node in manifest.findall("uses-permission")]
    assert "com.android.vending.BILLING" in permissions
    meta = {node.get(ns + "name"): node.get(ns + "value") for node in app.findall("meta-data")}
    assert meta["com.google.android.play.billingclient.version"] == "9.1.0"
    assert meta["org.godotengine.plugin.v2.GodotGooglePlayBilling"].endswith(".GodotGooglePlayBilling")
    with ZipFile(bundle) as archive:
        paths = archive.namelist()
        assert not any(re.search(r"(^|/)(tests|playtest|release|\.local)(/|$)|\.(save|v3|p8|jks|keystore|p12|pem|key|py|swift|aar)$", x, re.I) for x in paths)
        root = "assetPackInstallTime/assets/"
        catalog = "data/iap_products.json"
        assert archive.read(root + catalog) == (Path(__file__).resolve().parents[2] / catalog).read_bytes()
        dex = b"".join(archive.read(p) for p in paths if re.fullmatch(r"base/dex/classes\d*\.dex", p))
        assert b"GodotGooglePlayBilling" in dex and b"com/android/billingclient/api/BillingClient" in dex
        assert b"com/google/android/gms/ads/" not in dex
    print(json.dumps({"bundle": bundle.name, "sha256": hashlib.sha256(bundle.read_bytes()).hexdigest(),
                      "debug": debug, "billing": "9.1.0", "sku_count": 5, "permissions": permissions}))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--bundletool", type=Path, required=True)
    parser.add_argument("--debug", action="store_true")
    args = parser.parse_args()
    check(args.bundle, args.bundletool, args.debug)
