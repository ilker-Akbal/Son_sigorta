"""Exercise the Godot project edit and the pre-upload checks without Xcode."""
from pathlib import Path
import plistlib
import shutil
import tempfile
import unittest

from prepare import APP_ID, configure
from privacy import MANIFEST, SDKS, bundle, read_manifest, verify_app
from test_prepare import PBX, PRIVACY_BUILD_ID

REASONS = [{"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryFileTimestamp",
            "NSPrivacyAccessedAPITypeReasons": ["C617.1"]}]
DEVICE = {"NSPrivacyCollectedDataType": "NSPrivacyCollectedDataTypeDeviceID",
          "NSPrivacyCollectedDataTypeTracking": True,
          "NSPrivacyCollectedDataTypeLinked": False,
          "NSPrivacyCollectedDataTypePurposes": ["NSPrivacyCollectedDataTypePurposeThirdPartyAdvertising"]}


class PrivacyTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.project = Path(tmp.name)
        self.pbx = self.project / "SonSigorta.xcodeproj/project.pbxproj"
        self.pbx.parent.mkdir()
        self.pbx.write_text(PBX.replace("__TR_FILE__", "").replace("__TR_CHILD__", ""))
        self.root = self.project / MANIFEST
        self.root.write_bytes(plistlib.dumps({"NSPrivacyAccessedAPITypes": REASONS, "NSPrivacyTracking": False}))
        self.frameworks = []
        for name in SDKS:
            framework = self.project / "AdSDK" / (name + ".framework")
            framework.mkdir(parents=True)
            self.frameworks.append(framework)
            (framework / MANIFEST).write_bytes(plistlib.dumps({
                "NSPrivacyAccessedAPITypes": REASONS,
                "NSPrivacyCollectedDataTypes": [DEVICE] if name == "GoogleMobileAds" else [],
            }))
        en = self.project / "SonSigorta/en.lproj/InfoPlist.strings"
        en.parent.mkdir(parents=True)
        en.write_bytes(b'CFBundleDisplayName = "Son Sigorta";\n')
        self.info = self.project / "SonSigorta/SonSigorta-Info.plist"
        self.info.write_bytes(plistlib.dumps({}))
        self.app = self.project / "Payload/SonSigorta.app"
        self.app.mkdir(parents=True)

    def assemble(self):
        configure(self.project, self.frameworks, True)
        shutil.copy(self.root, self.app)
        for name in SDKS:
            shutil.copytree(self.project / bundle(name), self.app / bundle(name))

    def test_separate_originals_and_production_options(self):
        original = self.root.read_bytes()
        self.assemble()
        self.assertEqual(self.root.read_bytes(), original)
        text = self.pbx.read_text()
        self.assertEqual(text.count(PRIVACY_BUILD_ID), 2)
        self.assertEqual(text.count("isa = PBXBuildFile;"), 4)
        for fw in self.frameworks:
            name = bundle(fw.stem)
            self.assertEqual(text.count(name), 1)
            self.assertEqual((self.app / name / MANIFEST).read_bytes(), (fw / MANIFEST).read_bytes())
        info = plistlib.loads(self.info.read_bytes())
        self.assertEqual(info["GADApplicationIdentifier"], APP_ID)
        self.assertEqual(info["SonAdChannel"], "production")
        self.assertTrue(info["NSUserTrackingUsageDescription"])
        verify_app(self.project, self.app)

    def test_build_7_and_bad_pairs_are_rejected(self):
        for keys in ({"NSPrivacyTracking": True},
                     {"NSPrivacyTracking": True, "NSPrivacyTrackingDomains": []},
                     {"NSPrivacyTracking": True, "NSPrivacyTrackingDomains": [" "]},
                     {"NSPrivacyTracking": False, "NSPrivacyTrackingDomains": []},
                     {"NSPrivacyTrackingDomains": ["tracker.example"]},
                     {"NSPrivacyTracking": False, "NSPrivacyTrackingDomains": ["tracker.example"]},
                     {"NSPrivacyTracking": "true"}):
            with self.subTest(keys=keys), self.assertRaises(ValueError):
                self.root.write_bytes(plistlib.dumps(dict(keys, NSPrivacyAccessedAPITypes=REASONS)))
                read_manifest(self.root)

    def test_must_not_strip_new_sdk_domains(self):
        path = self.frameworks[0] / MANIFEST
        data = dict(plistlib.loads(path.read_bytes()), NSPrivacyTracking=True,
                    NSPrivacyTrackingDomains=["tracker.example"])
        path.write_bytes(plistlib.dumps(data))
        with self.assertRaisesRegex(ValueError, "review new tracking domains"):
            configure(self.project, self.frameworks, True)
        self.assertEqual(plistlib.loads(path.read_bytes()), data)

    def test_device_id_declaration_required(self):
        (self.frameworks[0] / MANIFEST).write_bytes(plistlib.dumps({"NSPrivacyAccessedAPITypes": REASONS}))
        with self.assertRaisesRegex(ValueError, "DeviceID"):
            configure(self.project, self.frameworks, True)

    def test_export_missing_sdk_or_changed_declarations(self):
        self.assemble()
        path = self.app / bundle("UserMessagingPlatform") / MANIFEST
        values = plistlib.loads(path.read_bytes())
        path.write_bytes(plistlib.dumps(values, fmt=plistlib.FMT_BINARY))
        verify_app(self.project, self.app)
        values["NSPrivacyCollectedDataTypes"] = [DEVICE]
        path.write_bytes(plistlib.dumps(values))
        with self.assertRaisesRegex(ValueError, "declarations changed"):
            verify_app(self.project, self.app)
        path.unlink()
        with self.assertRaisesRegex(ValueError, "missing or unexpected"):
            verify_app(self.project, self.app)

    def test_extra_invalid_nested_manifest(self):
        self.assemble()
        extra = self.app / "Nested.bundle" / MANIFEST
        extra.parent.mkdir()
        extra.write_bytes(plistlib.dumps({"NSPrivacyTracking": True}))
        with self.assertRaisesRegex(ValueError, "ITMS-91064"):
            verify_app(self.project, self.app)

    def test_resource_phase_failure_and_duplicate_guard(self):
        source = self.pbx.read_text()
        self.pbx.write_text(source.replace("PBXResourcesBuildPhase", "PBXSourcesBuildPhase"))
        with self.assertRaisesRegex(ValueError, "resources phase"):
            configure(self.project, self.frameworks, True)
        self.pbx.write_text(source)
        self.assemble()
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            configure(self.project, self.frameworks, True)


if __name__ == "__main__":
    unittest.main()
