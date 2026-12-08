#!/usr/bin/env python3
"""Local Debug admission boundary controls; no Apple tool, SDK or UI acceptance."""
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import types
import unittest
from unittest.mock import Mock, patch

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))

def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), CI / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

driver = load("runtime27-debug-consumer")
native = load("runtime27-original-editor-native")
local = load("original_editor_local_admission")
prepared = load("prepared_native_host_source")
SDK_INPUT = CI / "original-editor-application50b-debug03.inputs.json"
SDK_BYTES = SDK_INPUT.read_bytes()
assert hashlib.sha256(SDK_BYTES).hexdigest() == "7faf1e90de35290158024edd351b035220e0d49ada4bc2e4635f0b2b41e2ee3a"
SDK = json.loads(SDK_BYTES)
PIN = "Scripts/CI/local-debug-unit-input.json"
UNIT_SCOPE = "POLICY_CONTROLS_ONLY_NO_NATIVE_OR_SDK_ACCEPTANCE"

class LocalSelectorControls(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.root = Path(self.folder.name).resolve()
        self.path = self.root / PIN
        self.path.parent.mkdir(parents=True)
        self.path.write_bytes(SDK_BYTES)
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        self.git("add", ".")
        self.git("-c", "user.name=Unit Control", "-c", "user.email=unit@example.invalid",
                 "commit", "-qm", UNIT_SCOPE)
        self.preflight = Mock()
        self.modules = {
            "hq-original-editor-distribution.py": {"preflight_hanlin_source": self.preflight},
            "original_editor_local_admission.py": {"validate_configuration": local.validate_configuration},
        }

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args], stderr=subprocess.STDOUT).decode().strip()

    def select(self):
        with patch.dict(os.environ, {}, clear=True), patch.object(
                driver, "module", side_effect=lambda root, name: self.modules[name]):
            return driver.selected_debug(self.root, PIN)

    def replace_committed(self, change):
        value = copy.deepcopy(SDK)
        change(value)
        self.path.write_text(json.dumps(value))
        self.git("add", ".")
        self.git("-c", "user.name=Unit Control", "-c", "user.email=unit@example.invalid",
                 "commit", "-qm", UNIT_SCOPE)

    def test_actual_original_schema3_contract_reaches_original_preflight(self):
        self.assertEqual(self.select(), SDK)
        self.preflight.assert_called_once_with(self.root, SDK)

    def test_uncommitted_input_cannot_enter(self):
        self.path.write_bytes(SDK_BYTES + b"\n")
        with self.assertRaisesRegex(RuntimeError, "committed bytes"):
            self.select()
        self.preflight.assert_not_called()

    def test_local_record_cannot_claim_any_hosted_identity(self):
        for field in (driver.debug_job.FIELD, "hosted_input_schema", "hosted_producer",
                      "hosted_transport", "artifact_kind", "job_id"):
            with self.subTest(field=field):
                self.replace_committed(lambda v: v.update({field: {"unit_only": True}}))
                with self.assertRaises((RuntimeError, ValueError)):
                    self.select()
                self.preflight.assert_not_called()

    def test_release_device_and_incomplete_original_receipts_refuse(self):
        edits = [
            lambda v: v.update(configuration="Release"),
            lambda v: v.update(platform="iphoneos"),
            lambda v: v.update(schema=2),
            lambda v: v["local_receipts"].pop("abi_archived_verification"),
            lambda v: v.update(local_execution_sha256="0" * 64),
            lambda v: v.update(run_id="local-not-a-real-uuid"),
        ]
        for i, edit in enumerate(edits):
            with self.subTest(edit=i):
                self.replace_committed(edit)
                with self.assertRaises((RuntimeError, ValueError)):
                    self.select()
                self.preflight.assert_not_called()

    def test_original_hanlin_preflight_failure_is_not_a_hosted_fallback(self):
        self.preflight.side_effect = RuntimeError("original Hanlin source refused")
        with self.assertRaisesRegex(RuntimeError, "original Hanlin source refused"):
            self.select()

