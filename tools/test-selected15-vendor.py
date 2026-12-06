#!/usr/bin/env python3
"""Selected15 source/consumer controls; no installed SDK or native acceptance.

Real committed metadata and real Git descendants prove pending/downgrade
refusal. The positive SDK proof test covers its declared format only. Negative
cohort-shape cases use explicitly constructed review data; they cannot bind the
pending production review. HQ dispatch uses a labelled selection double while
the original pending contract reader remains real.
"""
import ast
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest import mock

os.environ["GIT_ATTR_NOSYSTEM"] = "1"
ROOT = Path(__file__).resolve().parents[1]
CI = ROOT / "Scripts/CI"


def load(name):
    spec = importlib.util.spec_from_file_location("selected15_control_" + name.replace("-", "_"),
                                                CI / (name + ".py"))
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


G = load("final_integration_source")
C = G.composed_vendor_module()
N = G.integration_release_vendor_module()
S = G.selected15_vendor_module()
API = load("hanlin_application_source")
RUNTIME = load("runtime27_hanlin_source")
HQ = load("hq-stage2-focused-apple")
PRIOR = json.loads((ROOT / N["REVIEW_PATH"]).read_bytes())
CONTRACT_RAW = (ROOT / S["CONTRACT_PATH"]).read_bytes()
CONTRACT = json.loads(CONTRACT_RAW)
PROFILE = CONTRACT["profileQualification"]


def constructed_review():
    """Field-validation data only; its false current gitlink must be refused."""
    app = copy.deepcopy(PRIOR["application"])
    app.update(application_contract=S["SELECTION"], revision=CONTRACT["revision"],
               tree=CONTRACT["tree"], products=CONTRACT["products"],
               verifier={"path": S["VERIFIER_PATH"], "sha256": S["VERIFIER_SHA256"]},
               contract={"path": S["CONTRACT_PATH"], "sha256": hashlib.sha256(CONTRACT_RAW).hexdigest()},
               generated_sha256=PROFILE["generatedSHA256"],
               native_prepared_source_sha256=PROFILE["nativePreparedSourceQualification"]["filesSHA256"],
               native_prepared_binding_sha256=PROFILE["nativePreparedSourceQualification"]["bindingSHA256"])
    head = G.text(ROOT, "rev-parse", "HEAD")
    path = "docs/hq-integration/otz-integration-release-20261205-sdk15/ORIGINAL-GENERATOR-RESULT.json"
    entries = G.vendor_entries(ROOT, N["SOURCE"])
    preserved = {p: row for p, row in entries.items() if p != "Vendor/HanlinSDK"}
    return {
        "schema": S["SCHEMA"], "scope": S["SCOPE"], "binding_status": S["BOUND"],
        "source": head, "base_source": N["SOURCE"], "vendor_tree": N["VENDOR_TREE"],
        "base_vendor_tree": N["VENDOR_TREE"], "prior_review": N["REFERENCE"],
        "native_qualified": False, "native_acceptance": "NOT_CLAIMED",
        "compiled_producer_admission": S["PENDING"], "application": app,
        "gitlink_transition": {
            "path": "Vendor/HanlinSDK", "component": head,
            "before": {"mode": "160000", "kind": "commit", "object": N["HANLIN_PIN"]},
            "after": {"mode": "160000", "kind": "commit", "object": app["revision"]},
            "patch": {"bytes": 0, "sha256": hashlib.sha256(b"").hexdigest()}},
        "preserved_inventory": {"entries": 217, "sha256": G.canonical(preserved)},
        "qualification_inputs": [{"path": path, "object": G.source_object(ROOT, head, path)}],
    }


