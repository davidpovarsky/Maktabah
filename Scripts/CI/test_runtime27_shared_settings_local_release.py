#!/usr/bin/env python3
"""Synthetic source/custody controls. Never SDK, XCTest or signed-keychain acceptance."""
import copy
import hashlib
import io
import json
import os
from pathlib import Path
import runpy
import sys
import tempfile
import unittest
from contextlib import redirect_stderr
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
CI = ROOT / "Scripts/CI"
sys.path.insert(0, str(CI))
HOSTED = runpy.run_path(str(CI / "runtime27-hosted-source-inputs.py"))
RUNTIME = runpy.run_path(str(CI / "runtime27.py"))
CASES = list(HOSTED["SHARED_SETTINGS_CASES"])
DEVICE = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
SCOPE = "SYNTHETIC CONTROL ONLY; NO NATIVE ACCEPTANCE"


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n")


def item(path):
    return {"relativePath": path.name, "bytes": path.stat().st_size,
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}


def native_fixture(output, label, cases, device=DEVICE, *, skipped=False):
    summary = {"result": "Passed", "totalTestCount": len(cases), "passedTests": len(cases),
               "failedTests": 0, "skippedTests": 0, "expectedFailures": 0, "testFailures": []}
    if skipped:
        summary.update(passedTests=len(cases)-1, skippedTests=1)
    tree = {"devices": [{"deviceId": device, "osVersion": "27.2"}], "testNodes": [{
        "nodeType": "Unit test bundle", "name": "Maktabah-iOSNativeTests.xctest", "result": "Passed",
        "children": [{"nodeType": "Test Suite", "name": case.split("/")[0], "result": "Passed",
                      "children": [{"nodeType": "Test Case", "name": case.split("/")[1] + "()",
                                    "testIdentifier": case, "result": "Passed"}]} for case in cases]}]}
    log = "".join("Test Case '-[Maktabah_iOSNativeTests." + case.replace("/", " ")
                  + "]' passed (0.001 seconds).\n" for case in cases)
    log += f"Executed {len(cases)} tests, with 0 failures (0 unexpected) in 0.010 seconds\n** TEST EXECUTE SUCCEEDED **\n"
    summary_path, tree_path, log_path = [output / (label + suffix) for suffix in
                                       ("-summary.json", "-tests.json", "-native.log")]
    save(summary_path, summary)
    save(tree_path, tree)
    log_path.write_text(log)
    receipt = {"schema": "otzaria.hosted-xctest/1", "status": "HOSTED_XCTEST_EXECUTED_PASS",
               "target": "Maktabah-iOSNativeTests", "required_hosted_cases": sorted(cases),
               "cases": {case: {"result": "Passed", "target": "Maktabah-iOSNativeTests"} for case in cases},
               "executed_total": len(cases), "failed": 0, "skipped": 0, "expected_device": device,
               "expected_os_major": 27, "native_ui_acceptance": False,
               "inputs": {"summary": item(summary_path), "tests": item(tree_path), "log": item(log_path)}}
    path = output / (label + "-verification.json")
    save(path, receipt)
    return path


