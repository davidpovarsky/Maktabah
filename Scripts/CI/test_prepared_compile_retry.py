#!/usr/bin/env python3
"""Failure-preparation boundary controls; not native app/runtime acceptance."""
import ast
import copy
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
