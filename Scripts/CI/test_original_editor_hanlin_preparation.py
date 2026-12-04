#!/usr/bin/env python3
"""Exercise the original editor caller through the existing HQ source controls.

The existing HQ fixture owns real Git-backed contracts and managed-proof checks.
Its physical SDK inspection and positive producer proof are explicit doubles.
Mac observations, preflight output and later Pod/build operations are doubled
here. No SDK install, compiler, Apple host, signing or native acceptance runs.
"""
import copy
import importlib.util
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import unittest
from unittest import mock

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
profile_controls = runpy.run_path(str(CI / "test-hq-hanlin-application-profile.py"))
HQ = profile_controls["HQ"]
subject_path = Path(os.environ.get("ORIGINAL_EDITOR_PREPARATION_SUBJECT",
                                  CI / "original-editor-build-routes.py"))
spec = importlib.util.spec_from_file_location("original_editor_preparation_control", subject_path)
subject = importlib.util.module_from_spec(spec)
spec.loader.exec_module(subject)


class PreflightFixture:
    def __init__(self, namespace, result):
        self.__globals__ = namespace
        self.result = result

    def __call__(self, config):
        return copy.deepcopy(self.result)


class OriginalEditorHanlinPreparationControls(unittest.TestCase):
    def setUp(self):
        # Reuse the original fixture without inheriting or rerunning its suite.
        self.fixture = profile_controls["HQApplicationProfile"]("runTest")
        self.fixture.setUp()
        self.addCleanup(self.fixture.doCleanups)
        self.after = []

    def prepare(self, *, legacy=False, failure=None):
        fixture = self.fixture
        config = copy.deepcopy(fixture.config)
        config["sefaria_gitlink"] = "f" * 40
        fixture.write("Scripts/CI/hq-stage2-focused-apple.inputs.json",
                      json.dumps(config).encode())
        lock = b'{"constructed":"existing native dependency lock"}\n'
        vendor = fixture.root / "Vendor/SefariaMobile/Upstream"
        fixture.write("Vendor/SefariaMobile/Upstream/package-lock.json", lock)
        fixture.write("Podfile", b"# Constructed input; no CocoaPods operation\n")
        initial = copy.deepcopy(fixture.report)
        self.assertNotIn("hanlin_sdk_source", initial, "An initial proof must never be preseeded")
        original_run_path = runpy.run_path
        original_check_output = subprocess.check_output
        original_logged = HQ.logged

        def load(path, *args, **kwargs):
            if Path(path) == fixture.root / "Scripts/CI/hq-stage2-focused-apple.py":
                return vars(HQ)
            return original_run_path(path, *args, **kwargs)

        def capture(*args):
            if args == ("git", "-C", str(vendor), "rev-parse", "HEAD"):
                return config["sefaria_gitlink"]
            return "explicit native observation fixture"

        def installed_lock(argv, *args, **kwargs):
            if argv == ["git", "show", "HEAD:package-lock.json"] and kwargs.get("cwd") == vendor:
                return lock
            return original_check_output(argv, *args, **kwargs)

        def logged(argv, name, report):
            self.assertEqual(argv[1], "Scripts/CI/prepare-hanlin-sdk.py")
            if failure is not None:
                raise failure
            if legacy or "--mode" not in argv:
                # The old caller reaches this explicit command double. It must
                # never start the physical packages-v1 installer during RED.
                fixture.logged_fixture(argv, name, report)
            else:
                # Existing fixture runs the original CLI/parser and HQ receipt
                # checks, doubling only the physical installed-source inspection.
                original_logged(argv, name, report)

        with mock.patch.object(subject, "ROOT", fixture.root), \
                mock.patch.object(HQ, "ROOT", fixture.root), \
                mock.patch.object(HQ, "OUT", fixture.out), \
                mock.patch.object(HQ, "preflight", PreflightFixture(vars(HQ), initial)), \
                mock.patch.object(HQ, "capture", side_effect=capture), \
                mock.patch.object(HQ, "logged", side_effect=logged), \
                mock.patch.object(HQ, "install_real_pods",
                                  side_effect=lambda *a, **k: self.after.append("pods")), \
                mock.patch.object(HQ, "verify_actual_sources",
                                  side_effect=lambda *a, **k: self.after.append("sources")), \
                mock.patch.object(HQ, "authorize_pinned_equatable_macro",
                                  side_effect=lambda *a, **k: self.after.append("macro")), \
                mock.patch.object(subject.routes, "prepare",
                                  side_effect=lambda *a, **k: self.after.append("routes")), \
                mock.patch.object(sys, "platform", "darwin"), \
                mock.patch.object(runpy, "run_path", side_effect=load), \
                mock.patch.object(subprocess, "check_output", side_effect=installed_lock):
            return subject.prepare_existing(fixture.out)

    def assert_refused_before_native_preparation(self, message):
        with self.assertRaisesRegex((RuntimeError, ValueError), message):
            self.prepare()
        self.assertEqual(self.after, [])
        report = json.loads((self.fixture.out / "result.json").read_bytes())
        self.assertEqual(report["status"], "FAIL")
        self.assertFalse(report["app_build_executed"])
        self.assertNotIn("hanlin_sdk_source", report)
        return report

    def legacy(self, explicit):
        if explicit:
            self.fixture.config["hanlin_source_mode"] = "packages-v1"
        else:
            self.fixture.config.pop("hanlin_source_mode")
        self.fixture.output = {"fixture": "legacy original verify-only output"}
        report = self.prepare(legacy=True)
        self.assertEqual(report["hanlin_sdk_source"], self.fixture.output)
        self.assertEqual(self.fixture.calls, [([
            sys.executable, "Scripts/CI/prepare-hanlin-sdk.py", "--sha",
            self.fixture.config["hanlin_gitlink"], "--verify-only", "--output",
            str(self.fixture.out / "hanlin-sdk-inputs.json")], "hanlin-sdk-inputs.log")])
        self.assertEqual(self.after, ["pods", "sources", "macro", "routes"])

    def test_default_legacy_preserves_exact_original_verify_command(self):
        self.legacy(explicit=False)

    def test_explicit_packages_preserves_exact_original_verify_command(self):
        self.legacy(explicit=True)

    def test_source_application_initial_check_publishes_only_verified_managed_proof(self):
        with self.fixture.reviewed_routing_fixture("source-v1") as values:
            output, inspection, source_reader, graph_reader = values
            report = self.prepare()
            self.assertEqual(report["hanlin_sdk_source"], output)
            self.assertEqual(self.after, ["pods", "sources", "macro", "routes"])
            source_reader.assert_called_once_with(self.fixture.root)
            graph_reader.assert_not_called()
            inspection.assert_called_once()
            argv, name = self.fixture.calls[0]
            self.assertEqual(argv[-3:], ["--mode", "application-v1", "--verify-only"])
            self.assertEqual(name, "hanlin-sdk.log")
            self.assertNotIn("--application-contract", argv)
            self.assertNotIn("hanlin_sdk_source", self.fixture.report)

    def test_authenticated_graph_reaches_original_graph_cli_without_legacy_fallback(self):
        with self.fixture.reviewed_routing_fixture("package-graph-v1", graph_protocol=True) as values:
            output, inspection, source_reader, graph_reader = values
            report = self.prepare()
            self.assertEqual(report["hanlin_sdk_source"], output)
            self.assertEqual(self.after, ["pods", "sources", "macro", "routes"])
            source_reader.assert_not_called()
            graph_reader.assert_called_once_with(self.fixture.root)
            inspection.assert_called_once()
            self.assertEqual(inspection.call_args.kwargs["check"], True)
            self.assertEqual(inspection.call_args.kwargs["application_contract"], "package-graph-v1")
            argv, name = self.fixture.calls[0]
            self.assertEqual(argv[-5:], ["--mode", "application-v1", "--verify-only",
                                         "--application-contract", "package-graph-v1"])
            self.assertEqual(name, "hanlin-sdk.log")
            self.assertNotIn("hanlin_sdk_source", self.fixture.report)

    def test_unknown_authenticated_selector_refuses_before_cli_or_pods(self):
        with self.fixture.reviewed_routing_fixture("unsupported-contract") as values:
            _, inspection, source_reader, graph_reader = values
            self.assert_refused_before_native_preparation("Unknown explicit composed application contract")
            self.assertEqual(self.fixture.calls, [])
            inspection.assert_not_called()
            source_reader.assert_not_called()
            graph_reader.assert_not_called()

    def test_missing_managed_marker_refuses_before_cli_or_pods(self):
        with self.fixture.reviewed_routing_fixture("source-v1") as values:
            marker = self.fixture.root / profile_controls["SDK_PATH"] / profile_controls["MARKER"]
            marker.unlink()
            self.assert_refused_before_native_preparation("absent or unmanaged")
            self.assertEqual(self.fixture.calls, [])
            values[1].assert_not_called()

    def test_changed_managed_inventory_refuses_before_pods(self):
        with self.fixture.reviewed_routing_fixture(
                "package-graph-v1", graph_protocol=True, marker_drift=True) as values:
            self.assert_refused_before_native_preparation("differs from the original managed")
            values[1].assert_called_once()
            self.assertEqual(len(self.fixture.calls), 1)

    def test_authenticated_preflight_receipt_mismatch_refuses_before_pods(self):
        with self.fixture.reviewed_routing_fixture(
                "package-graph-v1", graph_protocol=True, preflight_drift=True) as values:
            self.assert_refused_before_native_preparation("authenticated Vendor source preflight")
            values[1].assert_called_once()
            self.assertEqual(len(self.fixture.calls), 1)


if __name__ == "__main__":
    unittest.main()

