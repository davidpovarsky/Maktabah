"""Source-only routing controls; no Apple execution or acceptance is simulated."""
import argparse
import ast
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import uuid
import zipfile

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
SPEC = importlib.util.spec_from_file_location("study_layout_native_control", CI / "study-layout-native.py")
producer = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(producer)
gate = producer.gate
BASELINE = "2a87bd86498001e39f2aeef2ef33f2dc7d8bbe5e"


class LocalProducerControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="study22-source-control-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        (self.root / "build").mkdir()
        for name, value in (("ROOT", self.root), ("BASE", self.root / "build/artifacts/study-layout"),
                            ("CORE", self.root / "build/artifacts/study-layout/evidence"),
                            ("RAW", self.root / "build/artifacts/study-layout/raw")):
            change = patch.object(producer, name, value)
            change.start()
            self.addCleanup(change.stop)

    def args(self, **changes):
        values = {"source_asset": None, "local_release_provenance": "build/parent.json",
                  "local_release_provenance_sha256": "a" * 64, "local_output": "build/study-layout-local01",
                  "local_source_package": "build/source.zip", "local_source_package_sha256": "b" * 64,
                  "local_source_oracle": "build/study-layout-source-oracle/study-layout-oracle.json",
                  "local_source_embedded": "build/artifacts/embedded-original"}
        values.update(changes)
        return argparse.Namespace(**values)

    def local_paths(self):
        producer.BASE = self.root / "build/study-layout-local01"
        producer.CORE, producer.RAW = producer.BASE / "evidence", producer.BASE / "raw"
        producer.CORE.mkdir(parents=True)
        producer.RAW.mkdir()

    def test_routes_require_complete_disjoint_inputs(self):
        self.assertTrue(producer.local_arguments(self.args()))
        hosted = self.args(**{key: None for key in vars(self.args()) if key.startswith("local_")}, source_asset="{}")
        self.assertFalse(producer.local_arguments(hosted))
        for changes in ({"source_asset": "{}"}, {"local_release_provenance": None},
                        {"local_source_embedded": None}, {"local_source_package_sha256": "bad"},
                        {"local_release_provenance_sha256": "A" * 64}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                producer.local_arguments(self.args(**changes))

    def test_output_cannot_overlap_sealed_roots_or_existing_attempt(self):
        for name in ("build/artifacts/study-layout", "build/hq-stage2", "build/study-layout-source-oracle",
                     "build/DerivedData", "build/study-layout-local01/child", "../escape", "/tmp/escape"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                producer.local_arguments(self.args(local_output=name))
        target = self.root / "build/study-layout-local01"
        target.mkdir()
        with self.assertRaises(ValueError):
            producer.local_arguments(self.args())
        target.rmdir()
        target.symlink_to(self.root / "build")
        with self.assertRaises(ValueError):
            producer.local_arguments(self.args())

    def test_absolute_inputs_normalize_only_inside_repository(self):
        args = self.args(local_release_provenance=str(self.root / "build/parent.json"),
                         local_source_package=str(self.root / "build/source.zip"))
        self.assertTrue(producer.local_arguments(args))
        self.assertEqual(args.local_release_provenance, "build/parent.json")
        self.assertEqual(args.local_source_package, "build/source.zip")
        for changes in ({"local_source_package": "/outside/source.zip"},
                        {"local_source_package": "build/../source.zip"},
                        {"local_source_oracle": "../oracle.json"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                producer.local_arguments(self.args(**changes))
        (self.root / "build/source.zip").symlink_to(self.root / "elsewhere.zip")
        with self.assertRaises(ValueError):
            producer.local_arguments(self.args())

    def test_fixture_cwd_preserves_parent_marker_and_reports(self):
        self.local_paths()
        marker = self.root / "sim_udid.txt"
        marker.write_text("unrelated-parent-device")
        reports = self.root / "build/artifacts"
        reports.mkdir()
        saved = {}
        calls = []
        for label in ("13", "phone"):
            name = "miniTest10-native-fixture-install-" + label + ".json"
            saved[name] = b"original sealed parent fixture\n"
            (reports / name).write_bytes(saved[name])

        def fixture(command, log, **kwargs):
            calls.append((command, kwargs["cwd"]))
            role = "ipad" if command[-1] == "13" else "iphone"
            cwd = producer.BASE / "fixture-work" / role
            self.assertEqual(kwargs["cwd"], cwd)
            self.assertEqual(command[:2], [sys.executable, str(self.root / "Scripts/CI/prepare-faithful-ipad-fixtures.py")])
            target = cwd / ("build/artifacts/miniTest10-native-fixture-install-" + command[-1] + ".json")
            target.parent.mkdir(parents=True)
            target.write_text(json.dumps({"CONTROL_ONLY": True, "udid": (cwd / "sim_udid.txt").read_text()}))
            return 0

        with patch.object(producer.subprocess, "run"), patch.object(producer, "run", side_effect=fixture), \
             patch.object(producer, "container", return_value=self.root / "unit-container"):
            for label in ("13", "phone"):
                udid = str(uuid.uuid4())
                producer.provision({"udid": udid}, self.root / "unit-app", label, local=True)
                role = "ipad" if label == "13" else "iphone"
                retained = json.loads((producer.CORE / role / "fixture.json").read_bytes())
                self.assertEqual(retained["udid"], udid)
        self.assertEqual(marker.read_text(), "unrelated-parent-device")
        self.assertEqual({name: (reports / name).read_bytes() for name in saved}, saved)
        self.assertEqual(len(calls), 2)

    def test_archive_intake_requires_exact_hash_and_original_source_validator(self):
        self.local_paths()
        original = self.root / "build/source.zip"
        with zipfile.ZipFile(original, "x") as archive:
            archive.writestr("CONTROL_ONLY.txt", "Source-only archive routing fixture; not native evidence.")
        args = self.args(local_source_package_sha256=gate.digest(original))
        parent = {"source": {"CONTROL_ONLY": True}}
        proof = {"CONTROL_ONLY": "original source helper delegation"}
        with patch.object(gate, "local_source_binding", return_value=proof, create=True) as binding, \
             patch.object(gate, "verify_input_package", return_value={"CONTROL_ONLY": True}) as package:
            result = producer.local_source(args, parent)
            self.assertEqual(result, {"CONTROL_ONLY": True})
            binding.assert_called_once_with(self.root, parent, producer.BASE / "original-source-package.zip",
                args.local_source_package_sha256, args.local_source_oracle, args.local_source_embedded, producer.CORE / "source")
            package.assert_called_once_with(producer.CORE / "source", parent["source"])
        self.assertEqual((producer.BASE / "original-source-package.zip").read_bytes(), original.read_bytes())
        self.assertEqual(json.loads((producer.CORE / "source-local.json").read_bytes()), proof)
        self.assertFalse((producer.CORE / "RESULT.json").exists())

    def test_bad_archive_cannot_create_source_or_acceptance(self):
        self.local_paths()
        (self.root / "build/source.zip").write_bytes(b"not the requested source package")
        with self.assertRaises(ValueError):
            producer.local_source(self.args(), {"source": {}})
        self.assertFalse((producer.BASE / "original-source-package.zip").exists())
        self.assertFalse((producer.CORE / "source").exists())
        self.assertFalse((producer.CORE / "RESULT.json").exists())

    def test_parent_rejection_precedes_output_creation(self):
        with patch.object(gate, "local_release_parent", side_effect=ValueError("CONTROL_ONLY rejected parent"), create=True), \
             patch.object(producer, "native_required", side_effect=AssertionError("no hosted fallback")):
            with self.assertRaisesRegex(ValueError, "rejected parent"):
                producer.run_feature(self.args())
        self.assertFalse((self.root / "build/study-layout-local01").exists())

    def test_source_failure_retains_truthful_local_failure_without_hosted_metadata(self):
        original = self.root / "build/original-build.json"
        original.write_text('{"CONTROL_ONLY":true}\n')
        parent = {"source": {"CONTROL_ONLY": True}, "hosted_context": {"runtime": {}}, "products": [],
                  "execution_id": str(uuid.uuid4()), "provenance": {"CONTROL_ONLY": "parent"},
                  "identity": {"CONTROL_ONLY": "current local source and host"}}
        binding = {"original_build": gate.record(self.root, "build/original-build.json")}
        def wrong_scope(root):
            raise AssertionError("Local execution cannot borrow the hosted product inventory scope")
        transfer = {"product_inventory": wrong_scope}

        def modules(name):
            self.assertEqual(name, "runtime27_release_handoff.py")
            return transfer

        with patch.object(gate, "local_release_parent", return_value=parent, create=True), \
             patch.object(gate, "local_build_binding", return_value=binding, create=True), \
             patch.object(gate, "local_product_inventory", return_value=[], create=True) as inventory, \
             patch.object(producer, "module", side_effect=modules), \
             patch.object(producer, "local_source", side_effect=ValueError("CONTROL_ONLY source rejected")), \
             patch.object(producer, "create_device", side_effect=AssertionError("no native execution")):
            with self.assertRaisesRegex(ValueError, "source rejected"):
                producer.run_feature(self.args())
        result = json.loads((producer.CORE / "RESULT.json").read_bytes())
        self.assertEqual(result["status"], "FAIL")
        self.assertNotIn("producer", result)
        self.assertNotIn("raw_artifact", result)
        self.assertEqual(result["local_producer"]["producer_pid"], os.getpid())
        uuid.UUID(result["local_producer"]["execution_id"])
        self.assertNotEqual(result["local_producer"]["execution_id"], parent["execution_id"])
        self.assertEqual(result["local_producer"]["parent_execution_id"], parent["execution_id"])
        self.assertEqual(result["executions"], {})
        inventory.assert_called_once_with(self.root)

    def test_local_seal_rejection_occurs_after_cleanup_and_remains_failure(self):
        self.local_seal_control(cleanup_failure=False)

    def test_owned_cleanup_failure_cannot_be_sealed(self):
        self.local_seal_control(cleanup_failure=True)

    def local_seal_control(self, *, cleanup_failure):
        original = self.root / "build/original-build.json"
        original.write_text('{"CONTROL_ONLY":true}\n')
        products = self.root / "build/DerivedData/Build/Products"
        products.mkdir(parents=True)
        runs = {key: products / (key + ".xctestrun") for key in ("ui", "observer")}
        for path in runs.values():
            path.write_text("CONTROL_ONLY no native test-run contents\n")
        parent = {"source": {"CONTROL_ONLY": True}, "hosted_context": {"runtime": {}}, "products": [],
                  "execution_id": str(uuid.uuid4()), "provenance": {"CONTROL_ONLY": "parent"},
                  "identity": {"CONTROL_ONLY": "current local source and host"}}
        binding = {"original_build": gate.record(self.root, "build/original-build.json"),
                   "test_runs": {key: gate.record(self.root, path.relative_to(self.root).as_posix()) for key, path in runs.items()}}
        package = {"oracle": {"path": "CONTROL_ONLY.json", "sha256": "c" * 64}, "embedded_payloads": ["CONTROL_ONLY"]}
        commands = []

        def command(args, **kwargs):
            commands.append(args)
            if cleanup_failure and len(commands) == 3:
                raise subprocess.TimeoutExpired(args, 180)
            return subprocess.CompletedProcess(args, 0)

        def modules(name):
            self.assertEqual(name, "runtime27_release_handoff.py", "Local route must not invoke rewriting SDK/hosted wrappers")
            def wrong_scope(root):
                raise AssertionError("Local execution cannot borrow the hosted product inventory scope")
            return {"product_inventory": wrong_scope}

        def fixture(device, app, label, *, local):
            self.assertTrue(local)
            role = "ipad" if label == "13" else "iphone"
            folder = producer.BASE / "fixture-work" / role
            folder.mkdir(parents=True)
            (folder / "CONTROL_ONLY.txt").write_text("No native fixture execution\n")

        def execute(role, device, run, selectors, source_oracle=None):
            folder = producer.CORE / role
            folder.mkdir(parents=True)
            (folder / "CONTROL_ONLY.txt").write_text("No native test execution\n")
            (producer.RAW / (role + "-CONTROL_ONLY.log")).write_text("No Apple execution\n")
            return {"CONTROL_ONLY": True}

        def raw(repository, raw_root, supplemental_roots):
            self.assertFalse(cleanup_failure, "A retained original cleanup failure cannot reach sealing")
            self.assertEqual(len(commands), 3, "The two owned devices must finish original shutdown handling before sealing")
            self.assertTrue(all(args[:3] == ["xcrun", "simctl", "shutdown"] for args in commands))
            self.assertEqual(supplemental_roots, (producer.BASE / "fixture-work",))
            return {"CONTROL_ONLY": "raw routing fixture"}

        def reject(core, source, workflow, *, native_pending, local_parent):
            self.assertFalse(cleanup_failure, "A retained original cleanup failure cannot reach acceptance")
            self.assertEqual(len(commands), 3)
            self.assertIsNone(workflow)
            self.assertTrue(native_pending)
            self.assertEqual(local_parent, parent)
            result = json.loads((core / "RESULT.json").read_bytes())
            self.assertEqual(result["status"], "NATIVE_EXECUTION_PASS_PENDING_LOCAL_SEAL")
            self.assertEqual(result["local_raw"], {"CONTROL_ONLY": "raw routing fixture"})
            raise ValueError("CONTROL_ONLY independent local verifier refused")

        with patch.object(gate, "local_release_parent", return_value=parent, create=True), \
             patch.object(gate, "local_build_binding", return_value=binding, create=True), \
             patch.object(gate, "local_product_inventory", return_value=[], create=True) as inventory, \
             patch.object(gate, "local_raw_binding", side_effect=raw, create=True), \
             patch.object(gate, "verify_evidence", side_effect=reject), \
             patch.object(producer, "module", side_effect=modules), \
             patch.object(producer, "local_source", return_value=package), \
             patch.object(producer, "original_test_runs", return_value=runs), \
             patch.object(producer, "create_device", side_effect=lambda family, runtime: {"udid": str(uuid.uuid4())}), \
             patch.object(producer, "provision", side_effect=fixture), \
             patch.object(producer, "execute", side_effect=execute), \
             patch.object(producer, "collect_observer", return_value={"payloads": package["embedded_payloads"]}), \
             patch.object(producer.subprocess, "run", side_effect=command):
            message = "owned-device cleanup failed" if cleanup_failure else "independent local verifier refused"
            with self.assertRaisesRegex(ValueError, message):
                producer.run_feature(self.args())
        result = json.loads((producer.CORE / "RESULT.json").read_bytes())
        self.assertEqual(result["status"], "FAIL")
        self.assertNotIn("raw_artifact", result)
        self.assertNotIn("producer", result)
        self.assertEqual(len(commands), 3)
        self.assertEqual(bool(list(producer.RAW.glob("shutdown-*.json"))), cleanup_failure)
        self.assertEqual(inventory.call_count, 2)
        self.assertTrue(all(call.args == (self.root,) for call in inventory.call_args_list))

    def test_all_original_native_observer_interaction_and_source_bodies_unchanged(self):
        old = subprocess.check_output(["git", "show", BASELINE + ":Scripts/CI/study-layout-native.py"],
                                      cwd=CI, text=True)
        # Only the built product name changed since: Maktabah.app is now Maayanot.app.
        old = old.replace("/Maktabah.app", "/Maayanot.app")
        current = (CI / "study-layout-native.py").read_text()
        original = {n.name: ast.dump(n, include_attributes=False) for n in ast.parse(old).body if isinstance(n, ast.FunctionDef)}
        actual = {n.name: ast.dump(n, include_attributes=False) for n in ast.parse(current).body if isinstance(n, ast.FunctionDef)}
        changed = {name for name in original if actual[name] != original[name]}
        self.assertEqual(changed, {"run", "provision", "run_feature", "main"})
        self.assertEqual(set(actual) - set(original), {"local_arguments", "local_source"})
        self.assertEqual(len(gate.PAD), 19)
        self.assertEqual(len(gate.PHONE), 3)
        self.assertEqual(len(set(gate.PAD + gate.PHONE)), 22)


if __name__ == "__main__":
    unittest.main(verbosity=2)