class LocalBuildBindingControls(unittest.TestCase):
    def setUp(self):
        self.config = copy.deepcopy(SDK)
        self.raw = {"schema": 3, "producer_kind": "local-mac", "source_sha": SDK["source_sha"],
                    "admission_path": PIN, "admission_sha256": "a" * 64}
        for field in ("run_id", "run_attempt", "local_execution_sha256", "archive_sha256", "local_receipts"):
            self.raw[field] = SDK[field]
        self.context = {
            "checkout_sha": "b" * 40,
            "source": {"application_source_sha": "c" * 40,
                       "application_trees": {"Source": "s", "Vendor": "v", "Maktabah.xcodeproj": "p"}},
            "xcode": "unit observed toolchain", "swift": "unit observed compiler", "sdk": "27.2"}
        self.build = {
            "status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS",
            "checkout_sha": self.context["checkout_sha"], "application_source_sha": "c" * 40,
            "application_trees": copy.deepcopy(self.context["source"]["application_trees"]),
            "original_editor_distribution": copy.deepcopy(self.raw), "xcode": self.context["xcode"],
            "swift": self.context["swift"], "sdk_version": "27.2", "simulator_embedded_data_profile": "miniTest10"}
        self.plan = {"receipt_sha256": "d" * 64, "configuration": "Debug",
                     "platform": "iphonesimulator", "source_sha": SDK["source_sha"]}

    def verify(self):
        return driver.validate_build_binding(self.build, self.context, self.config, PIN, "a" * 64,
                                             self.raw, "d" * 64, self.plan)

    def test_actual_local_sdk_identity_binds_without_hosted_fields(self):
        self.assertEqual(self.verify(), self.raw)
        self.assertNotIn("hosted_producer", self.raw)
        self.assertNotIn("native_source_tree", self.raw)
        self.assertEqual(self.raw["local_receipts"], SDK["local_receipts"])

    def test_coherent_raw_and_build_edit_cannot_replace_actual_local_execution(self):
        for field in ("run_id", "run_attempt", "local_execution_sha256", "archive_sha256", "local_receipts"):
            with self.subTest(field=field):
                before = copy.deepcopy(self.raw)
                self.raw[field] = "forged"
                self.build["original_editor_distribution"] = copy.deepcopy(self.raw)
                with self.assertRaisesRegex(RuntimeError, "local SDK execution binding"):
                    self.verify()
                self.raw = before
                self.build["original_editor_distribution"] = copy.deepcopy(before)

    def test_hosted_scope_or_full_routes_cannot_be_added_to_local_build(self):
        for field in ("hosted_producer", "hosted_input_schema", driver.debug_job.FIELD):
            with self.subTest(field=field):
                self.raw[field] = {"unit_only": True}
                self.build["original_editor_distribution"] = copy.deepcopy(self.raw)
                with self.assertRaises(RuntimeError):
                    self.verify()
                del self.raw[field]
        self.build["original_editor_distribution"] = copy.deepcopy(self.raw)
        self.build["original_editor_routes"] = {"unit_only": True}
        with self.assertRaises(RuntimeError):
            self.verify()

    def test_failed_or_other_checkout_cannot_borrow_local_sdk_receipts(self):
        for field, value in (("status", "FAIL"), ("checkout_sha", "e" * 40),
                             ("application_source_sha", "e" * 40), ("sdk_version", "27.0"),
                             ("simulator_embedded_data_profile", "production")):
            with self.subTest(field=field):
                old = self.build[field]
                self.build[field] = value
                with self.assertRaises(RuntimeError):
                    self.verify()
                self.build[field] = old

