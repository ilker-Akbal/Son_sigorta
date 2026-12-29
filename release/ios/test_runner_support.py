"""Targeted simctl fixtures for exact, idempotent CI device preparation."""

import contextlib
import copy
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("runner_support", Path(__file__).with_name("runner_support.py"))
support = importlib.util.module_from_spec(spec)
spec.loader.exec_module(support)

TYPE = "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro"
MAX_TYPE = "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max"
OTHER_TYPE = "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
UDID = "00000000-0000-0000-0000-000000000017"


def inventory():
    return {
        "devicetypes": [
            {"name": "iPhone 17 Pro", "identifier": TYPE},
            {"name": "iPhone 17 Pro Max", "identifier": MAX_TYPE},
            {"name": "iPhone 18 Pro", "identifier": OTHER_TYPE},
        ],
        "runtimes": [{"version": "27.2", "identifier": RUNTIME, "isAvailable": True}],
        "devices": {RUNTIME: [{"name": "iPhone 18 Pro", "udid": "existing-18",
                               "deviceTypeIdentifier": OTHER_TYPE, "isAvailable": True}]},
    }


class ExactDeviceTest(unittest.TestCase):
    def setUp(self):
        self.inventory = inventory()
        self.calls = []
        self.publish_created_device = True
        self.env = patch.dict(os.environ, {"GITHUB_ACTIONS": "true", "RUNNER_ENVIRONMENT": "github-hosted"})
        self.command = patch.object(support.subprocess, "run", side_effect=self.run_simctl)
        self.env.start()
        self.command.start()
        self.addCleanup(self.env.stop)
        self.addCleanup(self.command.stop)

    def run_simctl(self, argv, **kwargs):
        self.calls.append(argv)
        if argv == ["xcrun", "simctl", "list", "--json"]:
            return subprocess.CompletedProcess(argv, 0, json.dumps(self.inventory), "")
        if argv[:3] == ["xcrun", "simctl", "create"]:
            _, _, _, model, device_type, runtime = argv
            if self.publish_created_device:
                self.inventory["devices"][runtime].append({
                    "name": model, "udid": UDID, "deviceTypeIdentifier": device_type, "isAvailable": True,
                })
            return subprocess.CompletedProcess(argv, 0, UDID + "\n", "")
        self.fail(f"Unexpected command: {argv}")

    def ensure(self, label="iphone-17-pro"):
        with contextlib.redirect_stdout(io.StringIO()):
            support.ensure_device(label, "27.2")

    def creates(self):
        return [call for call in self.calls if call[2] == "create"]

    def test_creates_exact_pro_once_and_inventory_keeps_native_dimensions(self):
        other = copy.deepcopy(self.inventory["devices"][RUNTIME][0])
        self.ensure()
        self.ensure()
        self.assertEqual(self.creates(), [["xcrun", "simctl", "create", "iPhone 17 Pro", TYPE, RUNTIME]])
        self.assertEqual(self.inventory["devices"][RUNTIME][0], other)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "devices.json"
            path.write_text(json.dumps(self.inventory), encoding="utf-8")
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                support.choose_devices(path, "27.2")
            self.assertEqual(output.getvalue().strip().split("\t"),
                             ["iphone-17-pro", "iPhone 17 Pro", UDID, "27.2", "1206", "2622"])

    def test_same_version_records_use_the_canonical_identifier_once(self):
        record = self.inventory["runtimes"][0]
        self.inventory["runtimes"] += [dict(record), dict(record, identifier=RUNTIME + "-other")]
        self.ensure("iphone-17-pro-max")
        self.ensure("iphone-17-pro-max")
        self.assertEqual(self.creates(), [["xcrun", "simctl", "create", "iPhone 17 Pro Max", MAX_TYPE, RUNTIME]])

    def test_noncanonical_record_never_substitutes(self):
        self.inventory["runtimes"][0]["identifier"] += "-other"
        with self.assertRaisesRegex(SystemExit, "available iOS 27.2"):
            self.ensure()
        self.assertEqual(self.creates(), [])

    def test_existing_device_is_read_only(self):
        self.inventory["devices"][RUNTIME].append({
            "name": "iPhone 17 Pro", "udid": UDID, "deviceTypeIdentifier": TYPE, "isAvailable": True,
        })
        with patch.dict(os.environ, {"GITHUB_ACTIONS": "false", "RUNNER_ENVIRONMENT": "self-hosted"}):
            self.ensure()
        self.assertEqual(self.creates(), [])

    def test_missing_exact_type_never_substitutes_iphone18(self):
        self.inventory["devicetypes"] = self.inventory["devicetypes"][1:]
        with self.assertRaisesRegex(SystemExit, "device type"):
            self.ensure()
        self.assertEqual(self.creates(), [])

    def test_missing_or_unavailable_runtime_never_downloads_or_substitutes(self):
        for candidate in ([], [{"version": "27.2", "identifier": RUNTIME, "isAvailable": False}],
                          [{"version": "26.5", "identifier": RUNTIME.replace("27-2", "26-5"), "isAvailable": True}]):
            with self.subTest(runtimes=candidate):
                self.inventory["runtimes"] = candidate
                with self.assertRaisesRegex(SystemExit, "available iOS 27.2"):
                    self.ensure()
        self.assertEqual(self.creates(), [])

    def test_creation_is_limited_to_hosted_actions(self):
        for actions, environment in (("false", "github-hosted"), ("true", "self-hosted")):
            with self.subTest(actions=actions, environment=environment):
                with patch.dict(os.environ, {"GITHUB_ACTIONS": actions, "RUNNER_ENVIRONMENT": environment}):
                    with self.assertRaisesRegex(SystemExit, "disposable GitHub-hosted"):
                        self.ensure()
        self.assertEqual(self.creates(), [])

    def test_misnamed_device_is_rejected_before_any_creation(self):
        self.inventory["devices"][RUNTIME][0]["name"] = "iPhone 17 Pro"
        with self.assertRaisesRegex(SystemExit, "mismatched"):
            self.ensure()
        self.assertEqual(self.creates(), [])

    def test_creation_requires_verified_exact_device(self):
        self.publish_created_device = False
        with self.assertRaisesRegex(SystemExit, "created iPhone 17 Pro was not available"):
            self.ensure()

    def test_explicit_max_request_uses_its_own_device_type(self):
        self.ensure("iphone-17-pro-max")
        self.assertEqual(self.creates(), [["xcrun", "simctl", "create", "iPhone 17 Pro Max", MAX_TYPE, RUNTIME]])


if __name__ == "__main__":
    unittest.main()
