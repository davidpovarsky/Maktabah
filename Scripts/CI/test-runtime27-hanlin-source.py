#!/usr/bin/env python3
"""Focused consumer routing controls; no installer, SDK or native acceptance.

Reuse the existing Release, prepared-input and HQ/source fixtures. Application
positives replace full Vendor admission with a labelled observer that delegates
to the original composed application observation. Its installed check and the
positive graph reader are doubles; the pending graph reader remains original.
"""
import contextlib
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import plistlib
import runpy
import subprocess
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent


def load(name):
    spec = importlib.util.spec_from_file_location("hanlin_control_" + name.replace("-", "_"),
                                                HERE / (name + ".py"))
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


adapter = load("runtime27_hanlin_source")
release_fixtures = load("test-runtime27-release-gate")
debug_fixtures = load("test-runtime27-debug-consumer")
hq_fixtures = load("test-hq-hanlin-application-profile")
gate = release_fixtures.gate
debug = debug_fixtures.driver


class HanlinConsumerRoutingControls(unittest.TestCase):
    def original_case(self, cls):
        value = cls(methodName="runTest")
        value.setUp()
        self.addCleanup(value.doCleanups)
        return value

    def application_dependencies(self):
        fixture = self.original_case(hq_fixtures.HQApplicationProfile)
        return {"hanlin_sdk_source": copy.deepcopy(fixture.receipt),
                "hanlin_source_mode": "application-v1", "hanlin_application_contract": "source-v1"}

    @contextlib.contextmanager
    def application(self, selection="source-v1", *, graph_protocol=False,
                    marker_drift=False, after_observation=None, pending_graph=False):
        """Real Git/reader/marker boundaries; upstream admission is a double."""
        f = self.original_case(hq_fixtures.HQApplicationProfile)
        try:
            with f.reviewed_routing_fixture(selection, graph_protocol=graph_protocol,
                                             marker_drift=marker_drift, pending_graph=pending_graph) as values:
                proof, inspection, legacy, graph = values
                for path in adapter.APPLICATION_IMPLEMENTATIONS:
                    f.write(path, (HERE / Path(path).name).read_bytes())
                f.write("Scripts/CI/hq-stage2-focused-apple.py",
                        (HERE / "hq-stage2-focused-apple.py").read_bytes())
                f.write(adapter.INPUTS, (json.dumps(f.config) + "\n").encode())
                lock = "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
                f.write(lock, (json.dumps({"pins": [{"identity": "routing-fixture",
                    "state": {"revision": "1" * 40}}]}) + "\n").encode())
                f.git("add", "Scripts", "Maktabah.xcodeproj")
                f.git("-c", "user.name=Consumer routing fixture", "-c", "user.email=fixture@localhost",
                      "-c", "commit.gpgSign=false", "-c", "core.hooksPath=/dev/null",
                      "commit", "--quiet", "--allow-empty", "-m", "Original consumer fixture inputs")
                binding = runpy.run_path(str(f.root / "Scripts/CI/final_integration_source.py"))
                composed = binding["composed_vendor_module"]()
                original = runpy.run_path(str(f.root / "Scripts/CI/hanlin_application_source.py"))
                f.source_plan_calls = []

                def observed_plan(root, config):
                    f.source_plan_calls.append((root, copy.deepcopy(config)))
                    self.assertEqual(config, f.config)
                    reference = {"manifest": f.report["reviewed_vendor_source"]["manifest"],
                                 "sha256": f.report["reviewed_vendor_source"]["manifest_sha256"]}
                    review = composed["load_application_review"](root, reference, binding)
                    observed, marker_sha = composed["original_application_observation"](
                        root, review, binding)
                    admitted = copy.deepcopy(f.report["reviewed_vendor_source"])
                    admitted.update(original_hanlin_application=observed,
                                    original_hanlin_marker_sha256=marker_sha)
                    if after_observation:
                        after_observation(f)
                    return admitted

                with mock.patch.dict(binding, reviewed_vendor_source_plan=observed_plan), \
                        mock.patch.dict(original, prepare_application=inspection):
                    yield f, proof, inspection, legacy, graph
        finally:
            f.doCleanups()

    def test_application_artifact_pin_preserves_whole_proof_and_acceptance(self):
        # Baseline must fail with the actual legacy KeyError('sha'), before any
        # candidate-format success is claimed. The entire UI packet is a fixture.
        f = self.original_case(release_fixtures.ReleaseGateTests)
        root_patch = mock.patch.dict(gate["verify_artifact_evidence"].__globals__, ROOT=f.root)
        root_patch.start()
        self.addCleanup(root_patch.stop)
        f.required_inputs.update(self.application_dependencies())
        f.sdk_before = copy.deepcopy(f.required_inputs["hanlin_sdk_source"])
        f.sdk_after = copy.deepcopy(f.sdk_before)
        f.build.update(hanlin_gitlink=f.sdk_before["revision"],
                       hanlin_sdk_source=copy.deepcopy(f.sdk_before))
        self.assertEqual(f.check()["required_ui_passed"], 1)
        self.assertNotIn("sha", f.sdk_before)
        f.sdk_after["inventory"]["Fixture.swift"]["bytes"] = 1
        with self.assertRaisesRegex(ValueError, "SDK source proof"):
            f.check()
        f.sdk_after = copy.deepcopy(f.sdk_before)
        f.build["hanlin_sdk_source"]["profileQualification"] = {}
        with self.assertRaisesRegex(ValueError, "Hanlin source"):
            f.check()
        f.build["hanlin_sdk_source"] = copy.deepcopy(f.sdk_before)
        f.result["full_release_acceptance"] = False
        with self.assertRaisesRegex(ValueError, "full real UI"):
            f.check()

    def test_prepared_application_pin_keeps_post_preparation_guards(self):
        f = self.original_case(release_fixtures.PreparedInputTests)
        f.actual_dependencies.update(self.application_dependencies())
        approval = json.loads(f.approval.read_bytes())
        approval["tested_build_report"]["hanlin_sdk_source"] = copy.deepcopy(
            f.actual_dependencies["hanlin_sdk_source"])
        f.approval.write_text(json.dumps(approval))
        result = f.check()  # Existing tool and source-auditor doubles only.
        self.assertEqual(result["status"], "RELEASE_UI_INPUTS_PASS")
        self.assertEqual(result["hanlin_sdk_sha"], f.actual_dependencies["hanlin_sdk_source"]["revision"])
        self.assertNotIn("sha", f.actual_dependencies["hanlin_sdk_source"])
        (f.root / "Pods/ExpoModulesProvider.swift").write_bytes(b"Changed accepted provider\n")
        with self.assertRaisesRegex(ValueError, "Generated Expo"):
            f.check()

    def test_candidate_dispatch_preserves_legacy_and_original_application_observer(self):
        legacy = debug_fixtures.OriginalSourcePreflightFixture()
        self.addCleanup(legacy.temporary.cleanup)
        # The original source fixture owns real clean package Git repositories.
        subprocess.run(["git", "-C", str(legacy.root), "update-index", "--add", "--cacheinfo",
                        "160000," + legacy.pin + ",Vendor/HanlinSDK"], check=True, timeout=20)
        subprocess.run(["git", "-C", str(legacy.root), "-c", "user.name=Consumer fixture",
                        "-c", "user.email=fixture@localhost", "-c", "commit.gpgSign=false",
                        "-c", "core.hooksPath=/dev/null", "commit", "--quiet", "-m", "Fixture Gitlink"],
                       check=True, timeout=20)
        function = gate["candidate_dependency_requirements"]
        with mock.patch.dict(function.__globals__, ROOT=legacy.root), \
                mock.patch.dict(gate["HANLIN_SOURCE"], verify_application_source=mock.Mock(
                    side_effect=AssertionError("Legacy must not run Vendor admission"))):
            result = function()
        self.assertEqual(result["hanlin_sdk_source"], legacy.build["hanlin_sdk_source"])
        self.assertEqual(set(result), {"package_pins", "package_resolved_sha256", "hanlin_sdk_source"})
        legacy.temporary.cleanup()
        for selection, graph_protocol in (("source-v1", False), ("package-graph-v1", True)):
            with self.subTest(selection=selection), self.application(
                    selection, graph_protocol=graph_protocol) as (f, proof, inspection, _, _), \
                    mock.patch.dict(function.__globals__, ROOT=f.root):
                result = function()
                self.assertEqual(result["hanlin_sdk_source"], proof)
                self.assertEqual(result["hanlin_application_contract"], selection)
                self.assertEqual(adapter.proof_pin(result), f.config["hanlin_gitlink"])
                self.assertEqual(len(f.source_plan_calls), 1)
                inspection.assert_called_once_with(f.root, f.config["hanlin_gitlink"],
                                                    check=True, application_contract=selection)

    def test_original_pending_graph_refuses_before_installed_check(self):
        with self.application("package-graph-v1", pending_graph=True) as (f, _, inspection, legacy, graph), \
                mock.patch.dict(gate["candidate_dependency_requirements"].__globals__, ROOT=f.root):
            with self.assertRaisesRegex(ValueError, "contract is unbound"):
                gate["candidate_dependency_requirements"]()
            graph.assert_called_once_with(f.root)
            legacy.assert_not_called()
            inspection.assert_not_called()

    def test_unknown_modes_schemas_and_synthetic_sha_have_no_fallback(self):
        valid = self.application_dependencies()
        self.assertEqual(adapter.proof_pin(valid), valid["hanlin_sdk_source"]["revision"])
        mutations = (
            ("mode", lambda v: v.update(hanlin_source_mode="automatic")),
            ("selector", lambda v: v.update(hanlin_application_contract="unknown")),
            ("schema", lambda v: v["hanlin_sdk_source"].update(schema="unreviewed")),
            ("synthetic-sha", lambda v: v["hanlin_sdk_source"].update(sha=v["hanlin_sdk_source"]["revision"])),
            ("missing-revision", lambda v: v["hanlin_sdk_source"].pop("revision")),
            ("legacy-fallback", lambda v: v.pop("hanlin_source_mode")),
        )
        for name, change in mutations:
            value = copy.deepcopy(valid)
            change(value)
            with self.subTest(name=name), self.assertRaises(ValueError):
                adapter.proof_pin(value)
        with self.assertRaisesRegex(ValueError, "Unknown original Hanlin source mode"):
            adapter.source_mode({"hanlin_source_mode": "automatic"})

    def test_original_marker_and_imported_implementation_drift_refuse(self):
        with self.application(marker_drift=True) as (f, _, _, _, _):
            with self.assertRaisesRegex(RuntimeError, "observation or marker changed"):
                adapter.verify_application_source(f.root, f.config)

        def change_adapter(f):
            path = f.root / "Scripts/CI/runtime27_hanlin_source.py"
            path.write_bytes(path.read_bytes() + b"\n# changed during original observation\n")

        with self.application(after_observation=change_adapter) as (f, _, _, _, _):
            with self.assertRaisesRegex(ValueError, "Uncommitted Hanlin consumer input"):
                adapter.verify_application_source(f.root, f.config)

    def imported_fixture(self, f, proof):
        """Join the original source/package auditor to the managed-proof fixture."""
        f.write(".gitignore", b"/Vendor/HanlinSDK/\n/build/\n")
        f.write("Source/current.swift", b"// Tracked consumer fixture\n")
        f.write("Source/PrivacyInfo.xcprivacy", plistlib.dumps({"NSPrivacyTracking": False}))
        f.write("Vendor/current.txt", b"Tracked consumer Vendor fixture\n")
        package = f.root / "build/SourcePackages/checkouts/original-fixture"
        f.write("build/SourcePackages/checkouts/original-fixture/Source.swift", b"// Real package fixture\n")
        package_pin = debug_fixtures.OriginalSourcePreflightFixture.repository(package)
        lock = "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        f.write(lock, (json.dumps({"pins": [{"identity": "original-fixture",
            "state": {"revision": package_pin}}]}) + "\n").encode())
        f.git("add", ".gitignore", "Source", "Vendor/current.txt", "Maktabah.xcodeproj")
        f.git("-c", "user.name=Imported application fixture", "-c", "user.email=fixture@localhost",
              "-c", "commit.gpgSign=false", "-c", "core.hooksPath=/dev/null",
              "commit", "--quiet", "-m", "Original source and package fixture")
        hq = runpy.run_path(str(f.root / "Scripts/CI/hq-stage2-focused-apple.py"))
        consumer = runpy.run_path(str(f.root / "Scripts/CI/runtime27_hanlin_source.py"))
        build = {"package_pins": {"original-fixture": package_pin},
                 "hanlin_sdk_source": copy.deepcopy(proof), "fixture_only": "No SDK/App/native acceptance"}
        f.write(debug.BUILD_RESULT, (json.dumps(build) + "\n").encode())
        expected = {}
        for row in f.git("ls-tree", "-r", "-z", "HEAD", "--", "Source", "Vendor").split(b"\0"):
            if row:
                meta, name = row.split(b"\t", 1)
                if meta.split()[1] == b"blob":
                    expected[name.decode()] = meta.split()[2].decode()
        f.write("build/hq-stage2/actual-source-inputs.json", (json.dumps(expected, indent=2) + "\n").encode())
        before = {name: (f.root / name).read_bytes() for name in
                  (debug.BUILD_RESULT, "build/hq-stage2/actual-source-inputs.json")}
        return hq, consumer, package, before

    def imported_call(self, f, modules, *, label="application"):
        origin = object()  # The separate authenticated factory remains a double here.
        evidence = f.root / "build/consumer-source" / label
        with mock.patch.object(debug, "module", side_effect=lambda root, name: modules[name]), \
                mock.patch.object(debug.private_handoff, "recheck_debug_origin") as live:
            result = debug.preflight_imported_original_sources(f.root, origin, evidence)
            self.assertEqual(live.call_count, 2)
            self.assertTrue(all(c.args == (origin, f.root) for c in live.call_args_list))
        return result

    def test_imported_application_preserves_source_audit_and_live_origin(self):
        # Baseline must specifically reject the genuine revision-format record
        # at its old sha-only comparison. No native dispatch is involved.
        with self.application() as (f, proof, inspection, _, _):
            hq, consumer, _, before = self.imported_fixture(f, proof)
            original_out = hq["verify_actual_sources"].__globals__["OUT"]
            result = self.imported_call(f, {
                "hq-stage2-focused-apple.py": hq, "runtime27_hanlin_source.py": consumer,
                "prepare-hanlin-sdk.py": runpy.run_path(str(f.root / "Scripts/CI/prepare-hanlin-sdk.py"))})
            self.assertEqual(result["status"], "ORIGINAL_SOURCE_PACKAGE_AND_HANLIN_PREFLIGHT_PASS")
            self.assertEqual(hq["verify_actual_sources"].__globals__["OUT"], original_out)
            self.assertEqual({name: (f.root / name).read_bytes() for name in before}, before)
            self.assertEqual(debug.read(f.root / result["hanlin_verify"]["path"]), proof)
            self.assertTrue(set(adapter.APPLICATION_IMPLEMENTATIONS) <= set(result["verifier_implementations"]))
            self.assertFalse(result["package_install_or_resolution_performed"])
            self.assertFalse(result["native_acceptance"])
            inspection.assert_called_once_with(f.root, f.config["hanlin_gitlink"],
                                                check=True, application_contract="source-v1")

    def test_imported_application_refuses_package_proof_and_producer_drift(self):
        for change in ("package", "proof", "implementation", "producer"):
            def after(f):
                if change == "producer":
                    path = f.root / debug.BUILD_RESULT
                    path.write_bytes(path.read_bytes() + b" \n")

            with self.subTest(change=change), self.application(after_observation=after) as (f, proof, inspection, _, _):
                hq, consumer, package, before = self.imported_fixture(f, proof)
                if change == "package":
                    (package / "Source.swift").write_bytes(b"Unaccepted package source\n")
                elif change == "proof":
                    path = f.root / debug.BUILD_RESULT
                    build = json.loads(path.read_bytes())
                    build["hanlin_sdk_source"]["inventory"]["Fixture.swift"]["bytes"] = 1
                    path.write_text(json.dumps(build))
                elif change == "implementation":
                    path = f.root / "Scripts/CI/runtime27_hanlin_source.py"
                    path.write_bytes(path.read_bytes() + b"\n# uncommitted input\n")
                pattern = {"package": "Pinned package", "proof": "differs from the successful build",
                           "implementation": "differs from committed source",
                           "producer": "Producer source receipts changed"}[change]
                with self.assertRaisesRegex(RuntimeError, pattern):
                    self.imported_call(f, {"hq-stage2-focused-apple.py": hq,
                                          "runtime27_hanlin_source.py": consumer})
                if change in ("package", "implementation"):
                    inspection.assert_not_called()
                self.assertEqual(hq["verify_actual_sources"].__globals__["OUT"], f.root / "build/hq-stage2")


if __name__ == "__main__":
    unittest.main()
