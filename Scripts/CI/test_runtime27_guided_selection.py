#!/usr/bin/env python3
"""Real committed-input and original declaration admission controls; no native UI.

Each test commits the exact current catalogs and selected input into a temporary
Git repository. The production selector, original execution-group validator,
original Release HID predicate and Swift declaration reader execute unchanged.
No installed SDK, app build, simulator, native receipt or PASS is supplied.
"""
import copy
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
API = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-debug-consumer.py"))
R27 = "docs/hq-integration/runtime27/R27_CASES.json"
RELEASE = "Scripts/CI/runtime27-release-manifest.json"
PAD = "Scripts/CI/runtime27-debug-guide-ipad.inputs.json"
PHONE = "Scripts/CI/runtime27-debug-guide-phone.inputs.json"
HANLIN = "Scripts/CI/runtime27-debug-hanlin-ipad.inputs.json"
SAFARI = "SafariPrototypeReferenceTests/testOriginalCompactAndExpandedToolbarOracle"


class GuidedSelectionAdmission(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="otz-guide-selection-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        for name in (R27, RELEASE, PAD, PHONE, HANLIN,
                     "Scripts/CI/runtime27.py", "Scripts/CI/runtime27-release.py",
                     "Scripts/CI/verify-faithful-xctest.py"):
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((ROOT / name).read_bytes())
        for original in (ROOT / "Maktabah-iOSUITests").rglob("*.swift"):
            target = self.root / original.relative_to(ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(original.read_bytes())
        self.r27_bytes = (self.root / R27).read_bytes()
        self.release_bytes = (self.root / RELEASE).read_bytes()
        self.git("init", "--quiet")
        self.git("add", "Scripts/CI", "docs/hq-integration/runtime27")
        self.commit("Exact original admission inputs; no native products")
        self.assertFalse((self.root / "build").exists())

    def git(self, *args):
        return subprocess.check_output(
            ["git", "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false", *args],
            cwd=self.root, stderr=subprocess.PIPE, timeout=20)

    def commit(self, message):
        self.git("-c", "user.name=Guide admission control",
                 "-c", "user.email=guide-control@example.invalid",
                 "commit", "--quiet", "-m", message)

    def changed_selection(self, name, **changes):
        path = self.root / name
        value = json.loads(path.read_bytes())
        value.update(changes)
        path.write_text(json.dumps(value, sort_keys=True) + "\n")
        self.git("add", name)
        self.commit("Explicit negative admission control")
        return name

    def admit(self, name):
        return API["selection_contract"](self.root, name)

    def assert_scope_only(self, result):
        self.assertEqual(result["scope"], "EXPLICIT_FOCUSED_DEBUG_UI_ONLY")
        self.assertTrue(result["diagnostic_only"])
        self.assertEqual(result["required_nonzero_cases"], len(result["cases"]))
        self.assertTrue(all(row["status"] == "NOT_RUN" for row in result["cases"]))
        for key in ("full_native116_acceptance", "study22_acceptance", "full_release_acceptance",
                    "release_device_accepted", "archive_accepted", "testflight_upload"):
            self.assertIs(result[key], False, key)
        self.assertEqual((self.root / R27).read_bytes(), self.r27_bytes)
        self.assertEqual((self.root / RELEASE).read_bytes(), self.release_bytes)
        original = json.loads(self.r27_bytes)
        self.assertEqual(len(original["cases"]) + len(original["supplemental_cases"]), 116)
        self.assertEqual(len(original["execution_case_ids"]), 116)
        self.assertFalse(any("testGuided" in row["case_id"]
                             for row in original["cases"] + original["supplemental_cases"]))
        self.assertFalse((self.root / "build").exists())

    def test_ipad_guides_keep_original_safari_oracle_and_exact_declared_scope(self):
        result = self.admit(PAD)
        requested = json.loads((self.root / PAD).read_bytes())["case_ids"]
        self.assertEqual(result["execution_case_ids"], requested + [SAFARI])
        self.assertEqual(result["required_original_oracle_cases"], [SAFARI])
        self.assertEqual(result["execution_groups"], [{
            "label": "11", "size": "11", "case_ids": requested + [SAFARI], "hid_comparison": False}])
        self.assertTrue(all(row["device"] == "ipad11" for row in result["cases"]))
        self.assertTrue(all("receipt" in row["oracle"] for row in result["cases"] if row["case_id"] in requested))
        self.assert_scope_only(result)

    def test_phone_study_guide_uses_original_phone_cohort_without_invented_oracle(self):
        result = self.admit(PHONE)
        requested = json.loads((self.root / PHONE).read_bytes())["case_ids"]
        self.assertEqual(result["execution_case_ids"], requested)
        self.assertEqual(result["required_original_oracle_cases"], [])
        self.assertEqual(result["execution_groups"], [{
            "label": "phone", "size": "phone", "case_ids": requested, "hid_comparison": False}])
        self.assertTrue(all(row["device"] == "iphone" for row in result["cases"]))
        self.assert_scope_only(result)

    def test_cross_device_guide_selection_is_refused(self):
        for name, device in ((PAD, "iphone"), (PHONE, "ipad11")):
            with self.subTest(device=device):
                selected = self.changed_selection(name, device=device)
                with self.assertRaisesRegex(RuntimeError, "absent from the current original native source contract"):
                    self.admit(selected)
        self.assertFalse((self.root / "build").exists())

    def test_unselected_original_practice_method_is_not_implicitly_admitted(self):
        selected = self.changed_selection(PAD, case_ids=[
            "NativeRoutingAcceptanceTests/testGuidedPracticeRequiresOriginalNativeNavigationBeforeCoaching"])
        with self.assertRaisesRegex(RuntimeError, "absent from the current original native source contract"):
            self.admit(selected)

    def test_changed_selection_bytes_refuse_before_original_catalog_or_products(self):
        path = self.root / PAD
        path.write_bytes(path.read_bytes() + b" ")
        with self.assertRaisesRegex(RuntimeError, "Input differs from committed bytes"):
            self.admit(PAD)
        self.assertFalse((self.root / "build").exists())

    def test_removed_original_method_fails_actual_swift_declaration_reader(self):
        path = self.root / "Maktabah-iOSUITests/NativeRoutingAcceptanceTests.swift"
        before = path.read_text()
        old = "func testGuidedStudyJourneyKeepsControlsInOriginalInspectorOnIPhone()"
        self.assertEqual(before.count(old), 1)
        path.write_text(before.replace(old, "func removedOriginalPhoneGuide()"))
        with self.assertRaisesRegex(RuntimeError, "Selected methods are absent from this exact checkout"):
            self.admit(PHONE)

    def test_separate_two_app_producer_cases_remain_refused(self):
        selected = self.changed_selection(PAD, case_ids=[
            "MiniAppsAnnotationAcceptanceTests/testOriginalNoteReturnsTextFromActualMiniAppsAndPersistsAfterRelaunch"])
        with self.assertRaisesRegex(RuntimeError, "separate original live/producer/receipt driver"):
            self.admit(selected)

    def test_original_hanlin_selection_keeps_existing_native116_cohort(self):
        result = self.admit(HANLIN)
        selected = json.loads((self.root / HANLIN).read_bytes())["case_ids"]
        self.assertEqual(result["execution_case_ids"], selected + [SAFARI])
        self.assert_scope_only(result)


if __name__ == "__main__":
    unittest.main(verbosity=2)
