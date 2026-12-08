#!/usr/bin/env python3
"""Portable boundary controls only. These execute no Apple tool or native UI."""
import copy
import contextlib
import hashlib
import io
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import runpy
import tarfile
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
            with patch.dict(os.environ, {}, clear=True), patch.object(driver, "committed_json", return_value=config), \
                    patch.object(driver, "module", side_effect=lambda root, name: modules[name]):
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
                    "source_sha": self.config["source_sha"], "hosted_producer": {driver.debug_job.FIELD: SCOPE},
                    "shared_package_policy": {"swift_syntax_requires_actual_runtime_absence": False}}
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
        def original_receipt_fixture(root, admitted, app, output, *, after_ui=False):
            prefix = "after-ui-" if after_ui else ""
            (output / (prefix + "built-app-distribution-verification.json")).write_text(json.dumps({
                "status": "EXACT_ORIGINAL_DISTRIBUTION_EMBEDDED", "unit_fixture_only": True}))
            (output / (prefix + "shared-app-ownership.json")).write_text('{"unit_fixture_only": true}')
        self.api = {"admit": Mock(return_value=copy.deepcopy(self.raw)), "require_unchanged": Mock(),
                    "verify_built_app": Mock(side_effect=original_receipt_fixture)}
        self.output = self.root / "build/boundary-verification"

    def verify(self, **kwargs):
        with patch.object(driver, "selected_debug", return_value=self.config), \
                patch.object(driver, "module", return_value=self.api), \
                patch.object(driver, "validate_host_enrichment"), patch.object(driver, "validate_target_plan"):
            return driver.verify_debug_sdk(self.root, "Scripts/CI/pin.json", self.output,
                                           context=self.context, **kwargs)

    def test_fresh_original_admission_and_signature_checks_are_mandatory(self):
        self.verify()
        self.api["admit"].assert_called_once_with(self.root, "Scripts/CI/pin.json", self.output,
                                               swift=self.context["swift"], sdk=self.context["sdk"])
        self.api["require_unchanged"].assert_called_once()
        self.api["verify_built_app"].assert_called_once()
        self.assertFalse(self.api["verify_built_app"].call_args.kwargs["after_ui"])

    def test_after_ui_requires_the_direct_retained_pre_ui_proofs(self):
        before = self.verify()[2]
        self.output = self.root / "build/after-verification"
        result = self.verify(after_ui=True, before_verification=before)[2]
        self.assertTrue(self.api["verify_built_app"].call_args.kwargs["after_ui"])
        self.assertEqual(result["pre_ui_custody"]["files"], before["proof_files"])

    def test_after_ui_without_pre_ui_result_is_refused_before_original_guard(self):
        with self.assertRaisesRegex(RuntimeError, "directly retained"):
            self.verify(after_ui=True)
        self.api["verify_built_app"].assert_not_called()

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


