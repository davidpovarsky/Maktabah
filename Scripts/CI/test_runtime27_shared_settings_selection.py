#!/usr/bin/env python3
"""Source controls for explicit SharedSettings8 selection; no native execution."""
import contextlib
import copy
import hashlib
import io
import json
from pathlib import Path
import re
import runpy
import sys
import tempfile
import unittest
from unittest.mock import Mock

ROOT = Path(__file__).resolve().parents[2]
CI = ROOT / "Scripts/CI"
sys.path.insert(0, str(CI))
HOSTED = runpy.run_path(str(CI / "runtime27-hosted-source-inputs.py"))
DEBUG = runpy.run_path(str(CI / "runtime27-debug-consumer.py"))
TEST_SOURCE = ROOT / "Maktabah-iOSNativeTests/OtzariaHanlinSharedAccountConnectionTests.swift"
CASE_NAMES = re.findall(r"^\s+func (test\w+)\(\)", TEST_SOURCE.read_text(), re.M)
CASES = ["OtzariaHanlinSharedAccountConnectionTests/" + name for name in CASE_NAMES]
DEVICE = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"


def write_json(path, value):
    path.write_text(json.dumps(value, sort_keys=True) + "\n")


def item(path):
    raw = path.read_bytes()
    return {"relativePath": path.name, "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


def hosted_receipt(directory, cases=CASES, *, skipped=False):
    summary = {"result": "Passed", "totalTestCount": len(cases), "passedTests": len(cases),
               "failedTests": 0, "skippedTests": 0, "expectedFailures": 0, "testFailures": []}
    if skipped:
        summary.update(passedTests=len(cases)-1, skippedTests=1)
    tree = {"devices": [{"deviceId": DEVICE, "osVersion": "27.0"}], "testNodes": [{
        "nodeType": "Unit test bundle", "name": "Maktabah-iOSNativeTests.xctest", "result": "Passed",
        "children": [{"nodeType": "Test Suite", "name": "OtzariaHanlinSharedAccountConnectionTests",
                      "result": "Passed", "children": [
            {"nodeType": "Test Case", "name": case.split("/")[1] + "()", "testIdentifier": case,
             "result": "Passed"} for case in cases]}]}]}
    log = "".join("Test Case '-[Maktabah_iOSNativeTests." + case.replace("/", " ")
                  + "]' passed (0.001 seconds).\n" for case in cases)
    log += f"Executed {len(cases)} tests, with 0 failures (0 unexpected) in 0.010 seconds\n** TEST EXECUTE SUCCEEDED **\n"
    write_json(directory / "summary.json", summary)
    write_json(directory / "tests.json", tree)
    (directory / "native.log").write_text(log)
    receipt = {"schema": "otzaria.hosted-xctest/1", "status": "HOSTED_XCTEST_EXECUTED_PASS",
               "target": "Maktabah-iOSNativeTests", "required_hosted_cases": sorted(cases),
               "cases": {case: {"result": "Passed", "target": "Maktabah-iOSNativeTests"} for case in cases},
               "executed_total": len(cases), "failed": 0, "skipped": 0,
               "expected_device": DEVICE, "expected_os_major": 27, "native_ui_acceptance": False,
               "inputs": {"summary": item(directory / "summary.json"), "tests": item(directory / "tests.json"),
                          "log": item(directory / "native.log")}}
    path = directory / "shared-settings-verification.json"
    write_json(path, receipt)
    return path


def instance(path, *, selected=True):
    producer = object.__new__(HOSTED["Producer"])
    producer.shared_settings_cases = list(CASES) if selected else []
    producer.report = {}
    producer.test = Mock(return_value=path)
    return producer


class SharedSettingsSelection(unittest.TestCase):
    def test_explicit_original_driver_selection_routes_shared_settings_only(self):
        args = DEBUG["arguments"](["hosted", "--debug-admission", "Scripts/CI/exact.json", "--shared-settings"])
        self.assertTrue(args.shared_settings)
        self.assertTrue(HOSTED["arguments"](["--debug-admission", "Scripts/CI/exact.json", "--shared-settings"]).shared_settings)
        self.assertFalse(DEBUG["arguments"](["hosted", "--debug-admission", "Scripts/CI/exact.json"]).shared_settings)
        self.assertFalse(HOSTED["arguments"]([]).shared_settings)

    def test_other_operations_cannot_borrow_shared_settings_selection(self):
        for operation in ("build", "matrix", "miniapps", "miniapps-recovery", "import"):
            with self.subTest(operation=operation), self.assertRaises((RuntimeError, ValueError)):
                DEBUG["arguments"]([operation, "--debug-admission", "Scripts/CI/exact.json", "--shared-settings"])
        with self.assertRaises(ValueError):
            HOSTED["arguments"](["--shared-settings"])

    def test_actual_original_swift_declarations_are_required(self):
        self.assertEqual(len(CASES), 8)
        self.assertEqual(HOSTED["shared_settings_selection"](ROOT), CASES)
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            source = root / "Maktabah-iOSNativeTests" / TEST_SOURCE.name
            source.parent.mkdir()
            source.write_text(TEST_SOURCE.read_text().replace("func " + CASE_NAMES[0] + "()", "func hiddenOriginalMethod()"))
            with self.assertRaises(ValueError):
                HOSTED["shared_settings_selection"](root)

    def test_default_does_not_execute_any_supplement(self):
        producer = instance(None, selected=False)
        producer.test_shared_settings(Path("unchanged-original.xctestrun"))
        producer.test.assert_not_called()
        self.assertEqual(producer.report, {})

    def test_explicit_selection_uses_original_test_and_raw_zero_skip_verifier(self):
        with tempfile.TemporaryDirectory() as temp:
            path = hosted_receipt(Path(temp))
            producer = instance(path)
            original = Path("original-native.xctestrun")
            producer.test_shared_settings(original)
            producer.test.assert_called_once_with(original, "shared-settings", CASES)
            self.assertEqual(producer.report["shared_settings_cases"], CASES)
            self.assertEqual(producer.report["shared_settings_verification"], item(path))
            self.assertNotIn("menu_verification", producer.report)
            self.assertNotIn("oracle_verification", producer.report)

    def test_missing_or_additional_executed_cases_are_rejected(self):
        for cases in (CASES[:-1], CASES + ["UnrelatedTests/testAdditionalCase"]):
            with self.subTest(count=len(cases)), tempfile.TemporaryDirectory() as temp:
                producer = instance(hosted_receipt(Path(temp), cases))
                with self.assertRaises(ValueError):
                    producer.test_shared_settings(Path("original-native.xctestrun"))
                self.assertNotIn("shared_settings_verification", producer.report)

    def test_skipped_original_native_case_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            producer = instance(hosted_receipt(Path(temp), skipped=True))
            with self.assertRaises(ValueError):
                producer.test_shared_settings(Path("original-native.xctestrun"))

    def test_changed_raw_native_receipt_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            path = hosted_receipt(Path(temp))
            (Path(temp) / "native.log").write_text("substituted successful-looking log\n")
            with self.assertRaises(ValueError):
                instance(path).test_shared_settings(Path("original-native.xctestrun"))

    def test_same_compiled_bundle_reuse_is_bound_without_requiring_menu_replay(self):
        for mutation in (None, "source", "bundle", "receipt", "missing_inventory", "active_owner"):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as temp:
                root = Path(temp)
                previous = root / "build/artifacts/runtime27-hosted"
                previous.mkdir(parents=True)
                app = root / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
                bundle = app / "PlugIns/Maktabah-iOSNativeTests.xctest"
                bundle.mkdir(parents=True)
                (bundle / "native-test").write_bytes(b"CONTROL FIXTURE: compiled-bundle bytes")
                (app / "main.jsbundle").write_bytes(b"CONTROL FIXTURE: original host resources")
                native = app.parents[1] / "Maktabah-iOSNativeTests_iphonesimulator27.0-arm64.xctestrun"
                native.write_bytes(b"CONTROL FIXTURE: original xctestrun")
                context = {"checkout_sha": "a" * 40}
                app_inputs = {"control_fixture": "original immutable app inputs"}
                receipt = {"status": "ORIGINAL_HOSTED_TEST_BUILD_PASS", "source_sha": context["checkout_sha"],
                           "original_app_inputs": app_inputs, "original_ui_xctestrun_unchanged": True,
                           "native_xctestrun": item(native), "native_ui_acceptance": False,
                           "main_jsbundle_sha256": hashlib.sha256((app / "main.jsbundle").read_bytes()).hexdigest(),
                           "native_bundle_inputs": HOSTED["handoff"].inventory(root, [bundle])}
                if mutation == "missing_inventory":
                    del receipt["native_bundle_inputs"]
                receipt_path = previous / "hosted-build-receipt.json"
                write_json(receipt_path, receipt)
                # An unrelated menu failure must not force that suite to run again.
                result = {"status": "FAIL", "context": context, "owned_cleanup": "PASS",
                          "commands": [{"label": "build-real-hosted-tests", "status": "PASS", "returncode": 0}],
                          "hosted_build_receipt": item(receipt_path)}
                if mutation == "active_owner":
                    result["owned_cleanup"] = "NOT_FINISHED"
                write_json(previous / "RESULT.json", result)
                if mutation == "source":
                    context = {"checkout_sha": "b" * 40}
                elif mutation == "bundle":
                    (bundle / "native-test").write_bytes(b"changed")
                elif mutation == "receipt":
                    receipt_path.write_text(receipt_path.read_text() + "\n")
                if mutation is None:
                    accepted = HOSTED["admit_shared_settings_bundle"](root, context, app_inputs, native)
                    self.assertEqual(accepted["native_tests_repeated"], 0)
                else:
                    with self.assertRaises(ValueError):
                        HOSTED["admit_shared_settings_bundle"](root, context, app_inputs, native)


if __name__ == "__main__":
    unittest.main()
