#!/usr/bin/env python3
"""Failure-preparation boundary controls; not native app/runtime acceptance."""
import ast
import copy
import hashlib
import json
import os
import signal
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

CI = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("retry", CI / "prepared_compile_retry.py")
R = importlib.util.module_from_spec(spec)
spec.loader.exec_module(R)


class RetryBoundaryTests(unittest.TestCase):
    def prior(self):
        return {"status": "FAILED", "scope": "SIMULATOR_BUILD_FOR_REAL_UI",
            "runtime": "NOT_RUN", "archive": False, "distribution": False,
            "error": "Focused command failed; inspect build/hq-stage2/simulator-build-for-testing.log",
            "commands": [["xcodebuild", "build-for-testing", "-disableAutomaticPackageResolution"]],
            "actual_source_inputs_verified": 1, "actual_package_checkouts": {"original": {}},
            "prepared_native_host_source": {}, "original_editor_distribution": {}}

    def config(self):
        return {"application_source_sha": "a" * 40,
            "application_trees": {"Maktabah.xcodeproj": "b" * 40, "Source": "c" * 40, "Vendor": "d" * 40},
            "final_product_source": {"sha256": "e" * 64}, "hanlin_gitlink": "f" * 40,
            "artifacts": [{"id": 1, "sha256": "1" * 64}]}

    def test_accepts_only_completed_preparation_with_actual_compiler_failure(self):
        self.assertEqual(R.failed_compilation(self.prior()), self.prior()["commands"][-1])
        for field, value in (("status", "SIMULATOR_BUILD_FOR_REAL_UI_PASS"),
                ("runtime", "PASS"), ("archive", True), ("distribution", True),
                ("actual_source_inputs_verified", 0), ("actual_package_checkouts", {}),
                ("prepared_native_host_source", None), ("original_editor_distribution", None)):
            with self.subTest(field=field):
                prior = self.prior()
                prior[field] = value
                with self.assertRaises(RuntimeError):
                    R.failed_compilation(prior)

    def test_rejects_preparation_and_other_command_failures(self):
        for command in (["pod", "install"], ["xcodebuild", "-resolvePackageDependencies"],
                        ["xcodebuild", "build-for-testing"]):
            prior = self.prior()
            prior["commands"] = [command]
            with self.assertRaises(RuntimeError):
                R.failed_compilation(prior)
        prior = self.prior()
        prior["error"] = "Original SDK admission failed"
        with self.assertRaises(RuntimeError):
            R.failed_compilation(prior)

    def test_rebinds_product_source_without_relabeling_dependency_inputs(self):
        before, after = self.config(), self.config()
        after["application_source_sha"] = "2" * 40
        after["application_trees"]["Source"] = "3" * 40
        after["final_product_source"]["sha256"] = "4" * 64
        R.stable_configuration(before, after)

    def test_rejects_dependency_artifact_project_drift(self):
        before = self.config()
        changes = [("hanlin_gitlink", "9" * 40), ("artifacts", [{"id": 2, "sha256": "1" * 64}]),
                   ("new_unreviewed_dependency", True)]
        for field, value in changes:
            after = copy.deepcopy(before)
            after[field] = value
            with self.assertRaises(RuntimeError):
                R.stable_configuration(before, after)
        after = copy.deepcopy(before)
        after["application_trees"]["Maktabah.xcodeproj"] = "9" * 40
        with self.assertRaises(RuntimeError):
            R.stable_configuration(before, after)

    def test_permits_only_reviewed_javascript_overlay_rebuild(self):
        name = "Vendor/SefariaMobile/Integration/JS/chavrusaRPCFacade.js"
        plan = {"mode": "REBUILD_EXACT_REVIEWED_JS", "overlay_paths": [name]}
        self.assertFalse(R.approved_vendor_delta([], plan))
        self.assertTrue(R.approved_vendor_delta([name], plan))
        for changed in (["Vendor/HanlinSDK"], ["Vendor/SefariaMobile/Integration/iOS/Bridge.swift"],
                        ["Vendor/OtzariaSearchEngine/Package.swift"]):
            with self.assertRaises(RuntimeError):
                R.approved_vendor_delta(changed, plan)
        with self.assertRaises(RuntimeError):
            R.approved_vendor_delta([name], {})

    def test_rejects_compiler_signing_profile_or_flag_changes(self):
        command = ["xcodebuild", "build-for-testing", "-disableAutomaticPackageResolution",
                   "CODE_SIGNING_ALLOWED=YES", "CODE_SIGN_IDENTITY=-",
                   "OTZARIA_DEFAULT_DATA_PROFILE=miniTest10"]
        admission = {"value": {"compiler_command": command}}
        R.validate_command(admission, list(command))
        for changed in (command[:-1], command + ["-skipMacroValidation"],
                        ["xcodebuild", "build", *command[2:]],
                        [x.replace("miniTest10", "production") for x in command]):
            with self.assertRaises(RuntimeError):
                R.validate_command(admission, changed)

    def test_owned_paths_reject_alias_escape_and_noncanonical_names(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name).resolve()
            (root / "build").mkdir()
            (root / "build/source").write_text("retained\n")
            self.assertEqual(R.owned(root, "build/source"), root / "build/source")
            (root / "build/link").symlink_to(root / "build/source")
            for path in ("/etc/passwd", "../outside", "build/../build/source",
                         "build//source", "build/link"):
                with self.assertRaises(RuntimeError):
                    R.owned(root, path)

    def test_cli_cannot_resume_without_original_gates(self):
        root = CI.parents[1]
        result_path = root / "build/hq-stage2/result.json"
        self.assertFalse(result_path.exists())
        base = [sys.executable, "-B", str(CI / "hq-stage2-focused-apple.py"),
                "--prepared-compile-manifest", "build/capture.json", "--prepared-compile-sha256", "a" * 64]
        cases = [[], ["--build-for-testing"],
                 ["--build-for-testing", "--original-editor-admission", "Scripts/CI/original.json"],
                 ["--build-for-testing", "--original-editor-admission", "Scripts/CI/original.json",
                  "--compiler-capacity-plans", "build/capacity", "--preflight-only"]]
        expected = ["Compiler retry requires original SDK admission, original capacity gate"] * 3
        expected.append("Compiler capacity wait requires the actual native build route")
        for args, diagnostic in zip(cases, expected):
            response = subprocess.run(base + args, cwd=root, capture_output=True, text=True)
            self.assertNotEqual(response.returncode, 0)
            self.assertIn(diagnostic, response.stderr)
            self.assertFalse(result_path.exists())

    def test_retry_is_in_original_execution_provenance_once(self):
        root = CI.parents[1]
        name = "Scripts/CI/reviewed_selected15_vendor.py"
        before = ast.parse(subprocess.check_output(["git", "show",
            "7e9909992589ce51a06dc3937a110fb9235f3a84:" + name], cwd=root))
        after = ast.parse((root / name).read_bytes())
        def closure(node):
            return isinstance(node, ast.Assign) and any(isinstance(t, ast.Name)
                and t.id == "LOCAL_RELEASE_INPUTS" for t in node.targets)
        old = ast.literal_eval(next(n for n in before.body if closure(n)).value)
        current = ast.literal_eval(next(n for n in after.body if closure(n)).value)
        helper = "Scripts/CI/prepared_compile_retry.py"
        self.assertEqual(current.count(helper), 1)
        self.assertEqual([n for n in current if n != helper], old)
        self.assertEqual([ast.dump(n, include_attributes=False) for n in before.body if not closure(n)],
                         [ast.dump(n, include_attributes=False) for n in after.body if not closure(n)])

    def test_original_hq_helpers_and_postbuild_tail_unchanged(self):
        root = CI.parents[1]
        prior = subprocess.check_output(["git", "show",
            "7e9909992589ce51a06dc3937a110fb9235f3a84:Scripts/CI/hq-stage2-focused-apple.py"], cwd=root)
        current = (CI / "hq-stage2-focused-apple.py").read_bytes()
        self.assertEqual(R.original_functions(prior), R.original_functions(current))
        def postbuild(raw):
            tree = ast.parse(raw)
            main = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "main")
            body = next(n for n in main.body if isinstance(n, ast.Try)).body
            start = next(i for i,n in enumerate(body) if isinstance(n, ast.Expr)
                and isinstance(n.value, ast.Call) and isinstance(n.value.func, ast.Name)
                and n.value.func.id == "logged" and n.value.args and isinstance(n.value.args[0], ast.Name)
                and n.value.args[0].id == "command")
            return [ast.dump(n, include_attributes=False) for n in body[start:]]
        self.assertEqual(postbuild(prior), postbuild(current))

