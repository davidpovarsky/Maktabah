"""Focused orchestration controls; these are not SDK, app or native acceptance."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("prepared_embedded_bundle",
    ROOT / "Scripts/CI/prepared_embedded_bundle.py")
PHASE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PHASE)
RETRY = runpy.run_path(str(ROOT / "Scripts/CI/prepared_compile_retry.py"))
ORIGINAL = subprocess.check_output(
    ["git", "show", "HEAD:Scripts/CI/hq-stage2-focused-apple.py"], cwd=ROOT)
RETAINED = {"original_hq_functions": RETRY["original_functions"](ORIGINAL)}


class OriginalProducerControls(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name).resolve()
        self.hq = self.root / PHASE.HQ
        self.hq.parent.mkdir(parents=True)
        self.hq.write_bytes(ORIGINAL)

    def tearDown(self):
        self.temp.cleanup()

    def test_all_original_hq_functions_preserved(self):
        self.assertEqual(RETRY["original_functions"](
            (ROOT / PHASE.HQ).read_bytes()), RETAINED["original_hq_functions"])
        self.assertEqual(len(RETAINED["original_hq_functions"]), 36)

    def test_actual_original_metro_argv_and_log(self):
        bundle = self.root / "build/jsbundle/main.jsbundle"
        command, log = PHASE.original_metro_command(self.root, bundle, RETRY, RETAINED)
        self.assertEqual(command, ["npx", "--no-install", "react-native", "bundle",
            "--config", "../Integration/metro.config.embedded.js", "--platform", "ios",
            "--dev", "false", "--entry-file", "../Integration/index.embedded.js",
            "--bundle-output", str(bundle), "--assets-dest", str(bundle.parent)])
        self.assertEqual(log, "matching-embedded-bundle.log")

    def test_original_producer_drift_is_rejected(self):
        raw = self.hq.read_text()
        changed = raw.replace('"--dev", "false"', '"--dev", "true"')
        self.assertNotEqual(changed, raw)
        self.hq.write_text(changed)
        with self.assertRaisesRegex(RuntimeError, "Original HQ preparation"):
            PHASE.original_metro_command(self.root,
                self.root / "build/jsbundle/main.jsbundle", RETRY, RETAINED)


class PreparedPhaseMechanicalControls(unittest.TestCase):
    """Small physical fixtures verify new orchestration, not original SDK validators."""
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name).resolve()
        self.bundle = self.root / "build/jsbundle/main.jsbundle"
        self.bundle.parent.mkdir(parents=True)
        self.bundle.write_bytes(b"original resource bundle")
        self.source = self.root / "prepared-source.swift"
        self.source.write_bytes(b"original prepared source")
        self.vendor = self.root / "Vendor/SefariaMobile/Upstream"
        self.vendor.mkdir(parents=True)
        self.overlay = self.root / "Vendor/SefariaMobile/Integration/JS/facade.js"
        self.overlay.parent.mkdir(parents=True)
        self.overlay.write_bytes(b"reviewed source fixture")
        self.source_hash = PHASE.digest(self.source)
        self.old_hash = PHASE.digest(self.bundle)
        self.field = "prepared_native_host_source"
        self.plan = {"embedded_bundle_build": {
            "source_tree": "a" * 40,
            "source_sha256": {str(self.overlay.relative_to(self.root)): PHASE.digest(self.overlay)}}}
        self.config = {"embedded_js_overlay_paths": [str(self.overlay.relative_to(self.root))],
                       "resource_bundle_sha256": self.old_hash}
        self.report = {"checkout_sha": "b" * 40,
            "embedded_bundle_build": copy.deepcopy(self.plan["embedded_bundle_build"]),
            "resource_inputs": {"jsbundle_sha256": self.old_hash},
            self.field: {"fixture_source_sha256": self.source_hash},
            "prepared_compiler_retry": {"original_preparation_only": True,
                "prior_app_build_accepted": False, "regenerate_reviewed_embedded_bundle": True,
                "manifest": "fixture/capture.json", "manifest_sha256": "c" * 64}}
        self.retained = {"mechanical_fixture": True}
        self.observations = []

        def verify(root, config, report):
            self.assertEqual(root, self.root)
            self.assertEqual(config, self.config)
            self.observations.append(report["resource_inputs"]["jsbundle_sha256"])
            if PHASE.digest(self.source) != report[self.field]["fixture_source_sha256"]:
                raise RuntimeError("physical prepared source drift")
            return {"fixture-only"}

        def plan(root, config, *, prepared_report):
            verify(root, config, prepared_report)
            return copy.deepcopy(self.plan)

        self.modules = {
            PHASE.PREPARED: {"FIELD": self.field, "verify": verify},
            PHASE.BINDING: {"reviewed_vendor_source_plan": plan},
            PHASE.RETRY: {"retained_capture": lambda *args:
                (self.root, self.retained, None, None, None, None)}}
        self.patches = [
            mock.patch.object(PHASE, "committed_module",
                              side_effect=lambda root, name: self.modules[name]),
            mock.patch.object(PHASE, "original_metro_command",
                return_value=(["original-producer-mechanical-fixture"], "matching-embedded-bundle.log")),
            mock.patch.object(PHASE.subprocess, "check_output", return_value=("a" * 40).encode())]
        for patch in self.patches:
            patch.start()

    def tearDown(self):
        for patch in reversed(self.patches):
            patch.stop()
        self.temp.cleanup()

    def test_success_reverifies_after_publishing_real_bundle_identity(self):
        def producer(command, log, report, *, cwd):
            self.assertEqual(cwd, self.vendor)
            self.bundle.write_bytes(b"current original producer output")
        PHASE.prepare(self.root, self.config, self.report, self.retained, producer)
        current = PHASE.digest(self.bundle)
        self.assertEqual(self.report["resource_inputs"]["jsbundle_sha256"], current)
        self.assertEqual(self.observations[-1], current)
        self.assertEqual(self.report["prepared_embedded_bundle"]["status"],
                         "ORIGINAL_METRO_ON_PREPARED_HOST_PASS")
        self.assertFalse(self.report["prepared_embedded_bundle"]["app_build_accepted"])
        self.assertEqual(self.report[self.field]["fixture_source_sha256"], self.source_hash)

    def test_original_producer_failure_remains_failure(self):
        def producer(*args, **kwargs):
            raise RuntimeError("original producer failed")
        with self.assertRaisesRegex(RuntimeError, "original producer failed"):
            PHASE.prepare(self.root, self.config, self.report, self.retained, producer)
        self.assertEqual(self.report["prepared_embedded_bundle"]["status"], "FAILED")
        self.assertEqual(self.report["resource_inputs"]["jsbundle_sha256"], self.old_hash)

    def test_physical_source_drift_after_producer_is_rejected(self):
        def producer(*args, **kwargs):
            self.bundle.write_bytes(b"unqualified candidate output")
            self.source.write_bytes(b"foreign physical source mutation")
        with self.assertRaisesRegex(RuntimeError, "physical prepared source drift"):
            PHASE.prepare(self.root, self.config, self.report, self.retained, producer)
        self.assertEqual(self.report["prepared_embedded_bundle"]["status"], "FAILED")
        self.assertEqual(self.report["resource_inputs"]["jsbundle_sha256"], self.old_hash)

    def test_interruption_preserves_failure_and_propagates(self):
        def producer(*args, **kwargs):
            raise KeyboardInterrupt("owned producer interrupted")
        with self.assertRaises(KeyboardInterrupt):
            PHASE.prepare(self.root, self.config, self.report, self.retained, producer)
        self.assertEqual(self.report["prepared_embedded_bundle"]["status"], "FAILED")
        self.assertTrue(self.report["prepared_embedded_bundle"]["error"].startswith("KeyboardInterrupt:"))
        self.assertEqual(self.report[self.field]["fixture_source_sha256"], self.source_hash)


if __name__ == "__main__":
    unittest.main(verbosity=2)
