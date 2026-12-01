"""Portable negative controls only; these never represent native XCTest runs."""
import copy
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import uuid

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
from runtime27_hosted_inputs import (
    BUNDLE, TARGET, MENU_CASES, MENU_COMMENTARY_ENV, MENU_SOURCE_INPUTS,
    V40_RELEASE, V40_DATABASE_BYTES, V40_DATABASE_SHA256,
    immutable_app_inputs, original_menu_commentary_input, projected_test_run, publish_projection,
)


class HostedInputControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.products = Path(self.temporary.name)
        self.app = self.products / "Debug-iphonesimulator/Maktabah.app"
        (self.app / "PlugIns" / (TARGET + ".xctest")).mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": BUNDLE, "CFBundleExecutable": "Maktabah"}))
        (self.app / "Maktabah").write_bytes(b"portable input-control fixture, not an app")
        (self.app / "main.jsbundle").write_bytes(b"portable source-control fixture")
        self.target = {"TestHostPath": "__TESTROOT__/Debug-iphonesimulator/Maktabah.app",
            "TestBundlePath": "__TESTHOST__/PlugIns/" + TARGET + ".xctest",
            "EnvironmentVariables": {"ORIGINAL_FIELD": "unchanged"}, "IsUITestBundle": False}
        self.document = {TARGET: self.target, "__xctestrun_metadata__": {"FormatVersion": 1}}

    def project(self, document=None, namespace=None, *, commentary_locator_json=None):
        original = self.products / "original.xctestrun"
        raw = plistlib.dumps(document or self.document)
        original.write_bytes(raw)
        destination = self.products / (str(uuid.uuid4()) + ".xctestrun")
        result = projected_test_run(original, destination, self.products, self.app,
                                    namespace or str(uuid.uuid4()), commentary_locator_json=commentary_locator_json)
        self.assertEqual(original.read_bytes(), raw)
        return result, plistlib.loads(destination.read_bytes())

    def test_all_original_and_new_hosted_menu_cases_are_required(self):
        self.assertEqual(MENU_CASES, (
            "SystemMenuNativeAcceptanceTests/testEveryOriginalCatalogNodeSurvivesProductionLazyExpansion",
            "SystemMenuNativeAcceptanceTests/testOriginalReaderTOCRebuildsAndRejectsRetiredTabLease",
            "SystemMenuNativeAcceptanceTests/testTwoRealScenesRouteNativeCommandsOnlyToFocusedReader",
            "SystemMenuNativeAcceptanceTests/testActualReaderAbsenceDisablesReaderAndTabCommands",
            "SystemMenuNativeAcceptanceTests/testOriginalSavedPositionsRemainDistinctAndDeletedBookmarkCannotNavigate",
            "SystemMenuNativeAcceptanceTests/testOriginalCommentaryMenuRetiresAfterSameTabPassageABA",
        ))

    @staticmethod
    def admitted_corpus():
        # Portable admission-shape fixture only; never an installed-app claim.
        return {"release_id": V40_RELEASE, "bytes": V40_DATABASE_BYTES,
                "sha256": V40_DATABASE_SHA256, "book_count": 8259,
                "native_installation": {"path": "portable-control-not-native.json"}}

    def test_retained_original_exact_line_and_next_unit_supply_only_inputs(self):
        value = original_menu_commentary_input(ROOT, self.admitted_corpus())
        self.assertEqual(json.loads(value["locator_json"]),
                         {"backend": "otzaria", "workKey": "book:1",
                          "position": {"kind": "legacyLine", "integer": 1182}})
        self.assertEqual(value["recorded_relationship"]["linkID"], 7899758)
        self.assertEqual(value["reading_unit"]["unitID"], "toc:39")
        self.assertEqual(value["next_reading_unit"],
                         {"unitID": "toc:40", "unitStartLineIndex": 1189, "unitEndLineIndex": 1212})
        self.assertEqual({row["path"]: row["sha256"] for row in value["source_evidence"]},
                         MENU_SOURCE_INPUTS)
        self.assertFalse(value["native_acceptance"])

    def test_wrong_or_missing_native_corpus_admission_cannot_supply_commentary(self):
        for key, value in (("release_id", 1), ("bytes", 1), ("sha256", "f" * 64),
                           ("book_count", 10), ("native_installation", None)):
            corpus = self.admitted_corpus()
            corpus[key] = value
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, "actual full-v40"):
                original_menu_commentary_input(ROOT, corpus)
        with self.assertRaisesRegex(ValueError, "actual full-v40"):
            original_menu_commentary_input(ROOT, {})

    def test_changed_retained_source_witness_is_rejected(self):
        root = self.products / "witness-mutation"
        for name in MENU_SOURCE_INPUTS:
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((ROOT / name).read_bytes())
        first = root / next(iter(MENU_SOURCE_INPUTS))
        first.write_bytes(first.read_bytes() + b"\n")
        with self.assertRaisesRegex(ValueError, "source witness changed"):
            original_menu_commentary_input(root, self.admitted_corpus())

    def test_original_commentary_input_is_forwarded_without_rewriting_other_host_inputs(self):
        value = original_menu_commentary_input(ROOT, self.admitted_corpus())
        original = copy.deepcopy(self.document)
        result, output = self.project(commentary_locator_json=value["locator_json"])
        target = output[TARGET]
        target.pop("CommandLineArguments")
        target["EnvironmentVariables"].pop("OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE")
        self.assertEqual(target["EnvironmentVariables"].pop(MENU_COMMENTARY_ENV), value["locator_json"])
        self.assertEqual(output, original)
        self.assertEqual(result["commentary_locator_sha256"],
                         hashlib.sha256(value["locator_json"].encode()).hexdigest())

    def test_inherited_commentary_override_is_rejected(self):
        self.target["EnvironmentVariables"][MENU_COMMENTARY_ENV] = '{"untrusted":"inherited"}'
        with self.assertRaisesRegex(ValueError, "inherited native acceptance"):
            self.project()

    def test_wrong_backend_root_or_malformed_commentary_input_is_rejected(self):
        valid = {"backend": "otzaria", "workKey": "book:1",
                 "position": {"kind": "legacyLine", "integer": 1182}}
        invalid = [
            {**valid, "backend": "sefaria"},
            {**valid, "workKey": "Genesis"},
            {**valid, "position": {"kind": "canonicalRef", "string": "Genesis 38"}},
            {**valid, "position": {"kind": "legacyLine", "integer": 0}},
            {**valid, "position": {"kind": "legacyLine", "integer": True}},
            {**valid, "extra": "unreviewed"},
        ]
        for value in invalid:
            with self.subTest(value=value), self.assertRaises(ValueError):
                self.project(commentary_locator_json=json.dumps(value))
        with self.assertRaises(ValueError):
            self.project(commentary_locator_json="not-json")

    def test_only_host_arguments_and_one_environment_key_change(self):
        original = copy.deepcopy(self.document)
        result, output = self.project()
        projected = output[TARGET]
        self.assertIn("-studyWorkspaceTestingNamespace", projected.pop("CommandLineArguments"))
        self.assertEqual(projected["EnvironmentVariables"].pop("OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE"), "1")
        self.assertEqual(output, original)
        self.assertFalse(result["ui_acceptance"])

    def test_original_version_two_target_is_supported_without_rewriting_config(self):
        self.target["BlueprintName"] = TARGET
        original = {"__xctestrun_metadata__": {"FormatVersion": 2},
            "TestConfigurations": [{"Name": "Debug", "IsEnabled": True, "TestTargets": [self.target]}]}
        _, output = self.project(original)
        target = output["TestConfigurations"][0]["TestTargets"][0]
        target.pop("CommandLineArguments")
        target["EnvironmentVariables"].pop("OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE")
        self.assertEqual(output, original)

    def test_wrong_host_cannot_borrow_the_native_bundle(self):
        self.target["TestHostPath"] = "__TESTROOT__/Foreign.app"
        with self.assertRaisesRegex(ValueError, "exact original app"):
            self.project()

    def test_external_native_bundle_is_rejected(self):
        self.target["TestBundlePath"] = "/tmp/Foreign.xctest"
        with self.assertRaisesRegex(ValueError, "genuine native XCTest"):
            self.project()

    def test_ui_bundle_cannot_claim_hosted_acceptance(self):
        self.target["IsUITestBundle"] = True
        with self.assertRaisesRegex(ValueError, "UI bundle"):
            self.project()

    def test_skipped_or_selected_cases_are_not_inherited(self):
        for key in ("SkipTestIdentifiers", "OnlyTestIdentifiers"):
            with self.subTest(key=key):
                target = copy.deepcopy(self.target)
                target[key] = ["SystemMenuNativeAcceptanceTests/testEveryOriginalCatalogNodeSurvivesProductionLazyExpansion"]
                with self.assertRaisesRegex(ValueError, "filtered/skipped"):
                    self.project({TARGET: target, "__xctestrun_metadata__": {"FormatVersion": 1}})

    def test_foreign_namespace_and_existing_arguments_are_rejected(self):
        with self.assertRaises(ValueError):
            self.project(namespace="a-user-workspace")
        self.target["CommandLineArguments"] = ["-smokeBypassBootstrap"]
        with self.assertRaisesRegex(ValueError, "existing host arguments"):
            self.project()

    def test_an_extra_target_is_rejected(self):
        self.document["OtherTests"] = copy.deepcopy(self.target)
        with self.assertRaisesRegex(ValueError, "only the genuine"):
            self.project()

    def test_native_plugin_and_signature_do_not_hide_original_resource_mutation(self):
        # This is only a resource-boundary control. The real Mach-O/signature
        # comparison is independently exercised on Apple's compiler/codesign.
        with patch("runtime27_hosted_inputs.macho_identity", return_value={"portable_fixture": True}):
            before = immutable_app_inputs(self.app)
            (self.app / "_CodeSignature").mkdir()
            (self.app / "_CodeSignature/CodeResources").write_bytes(b"signature may change when native tests are embedded")
            (self.app / "PlugIns" / (TARGET + ".xctest") / "native-test-fixture").write_bytes(b"not native execution")
            self.assertEqual(immutable_app_inputs(self.app), before)
            (self.app / "main.jsbundle").write_bytes(b"changed original resource")
            self.assertNotEqual(immutable_app_inputs(self.app), before)

    def test_failed_receipt_publication_restores_original_project(self):
        import os
        project = self.products / "project.pbxproj"
        before, after = b"actual-before", b"reviewed-after"
        project.write_bytes(before)
        receipt = self.products / "projection.json"
        replace = os.replace
        def fail_receipt(source, destination):
            if Path(destination) == receipt:
                raise OSError("controlled receipt publication failure")
            return replace(source, destination)
        with patch("runtime27_hosted_inputs.os.replace", side_effect=fail_receipt):
            with self.assertRaisesRegex(OSError, "controlled receipt"):
                publish_projection(project, before, after, receipt, {"reviewed": True})
        self.assertEqual(project.read_bytes(), before)
        self.assertFalse(receipt.exists())

    def test_failed_publication_never_overwrites_another_writer(self):
        import os
        project = self.products / "project.pbxproj"
        project.write_bytes(b"actual-before")
        receipt = self.products / "projection.json"
        replace = os.replace
        def foreign_writer(source, destination):
            if Path(destination) == receipt:
                project.write_bytes(b"foreign-owner")
                raise OSError("controlled independent writer")
            return replace(source, destination)
        with patch("runtime27_hosted_inputs.os.replace", side_effect=foreign_writer):
            with self.assertRaisesRegex(ValueError, "another actor"):
                publish_projection(project, b"actual-before", b"reviewed-after", receipt, {})
        self.assertEqual(project.read_bytes(), b"foreign-owner")

    def test_prior_transaction_is_preserved_and_blocks_publication(self):
        project = self.products / "project.pbxproj"
        project.write_bytes(b"actual-before")
        previous = self.products / ".otzaria-hosted-tests-pbx.tmp"
        previous.write_bytes(b"prior-owner")
        with self.assertRaisesRegex(ValueError, "prior project"):
            publish_projection(project, b"actual-before", b"reviewed-after", self.products / "projection.json", {})
        self.assertEqual(project.read_bytes(), b"actual-before")
        self.assertEqual(previous.read_bytes(), b"prior-owner")