class LocalSharedSettingsControls(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.products = self.root / "build/DerivedData/Build/Products"
        self.app = self.products / "Debug-iphonesimulator/Maktabah.app"
        self.bundle = self.app / "PlugIns/Maktabah-iOSNativeTests.xctest"
        self.bundle.mkdir(parents=True)
        self.native_image = self.bundle / "SyntheticNativeBundle"
        self.native_image.write_text(SCOPE)
        (self.app / "main.jsbundle").write_text(SCOPE + " original host")
        self.native = self.products / "Maktabah-iOSNativeTests_iphonesimulator27.2-arm64.xctestrun"
        self.native.write_text(SCOPE + " original native xctestrun")
        self.output = self.root / "build/artifacts/runtime27-hosted"
        self.output.mkdir(parents=True)
        original = ROOT / "Maktabah-iOSNativeTests/OtzariaHanlinSharedAccountConnectionTests.swift"
        target = self.root / original.relative_to(ROOT)
        target.parent.mkdir(parents=True)
        target.write_bytes(original.read_bytes())
        self.context = {"kind": "LOCAL_MAC_EXECUTION", "checkout_path": str(self.root),
                        "checkout_sha": "a" * 40, "local_execution_id": "synthetic-local-execution"}
        self.app_inputs = {"scope": SCOPE, "original_app_inputs": "fixed fixture"}
        self.build_receipt = {
            "status": "ORIGINAL_HOSTED_TEST_BUILD_PASS", "source_sha": self.context["checkout_sha"],
            "original_app_inputs": self.app_inputs, "original_ui_xctestrun_unchanged": True,
            "native_xctestrun": item(self.native), "native_ui_acceptance": False,
            "native_bundle_inputs": HOSTED["handoff"].inventory(self.root, [self.bundle]),
            "main_jsbundle_sha256": hashlib.sha256((self.app / "main.jsbundle").read_bytes()).hexdigest()}
        save(self.output / "hosted-build-receipt.json", self.build_receipt)
        self.globals = HOSTED["local_shared_settings_binding"].__globals__
        scoped = patch.dict(self.globals, {"ROOT": self.root, "OUT": self.output,
            "PRODUCTS": self.products, "APP": self.app,
            "immutable_app_inputs": lambda app: copy.deepcopy(self.app_inputs),
            "module": lambda name: runpy.run_path(str(CI / name))})
        scoped.start()
        self.addCleanup(scoped.stop)
        context_patch = patch.object(HOSTED["handoff"], "context", side_effect=lambda root: copy.deepcopy(self.context))
        context_patch.start()
        self.addCleanup(context_patch.stop)
        self.producer = object.__new__(HOSTED["Producer"])
        self.producer.include_shared_settings = True
        self.producer.debug_admission = None
        self.producer.shared_settings_cases = CASES.copy()
        self.producer.udid = DEVICE
        self.producer.report = {"context": copy.deepcopy(self.context), "device": {"udid": DEVICE}}
        self.producer.test = Mock(side_effect=lambda original, label, cases:
                                  native_fixture(self.output, label, cases))

    def run_supplement(self):
        self.producer.test_local_shared_settings(self.native, copy.deepcopy(self.context), self.build_receipt)

    def complete_fixture(self):
        self.run_supplement()
        report = self.producer.report
        report.update(status="ORIGINAL_HOSTED_MENUS_AND_SOURCE_INPUTS_PASS", owned_cleanup="PASS",
            native_ui_acceptance=False, full_release_acceptance=False,
            hosted_build_receipt=item(self.output / "hosted-build-receipt.json"),
            commands=[{"label": "build-real-hosted-tests", "status": "PASS", "returncode": 0}])
        report["menu_verification"] = item(native_fixture(self.output, "menus", HOSTED["MENU_CASES"]))
        report["oracle_verification"] = item(native_fixture(
            self.output, "embedded-oracle", [HOSTED["ORACLE_CASE"]]))
        self.save_report()
        return report

    def save_report(self):
        save(self.output / "RESULT.json", self.producer.report)

    def verify(self):
        return HOSTED["verify_local_release_shared_settings"](self.root, self.context)

    def test_local_flag_is_explicit_and_preserves_old_standalone_requirements(self):
        valid = {"RUNTIME27_MODE": "release", "OTZARIA_LOCAL_RELEASE_CONTEXT": "/control-only/context.json",
                 "OTZARIA_LOCAL_RELEASE_CONTEXT_SHA256": "b" * 64}
        with patch.dict(os.environ, valid, clear=True):
            self.assertTrue(HOSTED["arguments"](["--include-shared-settings"]).include_shared_settings)
            for extra in (["--debug-admission", "old.json"], ["--shared-settings"],
                          ["--build-hosted-only"], ["--core-bridge"]):
                with self.subTest(extra=extra), self.assertRaises(ValueError):
                    HOSTED["arguments"](["--include-shared-settings", *extra])
            with self.assertRaises(ValueError):
                HOSTED["arguments"](["--shared-settings"])
            old = HOSTED["arguments"](["--shared-settings", "--debug-admission", "original.json"])
            self.assertTrue(old.shared_settings)
            self.assertFalse(old.include_shared_settings)
        for delta in ({"RUNTIME27_MODE": "ui"}, {"RUNTIME27_RELEASE_STAGE": "build"},
                      {"OTZARIA_LOCAL_RELEASE_CONTEXT": ""},
                      {"OTZARIA_LOCAL_RELEASE_CONTEXT_SHA256": "foreign"}):
            with self.subTest(delta=delta), patch.dict(os.environ, {**valid, **delta}, clear=True):
                with self.assertRaises(ValueError):
                    HOSTED["arguments"](["--include-shared-settings"])

    def test_only_local_driver_selects_supplement(self):
        old = [sys.executable, "Scripts/CI/runtime27-hosted-source-inputs.py"]
        self.assertEqual(RUNTIME["original_hosted_command"](), old)
        self.assertEqual(RUNTIME["original_hosted_command"](True), old + ["--include-shared-settings"])

    def test_supplement_calls_original_test_without_build_or_second_device(self):
        self.run_supplement()
        self.producer.test.assert_called_once_with(self.native, "shared-settings", CASES)
        receipt = self.producer.report["local_release_shared_settings"]
        self.assertEqual(receipt["executed_total"], 8)
        self.assertEqual(receipt["device_udid"], DEVICE)
        self.assertEqual(receipt["binding"]["source_sha"], self.context["checkout_sha"])
        self.assertNotIn("native_ui_acceptance", receipt)

    def test_full_fixture_keeps_shared8_separate_from_ui_and_signed_keychain(self):
        self.complete_fixture()
        result = self.verify()
        self.assertEqual(result["executed_total"], 8)
        self.assertFalse(result["native_ui_acceptance"])
        self.assertFalse(result["signed_keychain_acceptance"])
        self.assertEqual(result["original_bundle_reuse"]["native_tests_repeated"], 0)
        self.assertNotIn("required_ui_passed", result)

    def test_context_source_native_bundle_and_xctestrun_mismatch_refuse(self):
        mutations = {
            "context": lambda: self.producer.report["context"].update(checkout_sha="b" * 40),
            "source": lambda: self.build_receipt.update(source_sha="b" * 40),
            "bundle": lambda: self.native_image.write_text("foreign native bundle"),
            "xctestrun": lambda: self.native.write_text("foreign xctestrun"),
            "device": lambda: self.producer.report["device"].update(udid="FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")}
        original_receipt = copy.deepcopy(self.build_receipt)
        for name, change in mutations.items():
            with self.subTest(name=name):
                self.producer.report = {"context": copy.deepcopy(self.context), "device": {"udid": DEVICE}}
                self.build_receipt = copy.deepcopy(original_receipt)
                self.native_image.write_text(SCOPE)
                self.native.write_text(SCOPE + " original native xctestrun")
                change()
                with self.assertRaises(ValueError):
                    self.run_supplement()
        self.producer.test.assert_not_called()

    def test_bundle_or_context_change_during_real_execution_boundary_refuses(self):
        for change in ("bundle", "context", "device"):
            with self.subTest(change=change):
                self.native_image.write_text(SCOPE)
                self.context["checkout_sha"] = "a" * 40
                self.producer.report = {"context": copy.deepcopy(self.context), "device": {"udid": DEVICE}}
                def test(original, label, cases):
                    receipt = native_fixture(self.output, label, cases,
                        "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF" if change == "device" else DEVICE)
                    if change == "bundle":
                        self.native_image.write_text("changed during execution")
                    if change == "context":
                        self.context["checkout_sha"] = "b" * 40
                    return receipt
                self.producer.test.side_effect = test
                with self.assertRaises(ValueError):
                    self.run_supplement()
                self.assertNotIn("local_release_shared_settings", self.producer.report)

    def test_missing_flag_receipt_or_current_bundle_cannot_qualify(self):
        self.complete_fixture()
        original = copy.deepcopy(self.producer.report)
        for mutation in ("marker", "source", "context", "cleanup", "build", "bundle"):
            with self.subTest(mutation=mutation):
                self.producer.report = copy.deepcopy(original)
                self.native_image.write_text(SCOPE)
                if mutation == "marker":
                    del self.producer.report["local_release_shared_settings"]
                elif mutation == "source":
                    self.producer.report["local_release_shared_settings"]["binding"]["source_sha"] = "b" * 40
                elif mutation == "context":
                    self.producer.report["context"]["checkout_sha"] = "b" * 40
                elif mutation == "cleanup":
                    self.producer.report["owned_cleanup"] = "NOT_FINISHED"
                elif mutation == "build":
                    self.producer.report["commands"] = []
                else:
                    self.native_image.write_text("foreign native bundle")
                self.save_report()
                with self.assertRaises(ValueError):
                    self.verify()

    def test_exact8_zero_skip_raw_results_and_same_device_are_mandatory(self):
        self.complete_fixture()
        for cases, skipped, device in [
            (CASES[:-1], False, DEVICE), (CASES + ["ForeignTests/testExtra"], False, DEVICE),
            (CASES, True, DEVICE), (CASES, False, "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")]:
            with self.subTest(cases=len(cases), skipped=skipped, device=device):
                path = native_fixture(self.output, "shared-settings", cases, device, skipped=skipped)
                self.producer.report["shared_settings_verification"] = item(path)
                self.save_report()
                with self.assertRaises(ValueError):
                    self.verify()

    def test_original_menu_or_oracle_cannot_belong_to_another_device(self):
        self.complete_fixture()
        for label, cases, key in [
            ("menus", HOSTED["MENU_CASES"], "menu_verification"),
            ("embedded-oracle", [HOSTED["ORACLE_CASE"]], "oracle_verification")]:
            with self.subTest(label=label):
                path = native_fixture(self.output, label, cases, "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF")
                self.producer.report[key] = item(path)
                self.save_report()
                with self.assertRaises(ValueError):
                    self.verify()
                self.producer.report[key] = item(native_fixture(self.output, label, cases))
                self.save_report()

    def test_success_looking_receipt_cannot_mask_changed_raw_log(self):
        self.complete_fixture()
        (self.output / "shared-settings-native.log").write_text("substituted successful-looking text")
        with self.assertRaises(ValueError):
            self.verify()


if __name__ == "__main__":
    unittest.main()
