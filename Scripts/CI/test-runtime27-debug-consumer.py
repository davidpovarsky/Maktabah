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


if __name__ == "__main__":
    unittest.main(verbosity=2)
