#!/usr/bin/env python3
"""Portable boundary controls only. These execute no Apple tool or native UI."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch, Mock

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), CI / (name + ".py"))
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


driver = load("runtime27-debug-consumer")
projection = load("original-editor-hosted-tests")
SCOPE = copy.deepcopy(driver.debug_job.SELECTOR)


def debug_config():
    # Exact original selector constants, only for the portable refusal boundary.
    # No original producer/native qualification or fake binary is fabricated.
    j = driver.debug_job
    return {j.FIELD: copy.deepcopy(j.SELECTOR), "schema": 3,
            "hosted_input_schema": "otzaria.hosted-original-editor-input/1",
            "producer_kind": "github-actions", "artifact_kind": "private-release-asset",
            "repository": j.REPOSITORY, "repository_id": j.REPOSITORY_ID,
            "source_sha": j.SOURCE_SHA, "source_tree": j.SOURCE_TREE,
            "run_id": j.RUN_ID, "run_attempt": 1, "job_id": j.JOB_ID,
            "head_branch": j.BRANCH, "workflow_path": j.WORKFLOW,
            "job_name": "original-editor-framework", "variant": "debug-simulator",
            "configuration": "Debug", "platform": "iphonesimulator", "architectures": ["arm64"],
            "current_hosted_ownership": {"schema": "otzaria.current-hosted-ownership-admission/1",
                                        "source_review_sha256": j.SOURCE_REVIEW_SHA256},
            "hosted_transport": {"assets": {k: {"source": v} for k, v in j.SOURCE_ASSETS.items()}}}


class RefusalControls(unittest.TestCase):
    def test_release_device_archive_cli_are_not_routes(self):
        for operation in ("release", "device", "archive"):
            with self.subTest(operation=operation), self.assertRaises(SystemExit):
                driver.arguments([operation, "--debug-admission", "Scripts/CI/pin.json"])

    def test_explicit_admission_and_exact_selection_are_required(self):
        with self.assertRaises(SystemExit):
            driver.arguments(["hosted"])
        with self.assertRaises(RuntimeError):
            driver.arguments(["matrix", "--debug-admission", "Scripts/CI/pin.json"])
        with self.assertRaises(RuntimeError):
            driver.arguments(["hosted", "--debug-admission", "Scripts/CI/pin.json", "--selection", "x"])
        with self.assertRaises(RuntimeError):
            driver.arguments(["miniapps", "--debug-admission", "Scripts/CI/pin.json"])

    def test_release_and_preselected_environment_are_refused(self):
        for key in driver.FORBIDDEN_ENV:
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                driver.debug_environment({key: "borrowed"})
        for value in ({"CONFIGURATION": "Release"}, {"PLATFORM_NAME": "iphoneos"}, {"VALIDATING_BASELINE": "true"}):
            with self.subTest(value=value), self.assertRaises(RuntimeError):
                driver.debug_environment(value)

    def test_environment_is_restored_even_after_failure(self):
        with patch.dict(os.environ, {"EXPLICIT_BOUNDARY": "before"}, clear=True):
            with self.assertRaises(ValueError):
                with driver.environment({"EXPLICIT_BOUNDARY": "during", "OWNED_NEW": "value"}):
                    raise ValueError("test boundary")
            self.assertEqual(dict(os.environ), {"EXPLICIT_BOUNDARY": "before"})

    def select(self, config):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "pin.json"
            path.write_text(json.dumps(config))
            original_select = Mock(return_value=path)
            modules = {"hq-original-editor-distribution.py": {"original_api": True},
                       "original_editor_hosted_admission.py": {"select_admission": original_select}}
            with patch.dict(os.environ, {}, clear=True), patch.object(driver, "module", side_effect=lambda root, name: modules[name]):
                value = driver.selected_debug(Path(folder), "Scripts/CI/pin.json")
            original_select.assert_called_once_with(Path(folder), "Scripts/CI/pin.json", {"original_api": True})
            return value

    def test_marked_scope_reaches_original_committed_selector(self):
        self.assertEqual(self.select(debug_config()), debug_config())

    def test_unmarked_successful_workflow_cannot_enter_explicit_failed_run_route(self):
        config = debug_config()
        del config[driver.debug_job.FIELD]
        with self.assertRaises(RuntimeError):
            self.select(config)

    def test_marker_cannot_claim_whole_run_success_or_release(self):
        for key, value in (("workflow_conclusion", "success"), ("archive_accepted", True), ("app_native_acceptance_granted", True)):
            config = debug_config()
            config[driver.debug_job.FIELD][key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.select(config)

    def test_changed_original_job_attempt_source_or_target_is_refused(self):
        for key, value in (("job_id", 1), ("run_attempt", 2), ("source_sha", "a" * 40), ("configuration", "Release"), ("platform", "iphoneos")):
            config = debug_config()
            config[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.select(config)


class BuildReceiptControls(unittest.TestCase):
    def setUp(self):
        self.config = debug_config()
        self.context = {"checkout_sha": "a" * 40, "source": {"application_source_sha": "b" * 40,
            "application_trees": {"Source": "s", "Vendor": "v", "Maktabah.xcodeproj": "p", "Maktabah-iOSUITests": "u"}},
            "xcode": "observed Xcode", "swift": "observed Swift", "sdk": "27.0"}
        self.raw = {"schema": 3, "admission_path": "Scripts/CI/pin.json", "admission_sha256": "c" * 64,
                    "source_sha": self.config["source_sha"], "hosted_producer": {driver.debug_job.FIELD: SCOPE}}
        self.build = {"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "checkout_sha": "a" * 40,
                      "application_source_sha": "b" * 40,
                      "application_trees": {"Source": "s", "Vendor": "v", "Maktabah.xcodeproj": "p"},
                      "original_editor_distribution": copy.deepcopy(self.raw),
                      "xcode": "observed Xcode", "swift": "observed Swift", "sdk_version": "27.0",
                      "simulator_embedded_data_profile": "miniTest10"}
        self.plan = {"receipt_sha256": "d" * 64, "configuration": "Debug", "platform": "iphonesimulator", "source_sha": self.config["source_sha"]}

    def validate(self):
        return driver.validate_build_binding(self.build, self.context, self.config,
            "Scripts/CI/pin.json", "c" * 64, self.raw, "d" * 64, self.plan)

    def test_original_three_product_tree_build_and_separately_bound_ui_are_valid_shape(self):
        self.assertEqual(self.validate(), self.raw)

    def test_stale_head_product_and_toolchain_are_refused(self):
        for key, value in (("checkout_sha", "e" * 40), ("application_source_sha", "e" * 40),
                           ("swift", "other compiler"), ("simulator_embedded_data_profile", "production")):
            before = copy.deepcopy(self.build)
            self.build[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.validate()
            self.build = before

    def test_fake_full_three_receipt_is_refused(self):
        self.build["original_editor_routes"] = {"status": "PASS"}
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_unbound_distribution_or_app_plan_is_refused(self):
        self.build["original_editor_distribution"]["admission_sha256"] = "e" * 64
        with self.assertRaises(RuntimeError):
            self.validate()
        self.build["original_editor_distribution"] = copy.deepcopy(self.raw)
        self.plan["receipt_sha256"] = "e" * 64
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_missing_original_admission_cannot_be_caller_asserted(self):
        self.raw.clear()
        with self.assertRaises(RuntimeError):
            self.validate()


class SDKDelegationControls(unittest.TestCase):
    """Hermetic call-boundary stubs, never SDK, native, or app evidence."""
    def setUp(self):
        BuildReceiptControls.setUp(self)
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.pin = self.root / "Scripts/CI/pin.json"
        self.pin.parent.mkdir(parents=True)
        self.pin.write_text(json.dumps(self.config))
        self.raw["admission_sha256"] = driver.digest(self.pin)
        evidence = self.root / driver.SDK_EVIDENCE
        evidence.mkdir(parents=True)
        raw_path = evidence / "distribution-admission.json"
        raw_path.write_text(json.dumps(self.raw))
        self.plan["receipt_sha256"] = driver.digest(raw_path)
        (evidence / "app-target-plan.json").write_text(json.dumps(self.plan))
        (evidence / "app-embedding.json").write_text('{"unit_fixture_only": true}')
        info = self.root / driver.APP / "Info.plist"
        info.parent.mkdir(parents=True)
        info.write_bytes(plistlib.dumps({"OtzariaDefaultDataProfile": "miniTest10"}))
        self.build["original_editor_distribution"] = copy.deepcopy(self.raw)
        self.build["built_app_info_sha256"] = driver.digest(info)
        (self.root / driver.BUILD_RESULT).write_text(json.dumps(self.build))
        self.api = {"admit": Mock(return_value=copy.deepcopy(self.raw)),
                    "require_unchanged": Mock(),
                    "verify_built_app": Mock(return_value={"unit_fixture_only": True, "native_executed": 0})}
        self.output = self.root / "build/boundary-verification"

    def verify(self, **kwargs):
        with patch.object(driver, "selected_debug", return_value=self.config), \
                patch.object(driver, "module", return_value=self.api):
            return driver.verify_debug_sdk(self.root, "Scripts/CI/pin.json", self.output,
                                           context=self.context, **kwargs)

    def test_fresh_original_admission_and_signature_checks_are_mandatory(self):
        self.verify(after_ui=True)
        self.api["admit"].assert_called_once_with(self.root, "Scripts/CI/pin.json", self.output,
                                               swift=self.context["swift"], sdk=self.context["sdk"])
        self.api["require_unchanged"].assert_called_once()
        self.api["verify_built_app"].assert_called_once()
        self.assertTrue(self.api["verify_built_app"].call_args.kwargs["after_ui"])

    def test_caller_receipts_do_not_override_original_provenance_failure(self):
        self.api["admit"].side_effect = RuntimeError("Original authenticated producer admission failed")
        with self.assertRaisesRegex(RuntimeError, "Original authenticated producer"):
            self.verify()
        self.api["verify_built_app"].assert_not_called()

    def test_fresh_original_sdk_proof_must_match_build_admission(self):
        self.api["admit"].return_value["source_sha"] = "e" * 40
        with self.assertRaisesRegex(RuntimeError, "freshly verified original SDK"):
            self.verify()
        self.api["verify_built_app"].assert_not_called()

    def test_empty_original_admission_cannot_turn_into_pass(self):
        self.api["admit"].return_value = {}
        with self.assertRaises(RuntimeError):
            self.verify()
        self.api["verify_built_app"].assert_not_called()

    def test_failed_actual_app_signature_is_not_accepted(self):
        self.api["verify_built_app"].side_effect = RuntimeError("Original codesign failed")
        with self.assertRaisesRegex(RuntimeError, "Original codesign failed"):
            self.verify()


class SelectionControls(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        (self.root / "Scripts/CI").mkdir(parents=True)
        (self.root / "Maktabah-iOSUITests").mkdir()
        for name in ("runtime27.py", "verify-faithful-xctest.py", "runtime27-release.py"):
            shutil.copyfile(CI / name, self.root / "Scripts/CI" / name)
        self.case = "StudyLayoutPadAcceptanceTests/testOriginalCurrentMethod"
        self.oracle = "SafariPrototypeReferenceTests/testOriginalCompactAndExpandedToolbarOracle"
        (self.root / "Maktabah-iOSUITests/Study.swift").write_text(
            "class StudyLayoutPadAcceptanceTests: XCTestCase {\n func testOriginalCurrentMethod() {}\n}\n"
            "class SafariPrototypeReferenceTests: XCTestCase {\n func testOriginalCompactAndExpandedToolbarOracle() {}\n}\n")
        self.selection = {"schema": driver.SELECTION_SCHEMA, "device": "ipad11", "case_ids": [self.case]}
        catalog = self.root / "docs/hq-integration/runtime27/R27_CASES.json"
        catalog.parent.mkdir(parents=True)
        catalog.write_text(json.dumps({"cases": [{"case_id": self.case, "device": "ipad11", "oracle": "Original assertion"}]}))
        (self.root / "Scripts/CI/runtime27-release-manifest.json").write_text(json.dumps({"configurations": [
            {"device_size": "11", "data_profile": "miniTest10", "required_ui_cases": [self.case], "required_oracle_cases": [self.oracle]}]}))
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)

    def commit(self):
        (self.root / "Scripts/CI/selection.json").write_text(json.dumps(self.selection))
        subprocess.run(["git", "add", "."], cwd=self.root, check=True)
        subprocess.run(["git", "-c", "user.name=Portable Controls", "-c", "user.email=controls@example.invalid",
                        "commit", "-qm", "Isolated portable contract fixture", "--allow-empty"], cwd=self.root, check=True)

    def contract(self):
        self.commit()
        return driver.selection_contract(self.root, "Scripts/CI/selection.json")

    def test_original_device_oracle_is_added_and_tiny_cohort_remains_bounded(self):
        result = self.contract()
        self.assertEqual(result["execution_case_ids"], [self.case, self.oracle])
        self.assertTrue(result["diagnostic_only"])
        self.assertFalse(result["full_release_acceptance"])
        self.assertFalse(result["study22_acceptance"])

    def test_newer_undeclared_method_cannot_borrow_old_catalog_membership(self):
        source = self.root / "Maktabah-iOSUITests/Study.swift"
        source.write_text(source.read_text().replace("testOriginalCurrentMethod", "testOtherMethod"))
        with self.assertRaises(RuntimeError):
            self.contract()

    def test_unknown_or_duplicate_case_cannot_enter_source_selection(self):
        for cases in ([self.case, self.case], ["FutureStudyTests/testNewerSource"]):
            self.selection["case_ids"] = cases
            with self.subTest(cases=cases), self.assertRaises(RuntimeError):
                self.contract()

    def test_missing_original_oracle_declaration_fails(self):
        source = self.root / "Maktabah-iOSUITests/Study.swift"
        source.write_text(source.read_text().replace("testOriginalCompactAndExpandedToolbarOracle", "testOtherOracle"))
        with self.assertRaises(RuntimeError):
            self.contract()

    def test_original_interaction_cohort_label_is_preserved(self):
        catalog = self.root / "docs/hq-integration/runtime27/R27_CASES.json"
        value = json.loads(catalog.read_text())
        value.update(hid_comparison=True, execution_case_ids=[self.case],
                     execution_groups=[{"label": "11-window", "size": "11", "case_ids": [self.case]}])
        catalog.write_text(json.dumps(value))
        result = self.contract()
        self.assertEqual(result["execution_groups"][0]["label"], "11-window")
        self.assertTrue(result["hid_comparison"])

    def test_distinct_original_interaction_cohorts_cannot_be_collapsed(self):
        extra = "StudyLayoutPadAcceptanceTests/testOriginalOtherMethod"
        source = self.root / "Maktabah-iOSUITests/Study.swift"
        source.write_text(source.read_text().replace("func testOriginalCurrentMethod() {}",
                                                   "func testOriginalCurrentMethod() {}\n func testOriginalOtherMethod() {}"))
        catalog = self.root / "docs/hq-integration/runtime27/R27_CASES.json"
        value = json.loads(catalog.read_text())
        value["cases"].append({"case_id": extra, "device": "ipad11", "oracle": "Original assertion"})
        value.update(execution_case_ids=[self.case, extra], execution_groups=[
            {"label": "11-window", "size": "11", "case_ids": [self.case]},
            {"label": "11-reader", "size": "11", "case_ids": [extra]}])
        catalog.write_text(json.dumps(value))
        self.selection["case_ids"] = [self.case, extra]
        with self.assertRaisesRegex(RuntimeError, "one original native cohort"):
            self.contract()

    def test_uncommitted_selection_refused(self):
        self.commit()
        (self.root / "Scripts/CI/selection.json").write_text("{}")
        with self.assertRaises(RuntimeError):
            driver.selection_contract(self.root, "Scripts/CI/selection.json")

    def test_live_and_miniapps_cannot_bypass_the_original_producer(self):
        for suite in ("MiniAppsAnnotationAcceptanceTests", "HanlinLiveProviderAcceptanceTests", "OriginalEditorAnnotationAcceptanceTests"):
            self.selection["case_ids"] = [suite + "/testOriginal"]
            with self.subTest(suite=suite), self.assertRaisesRegex(RuntimeError, "separate original live/producer/receipt driver"):
                self.contract()

    def test_alias_input_rejected(self):
        self.commit()
        (self.root / "Scripts/CI/alias.json").symlink_to("selection.json")
        with self.assertRaises(RuntimeError):
            driver.selection_contract(self.root, "Scripts/CI/alias.json")


class NativeResultControls(unittest.TestCase):
    def setUp(self):
        self.runtime = {"identifier": "actual-runtime", "version": "27.0", "build": "observed-build"}
        self.context = {"checkout_sha": "a" * 40, "runtime": self.runtime}
        self.contract = {"execution_case_ids": ["Original/testUI", "Oracle/testUI"],
                         "execution_groups": [{"label": "11", "size": "11"}]}
        self.report = {"executed_ui_pass": 2, "executed_ui_fail": 0, "executed_ui_skip": 0, "ui_not_run": 0}
        self.matrix = {"appSHA": "a" * 40, "configuration": "Debug", "selectedRuntimeIdentifier": "actual-runtime",
                       "fullMatrixAcceptance": False, "diagnosticCases": self.contract["execution_case_ids"],
                       "devices": [{"label": "11", "status": "EXECUTED_PASS", "ownedSimulatorCleanup": "PASS",
                                    "runtime": {"identifier": "actual-runtime", "version": "27.0", "buildversion": "observed-build"}}]}

    def validate(self):
        driver.validate_matrix_result(self.report, self.contract, self.matrix, self.context)

    def test_complete_selected_oracles_and_actual_runtime_shape(self):
        self.validate()

    def test_skipped_missing_or_failed_case_is_not_acceptance(self):
        for key in ("executed_ui_fail", "executed_ui_skip", "ui_not_run"):
            self.report[key] = 1
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.validate()
            self.report[key] = 0
        self.report["executed_ui_pass"] = 1
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_runtime_drift_or_failed_cleanup_is_refused(self):
        self.matrix["devices"][0]["runtime"]["buildversion"] = "other-build"
        with self.assertRaises(RuntimeError):
            self.validate()
        self.matrix["devices"][0]["runtime"]["buildversion"] = "observed-build"
        self.matrix["devices"][0]["ownedSimulatorCleanup"] = "FAIL"
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_full_acceptance_relabel_is_refused(self):
        self.matrix["fullMatrixAcceptance"] = True
        with self.assertRaises(RuntimeError):
            self.validate()


class ProjectionDispatchControls(unittest.TestCase):
    def stop_after_selection(self):
        raise LookupError("PORTABLE_STOP_BEFORE_ANY_PROJECT_OR_APP_ACCESS")

    def test_default_projection_reaches_only_original_full_three_admitter(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(projection.sys, "platform", "darwin"), \
                patch.object(projection.routes, "admitted_route", return_value=({}, {})) as original, \
                patch.object(projection.runpy, "run_path", side_effect=AssertionError("Unexpected Debug route")), \
                patch.object(projection, "project_path", side_effect=self.stop_after_selection):
            with self.assertRaises(LookupError):
                projection.prepare("exact-routes", "exact-hash", Path(folder) / "new-evidence")
            original.assert_called_once_with(projection.ROOT, "exact-routes", "exact-hash", "Debug", "iphonesimulator")

    def test_debug_projection_rejects_any_full_three_arguments(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(projection.sys, "platform", "darwin"), \
                patch.object(projection.routes, "admitted_route", side_effect=AssertionError("Wrong route")):
            with self.assertRaises(ValueError):
                projection.prepare("routes", "sha", Path(folder) / "new", debug_admission="Scripts/CI/pin.json")

    def test_debug_projection_invokes_original_sdk_verification_boundary(self):
        verify = Mock(return_value=({}, {}, {}))
        with tempfile.TemporaryDirectory() as folder, patch.object(projection.sys, "platform", "darwin"), \
                patch.object(projection.routes, "admitted_route", side_effect=AssertionError("Wrong full-three route")), \
                patch.object(projection.runpy, "run_path", return_value={"verify_debug_sdk": verify}), \
                patch.object(projection, "project_path", side_effect=self.stop_after_selection):
            evidence = Path(folder) / "new"
            with self.assertRaises(LookupError):
                projection.prepare(None, None, evidence, debug_admission="Scripts/CI/pin.json")
            verify.assert_called_once_with(projection.ROOT, "Scripts/CI/pin.json", evidence.with_name("new-debug-sdk"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
