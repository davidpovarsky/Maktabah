#!/usr/bin/env python3
"""Real-Git R2 intake controls. No app build, source-plan or runtime credit."""
import argparse
import ast
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import unittest


def git(root, *args, data=None):
    return subprocess.check_output(["git", "-C", str(root), *args], input=data, timeout=90)


def text(root, *args):
    return git(root, *args).decode().strip()


class Fixture:
    def __init__(self, repository, output):
        self.repository, self.output = repository, output
        self.root = output / "control-checkout"
        self.root.mkdir()
        spec = importlib.util.spec_from_file_location("r2_source_gate",
            repository / "Scripts/CI/final_integration_source.py")
        self.gate = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.gate)
        self.system = self.gate.system_vendor_module()
        self.reference = self.system["REFERENCE"]
        self.source = text(repository, "rev-parse", "HEAD")
        self.contract = json.loads((repository / self.system["REVIEW_PATH"]).read_bytes())
        self.before = json.loads(git(repository, "show",
            self.gate.INTEGRATION_BASE + ":" + self.gate.INPUTS))
        git(self.root, "init", "-q")
        objects = text(repository, "rev-parse", "--path-format=absolute", "--git-path", "objects")
        (self.root / ".git/objects/info/alternates").write_bytes((objects + "\n").encode("utf-8"))
        git(self.root, "config", "user.name", "R2 source admission controls")
        git(self.root, "config", "user.email", "source-controls@example.invalid")
        git(self.root, "config", "core.autocrlf", "false")
        git(self.root, "config", "core.hooksPath", str(output / "empty-hooks"))
        git(self.root, "read-tree", self.source)
        self.files = {}
        vendor = self.gate.vendor_entries(repository, self.source)
        names = [p for p, row in vendor.items() if row["kind"] == "blob"]
        names += [self.gate.VENDOR_REVIEW_PATH, self.gate.SEMANTIC_REVIEW_PATH,
                  self.gate.HANLIN_REVIEW_PATH, self.system["REVIEW_PATH"],
                  self.system["MODULE_PATH"]]
        for path, entry in vendor.items():
            if entry["kind"] == "commit":
                (self.root / path).mkdir(parents=True, exist_ok=True)
        for name in names:
            self.put(name, git(repository, "show", self.source + ":" + name))
        self.pristine = self.commit("CONTROL ONLY: exact R2 Vendor source", parent=self.source)
        self.original_files = dict(self.files)
        self.records = []

    def put(self, name, raw, mode="100644"):
        path = self.root / name
        if path.is_file() or path.is_symlink():
            path.unlink()
        path.parent.mkdir(parents=True, exist_ok=True)
        if mode == "160000":
            oid = raw.decode()
            path.mkdir(exist_ok=True)
        else:
            oid = git(self.root, "hash-object", "-w", "--stdin", data=raw).decode().strip()
            path.write_bytes(raw)
        git(self.root, "update-index", "--add", "--cacheinfo", mode + "," + oid + "," + name)
        if mode != "160000":
            self.files[name] = raw

    def commit(self, message, parent=None, orphan=False):
        tree = text(self.root, "write-tree", "--missing-ok")
        args = ["commit-tree", tree]
        if not orphan:
            args += ["-p", parent or text(self.root, "rev-parse", "HEAD")]
        commit = git(self.root, *args, data=(message + "\n").encode()).decode().strip()
        git(self.root, "update-ref", "HEAD", commit)
        return commit

    def reset(self):
        for name in self.files:
            path = self.root / name
            if path.is_file() or path.is_symlink():
                path.unlink()
        git(self.root, "read-tree", self.pristine)
        git(self.root, "update-ref", "HEAD", self.pristine)
        self.files = dict(self.original_files)
        for name, raw in self.files.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)

    def verify(self, source=None, reference=None):
        return self.gate.verify_reviewed_vendor(self.root, source or self.source,
            self.reference if reference is None else reference)