class HostedCommandCustodyControls(unittest.TestCase):
    def setUp(self):
        # Execute the real command wrapper with controlled launch failures.
        # No native command, simulator or acceptance result is simulated here.
        self.driver = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-hosted-source-inputs.py"))
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.output = self.root / "build/artifacts/runtime27-hosted"
        self.output.mkdir(parents=True)
        self.producer = self.driver["Producer"].__new__(self.driver["Producer"])
        self.producer.controller = self.driver["runtime27_interruption"].InterruptController()
        self.producer.report = {"status": "FAIL"}
        self.globals = self.producer.run.__globals__
        self.patcher = patch.dict(self.globals, {
            "ROOT": self.root, "OUT": self.output,
            "module": lambda name: {"xcodebuild_environment": lambda command, extra: {}},
        })
        self.patcher.start()
        self.addCleanup(self.patcher.stop)

    def test_launch_failure_retains_attempt_before_popen(self):
        import json
        command = ["controlled-nonexistent-native-command"]
        def fail_launch(*args, **kwargs):
            recorded = json.loads((self.output / "RESULT.json").read_bytes())["commands"][0]
            self.assertEqual(recorded["status"], "RUNNING")
            self.assertEqual(recorded["command"], command)
            raise FileNotFoundError("controlled launch failure")
        with patch.object(self.driver["subprocess"], "Popen", side_effect=fail_launch):
            with self.assertRaises(FileNotFoundError):
                self.producer.run(command, "launch-failure", 1)
        recorded = json.loads((self.output / "RESULT.json").read_bytes())["commands"][0]
        self.assertEqual(recorded["status"], "FAIL")
        self.assertEqual(recorded["error"]["type"], "FileNotFoundError")
        self.assertIsNone(recorded["returncode"])

    def test_timeout_retains_command_and_owned_stop_receipt(self):
        import json
        from unittest.mock import Mock
        command = ["controlled-native-timeout"]
        process = Mock(returncode=-15)
        process.wait.side_effect = subprocess.TimeoutExpired(command, 1)
        with patch.object(self.driver["subprocess"], "Popen", return_value=process), \
             patch.object(self.driver["runtime27_interruption"], "stop_owned_process_group",
                          return_value={"controlled_owned_stop": True}) as stop:
            with self.assertRaises(subprocess.TimeoutExpired):
                self.producer.run(command, "timeout", 1)
        stop.assert_called_once_with(process)
        recorded = json.loads((self.output / "RESULT.json").read_bytes())["commands"][0]
        self.assertEqual(recorded["command"], command)
        self.assertEqual(recorded["status"], "FAIL")
        self.assertEqual(recorded["error"]["type"], "TimeoutExpired")
        self.assertEqual(recorded["returncode"], -15)
        self.assertEqual(json.loads((self.output / "timeout.interruption.json").read_bytes()),
                         {"controlled_owned_stop": True})


if __name__ == "__main__":
    unittest.main()
