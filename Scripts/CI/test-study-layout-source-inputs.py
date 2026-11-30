#!/usr/bin/env python3
"""Contract rejection controls only; these fixtures never claim native execution."""
import copy
import json
from pathlib import Path
import runpy
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
VERIFY = runpy.run_path(str(ROOT / "Scripts/CI/verify-hosted-native-xctest.py"))
ORACLE = runpy.run_path(str(ROOT / "Scripts/CI/study-layout-source-oracle.py"))
UI = runpy.run_path(str(ROOT / "tools/verify_xcresult_zero_skips.py"))
CASE = "StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle"


class HostedContractControls(unittest.TestCase):
    def setUp(self):
        self.summary = {"result": "Passed", "totalTestCount": 1, "passedTests": 1,
                        "failedTests": 0, "skippedTests": 0, "expectedFailures": 0, "testFailures": []}
        self.tree = {"devices": [{"deviceId": "owned-contract-device", "osVersion": "27.0"}],
            "testNodes": [{"nodeType": "Unit test bundle", "name": "Maktabah-iOSNativeTests", "result": "Passed",
                "children": [{"nodeType": "Test Suite", "name": "StudyLayoutEmbeddedOracleTests",
                    "children": [{"nodeType": "Test Case", "name": CASE.split("/")[1] + "()",
                                  "testIdentifier": CASE + "()", "result": "Passed"}]}]}]}
        self.log = ("Test Case '-[Maktabah_iOSNativeTests.StudyLayoutEmbeddedOracleTests "
            "testOriginalEmbeddedTextAndRelationshipsOracle]' passed (0.001 seconds).\n"
            "Executed 1 test, with 0 failures (0 unexpected) in 0.001 seconds.\n** TEST EXECUTE SUCCEEDED **\n")

    def check(self, required=(CASE,)):
        return VERIFY["verify"](self.summary, self.tree, self.log, required,
                                expected_device="owned-contract-device", expected_os_major=27)

    def test_contract_accepts_explicit_hosted_shape_without_ui_credit(self):
        result = self.check()
        self.assertEqual(result["executed_total"], 1)
        self.assertIs(result["native_ui_acceptance"], False)

    def test_canonical_ui_guard_still_rejects_unit_bundle(self):
        with self.assertRaisesRegex(ValueError, "Unit test bundle cannot satisfy UI"):
            UI["verify"](self.summary, self.tree, self.log, [CASE], 1)

    def test_hosted_guard_rejects_ui_bundle_and_wrong_target(self):
        for kind, name in [("UI test bundle", "Maktabah-iOSUITests"),
                           ("Unit test bundle", "UnrelatedTests")]:
            with self.subTest(kind=kind):
                old = copy.deepcopy(self.tree)
                self.tree["testNodes"][0].update(nodeType=kind, name=name)
                with self.assertRaises(ValueError):
                    self.check()
                self.tree = old

    def test_failure_skip_missing_count_and_wrong_device_fail(self):
        for field, value in [("failedTests", 1), ("skippedTests", 1),
                             ("expectedFailures", 1), ("totalTestCount", 2), ("passedTests", None)]:
            with self.subTest(field=field):
                old = self.summary[field]; self.summary[field] = value
                with self.assertRaises(ValueError):
                    self.check()
                self.summary[field] = old
        for key, value in [("deviceId", "different-device"), ("osVersion", "26.2")]:
            old = self.tree["devices"][0][key]; self.tree["devices"][0][key] = value
            with self.assertRaisesRegex(ValueError, "actual hosted device or OS"):
                self.check()
            self.tree["devices"][0][key] = old

    def test_missing_case_duplicate_case_and_build_only_footer_fail(self):
        with self.assertRaisesRegex(ValueError, "Required hosted cases"):
            self.check(["OtherSuite/testAbsent"])
        duplicate = copy.deepcopy(self.tree["testNodes"][0]["children"][0]["children"][0])
        self.tree["testNodes"][0]["children"][0]["children"].append(duplicate)
        with self.assertRaisesRegex(ValueError, "Repeated hosted case"):
            self.check()
        self.tree["testNodes"][0]["children"][0]["children"].pop()
        self.log = self.log.replace("TEST EXECUTE SUCCEEDED", "TEST BUILD SUCCEEDED")
        with self.assertRaisesRegex(ValueError, "actual hosted execution footer"):
            self.check()

    def test_failed_or_skipped_log_cannot_be_relabelled_by_passed_tree(self):
        self.log = self.log.replace("' passed (", "' skipped (")
        with self.assertRaisesRegex(ValueError, "log and xcresult disagree"):
            self.check()


class OriginalSourceControls(unittest.TestCase):
    def test_study_inputs_are_required_for_both_real_device_suites_only(self):
        for suite in ["StudyLayoutPadAcceptanceTests", "StudyLayoutPhoneAcceptanceTests"]:
            self.assertTrue(ORACLE["needs_study"]([suite + "/testActual"]))
        self.assertFalse(ORACLE["needs_study"](["SystemMenuBarAcceptanceTests/testActual"]))
        self.assertFalse(ORACLE["needs_study"](["StudyLayoutPlannerTests/testPortable"]))

    def test_hash_and_flat_path_rejections(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve(); path = root / "source.json"; path.write_bytes(b'{"scope":"contract-control"}')
            with self.assertRaisesRegex(ValueError, "SHA256"):
                ORACLE["read_json"](path, "0" * 64)
            for name in ["../source.json", "x/source.json", "x\\source.json", ".."]:
                with self.subTest(name=name), self.assertRaisesRegex(ValueError, "flat basename"):
                    ORACLE["basename"](name)

    def test_original_null_and_expanded_anchor_semantics_are_preserved(self):
        from study_layout_embedded_oracle import linked, segments
        row = {"sourceWorkKey": "Rashi on Genesis", "sourceRef": None,
               "ref": "Rashi on Genesis 1:1:1", "anchorRef": "Genesis 1:1",
               "anchorRefExpanded": None, "backend": None}
        self.assertEqual(linked([row], "Rashi on Genesis", "Genesis 1:1"), [row])
        row["anchorRefExpanded"] = ["Genesis 1:2"]
        with self.assertRaisesRegex(ValueError, "Missing original linked work"):
            linked([row], "Rashi on Genesis", "Genesis 1:1")
        text = {"sectionRef": "Genesis 1", "content": [{"he": "Original source", "text": None}]}
        self.assertEqual(segments(text, "Genesis 1")[0]["text"], "")
        text["content"][0]["he"] = ["Nested original commentary"]
        with self.assertRaisesRegex(ValueError, "Unsupported original segment"):
            segments(text, "Genesis 1")

    def test_legacy_and_partial_results_cannot_establish_embedded_capture(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp).resolve()
            for result in [{"status": "PASS", "backend": "sefaria", "originalNativeRuntime": True, "studyGraphUsed": False},
                           {"status": "FAIL", "backend": "sefariaEmbedded", "originalNativeRuntime": True, "studyGraphUsed": False},
                           {"status": "PASS", "backend": "sefariaEmbedded", "originalNativeRuntime": False, "studyGraphUsed": False}]:
                (path / "RESULT.json").write_text(json.dumps(result), encoding="utf-8")
                with self.assertRaisesRegex(ValueError, "original hosted Embedded"):
                    ORACLE["read_capture"](path)


if __name__ == "__main__":
    unittest.main(verbosity=2)