class OriginalLocalSourceContextControls(unittest.TestCase):
    """Actual committed-file/HQ-status checks; source/projection calls are boundary stubs."""
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.root = Path(self.folder.name).resolve()
        for name in ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests"):
            p = self.root / name / "unit-fixture.txt"
            p.parent.mkdir(parents=True)
            p.write_text(UNIT_SCOPE)
        self.pin = self.root / PIN
        self.pin.parent.mkdir(parents=True)
        self.pin.write_bytes(SDK_BYTES)
        self.catalog = self.root / "unit-catalog.json"
        self.catalog.write_text('{"scope":"' + UNIT_SCOPE + '"}')
        self.release = self.root / "unit-release.json"
        self.release.write_text('{"scope":"' + UNIT_SCOPE + '"}')
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        self.commit()
        self.product_sha = self.git("rev-parse", "HEAD")
        self.trees = {p: self.git("rev-parse", self.product_sha + ":" + p)
                      for p in ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests")}
        self.inputs = self.root / "Scripts/CI/hq-stage2-focused-apple.inputs.json"
        self.binding = {"manifest": "Scripts/CI/final-integration-source.inputs.json", "sha256": "a" * 64}
        self.inputs.write_text(json.dumps({
            "final_product_source": self.binding, "application_source_sha": self.product_sha,
            "application_trees": {p: self.trees[p] for p in self.trees if p != "Maktabah-iOSUITests"},
            "hanlin_gitlink": "c" * 40}))
        self.commit()
        self.head = self.git("rev-parse", "HEAD")
        self.hq = self.root / "build/hq-stage2/result.json"
        self.hq.parent.mkdir(parents=True)
        self.report = {"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "scope": "SIMULATOR_BUILD_FOR_REAL_UI",
                       "checkout_sha": self.head, "prepared_native_host_source": {"unit_boundary_only": True}}
        self.write_report()
        self.full_gate = Mock(return_value={
            "application_source_sha": self.product_sha, "application_trees": self.trees,
            "hanlin_source": "c" * 40, "native_stageb_qualified": False})
        self.project_gate = Mock(return_value={"binding": {"unit_boundary_only": True}})
        self.preflight = Mock()
        self.execution_inputs = Mock(return_value={"unit_boundary_only": True})
        self.modules = {
            "hq-original-editor-distribution.py": {
                "owned_path": lambda root, name: driver.owned(root, name, "Scripts/CI/"),
                "preflight_hanlin_source": self.preflight},
            "original_editor_local_admission.py": {"validate_configuration": local.validate_configuration},
            "prepared_native_host_source.py": {"successful_build_report": prepared.successful_build_report},
            "final_integration_source.py": {"verify": self.full_gate},
            "original_editor_mac_projection.py": {"verify": self.project_gate},
            "completion-focused-native.py": {"exact_working_inputs": self.execution_inputs},
        }

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args], stderr=subprocess.STDOUT).decode().strip()

    def commit(self):
        self.git("add", ".")
        self.git("-c", "user.name=Unit Control", "-c", "user.email=unit@example.invalid",
                 "commit", "-qm", UNIT_SCOPE)

    def write_report(self):
        self.hq.write_text(json.dumps(self.report))

    def context(self, **kwargs):
        with patch.object(native, "ROOT", self.root), patch.object(native, "SOURCE", self.product_sha), \
                patch.object(native, "HOSTED_ADMISSION", None), patch.object(native, "FULL", self.catalog), \
                patch.object(native, "RELEASE", self.release), patch.object(native, "git", side_effect=self.git), \
                patch.object(native, "qualified_dependency_source", return_value={"unit_boundary_only": True}), \
                patch.object(native, "composed_product_source", return_value={"unit_boundary_only": True}), \
                patch.object(native.runpy, "run_path", side_effect=lambda name: self.modules[Path(name).name]), \
                patch.dict(os.environ, {"EXPECTED_CHECKOUT_SHA": self.head}, clear=True):
            return native.source_context(require_current_build=kwargs.get("current", True),
                                         local_debug_admission=PIN)

    def test_current_success_calls_complete_source_and_original_projection(self):
        result = self.context()
        self.full_gate.assert_called_once_with(self.root, self.root / self.binding["manifest"],
                                              self.binding["sha256"], prepared_report=self.report)
        self.project_gate.assert_called_once_with(self.root, self.full_gate.return_value, self.pin,
                                                 require_current_build=True)
        self.assertEqual(result["checkout_sha"], self.head)
        self.assertEqual(result["sdk_admission_sha256"], hashlib.sha256(SDK_BYTES).hexdigest())

    def test_no_preparation_only_or_failed_build_can_enter(self):
        for state in ("FAIL", "PREPARED_ORIGINAL_INPUTS_ONLY", "SIMULATOR_BUILD_PASS"):
            with self.subTest(state=state):
                self.report["status"] = state
                self.write_report()
                with self.assertRaisesRegex(RuntimeError, "same-SHA successful HQ"):
                    self.context()
                self.full_gate.assert_not_called()

    def test_report_from_old_checkout_cannot_be_relabelled(self):
        self.report["checkout_sha"] = self.product_sha
        self.write_report()
        with self.assertRaisesRegex(RuntimeError, "same-SHA successful HQ"):
            self.context()
        self.full_gate.assert_not_called()

    def test_current_build_cannot_be_optional_for_local_observation(self):
        with self.assertRaisesRegex(RuntimeError, "current build"):
            self.context(current=False)
        self.full_gate.assert_not_called()

    def test_original_complete_source_failure_stops_before_projection(self):
        self.full_gate.side_effect = RuntimeError("original full source refusal")
        with self.assertRaisesRegex(RuntimeError, "original full source refusal"):
            self.context()
        self.project_gate.assert_not_called()

    def test_original_projection_failure_is_not_accepted(self):
        self.project_gate.side_effect = RuntimeError("original generated projection refusal")
        with self.assertRaisesRegex(RuntimeError, "original generated projection refusal"):
            self.context()

    def test_local_admission_bytes_and_source_reference_remain_bound(self):
        self.pin.write_bytes(SDK_BYTES + b"\n")
        with self.assertRaisesRegex(RuntimeError, "committed source"):
            self.context()
        self.pin.write_bytes(SDK_BYTES)
        data = json.loads(self.inputs.read_text())
        del data["final_product_source"]
        self.inputs.write_text(json.dumps(data))
        with self.assertRaisesRegex(RuntimeError, "complete original final source profile"):
            self.context()
        self.full_gate.assert_not_called()

    def test_malformed_source_reference_cannot_use_historical_fallback(self):
        data = json.loads(self.inputs.read_text())
        data["final_product_source"]["manifest"] = "Scripts/CI/foreign.json"
        self.inputs.write_text(json.dumps(data))
        with self.assertRaisesRegex(RuntimeError, "Unfrozen current local Debug source profile"):
            self.context()
        self.full_gate.assert_not_called()

class ConsumerContextControls(unittest.TestCase):
    def test_local_context_requires_current_build_and_restores_environment(self):
        source = Mock(return_value={"source_boundary_only": True})
        original = {"source_context": source}
        with patch.object(driver, "selected_debug", return_value=SDK), \
                patch.object(driver, "module", return_value=original), \
                patch.object(driver.handoff, "reviewed_driver_inputs", return_value={"boundary_only": True}), \
                patch.dict(os.environ, {"ORIGINAL_EDITOR_HOSTED_ADMISSION": PIN}, clear=True):
            with self.assertRaisesRegex(RuntimeError, "current successful HQ"):
                driver.source_context(CI.parents[1], PIN)
            source.assert_not_called()
            result = driver.source_context(CI.parents[1], PIN, current_build=True)
            source.assert_called_once_with(require_current_build=True, local_debug_admission=PIN)
            self.assertEqual(os.environ["ORIGINAL_EDITOR_HOSTED_ADMISSION"], PIN)
            self.assertEqual(result["reviewed_driver_inputs"], {"boundary_only": True})

if __name__ == "__main__":
    unittest.main()
