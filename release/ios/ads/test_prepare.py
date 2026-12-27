"""Narrow regression for ATT localization in Godot's existing Xcode resources.

Run: python3 release/ios/ads/test_prepare.py
Fixture objects are the InfoPlist.strings and privacy resources from Godot 4.7.2:
misc/dist/apple_embedded_xcode/godot_apple_embedded.xcodeproj/project.pbxproj
No SDK download, Xcode build, game simulation or store request is performed.
"""
from pathlib import Path
import plistlib
import tempfile
import unittest

from prepare import TRACKING_DESCRIPTIONS, localize_tracking_description, tracking_strings


EN_ID = "D0BCFE4518AEBDA2004A7AAE"
TR_ID = "0123456789ABCDEF01234567"
GROUP_ID = "D0BCFE4418AEBDA2004A7AAE"
BUILD_ID = "D0BCFE4618AEBDA2004A7AAE"
PRIVACY_BUILD_ID = "F965960D2BC2C3A800579C7E"
KEY = "NSUserTrackingUsageDescription"
PBX = '''// !$*UTF8*$!
{
objects = {
/* Begin PBXBuildFile section */
 D0BCFE4618AEBDA2004A7AAE /* InfoPlist.strings in Resources */ = {isa = PBXBuildFile; fileRef = D0BCFE4418AEBDA2004A7AAE /* InfoPlist.strings */; };
 F965960D2BC2C3A800579C7E /* PrivacyInfo.xcprivacy in Resources */ = {isa = PBXBuildFile; fileRef = F965960C2BC2C3A800579C7E /* PrivacyInfo.xcprivacy */; };
/* End PBXBuildFile section */
/* Begin PBXFileReference section */
 D0BCFE4518AEBDA2004A7AAE /* en */ = {isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = en; path = en.lproj/InfoPlist.strings; sourceTree = "<group>"; };
 F965960C2BC2C3A800579C7E /* PrivacyInfo.xcprivacy */ = {isa = PBXFileReference; lastKnownFileType = text.xml; path = PrivacyInfo.xcprivacy; sourceTree = "<group>"; };
 __TR_FILE__
/* End PBXFileReference section */
/* Begin PBXResourcesBuildPhase section */
 D0BCFE3218AEBDA2004A7AAE /* Resources */ = {
  isa = PBXResourcesBuildPhase;
  files = (
   D0BCFE4618AEBDA2004A7AAE /* InfoPlist.strings in Resources */,
   F965960D2BC2C3A800579C7E /* PrivacyInfo.xcprivacy in Resources */,
  );
 };
/* End PBXResourcesBuildPhase section */
/* Begin PBXVariantGroup section */
 D0BCFE4418AEBDA2004A7AAE /* InfoPlist.strings */ = {
  isa = PBXVariantGroup;
  children = (
   D0BCFE4518AEBDA2004A7AAE /* en */,
   __TR_CHILD__
  );
  name = InfoPlist.strings;
  sourceTree = "<group>";
 };
/* End PBXVariantGroup section */
};
}
'''


class TrackingLocalizationTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.pbx = self.root / "SonSigorta.xcodeproj/project.pbxproj"
        self.pbx.parent.mkdir()
        self.manifest = self.root / "PrivacyInfo.xcprivacy"
        self.manifest.write_bytes(plistlib.dumps({"NSPrivacyTracking": True, "NSPrivacyAccessedAPITypes": []}))
        self.extra = self.root / "SonSigorta/Privacy/keep.txt"
        self.extra.parent.mkdir(parents=True)
        self.extra.write_bytes(b"Existing privacy resource\n")

    def fixture(self, en, tr=None):
        tr_file = f'{TR_ID} /* tr */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = tr; path = tr.lproj/InfoPlist.strings; sourceTree = "<group>"; }};' if tr is not None else ""
        self.pbx.write_text(PBX.replace("__TR_FILE__", tr_file).replace("__TR_CHILD__", f"{TR_ID} /* tr */," if tr is not None else ""))
        for locale, data in (("en", en), ("tr", tr)):
            if data is not None:
                path = self.root / f"SonSigorta/{locale}.lproj/InfoPlist.strings"
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)

    def snapshot(self):
        return {str(path.relative_to(self.root)): path.read_bytes() for path in self.root.rglob("*") if path.is_file()}

    def assert_canonical(self):
        text = self.pbx.read_text()
        self.assertEqual(text.count("isa = PBXVariantGroup;"), 1)
        self.assertEqual(text.count("fileRef = " + GROUP_ID), 1)
        self.assertEqual(text.count(BUILD_ID), 2)  # One declaration, one Resources connection.
        self.assertEqual(text.count(PRIVACY_BUILD_ID), 2)
        for locale in TRACKING_DESCRIPTIONS:
            self.assertEqual(text.count(f"path = {locale}.lproj/InfoPlist.strings;"), 1)
        self.assertNotIn("SonSigorta/Privacy/en.lproj", text)
        self.assertNotIn("SonSigorta/Privacy/tr.lproj", text)

    def test_existing_english_and_missing_turkish_are_merged_once(self):
        en = b'/* Localized versions of Info.plist keys */\nCFBundleDisplayName = "Son Sigorta";\n"NSCameraUsageDescription" = "Keep this text";\n// "NSUserTrackingUsageDescription" = "Only a comment";\n'
        self.fixture(en)
        before = self.snapshot()
        localize_tracking_description(self.root)
        after = self.snapshot()
        self.assertTrue(after["SonSigorta/en.lproj/InfoPlist.strings"].startswith(en))
        self.assertIn(TRACKING_DESCRIPTIONS["tr"], after["SonSigorta/tr.lproj/InfoPlist.strings"].decode())
        self.assertEqual(after["PrivacyInfo.xcprivacy"], before["PrivacyInfo.xcprivacy"])
        self.assertEqual(after["SonSigorta/Privacy/keep.txt"], before["SonSigorta/Privacy/keep.txt"])
        self.assert_canonical()
        localize_tracking_description(self.root)
        self.assertEqual(self.snapshot(), after)

    def test_existing_localized_values_and_resource_connections_survive(self):
        en = {"CFBundleDisplayName": "Son Sigorta", "NSCameraUsageDescription": "Keep camera text", KEY: "Old English"}
        tr_text = '"CFBundleDisplayName" = "Son Sigorta Türkçe";\n"NSCameraUsageDescription" = "Kamera metni";\n"NSUserTrackingUsageDescription" = "Eski metin";\n'
        self.fixture(plistlib.dumps(en), b"\xfe\xff" + tr_text.encode("utf-16-be"))
        before = self.snapshot()
        original_pbx = self.pbx.read_bytes()
        localize_tracking_description(self.root)
        after = self.snapshot()
        merged_en = plistlib.loads(after["SonSigorta/en.lproj/InfoPlist.strings"])
        self.assertEqual(merged_en, {**en, KEY: TRACKING_DESCRIPTIONS["en"]})
        tr_data = after["SonSigorta/tr.lproj/InfoPlist.strings"]
        self.assertTrue(tr_data.startswith(b"\xfe\xff"))
        tr = tr_data.decode("utf-16")
        self.assertIn('"CFBundleDisplayName" = "Son Sigorta Türkçe";', tr)
        self.assertIn('"NSCameraUsageDescription" = "Kamera metni";', tr)
        self.assertEqual(tr.count('"' + KEY + '" ='), 1)
        self.assertIn(TRACKING_DESCRIPTIONS["tr"], tr)
        self.assertEqual(self.pbx.read_bytes(), original_pbx)
        self.assertEqual(after["PrivacyInfo.xcprivacy"], before["PrivacyInfo.xcprivacy"])
        self.assertEqual(after["SonSigorta/Privacy/keep.txt"], before["SonSigorta/Privacy/keep.txt"])
        self.assert_canonical()
        localize_tracking_description(self.root)
        self.assertEqual(self.snapshot(), after)

    def test_binary_strings_keep_existing_keys(self):
        values = {"CFBundleDisplayName": "Son Sigorta", "OtherKey": "Quoted \"value\"", KEY: "Old"}
        merged = tracking_strings(plistlib.dumps(values, fmt=plistlib.FMT_BINARY), TRACKING_DESCRIPTIONS["en"])
        self.assertTrue(merged.startswith(b"bplist00"))
        self.assertEqual(plistlib.loads(merged), {**values, KEY: TRACKING_DESCRIPTIONS["en"]})
        self.assertEqual(tracking_strings(merged, TRACKING_DESCRIPTIONS["en"]), merged)

    def test_duplicate_resource_is_rejected_before_file_changes(self):
        self.fixture(b'CFBundleDisplayName = "Son Sigorta";\n')
        text = self.pbx.read_text().replace("files = (", f"files = ({BUILD_ID},", 1)
        self.pbx.write_text(text)
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, "one Resources connection"):
            localize_tracking_description(self.root)
        self.assertEqual(self.snapshot(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
