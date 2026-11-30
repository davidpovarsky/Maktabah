#!/usr/bin/env python3
"""Real-Git controls for the one-gitlink Hanlin transition; no native credit.

Only an isolated control repository is mutated. Its object alternate points
read-only at the caller repository. Real contracts, source objects, lineage,
working files, and all original semantic predicates execute unchanged in scope.
"""
import argparse
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import unittest


def git(root, *args, data=None):
    return subprocess.check_output(["git", "-C", str(root), *args], input=data, timeout=60)


def text(root, *args):
    return git(root, *args).decode().strip()


def encoded(value):
    return (json.dumps(value, indent=2, sort_keys=True) + "\n").encode()


class Fixture:
    def __init__(self, repository, output, source):
        self.repository, self.output = repository, output
        self.root = output / "control-checkout"
        self.root.mkdir()
        spec = importlib.util.spec_from_file_location("hanlin_source_gate",
            repository / "Scripts/CI/final_integration_source.py")
        self.gate = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.gate)
        g = self.gate
        self.source = text(repository, "rev-parse", source)
        self.reference = {"manifest": g.HANLIN_REVIEW_PATH, "sha256": g.HANLIN_REVIEW_SHA256}
        self.contract = json.loads((repository / g.HANLIN_REVIEW_PATH).read_bytes())
        self.before_inputs = json.loads(git(repository, "show", g.INTEGRATION_BASE + ":" + g.INPUTS))
        names = {g.VENDOR_REVIEW_PATH, g.SEMANTIC_REVIEW_PATH,
                 *(row["path"] for row in self.contract["entries"] if row["path"] != g.HANLIN_GITLINK)}
        self.files = {name: git(repository, "show", self.source + ":" + name) for name in names}
        self.files[g.HANLIN_REVIEW_PATH] = git(repository, "show", self.source + ":" + g.HANLIN_REVIEW_PATH)
        git(self.root, "init", "-q")
        objects = text(repository, "rev-parse", "--path-format=absolute", "--git-path", "objects")
        (self.root / ".git/objects/info/alternates").write_bytes((objects + "\n").encode("utf-8"))
        git(self.root, "config", "user.name", "Hanlin source admission controls")
        git(self.root, "config", "user.email", "source-controls@example.invalid")
        git(self.root, "config", "core.hooksPath", str(output / "empty-hooks"))
        git(self.root, "read-tree", self.source)
        for name, raw in list(self.files.items()):
            self.put(name, raw)
        self.pristine = self.commit("CONTROL ONLY: exact Hanlin source admission", parent=self.source)
        self.original_files = copy.deepcopy(self.files)
        self.physical_vendor = sorted(name for name in names if name.startswith("Vendor/"))
        self.records = []

    def put(self, name, raw, mode="100644"):
        path = self.root / name
        if path.is_file() or path.is_symlink():
            path.unlink()
        path.parent.mkdir(parents=True, exist_ok=True)
        if mode == "160000":
            oid = raw.decode()
        else:
            oid = git(self.root, "hash-object", "-w", "--stdin", data=raw).decode().strip()
            if mode == "120000":
                path.symlink_to(raw.decode())
            else:
                path.write_bytes(raw)
                path.chmod(0o755 if mode == "100755" else 0o644)
        git(self.root, "update-index", "--add", "--cacheinfo", mode + "," + oid + "," + name)
        self.files[name] = raw

    def commit(self, message, parent=None):
        parent = parent or text(self.root, "rev-parse", "HEAD")
        tree = text(self.root, "write-tree", "--missing-ok")
        commit = git(self.root, "commit-tree", tree, "-p", parent, data=(message + "\n").encode()).decode().strip()
        git(self.root, "update-ref", "HEAD", commit)
        return commit

    def reset(self):
        for name in self.files:
            path = self.root / name
            if path.is_file() or path.is_symlink():
                path.unlink()
        git(self.root, "read-tree", self.pristine)
        git(self.root, "update-ref", "HEAD", self.pristine)
        self.files = copy.deepcopy(self.original_files)
        for name, raw in self.files.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)
            path.chmod(0o644)

    def verify(self, source=None, reference=None):
        return self.gate.verify_reviewed_vendor(self.root, source or self.source,
            self.reference if reference is None else reference)