class R2VendorControls(unittest.TestCase):
    fixture = None

    def setUp(self):
        self.f = self.fixture
        self.f.reset()

    def refused(self, source=None, reference=None):
        with self.assertRaises((RuntimeError, subprocess.CalledProcessError, FileNotFoundError)) as caught:
            self.f.verify(source, reference)
        expected = {
            "test_wrong_committed_vendor_tree_is_rejected": "Current Vendor tree differs",
            "test_extra_committed_vendor_path_is_rejected": "Current Vendor tree differs",
            "test_altered_original_source_is_rejected": "Current Vendor tree differs",
            "test_changed_original_upstream_pin_is_rejected": "Current Vendor tree differs",
            "test_old_contract_cannot_admit_current_r2": "Missing exact R2 Vendor contract",
            "test_old_source_declaration_cannot_downgrade_current_r2": "Missing exact R2 Vendor contract",
            "test_same_vendor_tree_without_r2_ancestry_is_rejected": "source ancestry differs",
            "test_dirty_new_helper_bytes_are_rejected": "Working original or reviewed Vendor bytes differ",
            "test_dirty_original_unmodified_bytes_are_rejected": "Working original or reviewed Vendor bytes differ",
            "test_untracked_module_cannot_change_metro_resolution": "unreviewed input",
            "test_recomputed_manifest_hash_does_not_grant_native_credit": "Missing exact R2 Vendor contract",
            "test_historical_contract_cannot_be_replaced": "Historical contract object changed",
        }[self._testMethodName]
        self.assertIn(expected, str(caught.exception))
        self.f.records.append({"case": self._testMethodName,
                               "refused": True, "expectedReason": expected,
                               "reason": str(caught.exception)})

    def test_exact_current_source_preserves_original_snapshot_and_all_consumers(self):
        report = self.f.verify()
        self.assertFalse(report["native_qualified"])
        self.assertEqual(report["vendor_tree"], self.f.system["REVIEW_TREE"])
        self.assertEqual(report["historical_source_replay"]["source"], self.f.system["PREVIOUS_SOURCE"])
        self.assertFalse(report["historical_source_replay"]["native_qualified"])
        self.assertEqual(len(report["physical_source_sha256"]), 214)
        js, native = self.f.gate.reviewed_vendor_consumer_paths(report)
        extra = self.f.system["additional_consumer_paths"](report, vars(self.f.gate))
        paths = js + native + [p for group in extra.values() for p in group]
        self.assertEqual(len(paths), len(set(paths)))
        self.assertEqual(len(paths), 23)
        for p in paths:
            self.assertEqual(report["physical_source_sha256"][p],
                             hashlib.sha256(self.f.files[p]).hexdigest())

    def test_wrong_committed_vendor_tree_is_rejected(self):
        p = "Vendor/SefariaMobile/Integration/JS/ChavrusaStoragePaths.js"
        self.f.put(p, self.f.files[p] + b"\n// wrong tree control\n")
        self.refused(self.f.commit("CONTROL ONLY: wrong R2 Vendor tree"))

    def test_extra_committed_vendor_path_is_rejected(self):
        self.f.put("Vendor/unreviewed-control.js", b"// extra source\n")
        self.refused(self.f.commit("CONTROL ONLY: extra Vendor path"))

    def test_altered_original_source_is_rejected(self):
        p = self.f.gate.VENDOR_SWIFT_PATH
        self.f.put(p, self.f.files[p] + b"\n// changed original preserved input\n")
        self.refused(self.f.commit("CONTROL ONLY: altered preserved engine source"))

    def test_changed_original_upstream_pin_is_rejected(self):
        self.f.put("Vendor/SefariaMobile/Upstream", self.f.system["PREVIOUS_SOURCE"].encode(), "160000")
        self.refused(self.f.commit("CONTROL ONLY: wrong upstream pin"))

    def test_old_contract_cannot_admit_current_r2(self):
        self.refused(reference={"manifest": self.f.gate.HANLIN_REVIEW_PATH,
                                "sha256": self.f.gate.HANLIN_REVIEW_SHA256})

    def test_old_source_declaration_cannot_downgrade_current_r2(self):
        self.refused(self.f.system["PREVIOUS_SOURCE"],
                     {"manifest": self.f.gate.HANLIN_REVIEW_PATH,
                      "sha256": self.f.gate.HANLIN_REVIEW_SHA256})

    def test_same_vendor_tree_without_r2_ancestry_is_rejected(self):
        orphan = self.f.commit("CONTROL ONLY: same files without R2 ancestry", orphan=True)
        self.refused(orphan)

    def test_dirty_new_helper_bytes_are_rejected(self):
        p = self.f.root / "Vendor/SefariaMobile/Integration/JS/ChavrusaStoragePaths.js"
        p.write_bytes(p.read_bytes() + b"\n// uncommitted helper control\n")
        self.refused()

    def test_dirty_original_unmodified_bytes_are_rejected(self):
        p = self.f.root / self.f.gate.VENDOR_SWIFT_PATH
        p.write_bytes(p.read_bytes() + b"\n// uncommitted preserved source control\n")
        self.refused()

    def test_untracked_module_cannot_change_metro_resolution(self):
        name = "Vendor/SefariaMobile/Integration/JS/unreviewed-module.js"
        path = self.f.root / name
        path.write_bytes(b"// untracked module\n")
        self.f.files[name] = path.read_bytes()
        self.refused()

    def test_recomputed_manifest_hash_does_not_grant_native_credit(self):
        value = copy.deepcopy(self.f.contract)
        value["native_qualified"] = True
        raw = (json.dumps(value, indent=2, sort_keys=True) + "\n").encode()
        self.f.put(self.f.system["REVIEW_PATH"], raw)
        commit = self.f.commit("CONTROL ONLY: counterfeit native qualification")
        self.refused(commit, {"manifest": self.f.system["REVIEW_PATH"],
                              "sha256": hashlib.sha256(raw).hexdigest()})

    def test_historical_contract_cannot_be_replaced(self):
        p = self.f.gate.SEMANTIC_REVIEW_PATH
        self.f.put(p, self.f.files[p] + b"\n")
        self.refused(self.f.commit("CONTROL ONLY: changed prior contract"))

    def test_exact_only_build_input_transition_preserves_other_producers(self):
        report = self.f.verify()
        after = copy.deepcopy(self.f.before)
        after["embedded_js_overlay_paths"] = self.f.system["JS_PATHS"]
        result = self.f.gate.verify_reviewed_build_inputs(self.f.before, after, report)
        self.assertEqual(result["after"], self.f.system["JS_PATHS"])
        for key in ("resource_bundle_sha256", "engine_producer_sha", "rebuild_zayit_framework"):
            changed = copy.deepcopy(after)
            changed[key] = "unreviewed"
            with self.subTest(field=key), self.assertRaises(RuntimeError):
                self.f.gate.verify_reviewed_build_inputs(self.f.before, changed, report)
        after["embedded_js_overlay_paths"] = self.f.gate.SEMANTIC_JS_PATHS
        with self.assertRaises(RuntimeError):
            self.f.gate.verify_reviewed_build_inputs(self.f.before, after, report)

    def test_omitting_build_time_source_is_rejected(self):
        report = self.f.verify()
        report["consumer_inputs"] = copy.deepcopy(report["consumer_inputs"])
        report["consumer_inputs"]["build_time"].pop()
        with self.assertRaises(RuntimeError):
            self.f.system["additional_consumer_paths"](report, vars(self.f.gate))

    def test_original_historical_predicate_bodies_are_unchanged(self):
        p = "Scripts/CI/final_integration_source.py"
        old = git(self.f.repository, "show", self.f.system["REVIEW_SOURCE"] + ":" + p).decode()
        current = (self.f.repository / p).read_text()
        def functions(s):
            return {n.name: ast.get_source_segment(s, n) for n in ast.parse(s).body
                    if isinstance(n, ast.FunctionDef)}
        before, after = functions(old), functions(current)
        for name in ("verify_hanlin_vendor", "load_hanlin_vendor_review",
                     "_verify_semantic_vendor_snapshot", "verify_vendor_snapshot",
                     "verify_vendor_scope", "load_semantic_vendor_review", "load_vendor_review"):
            self.assertEqual(before[name], after[name], name)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repository", required=True, type=Path)
    p.add_argument("--output", required=True, type=Path)
    args = p.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    f = Fixture(args.repository.resolve(), args.output.resolve())
    R2VendorControls.fixture = f
    result = unittest.TextTestRunner(verbosity=2).run(
        unittest.defaultTestLoader.loadTestsFromTestCase(R2VendorControls))
    files = ["Scripts/CI/final_integration_source.py",
             "Scripts/CI/reviewed_system_vendor.py", "Scripts/CI/test-reviewed-system-vendor.py",
             f.system["REVIEW_PATH"]]
    report = {"scope": "REAL_GIT_R2_VENDOR_SOURCE_AND_INPUT_CONTROLS_ONLY",
              "repository_source": f.source, "fixture_commit": f.pristine,
              "source_sha256": {p: hashlib.sha256((f.repository / p).read_bytes()).hexdigest() for p in files},
              "contract_sha256": f.system["REVIEW_SHA256"], "tests_run": result.testsRun,
              "failures": len(result.failures), "errors": len(result.errors), "skipped": len(result.skipped),
              "status": "PASS" if result.wasSuccessful() else "FAIL", "refusals": f.records,
              "phase_metadata_preparation_claim": False, "native_qualified": False,
              "metro_build_executed": False, "runtime_executed": False}
    (args.output / "result.json").write_text(json.dumps(report, indent=2) + "\n")
    raise SystemExit(0 if result.wasSuccessful() else 1)


if __name__ == "__main__":
    main()