class GeneratedCustodyTests(unittest.TestCase):
    """Small physical Git/filesystem transaction controls, not SDK admission."""
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="otz-custody-control-")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name).resolve()
        self.prepared = {"PROJECT": "Maktabah.xcodeproj/project.pbxproj",
            "TRACKED": {"Maktabah.xcodeproj/project.pbxproj", "Source/PrivacyInfo.xcprivacy"},
            "OUTPUTS": ("Maktabah.xcodeproj/project.pbxproj", "Source/PrivacyInfo.xcprivacy",
                ".xcode.env", ".xcode.env.local", "Maktabah.xcworkspace/contents.xcworkspacedata",
                "Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved", "Podfile.lock")}
        self.canonical = {name: ("original source " + name + "\n").encode()
                          for name in self.prepared["TRACKED"]}
        for name, raw in self.canonical.items():
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
        self.git("init", "-q")
        self.git("config", "user.name", "Local custody control")
        self.git("config", "user.email", "custody-control@invalid.example")
        self.git("add", ".")
        self.git("-c", "commit.gpgsign=false", "commit", "-qm", "Original custody control fixture")
        (self.root / R.EVIDENCE).mkdir(parents=True)
        self.original = {}
        for name in self.prepared["OUTPUTS"]:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(("actual prepared " + name + "\n").encode())
            target.chmod(0o640)
            self.original[name] = self.identity(target)
        self.value = {"canonical_project": {
            "sha256": hashlib.sha256(self.canonical[self.prepared["PROJECT"]]).hexdigest()}}
        self.prior = {"generated_configuration": [{"original_sha256":
            hashlib.sha256(self.canonical["Source/PrivacyInfo.xcprivacy"]).hexdigest()}]}
        self.capture_sha = "a" * 64

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root,
            env=dict(os.environ, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull),
            stderr=subprocess.STDOUT)

    def identity(self, path):
        stat = path.stat()
        return (stat.st_dev, stat.st_ino, stat.st_mode, stat.st_uid, stat.st_gid,
                stat.st_size, stat.st_mtime_ns, path.read_bytes())

    def invoke(self, callback):
        return R.generated_preflight_custody(self.root, "build/fixture-capture.json",
            self.capture_sha, self.value, self.prior, self.prepared, callback)

    def record(self):
        return json.loads((self.root / R.EVIDENCE /
            ("preflight-custody-" + self.capture_sha[:16]) / "CUSTODY.json").read_text())

    def assertRestored(self):
        self.assertEqual({name: self.identity(self.root / name)
                          for name in self.prepared["OUTPUTS"]}, self.original)
        receipt = self.record()
        self.assertEqual(receipt["status"], "ORIGINAL_GENERATED_OUTPUTS_RESTORED")
        self.assertTrue(receipt["all_original_outputs_restored"])
        self.assertEqual(receipt["restoration_errors"], [])

    def checkCleanSourceView(self):
        for name in self.prepared["OUTPUTS"]:
            if name in self.prepared["TRACKED"]:
                self.assertEqual((self.root / name).read_bytes(), self.canonical[name])
            else:
                self.assertFalse((self.root / name).exists())
        self.assertEqual(self.git("diff", "--name-only", "HEAD", "--",
                                  *sorted(self.prepared["TRACKED"])), b"")

    def test_success_restores_every_original_inode_mode_time_and_byte(self):
        def original_gate():
            self.checkCleanSourceView()
            return {"original_gate": "PASS"}
        self.assertEqual(self.invoke(original_gate), {"original_gate": "PASS"})
        self.assertRestored()
        self.assertTrue(self.record()["original_preflight_passed"])

    def test_failed_gate_restores_all_generated_outputs(self):
        def original_gate():
            self.checkCleanSourceView()
            raise RuntimeError("Original source gate rejected")
        with self.assertRaisesRegex(RuntimeError, "Original source gate rejected"):
            self.invoke(original_gate)
        self.assertRestored()
        self.assertNotIn("original_preflight_passed", self.record())

    def test_interrupt_during_original_gate_restores_all_outputs(self):
        def original_gate():
            self.checkCleanSourceView()
            raise KeyboardInterrupt()
        with self.assertRaises(KeyboardInterrupt):
            self.invoke(original_gate)
        self.assertRestored()

    def test_interrupt_after_hold_rename_restores_unrecorded_hold(self):
        original_rename = Path.rename
        def interrupt_after_rename(path, target):
            result = original_rename(path, target)
            if path == self.root / self.prepared["PROJECT"]:
                raise KeyboardInterrupt()
            return result
        with mock.patch.object(Path, "rename", interrupt_after_rename):
            with self.assertRaises(KeyboardInterrupt):
                self.invoke(lambda: self.fail("Gate must not run during incomplete custody"))
        self.assertRestored()

    def test_interrupt_after_canonical_publication_restores_original(self):
        original_replace = Path.replace
        def interrupt_after_replace(path, target):
            result = original_replace(path, target)
            if path.name == "0.canonical":
                raise KeyboardInterrupt()
            return result
        with mock.patch.object(Path, "replace", interrupt_after_replace):
            with self.assertRaises(KeyboardInterrupt):
                self.invoke(lambda: self.fail("Gate must not run during incomplete custody"))
        self.assertRestored()

    def test_foreign_replacement_is_preserved_and_other_originals_restore(self):
        altered = "Source/PrivacyInfo.xcprivacy"
        def original_gate():
            self.checkCleanSourceView()
            (self.root / altered).write_bytes(b"foreign replacement must survive\n")
        with self.assertRaisesRegex(RuntimeError, "Generated-output restoration blocked"):
            self.invoke(original_gate)
        receipt = self.record()
        self.assertFalse(receipt["all_original_outputs_restored"])
        self.assertEqual([item["path"] for item in receipt["restoration_errors"]], [altered])
        self.assertEqual((self.root / altered).read_bytes(), b"foreign replacement must survive\n")
        row = next(item for item in receipt["rows"] if item["path"] == altered)
        held = self.root / R.EVIDENCE / ("preflight-custody-" + self.capture_sha[:16]) / row["held"]
        self.assertEqual(self.identity(held), self.original[altered])
        for name in self.prepared["OUTPUTS"]:
            if name != altered:
                self.assertEqual(self.identity(self.root / name), self.original[name])

    def test_second_use_of_same_capture_cannot_overwrite_custody(self):
        self.invoke(lambda: None)
        receipt = self.record()
        with self.assertRaisesRegex(RuntimeError, "already has a preflight custody record"):
            self.invoke(lambda: self.fail("Duplicate capture cannot run original gate"))
        self.assertRestored()
        self.assertEqual(self.record(), receipt)

    def assertBlockedOriginalRetained(self, altered, foreign_identity):
        self.assertEqual(self.identity(self.root / altered), foreign_identity)
        receipt = self.record()
        self.assertFalse(receipt["all_original_outputs_restored"])
        row = next(item for item in receipt["rows"] if item["path"] == altered)
        held = self.root / R.EVIDENCE / ("preflight-custody-" + self.capture_sha[:16]) / row["held"]
        self.assertEqual(self.identity(held), self.original[altered])
        self.assertEqual([item["path"] for item in receipt["restoration_errors"]], [altered])
        for name in self.prepared["OUTPUTS"]:
            if name != altered:
                self.assertEqual(self.identity(self.root / name), self.original[name])

    def test_same_byte_foreign_canonical_inode_is_preserved(self):
        altered = "Source/PrivacyInfo.xcprivacy"
        observed = {}
        def original_gate():
            self.checkCleanSourceView()
            target = self.root / altered
            replacement = self.root / "build/foreign-canonical-file"
            replacement.write_bytes(target.read_bytes())
            replacement.replace(target)
            observed["identity"] = self.identity(target)
        with self.assertRaisesRegex(RuntimeError, "Generated-output restoration blocked"):
            self.invoke(original_gate)
        self.assertBlockedOriginalRetained(altered, observed["identity"])

    def test_foreign_canonical_metadata_change_is_preserved(self):
        altered = "Source/PrivacyInfo.xcprivacy"
        observed = {}
        def original_gate():
            self.checkCleanSourceView()
            target = self.root / altered
            target.chmod(target.stat().st_mode ^ 0o100)
            observed["identity"] = self.identity(target)
        with self.assertRaisesRegex(RuntimeError, "Generated-output restoration blocked"):
            self.invoke(original_gate)
        self.assertBlockedOriginalRetained(altered, observed["identity"])

    def test_parent_alias_never_restores_into_foreign_directory(self):
        outside_directory = tempfile.TemporaryDirectory(prefix="otz-foreign-custody-control-")
        self.addCleanup(outside_directory.cleanup)
        outside = Path(outside_directory.name).resolve()
        (outside / "xcshareddata/swiftpm").mkdir(parents=True)
        (outside / "foreign-marker").write_bytes(b"preserve foreign tree\n")
        before = sorted(str(path.relative_to(outside)) for path in outside.rglob("*"))
        def original_gate():
            self.checkCleanSourceView()
            parent = self.root / "Maktabah.xcworkspace"
            parent.rename(self.root / "build/retained-original-workspace")
            parent.symlink_to(outside, target_is_directory=True)
        with self.assertRaisesRegex(RuntimeError, "Generated-output restoration blocked"):
            self.invoke(original_gate)
        self.assertEqual(sorted(str(path.relative_to(outside)) for path in outside.rglob("*")), before)
        self.assertEqual((outside / "foreign-marker").read_bytes(), b"preserve foreign tree\n")
        blocked = [name for name in self.prepared["OUTPUTS"] if name.startswith("Maktabah.xcworkspace/")]
        receipt = self.record()
        self.assertEqual(sorted(item["path"] for item in receipt["restoration_errors"]), sorted(blocked))
        for row in receipt["rows"]:
            if row["path"] in blocked:
                held = self.root / R.EVIDENCE / ("preflight-custody-" + self.capture_sha[:16]) / row["held"]
                self.assertEqual(self.identity(held), self.original[row["path"]])
            else:
                self.assertEqual(self.identity(self.root / row["path"]), self.original[row["path"]])

    def test_actual_sigint_during_restoration_propagates_after_all_outputs_restore(self):
        previous_mask = signal.pthread_sigmask(signal.SIG_BLOCK, set())
        original_replace = Path.replace
        interrupted = []
        def signal_after_first_restore(path, target):
            result = original_replace(path, target)
            if path.name == "6" and path.parent.name.startswith("preflight-custody-"):
                interrupted.append(True)
                os.kill(os.getpid(), signal.SIGINT)
            return result
        with mock.patch.object(Path, "replace", signal_after_first_restore):
            with self.assertRaises(KeyboardInterrupt):
                self.invoke(lambda: None)
        self.assertEqual(interrupted, [True])
        self.assertRestored()
        self.assertEqual(signal.pthread_sigmask(signal.SIG_BLOCK, set()), previous_mask)


if __name__ == "__main__":
    unittest.main(verbosity=2)
