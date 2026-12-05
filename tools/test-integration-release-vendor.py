#!/usr/bin/env python3
"""Closed Vendor source controls on a real Mac Git checkout; no native acceptance."""
import ast
import copy
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest

# Match the original producer patch environment across Apple/GNU Git.
os.environ["GIT_ATTR_NOSYSTEM"] = "1"

ROOT = Path(__file__).resolve().parents[1]
G = runpy.run_path(str(ROOT / "Scripts/CI/final_integration_source.py"))
C = G["composed_vendor_module"]()
S = G["system_vendor_module"]()
N = G["integration_release_vendor_module"]()
REVIEW = G["strict_json"]((ROOT / N["REVIEW_PATH"]).read_bytes())
PRIOR = G["strict_json"]((ROOT / C["APPLICATION_REVIEW_PATH"]).read_bytes())


def prove(value):
    return N["verify_source_objects"](ROOT, N["SOURCE"], value, PRIOR, G, C, S)


class SuccessorSourceControls(unittest.TestCase):
    def test_committed_contract_and_original_hanlin_selection(self):
        value, prior = N["load_review"](ROOT, N["REFERENCE"], G, C)
        self.assertEqual(value, REVIEW)
        self.assertEqual(prior, PRIOR)
        self.assertEqual(C["application_contract_selection"](value["application"], G), "source-v1")
        self.assertIs(value["native_qualified"], False)

    def test_real_git_source_closure_preserves_all_other_vendor_leaves(self):
        actual = prove(REVIEW)
        self.assertEqual(len(actual["entries"]), 218)
        self.assertEqual(len(REVIEW["entries"]), 3)
        self.assertEqual(REVIEW["preserved_inventory"]["entries"], 215)
        self.assertIs(actual["native_qualified"], False)
        self.assertEqual(actual["producer_scopes"]["zayit"]["reviewed_changed_paths"], [
            "Vendor/ZayitSearchPort/Rust/include/module.modulemap",
            "Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift",
            "Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift",
            "Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift",
            "Vendor/ZayitSearchPort/Swift/ZayitSearchViewModel.swift"])

    def test_real_forward_notebook_source_inventory(self):
        actual = N["verify_notebook"](ROOT, REVIEW, G)
        self.assertEqual(actual["revision"], "7162a75e0c8d5783959aac69b7e049fea2c61165")
        self.assertEqual(actual["tree"], "5431998c1ad020232accb2876abb85f509e99679")
        self.assertEqual(actual["verified_tracked_files"], 1004)
        self.assertIs(actual["native_qualified"], False)

    def test_original_application_public_gate_still_rejects_successor_tree(self):
        with self.assertRaisesRegex(RuntimeError, "Vendor tree differs"):
            C["verify_application_tree"](ROOT, N["SOURCE"], G["text"](ROOT, "rev-parse", "HEAD"),
                PRIOR, json.loads((ROOT / C["REVIEW_PATH"]).read_bytes()), G, S)

    def test_current_checkout_cannot_downgrade_to_prior_review(self):
        with self.assertRaisesRegex(RuntimeError, "Missing exact integration successor"):
            G["verify_reviewed_vendor"](ROOT, C["APPLICATION_MIGRATION"], C["APPLICATION_REFERENCE"])

    def test_altered_reference_digest_is_rejected(self):
        with self.assertRaisesRegex(RuntimeError, "Missing exact integration successor"):
            N["load_review"](ROOT, dict(N["REFERENCE"], sha256="0" * 64), G, C)

    def test_native_acceptance_claim_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["native_qualified"] = True
        with self.assertRaisesRegex(RuntimeError, "source or acceptance"):
            prove(changed)

    def test_extra_vendor_leaf_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["entries"].append(copy.deepcopy(changed["entries"][-1]))
        changed["entries"][-1]["path"] = "Vendor/Unreviewed.swift"
        with self.assertRaisesRegex(RuntimeError, "three reviewed"):
            prove(changed)

    def test_substituted_component_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["entries"][1]["component"] = N["SOURCE"]
        with self.assertRaisesRegex(RuntimeError, "three reviewed"):
            prove(changed)

    def test_changed_component_object_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["entries"][1]["after"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(RuntimeError, "component object or patch"):
            prove(changed)

    def test_changed_patch_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["entries"][2]["patch"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(RuntimeError, "component object or patch"):
            prove(changed)

    def test_changed_preserved_inventory_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["preserved_inventory"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(RuntimeError, "preserved Vendor leaf"):
            prove(changed)

    def test_changed_native_producer_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["producer_scopes"]["zayit"]["producer_tree"] = "0" * 40
        with self.assertRaisesRegex(RuntimeError, "native engine or Sefaria"):
            prove(changed)

    def test_changed_accepted_producer_tree_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["producer_scopes"]["zayit"]["accepted_tree"] = "0" * 40
        with self.assertRaisesRegex(RuntimeError, "accepted source tree"):
            prove(changed)

    def test_changed_sefaria_scope_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["producer_scopes"]["sefaria"]["accepted_tree"] = "0" * 40
        with self.assertRaisesRegex(RuntimeError, "native engine or Sefaria"):
            prove(changed)

    def test_unqualified_hanlin_cohort_substitution_is_rejected(self):
        changed = copy.deepcopy(REVIEW)
        changed["application"]["revision"] = "e09babf7bf11aa4e4c3bd9e1ed92360628ff4059"
        with self.assertRaisesRegex(RuntimeError, "Hanlin application contract"):
            prove(changed)

    def test_package_graph_selection_cannot_be_inferred(self):
        changed = copy.deepcopy(REVIEW)
        changed["application"]["application_contract"] = "package-graph-v1"
        with self.assertRaisesRegex(RuntimeError, "Hanlin application contract"):
            prove(changed)

    def test_notebook_original_resource_producer_is_preserved(self):
        changed = copy.deepcopy(REVIEW)
        changed["notebook"]["resource_script"]["object"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(RuntimeError, "Notebook resource producer"):
            prove(changed)

    def test_notebook_checkout_is_mandatory(self):
        with tempfile.TemporaryDirectory(prefix="otz-notebook-missing-") as directory:
            with self.assertRaisesRegex(RuntimeError, "Missing or aliased"):
                N["verify_notebook"](Path(directory), REVIEW, G)

    def test_old_source_cannot_be_relabelled_as_current(self):
        with self.assertRaisesRegex(RuntimeError, "source ancestry or Vendor tree"):
            N["verify_source_objects"](ROOT, C["APPLICATION_MIGRATION"], REVIEW, PRIOR, G, C, S)

    def test_actual_unreviewed_vendor_commit_is_rejected(self):
        # A real isolated Git descendant, using shared read-only objects, proves
        # this is not merely an expected-digest comparison of the JSON plan.
        with tempfile.TemporaryDirectory(prefix="otz-vendor-tamper-") as directory:
            root = Path(directory)
            def git(*args, input=None):
                return subprocess.check_output(["git", *args], cwd=root, input=input)
            git("init", "-q")
            objects = G["text"](ROOT, "rev-parse", "--path-format=absolute", "--git-path", "objects")
            (root / ".git/objects/info/alternates").write_text(objects + "\n")
            # Materialize the actual Vendor tree only; unrelated promisor blobs
            # are outside this deliberate Vendor-identity rejection control.
            git("read-tree", "--prefix=Vendor/", G["text"](ROOT, "rev-parse", "HEAD") + ":Vendor")
            blob = git("hash-object", "-w", "--stdin", input=b"unreviewed\n").decode().strip()
            git("update-index", "--add", "--cacheinfo", "100644," + blob + ",Vendor/unreviewed.txt")
            tree = git("write-tree").decode().strip()
            env = dict(os.environ, GIT_AUTHOR_NAME="Source control", GIT_AUTHOR_EMAIL="source-control@invalid",
                       GIT_COMMITTER_NAME="Source control", GIT_COMMITTER_EMAIL="source-control@invalid")
            commit = subprocess.check_output(["git", "commit-tree", tree, "-p",
                G["text"](ROOT, "rev-parse", "HEAD"), "-m", "Deliberate source rejection control"],
                cwd=root, env=env).decode().strip()
            git("update-ref", "HEAD", commit)
            with self.assertRaisesRegex(RuntimeError, "source ancestry or Vendor tree"):
                N["verify_source_objects"](root, N["SOURCE"], REVIEW, PRIOR, G, C, S)

    def test_historical_validator_predicates_are_unchanged(self):
        before = G["git"](ROOT, "show", N["SOURCE"] + ":Scripts/CI/final_integration_source.py").decode()
        after = (ROOT / "Scripts/CI/final_integration_source.py").read_text()
        def bodies(source):
            return {node.name: ast.get_source_segment(source, node)
                    for node in ast.parse(source).body if isinstance(node, ast.FunctionDef)}
        original, current = bodies(before), bodies(after)
        dispatchers = {
            "verify_reviewed_vendor", "verify_reviewed_build_inputs",
            "reviewed_vendor_source_plan", "verify_build_binding",
            "reviewed_vendor_consumer_paths", "application_vendor_transition",
            "verify_application_vendor_host_status"}
        for name, body in original.items():
            if name not in dispatchers:
                self.assertEqual(current[name], body, name)
        for path in ("Scripts/CI/reviewed_composed_notebook_vendor.py",
                     "Scripts/CI/reviewed_system_vendor.py",
                     "Scripts/CI/hanlin_application_source.py",
                     "Scripts/CI/hanlin-application-source.inputs.json",
                     "Scripts/CI/hanlin-application-package-graph.inputs.json"):
            self.assertEqual((ROOT / path).read_bytes(), G["git"](ROOT, "show", N["SOURCE"] + ":" + path), path)


if __name__ == "__main__":
    unittest.main(verbosity=2)