class PackagePolicyControls(unittest.TestCase):
    """Real original policy algorithm; synthetic files grant no SDK admission."""
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.api = dict(vars(load("hq-original-editor-distribution")))
        self.pins = {"swift-syntax": self.api["SYNTAX_APP"], "equatable": "597c2bb34af0c51331eb3b5e705f942d8ee20daa"}
        self.lock = self.root / "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        self.lock.parent.mkdir(parents=True)
        self.lock.write_text(json.dumps({"pins": [{"identity": name, "state": {"revision": revision}}
                                                for name, revision in self.pins.items()]}))
        subprocess.run(["git", "init", "-q"], cwd=self.root, check=True)
        subprocess.run(["git", "add", "."], cwd=self.root, check=True)
        subprocess.run(["git", "-c", "user.name=Portable Fixture", "-c", "user.email=fixture@example.invalid",
                        "commit", "-qm", "Synthetic package-policy fixture"], cwd=self.root, check=True)
        manifest = self.root / "build/SourcePackages/checkouts/swift-syntax/Package.swift"
        manifest.parent.mkdir(parents=True)
        manifest.write_text("// Synthetic fixture, never compiled or admitted\n")
        # The original revision-pair algorithm remains unchanged. Only its
        # external manifest inventory is a declared synthetic test oracle.
        self.api["SYNTAX_MANIFESTS"] = {self.api["SYNTAX_APP"]: {"sha256": driver.digest(manifest)}}
        self.macro = {"entry": {"fingerprint": self.pins["equatable"], "packageIdentity": "equatable",
                                "targetName": "EquatableMacros"},
                      "mode": "EXACT_PACKAGE_TARGET_REVISION_FINGERPRINT", "source_verified_clean": True,
                      "normal_xcode_fingerprint_validation": True, "existing_entries_preserved": True,
                      "global_validation_disabled": False, "unit_fixture_only": True}
        self.build = {"package_pins": self.pins, "compiler_macro_authorization": self.macro}
        self.fresh = {"shared_package_revisions": {**self.pins, "swift-syntax": self.api["SYNTAX_SDK"]},
                      "original_package_lock_sha256": "e" * 64}
        self.policy = {"identical_revisions": ["equatable"], "swift_syntax_requires_actual_runtime_absence": True,
            "reviewed_manifests": self.api["SYNTAX_MANIFESTS"], "original_sdk_lock_sha256": "e" * 64,
            "maktabah_lock_sha256": driver.digest(self.lock), "original_macro_authorization": self.macro,
            "producer_runtime_absence": {"unit_fixture_only": True}, "consumer_runtime_absence_required": True}
        self.raw = {"shared_package_policy": self.policy}

    def validate(self):
        return driver.validate_package_policy(self.root, self.build, self.raw, self.fresh, self.api)

    def test_real_original_reviewed_revision_pair_requires_runtime_absence(self):
        self.assertTrue(self.validate()["swift_syntax_requires_actual_runtime_absence"])

    def test_coherent_raw_build_policy_edit_cannot_disable_original_absence_branch(self):
        self.policy["swift_syntax_requires_actual_runtime_absence"] = False
        self.build["original_editor_distribution"] = copy.deepcopy(self.raw)
        with self.assertRaisesRegex(RuntimeError, "source-derived policy"):
            self.validate()

    def test_changed_operative_host_lock_cannot_claim_old_build_pins(self):
        self.lock.write_text(self.lock.read_text().replace(self.pins["equatable"], "e" * 40))
        with self.assertRaisesRegex(RuntimeError, "committed bytes"):
            self.validate()

    def test_actual_original_helper_rejects_other_shared_revision_drift(self):
        self.fresh["shared_package_revisions"]["equatable"] = "d" * 40
        with self.assertRaisesRegex(RuntimeError, "different revisions"):
            self.validate()

    def test_missing_or_changed_enrichment_cannot_be_self_attested(self):
        for key, value in (("consumer_runtime_absence_required", False),
                           ("original_sdk_lock_sha256", "a" * 64), ("maktabah_lock_sha256", "a" * 64),
                           ("reviewed_manifests", {}), ("producer_runtime_absence", None)):
            saved = self.policy[key]
            self.policy[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.validate()
            self.policy[key] = saved

    def test_macro_validation_cannot_be_disabled_in_matching_policy_and_build(self):
        self.macro["global_validation_disabled"] = True
        with self.assertRaisesRegex(RuntimeError, "macro authorization"):
            self.validate()


class CompleteTargetPlanControls(unittest.TestCase):
    """Synthetic receipt shapes exercise complete parity, not app acceptance."""
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.api = dict(vars(load("hq-original-editor-distribution")))
        self.project = self.root / "Maktabah.xcodeproj/project.pbxproj"
        self.project.parent.mkdir(parents=True)
        self.project.write_text("Synthetic generated project; no native build.\n")
        self.build = {"native_context": {"pre_original_editor_project_sha256": "b" * 64,
                                        "generated_project_sha256": driver.digest(self.project)}}
        self.raw = {"source_sha": "a" * 40, "distribution_root": "build/original-sdk",
                    "dynamic_frameworks": ["Original.framework"], "clang_import_context": {"original": True},
                    "host_clang_context": {"verified_host": True},
                    "shared_runtime": {"host_products": ["Original"], "producer_identity": {"sha": "a" * 40}},
                    "shared_pod_link_route": {"path": "Pods/original.debug.xcconfig", "before_sha256": "c" * 64,
                                              "after_sha256": "d" * 64}}
        self.plan = {"target": self.api["TARGET"], "bundle": self.api["BUNDLE"],
            **{key: self.raw[key] for key in ("source_sha", "distribution_root", "dynamic_frameworks",
                        "clang_import_context", "host_clang_context", "shared_runtime", "shared_pod_link_route")},
            "evidence": driver.SDK_EVIDENCE, "before_project_sha256": "b" * 64, "receipt_sha256": "f" * 64,
            "python": sys.executable, "configuration": "Debug", "platform": "iphonesimulator", "admission_schema": 3}
        self.configured = {"status": "APP_TARGET_ONLY_CONFIGURED", "target": self.api["TARGET"],
            "configuration": "Debug", "before_project_sha256": "b" * 64,
            "after_project_sha256": driver.digest(self.project), "all_other_objects_unchanged": True,
            "whole_project_inverse_exact": True, "shared_implementation_route": True,
            "generated_debug_pod_configuration": {**self.raw["shared_pod_link_route"],
                                                   "only_verified_shared_library_link_inputs_changed": True}}
        self.config_path = self.root / driver.SDK_EVIDENCE / "app-target-configuration.json"
        self.config_path.parent.mkdir(parents=True)
        self.config_path.write_text(json.dumps(self.configured))

    def validate(self):
        driver.validate_target_plan(self.root, self.build, self.raw, "f" * 64, self.plan, self.api)

    def test_exact_original_full_plan_is_bound_to_actual_generated_project(self):
        self.validate()

    def test_every_previously_ignored_plan_field_is_required_and_exact(self):
        for key in ("target", "bundle", "distribution_root", "dynamic_frameworks", "admission_schema",
                    "evidence", "python", "before_project_sha256", "clang_import_context",
                    "host_clang_context", "shared_runtime", "shared_pod_link_route"):
            saved = self.plan.pop(key)
            with self.subTest(missing=key), self.assertRaises(RuntimeError):
                self.validate()
            self.plan[key] = "COHERENT_CALLER_ASSERTION_IS_NOT_ORIGINAL_PROOF"
            with self.subTest(changed=key), self.assertRaises(RuntimeError):
                self.validate()
            self.plan[key] = saved

    def test_added_release_route_or_unknown_projection_fields_are_refused(self):
        self.plan["release_variants"] = {"release-device": "caller assertion"}
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_changed_actual_project_cannot_reuse_a_matching_json_pair(self):
        self.project.write_text("Changed actual project\n")
        with self.assertRaisesRegex(RuntimeError, "Actual original target configuration"):
            self.validate()

    def test_changed_generated_pod_receipt_is_refused(self):
        self.configured["generated_debug_pod_configuration"]["after_sha256"] = "f" * 64
        self.config_path.write_text(json.dumps(self.configured))
        with self.assertRaisesRegex(RuntimeError, "generated Pod configuration receipt"):
            self.validate()


class HostEnrichmentControls(unittest.TestCase):
    """Original Pod planner over synthetic generated files, never actual Pods."""
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.shared = dict(vars(load("original_editor_shared_runtime")))
        self.source = {"hanlin_files": 2, "pod_source_contracts": {
            name: {"unit_fixture_only": True} for name in self.shared["PODS"]}}
        self.path = self.root / self.shared["POD_XCCONFIG"]
        self.path.parent.mkdir(parents=True)
        before = 'OTHER_LDFLAGS = $(inherited)' + ''.join(' -l"' + name + '"' for name in self.shared["PODS"])
        before += ' -framework UIKit\nOTHER_CFLAGS = -DPORTABLE_FIXTURE\n'
        self.path.write_text(before)
        route = self.shared["plan_pod_link_route"](self.root, self.source)
        self.path.write_text(before.replace(route["before_line"], route["after_line"], 1))
        self.clang = {"unit_fixture_only": True, "original_export_modified": False}
        self.fresh = {"distribution_root": "build/synthetic-sdk", "clang_import_context": {"unit_fixture_only": True},
                      "hanlin_source": {"revision": "a" * 40}}
        self.build = {"hanlin_sdk_source": {"sha": "b" * 40}}
        self.raw = {"shared_host_sources": self.source, "host_clang_context": self.clang,
                    "shared_pod_link_route": route, "shared_hanlin_source_verified": {
                        "files": 2, "maktabah_revision": "b" * 40, "framework_revision": "a" * 40,
                        "comparison": "EXACT_COMPLETE_PACKAGE_SOURCES_RESOURCES_MANIFESTS_AND_OPERATIVE_LOCKS"}}
        self.shared["verify_host_sources"] = Mock(return_value=self.source)
        self.shared["project_clang_context"] = Mock(return_value=self.clang)
        self.output = self.root / "build/validation"
        self.output.mkdir(parents=True)

    def validate(self):
        with patch.object(driver, "validate_package_policy"), patch.object(driver, "module", return_value=self.shared):
            driver.validate_host_enrichment(self.root, self.build, self.raw, self.fresh, {}, self.output)

    def test_real_original_inverse_planner_preserves_live_projected_file_bytes(self):
        before = self.path.read_bytes()
        self.validate()
        self.assertEqual(self.path.read_bytes(), before)
        self.assertEqual(list(self.output.iterdir()), [])
        self.shared["verify_host_sources"].assert_called_once_with(self.root, self.fresh, self.build)
        self.shared["project_clang_context"].assert_called_once_with(
            self.root, self.root / self.fresh["distribution_root"], self.fresh["clang_import_context"])

    def test_self_asserted_host_or_clang_enrichment_is_refused(self):
        for key in ("shared_host_sources", "host_clang_context", "shared_hanlin_source_verified"):
            saved = self.raw[key]
            self.raw[key] = {"self_attested": True}
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.validate()
            self.raw[key] = saved

    def test_changed_actual_projected_configuration_is_refused(self):
        self.path.write_text(self.path.read_text() + "UNREVIEWED_FLAG = true\n")
        with self.assertRaisesRegex(RuntimeError, "projected Debug Pod configuration"):
            self.validate()

    def test_missing_original_shared_link_contract_is_refused(self):
        self.raw["shared_pod_link_route"]["shared_pod_libraries"] = []
        with self.assertRaisesRegex(RuntimeError, "shared Pod route differs"):
            self.validate()

    def test_wrong_inverse_cannot_be_recreated_by_modifying_actual_pods(self):
        before = self.path.read_bytes()
        self.raw["shared_pod_link_route"]["before_line"] += "UNREVIEWED\n"
        with self.assertRaisesRegex(RuntimeError, "preimage differs"):
            self.validate()
        self.assertEqual(self.path.read_bytes(), before)


class PreUIProofCustodyControls(unittest.TestCase):
    """Real original after-UI file/digest boundary over labelled synthetic images."""
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.shared = load("original_editor_shared_runtime")
        self.app = self.root / driver.APP
        self.app.mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": "Maktabah"}))
        (self.app / "Maktabah").write_bytes(b"SYNTHETIC PORTABLE FIXTURE; NOT MACH-O; NEVER EXECUTED")
        self.admitted = {"schema": 3, "shared_package_policy": {"swift_syntax_requires_actual_runtime_absence": True},
                         "shared_runtime": {"ownership": {"producer": {"unit_fixture_only": True}}},
                         "consumer_runtime_absence": {"old_build_fixture": True}}
        self.source = self.root / "build/before"
        self.output = self.root / "build/after"
        self.source.mkdir(parents=True)
        self.output.mkdir(parents=True)
        self.owner = {"status": "PASS_SINGLE_SHARED_APP_IMPLEMENTATIONS", "producer": {"unit_fixture_only": True},
            "image_sha256": {self.app.name: driver.digest(self.app / "Maktabah")}, "unit_fixture_only": True}
        (self.source / "shared-app-ownership.json").write_text(json.dumps(self.owner))
        (self.source / "app-embedding.json").write_text('{"unit_fixture_only": true}')
        (self.output / "app-embedding.json").write_bytes((self.source / "app-embedding.json").read_bytes())
        (self.source / "built-app-distribution-verification.json").write_text(json.dumps({
            "status": "EXACT_ORIGINAL_DISTRIBUTION_EMBEDDED", "unit_fixture_only": True}))
        self.absence = {"status": "EXACT_REVIEWED_BUILD_TOOL_PAIR_WITH_ACTUAL_RUNTIME_ABSENCE",
                       "sdk": {"unit_fixture_only": True}, "app": {"evidence": "build/before/original-symbol-logs"}}
        (self.source / "swift-syntax-runtime-absence.json").write_text(json.dumps(self.absence))
        self.binding = {"build_receipt_sha256": "a" * 64, "admission_sha256": "b" * 64,
                        "unit_fixture_only": True}
        self.context = {"checkout_sha": "c" * 40, "unit_fixture_only": True}
        self.before = {"schema": driver.SCHEMA, "status": "ORIGINAL_SINGLE_DEBUG_SDK_AND_APP_VERIFIED",
            "after_ui": False, "binding": self.binding, "context": self.context,
            "verification_evidence": self.source.relative_to(self.root).as_posix(),
            "proof_files": {name: driver.proof_file(self.root, self.source / name)
                            for name in driver.proof_names(self.admitted)}}
        (self.source / "RESULT.json").write_text(json.dumps(self.before))

    def retain(self):
        return driver.retain_pre_ui_proofs(self.root, self.before, self.output,
                                           self.binding, self.context, self.admitted)

    def original_after_guard(self):
        # Disable only the separate current-framework contract for this tiny
        # fixture. The original proof-file read, producer and actual image hashes
        # below are all real; no command, simulator, signature or app is invoked.
        with patch.object(self.shared.current_ownership, "app_contract", return_value=None):
            return self.shared.verify_app_ownership(self.root, self.admitted, self.app, self.output,
                Mock(side_effect=AssertionError("No native commands in this portable fixture")), after_ui=True)

    def test_exact_custody_reaches_real_original_after_ui_proof_file_read(self):
        custody = self.retain()
        result = self.original_after_guard()
        self.assertEqual(custody["files"], self.before["proof_files"])
        self.assertFalse(result["native_symbol_commands_replayed"])
        self.assertEqual(result["source_receipt_sha256"], driver.digest(self.source / "shared-app-ownership.json"))
        self.assertNotIn("consumer_runtime_absence", self.admitted)
        self.assertEqual((self.output / "swift-syntax-runtime-absence.json").read_bytes(),
                         (self.source / "swift-syntax-runtime-absence.json").read_bytes())
        self.assertEqual(driver.read(self.output / "swift-syntax-runtime-absence.json")["app"]["evidence"],
                         "build/before/original-symbol-logs")

    def test_real_original_guard_still_refuses_missing_copied_ownership_file(self):
        self.retain()
        (self.output / "shared-app-ownership.json").unlink()
        with self.assertRaises(FileNotFoundError):
            self.original_after_guard()

    def test_real_original_guard_still_refuses_changed_actual_image(self):
        self.retain()
        (self.app / "Maktabah").write_bytes(b"CHANGED SYNTHETIC IMAGE")
        with self.assertRaisesRegex(RuntimeError, "image closure changed"):
            self.original_after_guard()

    def test_real_original_guard_still_refuses_changed_copied_producer(self):
        self.retain()
        self.owner["producer"] = {"different": True}
        (self.output / "shared-app-ownership.json").write_text(json.dumps(self.owner))
        with self.assertRaisesRegex(RuntimeError, "image closure changed"):
            self.original_after_guard()

    def test_changed_pre_ui_ownership_or_absence_bytes_are_refused_before_reuse(self):
        for name in ("shared-app-ownership.json", "swift-syntax-runtime-absence.json"):
            path = self.source / name
            saved = path.read_bytes()
            path.write_bytes(saved + b" ")
            with self.subTest(name=name), self.assertRaisesRegex(RuntimeError, "proof bytes changed"):
                self.retain()
            path.write_bytes(saved)
            # A later failure may already have retained the first exact proof.
            for copied in self.output.iterdir():
                if copied.name != "app-embedding.json":
                    copied.unlink()

    def test_missing_pre_ui_proof_is_refused(self):
        (self.source / "shared-app-ownership.json").unlink()
        with self.assertRaises(FileNotFoundError):
            self.retain()

    def test_wrong_build_or_source_cannot_borrow_the_previous_result(self):
        with self.assertRaisesRegex(RuntimeError, "directly retained"):
            driver.retain_pre_ui_proofs(self.root, self.before, self.output,
                {**self.binding, "build_receipt_sha256": "d" * 64}, self.context, self.admitted)
        with self.assertRaisesRegex(RuntimeError, "directly retained"):
            driver.retain_pre_ui_proofs(self.root, self.before, self.output,
                self.binding, {**self.context, "checkout_sha": "e" * 40}, self.admitted)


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


class HostedBudgetControls(unittest.TestCase):
    """Execute the original dispatch until projection; no native call occurs."""
    def observe_budget(self, admission):
        hosted = load("runtime27-hosted-source-inputs")
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            products = root / driver.PRODUCTS
            app = root / driver.APP
            app.mkdir(parents=True)
            (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": "Maktabah"}))
            (app / "Maktabah").write_bytes(b"SYNTHETIC; NOT EXECUTED")
            (products / "Maktabah-iOS_iphonesimulator27.0-arm64.xctestrun").write_bytes(b"SYNTHETIC; NOT RUN")
            project = root / "Maktabah.xcodeproj/project.pbxproj"
            project.parent.mkdir(parents=True)
            project.write_text("SYNTHETIC; NOT BUILT")
            path = root / driver.BUILD_RESULT
            path.parent.mkdir(parents=True)
            path.write_text(json.dumps({"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "checkout_sha": "a" * 40,
                                       "original_editor_routes": {"path": "original-routes", "sha256": "b" * 64}}))
            context = {"checkout_sha": "a" * 40}
            instance = hosted.Producer.__new__(hosted.Producer)
            instance.debug_admission = admission
            instance.report = {}
            instance.app_entitlements = Mock(return_value={"unit_fixture_only": True})
            observed = []
            def no_native(command, label, timeout, **kwargs):
                observed.append((command, label, timeout))
                if label == "prepare-original-hosted-imports":
                    raise LookupError("STOP_BEFORE_PROJECTION_OR_NATIVE")
                self.assertEqual(label, "verify-original-app-signature")
                return ""
            instance.run = no_native
            debug_api = {"debug_context": Mock(return_value=context),
                         "verify_debug_sdk": Mock(return_value=({}, {}, {"unit_fixture_only": True}))}
            route_api = {"verify": Mock(return_value={"unit_fixture_only": True})}
            def module(name):
                self.assertIn(name, {"runtime27-debug-consumer.py", "original_editor_sdk_routes.py"})
                return debug_api if name == "runtime27-debug-consumer.py" else route_api
            with patch.multiple(hosted, ROOT=root, OUT=root / "build/hosted", PRODUCTS=products, APP=app), \
                    patch.object(hosted, "module", side_effect=module), \
                    patch.object(hosted, "original_pack"), patch.object(hosted, "immutable_app_inputs", return_value={}), \
                    patch.object(hosted.handoff, "context", return_value=context):
                with self.assertRaisesRegex(LookupError, "STOP_BEFORE"):
                    instance.execute()
            return observed[-1]

    def test_explicit_debug_allows_reviewed_bounded_relay_and_original_validation(self):
        command, label, timeout = self.observe_budget("Scripts/CI/pin.json")
        self.assertEqual(timeout, 900)
        self.assertEqual(command[-2:], ["--debug-admission", "Scripts/CI/pin.json"])

    def test_default_full_three_projection_retains_exact_original_180_seconds(self):
        command, label, timeout = self.observe_budget(None)
        self.assertEqual(timeout, 180)
        self.assertEqual(command[-4:], ["--routes", "original-routes", "--routes-sha256", "b" * 64])


class OriginalDebugInputFixture:
    """Small real Git/files/plists; platform/source admission is an explicit double.

    No Apple binary, SDK admission, authenticated job or compiler result is
    represented by these synthetic receipts. Original privacy/Clang/plist,
    target-plan, file inventory and capture functions execute without copies.
    """
    def __init__(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="original-debug-input-control-")
        self.root = Path(self.temporary.name).resolve()
        self.config = debug_config()
        self.admission = "Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json"
        self.modules = {name: vars(load(name.removesuffix(".py"))) for name in (
            "retain-runtime27-release-evidence.py", "original_editor_shared_runtime.py",
            "original_editor_host_clang_context.py", "original_editor_mac_projection.py",
            "otzaria-miniapps-native.py", "hq-original-editor-distribution.py")}
        self.retained = self.modules["retain-runtime27-release-evidence.py"]
        self.shared = self.modules["original_editor_shared_runtime.py"]
        for name in ("retain-current-miniapps-evidence.py", "hq-stage2-focused-apple.py"):
            self.write("Scripts/CI/" + name, (CI / name).read_bytes())
        self.write(self.admission, self.config)
        self.before_privacy = {"NSPrivacyTracking": False, "NSPrivacyAccessedAPITypes": []}
        self.write("Source/PrivacyInfo.xcprivacy", plistlib.dumps(self.before_privacy))
        for name in ("Vendor/source.txt", "Maktabah-iOSUITests/source.swift", "Maktabah-iOSNativeTests/source.swift"):
            self.write(name, b"Portable fixture only.\n")
        self.write("Maktabah.xcodeproj/project.pbxproj", b"Canonical fixture project.\n")
        self.write("Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved", {"pins": []})
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        subprocess.run(["git", "-C", str(self.root), "add", "."], check=True)
        subprocess.run(["git", "-C", str(self.root), "-c", "user.name=Original input control",
                        "-c", "user.email=control@example.invalid", "commit", "-qm", "Synthetic input boundary"], check=True)
        self.head = self.git("rev-parse", "HEAD")
        self.trees = {name: self.git("rev-parse", "HEAD:" + name) for name in
                      ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests")}
        self.hosted = {"execution_origin": "AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD",
                       "source_sha": self.head, "run_id": 77, "run_attempt": 1, "job_id": 201,
                       "runtime27_mode": "debug-build", "stage": "build", "job": "runtime27-debug-build",
                       "workflow_path": ".github/workflows/sefaria-embedded-validation.yml",
                       "event": "workflow_dispatch", "head_branch": "control",
                       "execution_inputs": {self.admission: {"sha256": self.sha(self.admission)}},
                       "fixture_not_authenticated": True}
        self.context = {"schema": driver.SCHEMA, "execution_origin": self.hosted["execution_origin"],
                        "github_actions": self.hosted, "checkout_sha": self.head, "configuration": "Debug",
                        "platform": "iphonesimulator", "xcode": "Synthetic observed Xcode", "swift": "Synthetic observed Swift",
                        "sdk": "27.0", "source": {"checkout_sha": self.head, "application_source_sha": self.head,
                            "application_trees": {name: value for name, value in self.trees.items()
                                                  if name != "Maktabah-iOSNativeTests"}}, **driver.NO_CREDIT}
        self.write("Podfile.lock", b"Original installed lock fixture.\n")
        self.write("Pods/Manifest.lock", (self.root / "Podfile.lock").read_bytes())
        self.write("Maktabah.xcworkspace/contents.xcworkspacedata", b"<Workspace/>\n")
        self.write("Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved", {"pins": []})
        preproject = self.write("build/hq-stage2/generated-Maktabah-project.pbxproj", b"Original generated Pods project.\n")
        self.write("Maktabah.xcodeproj/project.pbxproj", b"Original final SDK projection fixture.\n")
        self.write(driver.SDK_EVIDENCE + "/generated-Maktabah-project.pbxproj",
                   (self.root / "Maktabah.xcodeproj/project.pbxproj").read_bytes())
        self.write("build/hq-stage2/resolved-Podfile.lock", (self.root / "Podfile.lock").read_bytes())
        self.write("build/hq-stage2/generated-pods-project.diff", b"Original diagnostic fixture.\n")
        source_proof = {"pod_source_contracts": {"fixture": "Only the original planner is exercised"}}
        before = 'OTHER_LDFLAGS = $(inherited)' + ''.join(' -l"' + pod + '"' for pod in self.shared["PODS"]) + ' -lc++\n'
        self.write(self.shared["POD_XCCONFIG"], before.encode())
        route = self.shared["plan_pod_link_route"](self.root, source_proof, configuration="Debug")
        self.write(self.shared["POD_XCCONFIG"], before.replace(route["before_line"], route["after_line"], 1).encode())
        self.clang = {"module_maps": [], "header_search_paths": [], "producer_identity": {"fixture_only": True}}
        distribution = "build/fixture-original-sdk"
        for module_name, (pod, suffix) in self.shared["CLANG_PODS"].items():
            directory = "Clang/Packages/" + suffix
            map_name = directory + "/module.modulemap"
            map_body = 'module ' + module_name + ' {\n' + ('  exclude header "FBLPromisePrivate.h"\n' if module_name == "FBLPromises" else '') + '}\n'
            self.write(distribution + "/" + map_name, map_body.encode())
            self.write("Pods/Headers/Public/" + pod + "/module.modulemap", ('module ' + module_name + ' {}\n').encode())
            header = "pb.h" if module_name == "nanopb" else module_name + ".h"
            body = ("/* Original declaration fixture: " + module_name + " */\n").encode()
            target = self.write("Pods/" + pod + "/include/" + header, body)
            alias = self.root / "Pods/Headers/Public" / pod / header
            alias.symlink_to(os.path.relpath(target, alias.parent))
            if module_name == "nanopb":
                self.write(distribution + "/" + directory + "/pb.h", b'#include "nanopb/pb.h"\n')
                self.write(distribution + "/" + directory + "/nanopb/pb.h", body)
            else:
                self.write(distribution + "/" + directory + "/" + header, body)
            if module_name == "FBLPromises":
                private = self.write("Pods/PromisesObjC/private/FBLPromisePrivate.h", b"/* Original excluded declaration */\n")
                alias = self.root / "Pods/Headers/Private/PromisesObjC/FBLPromisePrivate.h"
                alias.parent.mkdir(parents=True)
                alias.symlink_to(os.path.relpath(private, alias.parent))
                self.write(distribution + "/" + directory + "/FBLPromisePrivate.h", private.read_bytes())
            self.clang["module_maps"].append(map_name)
            self.clang["header_search_paths"].append(directory)
        native = {"pod_lock_sha256": self.sha("Podfile.lock"),
                  "workspace_sha256": self.sha("Maktabah.xcworkspace/contents.xcworkspacedata"),
                  "pre_original_editor_project_sha256": driver.digest(preproject),
                  "generated_project_sha256": self.sha("Maktabah.xcodeproj/project.pbxproj")}
        targets = []
        for target in ("Maktabah-iOS", "Maktabah-iOSNativeTests", "OriginalSystemHost"):
            name = "Pods/Target Support Files/Pods-" + target + "/ExpoModulesProvider.swift"
            self.write(name, b"// Original generated fixture provider\n")
            retained_name = "build/hq-stage2/" + ("ExpoModulesProvider.swift" if target == "Maktabah-iOS" else "ExpoModulesProvider-" + target + ".swift")
            self.write(retained_name, (self.root / name).read_bytes())
            targets.append({"target": target, "path": name, "sha256": self.sha(name), "retained_path": retained_name})
        expo = {"status": "EXACT_ORIGINAL_EXPO_PROVIDER_TARGET_MEMBERSHIP",
                "project_sha256": native["pre_original_editor_project_sha256"], "targets": targets}
        membership = self.write("build/hq-stage2/generated-expo-provider-membership.json", expo)
        native["expo_provider_membership"] = {"path": str(membership), "sha256": driver.digest(membership)}
        native["generated_expo_providers"] = [{key: row[key] for key in ("path", "sha256")} for row in targets]
        self.raw = {"schema": 3, "admission_path": self.admission, "admission_sha256": self.sha(self.admission),
                    "source_sha": self.config["source_sha"], "hosted_producer": {driver.debug_job.FIELD: SCOPE},
                    "distribution_root": distribution, "dynamic_frameworks": [], "clang_import_context": self.clang,
                    "host_clang_context": self.shared["project_clang_context"](self.root, self.root / distribution, self.clang),
                    "shared_runtime": {"host_products": [], "producer_identity": {"fixture_only": True},
                                       "ownership": {"producer": {"fixture_only": True}}},
                    "shared_package_policy": {"swift_syntax_requires_actual_runtime_absence": False},
                    "shared_host_sources": source_proof, "shared_pod_link_route": route}
        self.write(driver.SDK_EVIDENCE + "/distribution-admission.json", self.raw)
        self.build = {"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "checkout_sha": self.head,
                      "canonical_project_sha256": hashlib.sha256(
                          subprocess.check_output(["git", "-C", str(self.root), "show", "HEAD:Maktabah.xcodeproj/project.pbxproj"])).hexdigest(),
                      "application_source_sha": self.head, "application_trees": {name: self.trees[name] for name in
                          ("Source", "Vendor", "Maktabah.xcodeproj")}, "original_editor_distribution": self.raw,
                      "xcode": self.context["xcode"], "swift": self.context["swift"], "sdk_version": "27.0",
                      "simulator_embedded_data_profile": "miniTest10", "native_context": native,
                      "artifact_inputs": {"fixture_only": True}, "compiler_macro_authorization": {"fixture_only": True}}
        self.set_privacy(addition=True)
        api = self.modules["hq-original-editor-distribution.py"]
        self.plan = {"target": api["TARGET"], "bundle": api["BUNDLE"], "distribution_root": distribution,
                     "dynamic_frameworks": [], "source_sha": self.raw["source_sha"], "evidence": driver.SDK_EVIDENCE,
                     "before_project_sha256": native["pre_original_editor_project_sha256"],
                     "receipt_sha256": self.sha(driver.SDK_EVIDENCE + "/distribution-admission.json"),
                     "python": sys.executable, "configuration": "Debug", "platform": "iphonesimulator", "admission_schema": 3,
                     "clang_import_context": self.clang, "host_clang_context": self.raw["host_clang_context"],
                     "shared_runtime": {key: self.raw["shared_runtime"][key] for key in ("host_products", "producer_identity")},
                     "shared_pod_link_route": route}
        self.write(driver.SDK_EVIDENCE + "/app-target-plan.json", self.plan)
        self.write(driver.SDK_EVIDENCE + "/app-target-configuration.json", {
            "status": "APP_TARGET_ONLY_CONFIGURED", "target": api["TARGET"], "configuration": "Debug",
            "before_project_sha256": native["pre_original_editor_project_sha256"],
            "after_project_sha256": native["generated_project_sha256"], "all_other_objects_unchanged": True,
            "whole_project_inverse_exact": True, "shared_implementation_route": True,
            "generated_debug_pod_configuration": {**{key: route[key] for key in ("path", "before_sha256", "after_sha256")},
                "only_verified_shared_library_link_inputs_changed": True}})
        self.write("build/hq-stage2/actual-source-inputs.json", {"portable_fixture_not_source_qualification": True})
        self.products = self.root / driver.PRODUCTS
        for bundle in ("Maktabah.app", "Maktabah-iOSUITests-Runner.app"):
            self.write(driver.PRODUCTS + "/Debug-iphonesimulator/" + bundle + "/Info.plist", plistlib.dumps({"CFBundleExecutable": "Fixture"}))
            self.write(driver.PRODUCTS + "/Debug-iphonesimulator/" + bundle + "/Fixture", b"Not an Apple executable.\n")
        self.write(driver.PRODUCTS + "/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app/PlugIns/Maktabah-iOSUITests.xctest/Fixture", b"No native test.\n")
        self.write(driver.PRODUCTS + "/Debug-iphonesimulator/Auxiliary.framework/Auxiliary", b"Original reference fixture.\n")
        self.write(driver.PRODUCTS + "/Debug-iphonesimulator/Shared.framework/Shared", b"Original shared alias fixture.\n")
        alias = self.root / driver.APP / "Frameworks/Shared.framework"
        alias.parent.mkdir()
        alias.symlink_to("../../Shared.framework")
        self.run_document = {"__xctestrun_metadata__": {"FormatVersion": 1}, "Maktabah-iOSUITests": {
            "IsUITestBundle": True, "IsXCTRunnerHostedTestBundle": True,
            "TestHostPath": "__TESTROOT__/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app",
            "TestBundlePath": "__TESTHOST__/PlugIns/Maktabah-iOSUITests.xctest",
            "UITargetAppPath": "__TESTROOT__/Debug-iphonesimulator/Maktabah.app",
            "DependentProductPaths": ["__TESTROOT__/Debug-iphonesimulator/Auxiliary.framework",
                                      "__PLATFORMS__/iPhoneSimulator.platform/Developer/Library/Frameworks/XCTest.framework"]}}
        self.run_name = driver.PRODUCTS + "/Maktabah-iOS_iphonesimulator27.0-arm64.xctestrun"
        self.write(self.run_name, plistlib.dumps(self.run_document))
        self.libraries = {}
        for pod in self.shared["PODS"]:
            name = driver.PRODUCTS + "/Debug-iphonesimulator/" + pod + "/lib" + pod + ".a"
            self.write(name, ("Synthetic archive body; no Mach-O/nm claim: " + pod + "\n").encode())
            self.libraries[pod] = {"path": name, "sha256": self.sha(name)}
        self.ownership = {"status": "PASS_SINGLE_SHARED_APP_IMPLEMENTATIONS",
                          "producer": self.raw["shared_runtime"]["ownership"]["producer"],
                          "host_library_proofs": copy.deepcopy(self.libraries), "fixture_only": True}
        proof_root = "build/artifacts/runtime27-debug-consumer/build/sdk-after"
        embedding = {"target": str(self.root / driver.APP), "status": "EXACT_PRODUCTS_PRESENT",
                     "overwritten_products": 0, "codesign_on_copy": False,
                     "remove_headers_on_copy": False, "products": [], "fixture_only": True}
        self.write(driver.SDK_EVIDENCE + "/app-embedding.json", embedding)
        self.write(proof_root + "/app-embedding.json", embedding)
        self.write(proof_root + "/shared-app-ownership.json", self.ownership)
        self.write(proof_root + "/built-app-distribution-verification.json",
                   {"status": "EXACT_ORIGINAL_DISTRIBUTION_EMBEDDED", "fixture_only": True})
        self.verification = {"schema": driver.SCHEMA, "status": "ORIGINAL_SINGLE_DEBUG_SDK_AND_APP_VERIFIED",
                             "context": self.context, "after_ui": False,
                             "binding": {"path": driver.SDK_EVIDENCE + "/distribution-admission.json",
                                 "sha256": self.sha(driver.SDK_EVIDENCE + "/distribution-admission.json"),
                                 "evidence": driver.SDK_EVIDENCE, "admission_path": self.admission,
                                 "admission_sha256": self.sha(self.admission), "scope": driver.SCHEMA,
                                 "build_receipt_sha256": self.sha(driver.BUILD_RESULT), **driver.NO_CREDIT},
                             "verification_evidence": "build/artifacts/runtime27-debug-consumer/build/sdk-after",
                             "proof_files": {name: driver.proof_file(self.root, self.root / proof_root / name)
                                             for name in driver.proof_names(self.raw)},
                             "fixture_not_sdk_verification": True, **driver.NO_CREDIT}
        self.write(self.verification["verification_evidence"] + "/RESULT.json", self.verification)
        self.report = {"schema": driver.SCHEMA, "status": "FAIL", "operation": "build", "native_cases_executed": 0,
                       "context_before": copy.deepcopy(self.context), "context_after": self.context,
                       "sdk_after": self.verification, "products_after": driver.product_fingerprint(self.root), **driver.NO_CREDIT}
        self.transport = self.retained["load_transport"](self.root)

    def write(self, name, value):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(value if isinstance(value, bytes) else (json.dumps(value, sort_keys=True) + "\n").encode())
        return path

    def sha(self, name):
        return driver.digest(self.root / name)

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args], text=True).strip()

    def set_privacy(self, *, addition):
        generated = copy.deepcopy(self.before_privacy)
        added = []
        if addition:
            category, reason = "NSPrivacyAccessedAPICategoryDiskSpace", "E174.1"
            generated["NSPrivacyAccessedAPITypes"] = [{"NSPrivacyAccessedAPIType": category,
                                                       "NSPrivacyAccessedAPITypeReasons": [reason]}]
            name, retained = "Pods/OriginalDependency/PrivacyInfo.xcprivacy", "privacy-dependency-inputs/OriginalDependency.xcprivacy"
            self.write(name, plistlib.dumps(generated))
            self.write("build/hq-stage2/" + retained, (self.root / name).read_bytes())
            added = [{"category": category, "reason": reason,
                      "dependency_inputs": [{"path": name, "artifact_path": retained, "sha256": self.sha(name)}]}]
        self.write("Source/PrivacyInfo.xcprivacy", plistlib.dumps(generated))
        self.write("build/hq-stage2/privacy-original.xcprivacy", plistlib.dumps(self.before_privacy))
        self.write("build/hq-stage2/privacy-generated.xcprivacy", plistlib.dumps(generated))
        self.write("build/hq-stage2/generated-privacy.diff", b"Original generated privacy diagnostic fixture.\n")
        self.build["generated_configuration"] = [{"path": "Source/PrivacyInfo.xcprivacy",
            "origin": "Original React Native CocoaPods privacy aggregation",
            "original_git_blob": self.git("rev-parse", "HEAD:Source/PrivacyInfo.xcprivacy"),
            "original_sha256": self.sha("build/hq-stage2/privacy-original.xcprivacy"),
            "compiled_sha256": self.sha("Source/PrivacyInfo.xcprivacy"),
            "all_other_declarations_unchanged": True, "all_original_reasons_retained": True, "added_reasons": added}]
        self.write(driver.BUILD_RESULT, self.build)

    @contextlib.contextmanager
    def boundaries(self):
        with patch.object(driver, "module", side_effect=lambda root, name: self.modules[name]), \
                patch.object(driver, "source_context", return_value=copy.deepcopy(self.context["source"])), \
                patch.object(driver, "selected_debug", return_value=self.config):
            yield

    def selection(self):
        with self.boundaries():
            return driver.original_debug_input_selection(self.root, self.build, self.raw, self.report["products_after"],
                                                         sdk_verification=self.verification)

    def snapshot(self):
        with self.boundaries():
            return driver.original_debug_input_snapshot(self.root, self.admission, self.context, self.report)

    def capture(self):
        with self.boundaries():
            proof = driver.capture_original_debug_inputs(self.root, self.admission, self.context, self.report)
        self.report.update(status="ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS", original_debug_input_capture=proof)
        self.write("build/artifacts/runtime27-debug-consumer/build/RESULT.json", self.report)
        return proof


class OriginalDebugInputCaptureControls(unittest.TestCase):
    def setUp(self):
        self.fixture = OriginalDebugInputFixture()
        self.addCleanup(self.fixture.temporary.cleanup)
        self.root = self.fixture.root

    def test_actual_original_boundaries_capture_complete_bodies_without_acceptance(self):
        f = self.fixture
        f.capture()
        with f.boundaries():
            value = driver.validate_original_debug_input_capture(self.root, f.hosted, f.report)
        snapshot = value["snapshot"]
        members = snapshot["members"]
        self.assertEqual(snapshot["application_test_trees"], f.trees)
        self.assertEqual(set(snapshot["original_host_library_inputs"]["libraries"]), set(f.shared["PODS"]))
        for pod, row in snapshot["original_host_library_inputs"]["libraries"].items():
            self.assertEqual(row["path"], f.libraries[pod]["path"])
            self.assertEqual(row["sha256"], f.sha(row["path"]))
            self.assertEqual(members[row["path"]]["sha256"], row["sha256"])
        self.assertEqual(snapshot["privacy"]["added_reason_count"], 1)
        self.assertEqual(set(snapshot["original_host_module_inventory"]), set(f.shared["CLANG_PODS"]))
        for name in ("Pods/OriginalDependency/PrivacyInfo.xcprivacy", "build/hq-stage2/privacy-dependency-inputs/OriginalDependency.xcprivacy",
                     "Pods/PromisesObjC/private/FBLPromisePrivate.h", "Pods/nanopb/include/pb.h",
                     driver.PRODUCTS + "/Debug-iphonesimulator/Auxiliary.framework/Auxiliary",
                     driver.PRODUCTS + "/Debug-iphonesimulator/Shared.framework/Shared"):
            self.assertEqual(members[name]["sha256"], f.sha(name))
        self.assertEqual(members["Pods/Headers/Public/nanopb/pb.h"]["kind"], "symlink")
        self.assertEqual(snapshot["python"]["invocation"], sys.executable)
        self.assertEqual(snapshot["python"]["sha256"], driver.digest(Path(sys.executable).resolve()))
        self.assertEqual(snapshot["effective_preparation"]["source"]["sha256"], f.sha(driver.BUILD_RESULT))
        self.assertNotIn("native_context", snapshot["effective_preparation"])
        for key in ("native_acceptance", "import_admission", *driver.NO_CREDIT):
            self.assertIs(value[key], False)

    def test_zero_privacy_reasons_still_require_original_preparation_receipt(self):
        f = self.fixture
        f.set_privacy(addition=False)
        self.assertEqual(f.selection()["privacy"]["added_reason_count"], 0)
        f.build["generated_configuration"] = []
        with self.assertRaisesRegex(RuntimeError, "one exact privacy"):
            f.selection()

    def test_changed_or_missing_dependency_body_cannot_be_substituted(self):
        f = self.fixture
        path = self.root / "Pods/OriginalDependency/PrivacyInfo.xcprivacy"
        original = path.read_bytes()
        path.write_bytes(b"A different contribution")
        with self.assertRaises(RuntimeError):
            f.selection()
        path.write_bytes(original)
        (self.root / "build/hq-stage2/privacy-dependency-inputs/OriginalDependency.xcprivacy").unlink()
        with self.assertRaises(RuntimeError):
            f.selection()

    def test_installed_locks_project_and_original_link_inverse_refuse_drift(self):
        f = self.fixture
        names = ("Pods/Manifest.lock", "Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved",
                 "Maktabah.xcworkspace/contents.xcworkspacedata", f.shared["POD_XCCONFIG"],
                 "build/hq-stage2/generated-Maktabah-project.pbxproj")
        for name in names:
            path = self.root / name
            before = path.read_bytes()
            path.write_bytes(before + b"changed\n")
            with self.subTest(name=name), self.assertRaises(RuntimeError):
                f.selection()
            path.write_bytes(before)
        f.raw["shared_pod_link_route"]["before_sha256"] = "f" * 64
        with self.assertRaisesRegex(RuntimeError, "preimage changed"):
            f.selection()

    def test_original_private_header_forwarder_and_expo_witnesses_refuse_drift(self):
        f = self.fixture
        for name in ("Pods/PromisesObjC/private/FBLPromisePrivate.h", "Pods/nanopb/include/pb.h",
                     "Pods/Headers/Public/FirebaseCore/module.modulemap",
                     "build/hq-stage2/ExpoModulesProvider-OriginalSystemHost.swift"):
            path = self.root / name
            before = path.read_bytes()
            path.write_bytes(before + b"changed\n")
            with self.subTest(name=name), self.assertRaises(RuntimeError):
                f.selection()
            path.write_bytes(before)

    def test_unsafe_aliases_are_refused_before_disallowed_body_read(self):
        f = self.fixture
        original = (self.root / "Podfile.lock").read_bytes()
        outside = self.root.parent / (self.root.name + "-outside")
        outside.write_bytes(b"Must never be read")
        self.addCleanup(lambda: outside.unlink(missing_ok=True))
        path = self.root / "Podfile.lock"
        path.unlink()
        path.symlink_to(outside)
        actual_read = Path.read_bytes
        def no_external_read(item):
            if item == outside:
                self.fail("Disallowed body was read")
            return actual_read(item)
        with patch.object(Path, "read_bytes", no_external_read), self.assertRaises(RuntimeError):
            f.selection()
        path.unlink()
        path.write_bytes(original)
        for name, target in (("escape.h", "../" + outside.name), ("credential.h", ".git/config"),
                             ("absent.h", "missing.h"), ("cycle.h", "cycle2.h")):
            alias = self.root / name
            alias.symlink_to(target)
            if name == "cycle.h":
                (self.root / "cycle2.h").symlink_to("cycle.h")
            with self.subTest(name=name), self.assertRaises((RuntimeError, ValueError)):
                driver.original_input_path_specs(self.root, f.transport, [name])

    def test_original_product_collector_keeps_alias_and_auxiliary_and_refuses_foreign_placeholder(self):
        f = self.fixture
        value = f.selection()
        self.assertIn(driver.PRODUCTS + "/Debug-iphonesimulator/Shared.framework", value["product_roots"])
        self.assertIn("Debug-iphonesimulator/Auxiliary.framework", value["original_test_product_references"])
        self.assertEqual(len(value["xcode_platform_provided_references"]), 1)
        original = copy.deepcopy(f.run_document)
        for reference in ("__UNREVIEWED__/Auxiliary.framework", str(self.root / "outside-products")):
            f.run_document["Maktabah-iOSUITests"]["DependentProductPaths"] = [reference]
            f.write(f.run_name, plistlib.dumps(f.run_document))
            f.report["products_after"] = driver.product_fingerprint(self.root)
            with self.subTest(reference=reference), self.assertRaises((RuntimeError, FileNotFoundError)):
                f.selection()
        f.run_document = original

    def test_source_job_failure_and_actual_plan_python_cannot_be_rebound(self):
        f = self.fixture
        for mutation in ("failed-build", "foreign-job", "plan-python", "changed-source"):
            build, report, plan = copy.deepcopy(f.build), copy.deepcopy(f.report), copy.deepcopy(f.plan)
            if mutation == "failed-build":
                f.build["status"] = "FAIL"
                f.write(driver.BUILD_RESULT, f.build)
            elif mutation == "foreign-job":
                f.report["context_before"]["github_actions"]["job_id"] += 1
            elif mutation == "plan-python":
                f.plan["python"] = "/different/python"
                f.write(driver.SDK_EVIDENCE + "/app-target-plan.json", f.plan)
            with f.boundaries():
                if mutation == "changed-source":
                    with patch.object(driver, "source_context", return_value={"different": True}), self.assertRaises(RuntimeError):
                        driver.original_debug_input_snapshot(self.root, f.admission, f.context, f.report)
                else:
                    with self.subTest(mutation=mutation), self.assertRaises(RuntimeError):
                        driver.original_debug_input_snapshot(self.root, f.admission, f.context, f.report)
            f.build, f.report, f.plan = build, report, plan
            f.write(driver.BUILD_RESULT, build)
            f.write(driver.SDK_EVIDENCE + "/app-target-plan.json", plan)

    def test_capture_recheck_refuses_real_header_drift_and_preserves_build_receipt(self):
        f = self.fixture
        before = (self.root / driver.BUILD_RESULT).read_bytes()
        actual, calls = driver.original_debug_input_snapshot, []
        def change_after_first(*args):
            value = actual(*args)
            calls.append(value)
            if len(calls) == 1:
                (self.root / "Pods/nanopb/include/pb.h").write_bytes(b"Changed between capture observations\n")
            return value
        with f.boundaries(), patch.object(driver, "original_debug_input_snapshot", side_effect=change_after_first), self.assertRaises(RuntimeError):
            driver.capture_original_debug_inputs(self.root, f.admission, f.context, f.report)
        self.assertFalse((self.root / driver.INPUT_CAPTURE_PATH).exists())
        self.assertEqual((self.root / driver.BUILD_RESULT).read_bytes(), before)

    def test_manifest_paths_and_admission_are_reselected_not_trusted(self):
        f = self.fixture
        f.capture()
        path = self.root / driver.INPUT_CAPTURE_PATH
        value = driver.read(path)
        value["snapshot"]["members"]["unrelated.txt"] = {"path": "unrelated.txt", "kind": "file", "sha256": "f" * 64}
        f.write(driver.INPUT_CAPTURE_PATH, value)
        f.report["original_debug_input_capture"] = driver.proof_file(self.root, path)
        with f.boundaries(), self.assertRaisesRegex(RuntimeError, "Captured original bodies"):
            driver.validate_original_debug_input_capture(self.root, f.hosted, f.report)
        foreign = copy.deepcopy(f.hosted)
        foreign["job_id"] += 1
        with f.boundaries(), self.assertRaisesRegex(RuntimeError, "successful hosted result"):
            driver.validate_original_debug_input_capture(self.root, foreign, f.report)

    def execute_build_boundary(self, *, hosted):
        f = self.fixture
        hq_bytes = (self.root / driver.BUILD_RESULT).read_bytes()
        (self.root / driver.BUILD_RESULT).unlink()
        instance = driver.Consumer.__new__(driver.Consumer)
        instance.args = Mock(operation="build", github_hosted_build=hosted, compiler_capacity_plans=None,
                             debug_admission=f.admission, prepared_inputs_manifest=None, prepared_inputs_sha256=None)
        instance.output = self.root / "build/artifacts/runtime27-debug-consumer/build"
        instance.report = {"schema": driver.SCHEMA, "status": "FAIL", "operation": "build", "native_cases_executed": 0,
                           **driver.NO_CREDIT}
        instance.write = Mock()
        commands = []
        def original_producer_double(command, label, timeout):
            # The already declared synthetic receipt is restored only at the
            # real call boundary. No producer or Apple command executes.
            commands.append(label)
            if label == "original-app-build":
                (self.root / driver.BUILD_RESULT).write_bytes(hq_bytes)
        instance.run = original_producer_double
        with f.boundaries(), patch.object(driver, "ROOT", self.root), \
                patch.object(driver, "authenticated_hosted", return_value=f.hosted), \
                patch.object(driver, "hosted_capacity", return_value="build/capacity-fixture"), \
                patch.object(driver, "debug_context", side_effect=lambda *args, **kwargs: copy.deepcopy(f.context)), \
                patch.object(driver, "verify_debug_sdk", return_value=({}, {}, f.verification)):
            try:
                instance.execute()
            finally:
                self.observed_instance, self.observed_commands = instance, commands
        return instance

    def test_hosted_capture_failure_cannot_publish_build_pass_or_replace_hq_failure_custody(self):
        f = self.fixture
        original = (self.root / driver.BUILD_RESULT).read_bytes()
        (self.root / "Pods/OriginalDependency/PrivacyInfo.xcprivacy").unlink()
        with self.assertRaises(RuntimeError):
            self.execute_build_boundary(hosted=True)
        self.assertEqual(self.observed_commands, ["original-sdk-restore", "original-app-build"])
        self.assertEqual(self.observed_instance.report["status"], "FAIL")
        self.assertNotIn("original_debug_input_capture", self.observed_instance.report)
        self.assertFalse((self.root / driver.INPUT_CAPTURE_PATH).exists())
        self.assertEqual((self.root / driver.BUILD_RESULT).read_bytes(), original)

    def test_existing_nonhosted_build_does_not_gain_capture_or_native_authority(self):
        with patch.object(driver, "capture_original_debug_inputs", side_effect=AssertionError("Unexpected hosted capture")):
            instance = self.execute_build_boundary(hosted=False)
        self.assertEqual(self.observed_commands, ["original-app-build"])
        self.assertEqual(instance.report["status"], "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS")
        self.assertNotIn("original_debug_input_capture", instance.report)
        self.assertEqual(instance.report["native_cases_executed"], 0)
        for key in driver.NO_CREDIT:
            self.assertIs(instance.report[key], False)


class OriginalDebugInputClosureControls(unittest.TestCase):
    """The two author-discovered RED cases, preserving their original assertions."""
    def setUp(self):
        self.f = OriginalDebugInputFixture()
        self.addCleanup(self.f.temporary.cleanup)

    def test_original_external_pod_privacy_body_is_not_rejected_as_foreign(self):
        f = self.f
        row = f.build['generated_configuration'][0]['added_reasons'][0]['dependency_inputs'][0]
        name = 'node_modules/original-external-pod/PrivacyInfo.xcprivacy'
        f.write(name, (f.root / row['path']).read_bytes())
        row.update(path=name, pod_source='OriginalExternalPod')
        lock = b'EXTERNAL SOURCES:\n  OriginalExternalPod:\n    :path: node_modules/original-external-pod\n'
        for path in ('Podfile.lock', 'Pods/Manifest.lock', 'build/hq-stage2/resolved-Podfile.lock'):
            f.write(path, lock)
        f.build['native_context']['pod_lock_sha256'] = f.sha('Podfile.lock')
        f.write(driver.BUILD_RESULT, f.build)
        original = f.modules['original_editor_mac_projection.py']['verify_privacy'](f.root, f.build)
        self.assertEqual(original['original_semantic_validator'], 'PASS')
        self.assertEqual(original['added_reason_count'], 1)
        result = f.selection()
        self.assertEqual(result['members'][name]['sha256'], f.sha(name))

    def test_modified_hq_body_after_original_sdk_verification_cannot_be_captured(self):
        f = self.f
        f.verification['binding'] = {'path': driver.SDK_EVIDENCE + '/distribution-admission.json',
            'sha256': f.sha(driver.SDK_EVIDENCE + '/distribution-admission.json'), 'evidence': driver.SDK_EVIDENCE,
            'admission_path': f.admission, 'admission_sha256': f.sha(f.admission), 'scope': driver.SCHEMA,
            'build_receipt_sha256': f.sha(driver.BUILD_RESULT), **driver.NO_CREDIT}
        f.write(f.verification['verification_evidence'] + '/RESULT.json', f.verification)
        f.build['artifact_inputs'] = {'changed_after_sdk_verification': True}
        f.write(driver.BUILD_RESULT, f.build)
        with self.assertRaisesRegex(RuntimeError, 'binding|verification'):
            f.snapshot()



class DebugImportFixture(OriginalDebugInputFixture):
    """Real Git, original capture/retainer, bytes and archives; API/Apple are doubles."""
    def __init__(self):
        super().__init__()
        self.driver = driver
        self.private = driver.private_handoff
        self.raw_controls = runpy.run_path(str(CI / "test-retain-runtime27-release-evidence.py"))
        paths = [row.relative_to(CI.parent.parent).as_posix() for row in
                 [CI / name for name in ("runtime27-debug-consumer.py", "runtime27_release_handoff.py",
                  "runtime27_release_private_handoff.py", "original_editor_mac_projection.py",
                  "hq-original-editor-distribution.py", "retain-runtime27-release-evidence.py",
                  "original_editor_shared_runtime.py")]]
        paths += [driver.handoff.WORKFLOW, *driver.handoff.MENU_SOURCE_INPUTS]
        for name in paths:
            source = CI.parent.parent / name
            # The owned sparse checkout may omit an unchanged tracked workflow.
            # Retain its actual immutable Git body in this synthetic fixture;
            # changed controls/helpers always use their actual physical bytes.
            body = (source.read_bytes() if source.is_file() else subprocess.check_output(
                ["git", "-C", str(CI.parent.parent), "show", "HEAD:" + name],
                env={**os.environ, "GIT_NO_LAZY_FETCH": "1"}, timeout=30))
            self.write(name, body)
        subprocess.run(["git", "-C", str(self.root), "add", "--", *paths], check=True)
        subprocess.run(["git", "-C", str(self.root), "-c", "user.name=Original import control",
                        "-c", "user.email=control@example.invalid", "commit", "-qm", "Original test input bodies"], check=True)
        self.head = self.git("rev-parse", "HEAD")
        self.trees = {name: self.git("rev-parse", "HEAD:" + name) for name in self.trees}
        execution = {name: {"bytes": (self.root / name).stat().st_size, "sha256": self.sha(name)}
                     for name in paths if name.startswith(("Scripts/CI/", ".github/"))}
        execution[self.admission] = {"bytes": (self.root / self.admission).stat().st_size, "sha256": self.sha(self.admission)}
        self.hosted = {"repository": driver.handoff.REPOSITORY, "source_sha": self.head, "run_id": 77, "run_attempt": 1,
                       "job": "runtime27-debug-build", "job_id": 201,
                       "job_name": "Original Debug App build only (no native acceptance)", "stage": "debug-build",
                       "event": "workflow_dispatch", "head_branch": "control", "workflow_path": driver.handoff.WORKFLOW,
                       "workflow_ref": driver.handoff.REPOSITORY + "/" + driver.handoff.WORKFLOW + "@refs/heads/control",
                       "runner_id": 3, "runner_route": "standard", "runner_name": "Synthetic hosted boundary",
                       "runner_group_name": "GitHub Actions", "runtime27_mode": "debug-build",
                       "execution_origin": "AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD", "configuration": "Debug",
                       "platform": "iphonesimulator", "handoff_transport": "private-release-assets", "execution_inputs": execution}
        self.context.update(checkout_sha=self.head, github_actions=self.hosted,
                            runtime={"identifier": "Synthetic-runtime", "version": "27.0", "build": "Synthetic-only"})
        self.context["source"].update(checkout_sha=self.head, application_source_sha=self.head,
            application_trees={name: value for name, value in self.trees.items() if name != "Maktabah-iOSNativeTests"},
            reviewed_driver_inputs=driver.handoff.reviewed_driver_inputs(self.root))
        self.build.update(checkout_sha=self.head, application_source_sha=self.head,
                          application_trees={name: self.trees[name] for name in ("Source", "Vendor", "Maktabah.xcodeproj")})
        self.write(driver.BUILD_RESULT, self.build)
        self.verification["context"] = self.context
        self.verification["binding"]["build_receipt_sha256"] = self.sha(driver.BUILD_RESULT)
        self.write(self.verification["verification_evidence"] + "/RESULT.json", self.verification)
        self.report.update(context_before=copy.deepcopy(self.context), context_after=self.context,
                           sdk_after=self.verification, products_after=driver.product_fingerprint(self.root))
        job = {"id": 201, "name": self.hosted["job_name"], "run_id": 77, "run_attempt": 1,
               "head_sha": self.head, "runner_id": 3, "runner_name": self.hosted["runner_name"],
               "runner_group_id": 0, "runner_group_name": "GitHub Actions", "labels": ["xcode-27"],
               "status": "in_progress", "conclusion": None, "started_at": "2026-12-02T10:00:00Z", "completed_at": None}
        self.api = self.raw_controls["FakeAPI"](self.hosted, job)
        self.api.calls = []
        self.api.after_download = None
        self.api.run_edit = self.api.job_edit = None
        original_request = self.api.request
        def request(endpoint, method="GET", payload=None):
            self.api.calls.append((method, endpoint))
            value = original_request(endpoint, method, payload)
            if "/actions/runs/" in endpoint and "/jobs?" not in endpoint:
                value.update(status="completed", conclusion="failure",
                    repository={"id": driver.handoff.REPOSITORY_ID, "full_name": driver.handoff.REPOSITORY},
                    head_repository={"id": driver.handoff.REPOSITORY_ID, "full_name": driver.handoff.REPOSITORY})
                if self.api.run_edit:
                    self.api.run_edit(value)
            elif "/jobs?" in endpoint and self.api.job_edit:
                self.api.job_edit(value)
            return value
        self.api.request = request
        def download(asset, path):
            body = self.api.payloads[asset["id"]]
            if len(body) != asset["size"] or "sha256:" + hashlib.sha256(body).hexdigest() != asset["digest"]:
                raise ValueError("Actual synthetic-service bytes differ")
            with path.open("xb") as stream:
                stream.write(body)
            if self.api.after_download:
                self.api.after_download(asset, path)
        self.api.download = download

    @contextlib.contextmanager
    def imported_boundaries(self):
        actual = runpy.run_path
        def load_original(path, *args, **kwargs):
            path = Path(path)
            if path.name == "runtime27-debug-consumer.py":
                return vars(driver)
            if path.name in self.modules:
                return self.modules[path.name]
            return actual(path, *args, **kwargs)
        with self.boundaries(), patch.object(runpy, "run_path", side_effect=load_original), \
                patch.dict(os.environ, {"RUNTIME27_HANDOFF_TRANSPORT": self.private.TRANSPORT,
                                        "EXPECTED_CHECKOUT_SHA": self.head}, clear=True):
            yield

    def packet(self, *, part_bytes=None):
        self.capture()
        with self.imported_boundaries(), patch.dict(self.retained["identity"].__globals__, identity=lambda *a: self.hosted):
            if part_bytes is None:
                result, directory = self.retained["retain"](
                    self.root, {"GITHUB_RUN_ID": "77", "GITHUB_RUN_ATTEMPT": "1"}, self.api, {}, self.transport)
            else:
                original_parts = self.transport.Parts
                with patch.object(self.transport, "Parts",
                                  side_effect=lambda directory, prefix, publisher: original_parts(directory, prefix, publisher, limit=part_bytes)):
                    result, directory = self.retained["retain"](
                        self.root, {"GITHUB_RUN_ID": "77", "GITHUB_RUN_ATTEMPT": "1"}, self.api, {}, self.transport)
        self.index = json.loads(self.api.payloads[result["index"]["asset"]["id"]])
        self.api.job.update(status="completed", conclusion="success", completed_at="2026-12-02T10:05:00Z")
        for row in self.api.rows:
            row.update(created_at="2026-12-02T10:02:00Z", updated_at="2026-12-02T10:02:00Z")
        self.request = {"schema": self.private.DEBUG_REQUEST_SCHEMA, "repository": driver.handoff.REPOSITORY,
                        "source_sha": self.head, "source_tree": self.git("rev-parse", "HEAD^{tree}"),
                        "workflow_path": driver.handoff.WORKFLOW, "producer_run_id": 77, "producer_run_attempt": 1,
                        "producer_job_id": 201, "producer_job_name": self.hosted["job_name"], "producer_branch": "control",
                        "release_id": result["release_id"], "index_asset_id": result["index"]["asset"]["id"],
                        "index_sha256": result["index"]["authenticated_readback"]["sha256"],
                        "compressed_bytes": self.index["compressed_bytes"], "compressed_sha256": self.index["compressed_sha256"],
                        "capture_manifest_sha256": self.report["original_debug_input_capture"]["sha256"],
                        "debug_admission_path": self.admission, "debug_admission_sha256": self.sha(self.admission),
                        "consumer_capacity": {"owner": "Explicit portable fixture only", "observed_at": "2026-12-02T10:06:00Z",
                                              "peer_remaining_growth_bytes": 1, "margin_bytes": 1}}
        self.api.calls = []
        return self.request

    def destination(self, name="consumer"):
        parent = Path(self.temporary.name).parent / (Path(self.temporary.name).name + "-" + name)
        self.consumers = getattr(self, "consumers", []) + [parent]
        subprocess.run(["git", "clone", "--quiet", "--no-hardlinks", str(self.root), str(parent)], check=True)
        shutil.copytree(self.root / self.raw["distribution_root"], parent / self.raw["distribution_root"])
        return parent

    def import_to(self, target, *, operation="import", cached=None, evidence="first"):
        with self.imported_boundaries():
            return self.private.authenticate_debug_import_origin(
                target, self.request, target / "build/import-control" / evidence,
                operation=operation, cached_packet=cached, api=self.api)

    def clean_consumers(self):
        for path in getattr(self, "consumers", []):
            shutil.rmtree(path)



class OriginalDebugAliasRoleControls(unittest.TestCase):
    def test_original_same_pod_header_and_generated_modulemap_aliases_remain_usable(self):
        f = DebugImportFixture()
        self.addCleanup(f.temporary.cleanup)
        self.addCleanup(f.clean_consumers)
        name = "Pods/Headers/Public/FirebaseCore/module.modulemap"
        public_map = f.root / name
        body = public_map.read_bytes()
        target = f.write("Pods/Target Support Files/FirebaseCore/module.modulemap", body)
        public_map.unlink()
        public_map.symlink_to(os.path.relpath(target, public_map.parent))
        f.packet()
        destination = f.destination("same-pod")
        origin, proof = f.import_to(destination)
        self.assertEqual((destination / name).read_bytes(), body)
        self.assertTrue((destination / name).is_symlink())
        self.assertIsInstance(origin, f.private.AuthenticatedDebugImportOrigin)
        self.assertFalse(proof["native_acceptance"])

    def test_original_pod_header_alias_cannot_authorize_unreviewed_root_file(self):
        f = DebugImportFixture()
        self.addCleanup(f.temporary.cleanup)
        self.addCleanup(f.clean_consumers)
        alias = f.root / "Pods/Headers/Public/FirebaseCore/FirebaseCore.h"
        before = alias.read_bytes()
        target = f.write("unreviewed.txt", before)
        alias.unlink()
        alias.symlink_to(os.path.relpath(target, alias.parent))
        f.packet()
        destination = f.destination("alias-scope")
        with self.assertRaisesRegex(RuntimeError, "alias.*role|role.*alias"):
            f.import_to(destination)
        self.assertFalse((destination / "unreviewed.txt").exists())
        self.assertFalse((destination / driver.APP).exists())


class OriginalHostArchiveCaptureControls(unittest.TestCase):
    def fixture(self):
        value = OriginalDebugInputFixture()
        self.addCleanup(value.temporary.cleanup)
        return value

    def rebind_ownership(self, f):
        path = f.verification["verification_evidence"] + "/shared-app-ownership.json"
        f.write(path, f.ownership)
        f.verification["proof_files"]["shared-app-ownership.json"] = driver.proof_file(f.root, f.root / path)
        f.write(f.verification["verification_evidence"] + "/RESULT.json", f.verification)

    def test_missing_archive_proof_key_and_ambiguous_real_candidate_are_refused(self):
        for change in ("missing", "key", "duplicate"):
            f = self.fixture()
            pod = "FirebaseCore"
            if change == "missing":
                (f.root / f.libraries[pod]["path"]).unlink()
            elif change == "key":
                del f.ownership["host_library_proofs"][pod]
                self.rebind_ownership(f)
            else:
                f.write(driver.PRODUCTS + "/Debug-iphonesimulator/duplicate/lib" + pod + ".a", b"Duplicate body")
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                f.selection()

    def test_archive_or_direct_ownership_proof_drift_is_refused(self):
        for change in ("archive", "proof"):
            f = self.fixture()
            name = (f.libraries["nanopb"]["path"] if change == "archive" else
                    f.verification["verification_evidence"] + "/shared-app-ownership.json")
            (f.root / name).write_bytes(b"Changed actual body\n")
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                f.selection()

    def test_foreign_aliased_and_wrong_name_library_roles_are_refused(self):
        for change in ("foreign", "alias", "name"):
            f = self.fixture()
            pod = "FirebaseCore"
            old = f.root / f.libraries[pod]["path"]
            if change == "alias":
                retained = f.write("build/private-original-library.a", old.read_bytes())
                old.unlink()
                old.symlink_to(os.path.relpath(retained, old.parent))
            else:
                name = ("build/foreign/lib" + pod + ".a" if change == "foreign" else
                        driver.PRODUCTS + "/Debug-iphonesimulator/" + pod + "/different.a")
                f.write(name, old.read_bytes())
                f.ownership["host_library_proofs"][pod] = {"path": name, "sha256": f.sha(name)}
                self.rebind_ownership(f)
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                f.selection()

    def test_eight_direct_archives_do_not_capture_unrelated_products(self):
        f = self.fixture()
        foreign = driver.PRODUCTS + "/Debug-iphonesimulator/Unrelated/libUnrelated.a"
        f.write(foreign, b"Not selected by original proof")
        value = f.selection()
        self.assertEqual(len(value["original_host_library_inputs"]["libraries"]), 8)
        self.assertNotIn(foreign, value["members"])
        self.assertFalse(any(row["path"] == driver.PRODUCTS for row in value["members"].values()))




class OriginalSourcePreflightFixture:
    """Real temporary Git packages and original verifiers; live origin is a test boundary."""
    def __init__(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="original-source-preflight-control-")
        self.root = Path(self.temporary.name).resolve()
        self.out = self.root / "build/hq-stage2"
        self.out.mkdir(parents=True)
        for name in ("hq-stage2-focused-apple.py", "prepare-hanlin-sdk.py"):
            self.write("Scripts/CI/" + name, (CI / name).read_bytes())
        self.sdk = self.root / "Vendor/HanlinSDK"
        for name in ("HanlinAgentSDK", "HanlinPlatform", "HanlinPresentationSDK", "HanlinMiniAppsBridge"):
            self.write("Vendor/HanlinSDK/Packages/" + name + "/Package.swift", b"// Real Git fixture only, no SDK compilation.\n")
        self.pin = self.repository(self.sdk)
        self.package = self.root / "build/SourcePackages/checkouts/original-fixture"
        self.write(self.package.relative_to(self.root).as_posix() + "/Source.swift", b"// Original package fixture\n")
        self.package_pin = self.repository(self.package)
        self.write("Source/current.swift", b"// Tracked source fixture\n")
        self.write("Vendor/current.txt", b"Tracked Vendor fixture\n")
        self.write("Source/PrivacyInfo.xcprivacy", plistlib.dumps({"NSPrivacyTracking": False}))
        self.write(".gitignore", b"build/\nVendor/HanlinSDK/\n")
        self.write("Scripts/CI/hq-stage2-focused-apple.inputs.json", {"hanlin_gitlink": self.pin})
        self.write("Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
                   {"pins": [{"identity": "original-fixture", "state": {"revision": self.package_pin}}]})
        self.head = self.repository(self.root)
        self.modules = {name: runpy.run_path(str(self.root / "Scripts/CI" / name))
                        for name in ("hq-stage2-focused-apple.py", "prepare-hanlin-sdk.py")}
        self.hq = self.modules["hq-stage2-focused-apple.py"]
        self.hanlin = self.modules["prepare-hanlin-sdk.py"]
        self.build = {"package_pins": {"original-fixture": self.package_pin},
                      "hanlin_sdk_source": self.hanlin["verify"](self.pin),
                      "fixture_only": "No SDK/App/native acceptance"}
        self.write(driver.BUILD_RESULT, self.build)
        raw = subprocess.check_output(["git", "ls-tree", "-r", "-z", "HEAD", "--", "Source", "Vendor"], cwd=self.root)
        expected = {}
        for entry in raw.split(b"\0"):
            if entry:
                meta, name = entry.split(b"\t", 1)
                if meta.split()[1] == b"blob":
                    expected[name.decode()] = meta.split()[2].decode()
        self.write("build/hq-stage2/actual-source-inputs.json", (json.dumps(expected, indent=2) + "\n").encode())
        self.before = {name: (self.root / name).read_bytes() for name in
                       (driver.BUILD_RESULT, "build/hq-stage2/actual-source-inputs.json")}
        self.origin = object()  # Explicit test double for the separately tested live factory.

    def write(self, name, body):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(body if isinstance(body, bytes) else (json.dumps(body) + "\n").encode())
        return path

    @staticmethod
    def repository(path):
        subprocess.run(["git", "init", "-q", str(path)], check=True)
        subprocess.run(["git", "-C", str(path), "add", "."], check=True)
        subprocess.run(["git", "-C", str(path), "-c", "user.name=Source preflight control",
                        "-c", "user.email=control@example.invalid", "commit", "-qm", "Actual portable source fixture"], check=True)
        return subprocess.check_output(["git", "-C", str(path), "rev-parse", "HEAD"], text=True).strip()

    @contextlib.contextmanager
    def boundary(self):
        with patch.object(driver, "module", side_effect=lambda root, name: self.modules[name]), \
                patch.object(driver.private_handoff, "recheck_debug_origin") as origin, \
                patch.dict(self.hanlin["verify"].__globals__,
                           initialize=Mock(side_effect=AssertionError("No initializer permitted"))):
            yield origin

    def preflight(self, label="current"):
        return driver.preflight_imported_original_sources(
            self.root, self.origin, self.root / "build/consumer-source" / label)


class ImportedOriginalSourcePreflightControls(unittest.TestCase):
    def fixture(self):
        f = OriginalSourcePreflightFixture()
        self.addCleanup(f.temporary.cleanup)
        return f

    def assert_preserved(self, f):
        self.assertEqual(f.hq["verify_actual_sources"].__globals__["OUT"], f.out)
        self.assertEqual({name: (f.root / name).read_bytes() for name in f.before}, f.before)

    def test_real_original_source_package_and_hanlin_verifiers_preserve_producer_and_output_context(self):
        f = self.fixture()
        with f.boundary() as origin:
            result = f.preflight()
            self.assertEqual(origin.call_count, 2)
            self.assertTrue(all(call.args == (f.origin, f.root) for call in origin.call_args_list))
        self.assert_preserved(f)
        self.assertEqual(result["status"], "ORIGINAL_SOURCE_PACKAGE_AND_HANLIN_PREFLIGHT_PASS")
        self.assertTrue(result["original_output_context_restored"])
        self.assertFalse(result["package_install_or_resolution_performed"])
        audit = driver.read(f.root / result["source_audit"]["path"])
        self.assertEqual(audit["actual_package_checkouts"],
                         {"original-fixture": {"head": f.package_pin, "status": "CLEAN"}})
        self.assertEqual(driver.read(f.root / result["hanlin_verify"]["path"]), f.build["hanlin_sdk_source"])
        for name, row in result["verifier_implementations"].items():
            self.assertEqual(row["sha256"], driver.digest(f.root / name))
        with f.boundary(), self.assertRaisesRegex(RuntimeError, "previous"):
            f.preflight()

    def test_missing_dirty_or_wrong_revision_package_refuses_before_hanlin_or_native(self):
        for change in ("missing", "dirty", "revision"):
            f = self.fixture()
            if change == "missing":
                f.package.rename(f.root / "retained-original-package")
            else:
                (f.package / "Source.swift").write_bytes(b"Changed original package fixture\n")
                if change == "revision":
                    subprocess.run(["git", "-C", str(f.package), "add", "."], check=True)
                    subprocess.run(["git", "-C", str(f.package), "-c", "user.name=Source preflight control",
                                    "-c", "user.email=control@example.invalid", "commit", "-qm", "Different revision"], check=True)
            with self.subTest(change=change), f.boundary(), \
                    patch.dict(f.hanlin, verify=Mock(side_effect=AssertionError("Package refusal must be earlier"))), \
                    self.assertRaisesRegex(RuntimeError, "Pinned package"):
                f.preflight(change)
            self.assert_preserved(f)
            result = driver.read(f.root / "build/consumer-source" / change / "RESULT.json")
            self.assertEqual(result["status"], "REFUSED")
            self.assertTrue(result["original_output_context_restored"])

    def test_changed_tracked_source_or_original_sdk_refuses_without_initializing_or_rewriting(self):
        for change in ("tracked-source", "sdk-source", "sdk-proof"):
            f = self.fixture()
            if change == "tracked-source":
                (f.root / "Source/current.swift").write_bytes(b"Changed tracked source\n")
            elif change == "sdk-source":
                (f.sdk / "Packages/HanlinAgentSDK/Package.swift").write_bytes(b"Changed SDK source\n")
            else:
                f.build["hanlin_sdk_source"]["verified_files"] += 1
                f.write(driver.BUILD_RESULT, f.build)
                f.before[driver.BUILD_RESULT] = (f.root / driver.BUILD_RESULT).read_bytes()
            with self.subTest(change=change), f.boundary(), self.assertRaises(RuntimeError):
                f.preflight(change)
            self.assert_preserved(f)
            self.assertTrue(driver.read(f.root / "build/consumer-source" / change / "RESULT.json")[
                "original_output_context_restored"])

    def test_consumer_preparation_refuses_missing_packages_before_context_or_native_dispatch(self):
        from types import SimpleNamespace
        f = self.fixture()
        f.package.rename(f.root / "retained-original-package")
        previous = f.write("build/prior-import.json", b"Explicit prior-admission test boundary\n")
        request = {"source_sha": f.head, "debug_admission_path": "Scripts/CI/fixture-debug-admission.json"}
        consumer = driver.Consumer.__new__(driver.Consumer)
        consumer.args = SimpleNamespace(operation="miniapps", debug_admission=request["debug_admission_path"],
            imported_debug_admission=previous.relative_to(f.root).as_posix(),
            imported_debug_admission_sha256=driver.digest(previous))
        consumer.output = f.root / "build/consumer-operation"
        consumer.output.mkdir()
        consumer.report, consumer.write = {}, Mock()
        with f.boundary(), patch.object(driver, "ROOT", f.root), \
                patch.object(driver, "read_imported_debug_admission", return_value=(
                    {"packet": "explicit-fixture", "consumer_python": {}}, request)), \
                patch.object(driver, "recheck_consumer_python"), \
                patch.object(driver.private_handoff, "authenticate_debug_import_origin", return_value=(f.origin, {})), \
                patch.object(driver, "imported_debug_context") as context, \
                patch.dict(os.environ, {"EXPECTED_CHECKOUT_SHA": f.head}, clear=True), \
                self.assertRaisesRegex(RuntimeError, "Pinned package"):
            consumer.prepare_import_origin()
        context.assert_not_called()
        self.assertIs(consumer.import_origin, f.origin)
        self.assert_preserved(f)


class ImportedDebugConsumerBoundaryControls(unittest.TestCase):
    def test_cli_requires_both_reviewed_import_request_and_explicit_native_admission(self):
        admission = "Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json"
        result = driver.arguments(["import", "--debug-admission", admission,
                                   "--debug-capture-request", "build/request.json",
                                   "--debug-capture-request-sha256", "a" * 64])
        self.assertEqual(result.operation, "import")
        for argv in (["import", "--debug-admission", admission],
                     ["hosted", "--debug-admission", admission, "--imported-debug-admission", "build/a.json",
                      "--imported-debug-admission-sha256", "b" * 64],
                     ["build", "--debug-admission", admission, "--imported-debug-admission", "build/a.json",
                      "--imported-debug-admission-sha256", "b" * 64],
                     ["matrix", "--debug-admission", admission, "--selection", "Scripts/CI/one.json",
                      "--imported-debug-admission", "build/a.json"]):
            with self.subTest(argv=argv), self.assertRaises(RuntimeError):
                driver.arguments(argv)
        for operation in ("miniapps", "miniapps-recovery"):
            result = driver.arguments([operation, "--debug-admission", admission,
                "--miniapps-inputs", "Scripts/CI/original.json", "--imported-debug-admission", "build/a.json",
                "--imported-debug-admission-sha256", "b" * 64])
            self.assertEqual(result.operation, operation)
            self.assertEqual(result.miniapps_inputs, "Scripts/CI/original.json")
        self.assertEqual(driver.arguments(["hosted", "--debug-admission", admission]).operation, "hosted")

    def test_actual_original_python_preflight_is_distinct_and_collision_or_source_drift_refuses(self):
        # Actual original import/AST preflight executes on real portable files.
        # Only its SDK selection and Apple platform identity are fixture boundaries.
        with tempfile.TemporaryDirectory(prefix="original-python-import-control-") as directory:
            root = Path(directory).resolve()
            for path in CI.glob("*.py"):
                target = root / "Scripts/CI" / path.name
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(path, target)
            native = load("runtime27-original-editor-native")
            output = root / "build/python-original-preflight"
            output.mkdir(parents=True)
            function = native.runtime_dependency_preflight
            with patch.dict(function.__globals__, ROOT=root, OUT=output, selected_sdk_input=lambda: debug_config()), \
                    patch.object(driver, "module", return_value=vars(native)), \
                    patch.object(driver.sys, "platform", "darwin"):
                receipt = driver.actual_consumer_python(root, "Scripts/CI/fixture.json")
                original = output / "python-runtime-preflight.json"
                before = original.read_bytes()
                self.assertEqual(receipt["sha256"], driver.digest(Path(sys.executable).resolve()))
                self.assertFalse(receipt["producer_python_impersonated"])
                driver.recheck_consumer_python(root, receipt)
                with self.assertRaisesRegex(RuntimeError, "never overwrite"):
                    driver.actual_consumer_python(root, "Scripts/CI/fixture.json")
                self.assertEqual(original.read_bytes(), before)
                body = json.loads(before)
                changed = next(iter(body["source_inputs"]))
                path = root / "Scripts/CI" / changed
                path.write_bytes(path.read_bytes() + b"\n# changed actual dependency after preflight\n")
                with self.assertRaisesRegex(RuntimeError, "dependency source changed"):
                    driver.recheck_consumer_python(root, receipt)

    def test_python_receipt_cannot_substitute_a_different_actual_executable_or_foreign_body(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            # A caller JSON cannot replace the actual original receipt and
            # interpreter fingerprint even with the current invocation string.
            forged = {"invocation": sys.executable, "resolved_path": str(Path(sys.executable).resolve()),
                      "version": sys.version, "bytes": 1, "sha256": "a" * 64, "uid": os.geteuid(),
                      "producer_python_impersonated": False}
            with patch.object(driver.sys, "platform", "darwin"), \
                    self.assertRaisesRegex(RuntimeError, "Python/identity changed"):
                driver.recheck_consumer_python(root, forged)

    def test_one_expo_observation_prefix_does_not_rewrite_or_accept_foreign_paths(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            valid = "/actual/producer/build/hq-stage2/generated-expo-provider-membership.json"
            target = driver.original_expo_observation_path(root, valid, producer_root="/actual/producer")
            self.assertEqual(target, root / "build/hq-stage2/generated-expo-provider-membership.json")
            self.assertEqual(valid, "/actual/producer/build/hq-stage2/generated-expo-provider-membership.json")
            for name in ("/actual/producer-other/build/hq-stage2/x.json", "/foreign/build/hq-stage2/x.json",
                         "/actual/producer/../private.json", "/actual/producer/Source/other.json"):
                with self.subTest(name=name), self.assertRaises((RuntimeError, ValueError)):
                    driver.original_expo_observation_path(root, name, producer_root="/actual/producer")


if __name__ == "__main__":
    unittest.main(verbosity=2)
