#!/usr/bin/env python3
"""Real Git source-boundary controls; no native/SDK/application acceptance."""
import copy
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest

CI = Path(__file__).resolve().parent
ROOT = CI.parents[1]
G = runpy.run_path(str(CI / "final_integration_source.py"))
O = runpy.run_path(str(CI / "reviewed_selected15_overlay.py"))
S = runpy.run_path(str(CI / "reviewed_selected15_vendor.py"))
P = runpy.run_path(str(CI / "reviewed_integration_release_vendor.py"))
C = runpy.run_path(str(CI / "reviewed_composed_notebook_vendor.py"))


class Selected15OverlayTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # A real metadata-only Git child of the actual adopted source. It is a
        # local control fixture, never a product commit or accepted installation.
        cls.directory = tempfile.TemporaryDirectory(prefix="otz-overlay-control-")
        cls.root = Path(cls.directory.name).resolve()
        objects = G["text"](ROOT, "rev-parse", "--path-format=absolute", "--git-path", "objects")
        cls.env = dict(os.environ, GIT_ATTR_NOSYSTEM="1", GIT_NO_LAZY_FETCH="1",
            GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
            GIT_AUTHOR_NAME="Local source control", GIT_COMMITTER_NAME="Local source control",
            GIT_AUTHOR_EMAIL="source-control@invalid.example", GIT_COMMITTER_EMAIL="source-control@invalid.example")
        cls.git("init", "-q")
        (cls.root / ".git/objects/info/alternates").write_text(objects + "\n")
        cls.git("config", "core.autocrlf", "false")
        cls.git("config", "core.hooksPath", str(cls.root / ".empty-hooks"))
        cls.git("read-tree", O["SOURCE"])
        old = json.loads((ROOT / S["REVIEW_PATH"]).read_text())
        paths = list(dict.fromkeys([".gitmodules", ".gitignore", S["MODULE_PATH"],
            S["REVIEW_PATH"], S["VERIFIER_PATH"], S["CONTRACT_PATH"],
            "Scripts/CI/hanlin-application-source.inputs.json",
            "Scripts/CI/hanlin-application-package-graph.inputs.json", P["REVIEW_PATH"],
            C["APPLICATION_REVIEW_PATH"], G["NOTEBOOK_REVIEW_PATH"],
            *(row["path"] for row in old["qualification_inputs"]),
            O["MODULE_PATH"], O["REVIEW_PATH"]]))
        for name in paths:
            raw = G["committed_bytes"](ROOT, name)
            entry = G["source_object"](ROOT, "HEAD", name)
            if entry["mode"] not in ("100644", "100755") or entry["kind"] != "blob":
                raise RuntimeError("Fixture input is not original regular metadata: " + name)
            cls.git("update-index", "--add", "--cacheinfo", entry["mode"], entry["object"], name)
            target = cls.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
            target.chmod(int(entry["mode"], 8) & 0o777)
        tree = cls.git("write-tree").decode().strip()
        cls.head = cls.git("commit-tree", tree, "-p", O["SOURCE"],
                          "-m", "Local exact overlay source-control fixture only").decode().strip()
        cls.git("update-ref", "HEAD", cls.head)
        cls.review, cls.selected_review, cls.prior = O["load_review"](
            cls.root, O["REFERENCE"], G, C, P, S)

    @classmethod
    def tearDownClass(cls):
        cls.directory.cleanup()

    @classmethod
    def git(cls, *args, input=None):
        return subprocess.check_output(["git", *args], cwd=cls.root,
            env=cls.env, input=input, stderr=subprocess.STDOUT, timeout=90)

    def tearDown(self):
        self.git("read-tree", self.head)
        self.git("update-ref", "HEAD", self.head)

    def change_vendor_head(self, path, mode, identity):
        self.git("update-index", "--add", "--cacheinfo", mode, identity, path)
        tree = self.git("write-tree").decode().strip()
        changed = self.git("commit-tree", tree, "-p", self.head,
                          "-m", "Unreviewed local mutation control").decode().strip()
        self.git("update-ref", "HEAD", changed)
        return changed

    def test_exact_current_objects_replay_original_selected15_and_producer_checks(self):
        identity = O["verify_source_objects"](self.root, O["SOURCE"], self.review,
            self.selected_review, self.prior, G, C, P, S)
        self.assertEqual(len(identity["entries"]), 218)
        self.assertEqual(identity["original_selected15_source"]["source"], O["BASE"])
        self.assertEqual(identity["original_selected15_source"]["metadata"], O["METADATA"])
        self.assertEqual(identity["original_selected15_source"]["review"], S["REFERENCE"])
        self.assertFalse(identity["native_qualified"])
        self.assertFalse(identity["original_selected15_source"]["native_qualified"])
        self.assertEqual(identity["producer_scopes"]["sefaria"]["current_tree"],
                         self.review["sefaria_producer_scope"]["accepted_tree"])
        self.assertEqual(identity["producer_scopes"]["zayit"]["current_tree"],
                         self.prior["producer_scopes"]["zayit"]["accepted_tree"])

    def test_original_sdk_change_fails_exact_tree_boundary(self):
        changed = self.change_vendor_head("Vendor/HanlinSDK", "160000", P["HANLIN_PIN"])
        with self.assertRaisesRegex(RuntimeError, "exact Vendor tree differs"):
            O["verify_source_objects"](self.root, changed, self.review,
                self.selected_review, self.prior, G, C, P, S)

    def test_unreviewed_facade_bytes_fail_exact_tree_boundary(self):
        raw = G["git"](self.root, "show", O["SOURCE"] + ":" + O["PATH"])
        blob = self.git("hash-object", "-w", "--stdin", input=raw + b"\n// unreviewed\n").decode().strip()
        changed = self.change_vendor_head(O["PATH"], "100644", blob)
        with self.assertRaisesRegex(RuntimeError, "exact Vendor tree differs"):
            O["verify_source_objects"](self.root, changed, self.review,
                self.selected_review, self.prior, G, C, P, S)

    def test_old_source_cannot_claim_the_new_adoption(self):
        with self.assertRaisesRegex(RuntimeError, "source ancestry"):
            O["verify_source_objects"](self.root, O["BASE"], self.review,
                self.selected_review, self.prior, G, C, P, S)

    def test_old_reference_cannot_downgrade_current_source_route(self):
        self.assertTrue(O["required"](self.root, O["SOURCE"], G))
        with self.assertRaisesRegex(RuntimeError, "Missing exact selected15 overlay review"):
            G["verify_reviewed_vendor"](self.root, O["SOURCE"], S["REFERENCE"])
        with self.assertRaisesRegex(RuntimeError, "Missing exact selected15 overlay review"):
            G["application_vendor_transition"](self.root, O["SOURCE"], S["REFERENCE"])

    def test_sdk_selection_acceptance_and_other_producer_rows_cannot_change(self):
        changes = []
        sdk = copy.deepcopy(self.review)
        sdk["application"]["revision"] = P["HANLIN_PIN"]
        changes.append(sdk)
        qualified = copy.deepcopy(self.review)
        qualified["native_qualified"] = True
        changes.append(qualified)
        producer = copy.deepcopy(self.review)
        next(row for row in producer["sefaria_producer_scope"]["changes"]
             if row["path"] != O["PATH"])["after"]["sha256"] = "0" * 64
        changes.append(producer)
        for value in changes:
            with self.assertRaises(RuntimeError):
                O["validate_review"](value, self.selected_review, self.prior, G, S)

    def test_original_contract_selection_and_ordered_provenance_are_retained(self):
        transition = G["application_vendor_transition"](self.root, O["SOURCE"], O["REFERENCE"])
        original = S["application_transition"](self.root, O["BASE"], S["REFERENCE"], G, C, P)
        self.assertEqual(transition["hanlin_source"], original["hanlin_source"])
        self.assertEqual(transition["hanlin_source_mode"], original["hanlin_source_mode"])
        self.assertEqual(transition["profile_input_paths"],
                         [*original["profile_input_paths"], O["MODULE_PATH"], O["REVIEW_PATH"]])
        self.assertEqual(len(transition["profile_input_paths"]),
                         len(set(transition["profile_input_paths"])))
        selected = G["application_review_selection"](self.root, O["REFERENCE"])
        self.assertEqual(selected["application"], self.selected_review["application"])
        self.assertEqual(selected["selection"], "package-graph-sdk15-v1")
        self.assertEqual(selected["contract_key"], "SDK15_GRAPH_CONTRACT")

    def test_original_build_fields_remain_closed_with_exact_overlay_reference(self):
        # Exercise the real source-plan binder using original committed build
        # inputs and original System declarations. This is not an SDK observation.
        system = G["system_vendor_module"]()
        baseline = G["strict_json"](G["git"](ROOT, "show", G["INTEGRATION_BASE"] + ":" + G["INPUTS"]))
        current = G["strict_json"](G["git"](ROOT, "show", O["METADATA"] + ":" + G["INPUTS"]))
        system_review = G["strict_json"](G["committed_bytes"](ROOT, system["REVIEW_PATH"]))
        plan = {"manifest": O["REVIEW_PATH"], "manifest_sha256": O["REVIEW_SHA256"],
            "scope": O["SCOPE"], "vendor_tree": O["TREE"],
            "hanlin_source_mode": "application-v1", "hanlin_application_contract": S["SELECTION"],
            "compiled_producer_admission": O["PENDING"], "native_qualified": False,
            "original_hanlin_application": {"revision": self.selected_review["application"]["revision"],
                                            "products": S["PRODUCTS"]},
            "historical_predecessor": {"manifest": system["REVIEW_PATH"],
                "manifest_sha256": system["REVIEW_SHA256"], "native_qualified": False,
                "consumer_inputs": system["CONSUMERS"], "build_inputs": system_review["build_inputs"]}}
        trees = {path: G["text"](self.root, "rev-parse", O["SOURCE"] + ":" + path)
                 for path in G["ROOTS"]}
        manifest_path, manifest_sha, additions_sha = "Scripts/CI/final-integration-source.inputs.json", "a" * 64, "b" * 64
        current.update(application_source_sha=O["SOURCE"],
            application_trees={path: tree for path, tree in trees.items() if path != "Maktabah-iOSUITests"},
            final_product_source={"manifest": manifest_path, "sha256": manifest_sha},
            otzaria_test_additions_sha256=additions_sha)
        transition = G["verify_reviewed_build_inputs"](baseline, current, plan)
        value = {"application_source_sha": O["SOURCE"], "application_trees": trees,
            "hanlin_source": self.selected_review["application"]["revision"],
            "reviewed_build_input_transition": transition,
            "preserved_build_inputs_canonical_sha256": G["canonical"]({
                key: item for key, item in baseline.items() if key not in G["BINDING_FIELDS"]})}
        self.assertEqual(G["verify_build_binding"](baseline, current, value,
            manifest_path, manifest_sha, additions_sha, plan), transition)
        for changed in (dict(current, unreviewed_native_skip=True),
                        {key: item for key, item in current.items() if key != "hanlin_source_mode"}):
            with self.assertRaises(RuntimeError):
                G["verify_build_binding"](baseline, changed, value, manifest_path,
                    manifest_sha, additions_sha, plan)
        wrong = copy.deepcopy(plan)
        wrong["manifest_sha256"] = "0" * 64
        with self.assertRaises(RuntimeError):
            G["verify_build_binding"](baseline, current, value, manifest_path,
                manifest_sha, additions_sha, wrong)


if __name__ == "__main__":
    unittest.main(verbosity=2)