class HanlinTransitionControls(unittest.TestCase):
    fixture = None

    def setUp(self):
        self.f = self.fixture
        self.f.reset()

    def refused(self, source=None, reference=None):
        with self.assertRaises((RuntimeError, subprocess.CalledProcessError, FileNotFoundError)) as caught:
            self.f.verify(source, reference)
        self.f.records.append({"case": self._testMethodName, "refused": True, "reason": str(caught.exception)})

    def test_exact_hanlin_transition_preserves_native_false(self):
        report = self.f.verify()
        self.assertEqual(report["vendor_tree"], self.f.gate.HANLIN_REVIEW_TREE)
        self.assertEqual(report["hanlin_consumer_revision"], self.f.gate.HANLIN_CONSUMER_PIN)
        self.assertFalse(report["native_qualified"])
        self.assertEqual(report["source_transition"]["unchanged_previous_entries"], 202)
        self.assertEqual(self.f.gate.reviewed_vendor_consumer_paths(report),
            (self.f.gate.SEMANTIC_JS_PATHS, self.f.gate.SEMANTIC_NATIVE_PATHS))

    def test_original_semantic_route_still_passes_its_real_snapshot(self):
        g = self.f.gate
        git(self.f.root, "read-tree", g.SEMANTIC_REVIEW_SOURCE)
        # The product snapshot predates its immutable review manifests. Keep
        # the real historical Vendor tree and add only the two exact contracts
        # to the descendant metadata commit, as the original intake did.
        for path in (g.VENDOR_REVIEW_PATH, g.SEMANTIC_REVIEW_PATH):
            self.f.put(path, self.f.original_files[path])
        self.f.commit("CONTROL ONLY: historical semantic regression", parent=g.SEMANTIC_REVIEW_SOURCE)
        report = g.verify_semantic_vendor(self.f.root, g.SEMANTIC_REVIEW_SOURCE,
            {"manifest": g.SEMANTIC_REVIEW_PATH, "sha256": g.SEMANTIC_REVIEW_SHA256})
        self.assertEqual(report["vendor_tree"], g.SEMANTIC_REVIEW_TREE)
        self.assertFalse(report["native_qualified"])

    def test_old_declaration_cannot_downgrade_current_checkout(self):
        g = self.f.gate
        self.refused(g.SEMANTIC_REVIEW_SOURCE,
            {"manifest": g.SEMANTIC_REVIEW_PATH, "sha256": g.SEMANTIC_REVIEW_SHA256})

    def test_new_reference_does_not_authorize_an_old_source(self):
        self.refused(self.f.gate.SEMANTIC_REVIEW_SOURCE)

    def test_another_hanlin_revision_is_rejected(self):
        self.f.put(self.f.gate.HANLIN_GITLINK, self.f.gate.HANLIN_PREVIOUS_PIN.encode(), "160000")
        self.refused(self.f.commit("CONTROL ONLY: wrong Hanlin revision"))

    def test_added_vendor_file_is_rejected(self):
        self.f.put("Vendor/unreviewed.swift", b"// unreviewed control\n")
        self.refused(self.f.commit("CONTROL ONLY: extra Vendor source"))

    def test_other_vendor_source_change_is_rejected(self):
        path = self.f.physical_vendor[0]
        self.f.put(path, self.f.files[path] + b"\n// control mutation\n")
        self.refused(self.f.commit("CONTROL ONLY: changed non-Hanlin source"))

    def test_gitlink_replaced_by_regular_file_is_rejected(self):
        self.f.put(self.f.gate.HANLIN_GITLINK, b"not a submodule\n")
        self.refused(self.f.commit("CONTROL ONLY: changed gitlink type"))

    def test_dirty_vendor_source_is_rejected(self):
        path = self.f.root / self.f.physical_vendor[0]
        path.write_bytes(path.read_bytes() + b"\n// uncommitted mutation\n")
        self.refused()

    def test_dirty_vendor_mode_is_rejected(self):
        (self.f.root / self.f.physical_vendor[0]).chmod(0o755)
        self.refused()

    def test_symlink_cannot_substitute_a_working_source(self):
        path = self.f.root / self.f.physical_vendor[0]
        target = self.f.output / "same-source-control"
        target.write_bytes(path.read_bytes())
        path.unlink()
        path.symlink_to(target)
        self.refused()

    def test_contract_mutation_with_recomputed_digest_is_rejected(self):
        value = copy.deepcopy(self.f.contract)
        value["native_qualified"] = True
        raw = encoded(value)
        self.f.put(self.f.gate.HANLIN_REVIEW_PATH, raw)
        self.f.commit("CONTROL ONLY: counterfeit native claim")
        self.refused(reference={"manifest": self.f.gate.HANLIN_REVIEW_PATH,
            "sha256": hashlib.sha256(raw).hexdigest()})

    def test_historical_contract_changes_are_rejected(self):
        path = self.f.gate.SEMANTIC_REVIEW_PATH
        self.f.put(path, self.f.files[path] + b"\n")
        self.f.commit("CONTROL ONLY: changed historical contract")
        self.refused()

    def test_reviewed_miniapps_proof_cannot_be_relabelled(self):
        path = self.f.contract["hanlin_review"][0]["path"]
        raw = git(self.f.repository, "show", self.f.source + ":" + path)
        self.f.put(path, raw + b"\n")
        self.f.commit("CONTROL ONLY: changed retained producer proof")
        self.refused()

    def test_only_existing_semantic_build_input_change_is_accepted(self):
        report = self.f.verify()
        after = copy.deepcopy(self.f.before_inputs)
        after["embedded_js_overlay_paths"] = self.f.gate.SEMANTIC_JS_PATHS
        transition = self.f.gate.verify_reviewed_build_inputs(self.f.before_inputs, after, report)
        self.assertEqual(transition["after"], self.f.gate.SEMANTIC_JS_PATHS)
        for key in ("resource_bundle_sha256", "engine_producer_sha", "rebuild_zayit_framework"):
            with self.subTest(field=key):
                changed = copy.deepcopy(after)
                changed[key] = "unreviewed mutation"
                with self.assertRaises(RuntimeError):
                    self.f.gate.verify_reviewed_build_inputs(self.f.before_inputs, changed, report)
        after["embedded_js_overlay_paths"] = self.f.gate.VENDOR_JS_PATHS
        with self.assertRaises(RuntimeError):
            self.f.gate.verify_reviewed_build_inputs(self.f.before_inputs, after, report)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--source", default="5abf96f6ea7c9961bfe807d140cafffdfd9b1eb4",
                        help="Exact original product snapshot; newer R2 Vendor source is not a Hanlin fixture")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    fixture = Fixture(args.repository.resolve(), args.output.resolve(), args.source)
    HanlinTransitionControls.fixture = fixture
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(HanlinTransitionControls))
    report = {"scope": "REAL_GIT_SOURCE_CONTROLS_ONLY", "native_qualified": False,
        "repository_source": text(fixture.repository, "rev-parse", "HEAD"),
        "historical_product_source": fixture.source, "fixture_commit": fixture.pristine,
        "tested_module_sha256": hashlib.sha256((args.repository / "Scripts/CI/final_integration_source.py").read_bytes()).hexdigest(),
        "contract_sha256": fixture.gate.HANLIN_REVIEW_SHA256, "tests_run": result.testsRun,
        "failures": len(result.failures), "errors": len(result.errors), "skipped": len(result.skipped),
        "status": "PASS" if result.wasSuccessful() else "FAIL", "refusals": fixture.records}
    (args.output / "RESULT.json").write_bytes(encoded(report))
    print(json.dumps(report))
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