class Selected15SourceControls(unittest.TestCase):
    def validate(self, value):
        return S["validate_review"](value, PRIOR, vars(G), N)

    def test_real_committed_pending_review_refuses_before_source_or_installation(self):
        with self.assertRaisesRegex(RuntimeError, "published selected15 cohort is not bound"):
            S["load_review"](ROOT, S["REFERENCE"], vars(G), C, N)

    def test_exact_new_reference_is_required(self):
        with self.assertRaisesRegex(RuntimeError, "Missing exact selected15"):
            S["load_review"](ROOT, dict(S["REFERENCE"], sha256="0" * 64), vars(G), C, N)

    def test_original_selected15_pending_reader_remains_authoritative(self):
        with self.assertRaisesRegex(ValueError, "unbound"):
            S["original_application_observation"](ROOT, constructed_review(), vars(G))

    def test_live99_gitlink_does_not_activate_new_cohort(self):
        self.assertFalse(S["required"](ROOT, N["SOURCE"], vars(G), N))

    def test_old99_review_selection_is_unchanged_without_installation_credit(self):
        result = G.application_review_selection(ROOT, N["REFERENCE"])
        self.assertEqual(result["selection"], "source-v1")
        self.assertEqual(result["contract_key"], "CONTRACT")
        self.assertEqual(result["application"], PRIOR["application"])

    def test_old_composed_review_selection_is_unchanged(self):
        result = G.application_review_selection(ROOT, C["APPLICATION_REFERENCE"])
        self.assertEqual(result["selection"], "source-v1")
        self.assertEqual(result["contract_key"], "CONTRACT")

    def test_public_selector_cannot_activate_pending_new_review(self):
        with self.assertRaisesRegex(RuntimeError, "published selected15 cohort is not bound"):
            G.application_review_selection(ROOT, S["REFERENCE"])

    def test_current99_source_cannot_be_relabelled_as_prepared15(self):
        with self.assertRaisesRegex(RuntimeError, "retained Vendor component"):
            S["verify_source_objects"](ROOT, G.text(ROOT, "rev-parse", "HEAD"),
                                       constructed_review(), PRIOR, vars(G), C, N)

    def test_native_acceptance_claim_refuses(self):
        review = constructed_review()
        review["native_qualified"] = True
        with self.assertRaisesRegex(RuntimeError, "source or acceptance"):
            self.validate(review)

    def test_selected14_cannot_be_substituted(self):
        review = constructed_review()
        review["application"]["application_contract"] = "package-graph-v1"
        with self.assertRaisesRegex(RuntimeError, "application contract or acceptance"):
            self.validate(review)

    def test_required_script_extensions_export_cannot_be_removed(self):
        review = constructed_review()
        review["application"]["products"].remove("HanlinScriptExtensions")
        with self.assertRaisesRegex(RuntimeError, "application contract or acceptance"):
            self.validate(review)

    def test_original_verifier_cannot_be_substituted(self):
        review = constructed_review()
        review["application"]["verifier"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(RuntimeError, "application contract or acceptance"):
            self.validate(review)

    def test_old_contract_path_cannot_be_used_for15(self):
        review = constructed_review()
        review["application"]["contract"]["path"] = API.GRAPH_CONTRACT
        with self.assertRaisesRegex(RuntimeError, "application contract or acceptance"):
            self.validate(review)

    def test_another_vendor_path_cannot_be_included(self):
        review = constructed_review()
        review["gitlink_transition"]["path"] = "Vendor/NotebookEditorSDK"
        with self.assertRaisesRegex(RuntimeError, "SDK gitlink transition"):
            self.validate(review)

    def test_missing_qualification_handoff_refuses(self):
        review = constructed_review()
        review["qualification_inputs"] = []
        with self.assertRaisesRegex(RuntimeError, "qualification handoff"):
            self.validate(review)

    def test_real_changed_gitlink_requires_new_review_and_refuses_downgrade(self):
        with tempfile.TemporaryDirectory(prefix="selected15-gitlink-") as directory:
            root = Path(directory).resolve()
            def git(*args, data=None):
                return subprocess.check_output(["git", *args], cwd=root, input=data)
            git("init", "-q")
            objects = G.text(ROOT, "rev-parse", "--path-format=absolute", "--git-path", "objects")
            (root / ".git/objects/info/alternates").write_text(objects + "\n")
            parent = G.text(ROOT, "rev-parse", "HEAD")
            git("read-tree", "--prefix=Vendor/", parent + ":Vendor")
            git("update-index", "--cacheinfo", "160000," + CONTRACT["revision"] + ",Vendor/HanlinSDK")
            tree = git("write-tree").decode().strip()
            env = dict(os.environ, GIT_AUTHOR_NAME="Routing control", GIT_AUTHOR_EMAIL="routing@invalid",
                       GIT_COMMITTER_NAME="Routing control", GIT_COMMITTER_EMAIL="routing@invalid")
            commit = subprocess.check_output(["git", "commit-tree", tree, "-p", parent, "-m",
                "Synthetic SDK gitlink rejection control [skip ci]"], cwd=root, env=env).decode().strip()
            git("update-ref", "HEAD", commit)
            self.assertTrue(S["required"](root, N["SOURCE"], vars(G), N))
            for reference in (N["REFERENCE"], C["APPLICATION_REFERENCE"]):
                with self.subTest(reference=reference), self.assertRaisesRegex(
                        RuntimeError, "Missing exact selected15"):
                    G.verify_reviewed_vendor(root, N["SOURCE"], reference)

    def test_explicit_proof_format_does_not_infer_selector_or_accept_native_claim(self):
        value = {"hanlin_source_mode": "application-v1", "hanlin_application_contract": S["SELECTION"],
                 "hanlin_sdk_source": {"mode": "application-v1", "schema": API.GRAPH_SCHEMA,
                     "revision": CONTRACT["revision"], "nativeAcceptance": False, "originalAppAdmission": False}}
        self.assertEqual(RUNTIME.proof_pin(value), CONTRACT["revision"])
        for mutation in ("selector_absent", "selector_unknown", "native_claim", "legacy_sha"):
            with self.subTest(mutation=mutation):
                changed = copy.deepcopy(value)
                if mutation == "selector_absent":
                    del changed["hanlin_application_contract"]
                elif mutation == "selector_unknown":
                    changed["hanlin_application_contract"] = "package-graph-sdk16-v1"
                elif mutation == "native_claim":
                    changed["hanlin_sdk_source"]["nativeAcceptance"] = True
                else:
                    changed["hanlin_sdk_source"]["sha"] = CONTRACT["revision"]
                with self.assertRaises(ValueError):
                    RUNTIME.proof_pin(changed)

    def test_hq_reaches_original_pending15_reader_before_cli(self):
        # Only the authenticated metadata-selection result is doubled; the
        # current original committed graph reader must refuse its pending state.
        review = constructed_review()
        selected = {"application": review["application"], "selection": S["SELECTION"],
                    "contract_key": "SDK15_GRAPH_CONTRACT"}
        report = {"reviewed_vendor_source": {
            "hanlin_source_mode": "application-v1", "application_source_sha": review["source"],
            "manifest": S["REVIEW_PATH"], "manifest_sha256": S["REVIEW_SHA256"]}}
        config = {"hanlin_source_mode": "application-v1", "application_source_sha": review["source"],
                  "hanlin_gitlink": CONTRACT["revision"]}
        original_run_path = runpy.run_path
        def route(path, *args, **kwargs):
            if Path(path) == ROOT / "Scripts/CI/final_integration_source.py":
                return vars(G)
            return original_run_path(path, *args, **kwargs)
        with tempfile.TemporaryDirectory(prefix="selected15-hq-") as directory, \
                mock.patch.object(G, "application_review_selection", return_value=selected), \
                mock.patch.object(HQ, "ROOT", ROOT), mock.patch.object(HQ, "OUT", Path(directory)), \
                mock.patch.object(HQ.runpy, "run_path", side_effect=route), \
                mock.patch.object(HQ, "logged") as external:
            with self.assertRaisesRegex(ValueError, "unbound"):
                HQ.prepare_original_hanlin(config, report)
            external.assert_not_called()
            self.assertNotIn("hanlin_sdk_source", report)

    def test_historical_review_bytes_and_predicates_are_preserved(self):
        for path in ("Scripts/CI/reviewed_integration_release_vendor.py",
                     "Scripts/CI/reviewed-integration-release-vendor.inputs.json",
                     "Scripts/CI/reviewed_composed_notebook_vendor.py",
                     "Scripts/CI/reviewed_system_vendor.py",
                     "Scripts/CI/hanlin-application-source.inputs.json",
                     "Scripts/CI/hanlin-application-package-graph.inputs.json"):
            self.assertEqual((ROOT / path).read_bytes(),
                             G.git(ROOT, "show", "a8671c22eeaa54d391b95893aefa41603a6e5d1b:" + path), path)
        self.assertEqual((ROOT / S["VERIFIER_PATH"]).read_bytes(),
                         G.git(ROOT, "show", S["API_COMPONENT"] + ":" + S["VERIFIER_PATH"]))
        before = G.git(ROOT, "show", "a8671c22eeaa54d391b95893aefa41603a6e5d1b:Scripts/CI/final_integration_source.py").decode()
        after = (CI / "final_integration_source.py").read_text()
        def bodies(source):
            return {node.name: ast.get_source_segment(source, node)
                    for node in ast.parse(source).body if isinstance(node, ast.FunctionDef)}
        changed = {"verify_reviewed_vendor", "verify_reviewed_build_inputs", "reviewed_vendor_source_plan",
                   "verify_build_binding", "reviewed_vendor_consumer_paths", "application_vendor_transition",
                   "verify_application_vendor_host_status"}
        originals, current = bodies(before), bodies(after)
        for name, body in originals.items():
            if name not in changed:
                self.assertEqual(current[name], body, name)


if __name__ == "__main__":
    unittest.main(verbosity=2)
