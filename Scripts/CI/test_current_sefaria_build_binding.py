#!/usr/bin/env python3
"""Focused source-binding controls using actual pinned original contract data.

These pure build-input fixtures confer no native, physical SDK, or app credit.
"""
import copy
import hashlib
import json
from pathlib import Path
import runpy
import unittest

ROOT = Path(__file__).resolve().parents[2]
GATE = runpy.run_path(str(ROOT / "Scripts/CI/final_integration_source.py"))
CURRENT = runpy.run_path(str(ROOT / "Scripts/CI/reviewed_current_native15_vendor.py"))
SYSTEM = GATE["system_vendor_module"]()
SELECTED = GATE["selected15_vendor_module"]()
DRIVER = runpy.run_path(str(ROOT / "Scripts/CI/prepare-current-sefaria-source.py"))


class CurrentSefariaBinding(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = GATE["text"](ROOT, "rev-parse", "HEAD")
        cls.review = CURRENT["load_review"](ROOT, CURRENT["REFERENCE"], GATE)
        cls.transition = CURRENT["sefaria_build_transition"](ROOT, cls.source, cls.review, GATE)
        system = SYSTEM["load_review"](ROOT, SYSTEM["REFERENCE"], GATE)
        cls.before = json.loads(GATE["git"](ROOT, "show",
            GATE["INTEGRATION_BASE"] + ":" + GATE["INPUTS"]))
        cls.after = json.loads(GATE["committed_bytes"](ROOT, GATE["INPUTS"]))
        cls.after["sefaria_gitlink"] = cls.transition["after"]
        cls.observation = {
            "manifest": CURRENT["REVIEW_PATH"], "manifest_sha256": CURRENT["REVIEW_SHA256"],
            "scope": CURRENT["SCOPE"], "vendor_tree": GATE["text"](ROOT, "rev-parse", "HEAD:Vendor"),
            "hanlin_source_mode": "application-v1",
            "hanlin_application_contract": CURRENT["SELECTION"], "native_qualified": False,
            "compiled_producer_admission": CURRENT["PENDING"],
            "historical_predecessor": {
                "manifest": SYSTEM["REVIEW_PATH"], "manifest_sha256": SYSTEM["REVIEW_SHA256"],
                "native_qualified": False, "consumer_inputs": system["consumer_inputs"],
                "build_inputs": system["build_inputs"]},
            "original_hanlin_application": {
                "revision": cls.review["application"]["revision"], "products": SELECTED["PRODUCTS"]},
            "historical_overlay_source": {"review": cls.review["prior_review"]},
            "sefaria_build_source": cls.transition,
            "native_test_api_transition": CURRENT["native_test_review"](),
        }

    def verify(self, after=None, observation=None):
        return CURRENT["verify_build_inputs"](
            self.before, self.after if after is None else after,
            self.observation if observation is None else observation,
            GATE, SYSTEM, SELECTED)

    def test_current_pin_retains_original_build_predicates(self):
        result = self.verify()
        self.assertEqual(result["sefaria_build_source"], self.transition)
        self.assertEqual(result["hanlin_application"]["revision"], self.after["hanlin_gitlink"])
        self.assertEqual(result["original_system"]["after"], SYSTEM["JS_PATHS"])

    def test_old_pin_cannot_admit_current_source(self):
        for old_pin in [CURRENT["SEFARIA_BEFORE"], CURRENT["SEFARIA_AFTER"]]:
            after = copy.deepcopy(self.after)
            after["sefaria_gitlink"] = old_pin
            with self.assertRaises(RuntimeError):
                self.verify(after=after)

    def test_unreviewed_new_pin_rejected(self):
        after = copy.deepcopy(self.after)
        after["sefaria_gitlink"] = "f" * 40
        with self.assertRaises(RuntimeError):
            self.verify(after=after)

    def test_resource_byte_contract_rejected(self):
        after = copy.deepcopy(self.after)
        after["resources"]["sources/toc.json"]["size"] += 1
        with self.assertRaises(RuntimeError):
            self.verify(after=after)

    def test_other_original_artifact_contract_rejected(self):
        after = copy.deepcopy(self.after)
        after["resource_bundle_sha256"] = "0" * 64
        with self.assertRaises(RuntimeError):
            self.verify(after=after)

    def test_forged_resource_proof_rejected(self):
        observation = copy.deepcopy(self.observation)
        observation["sefaria_build_source"]["resource_proof"]["sha256"] = "0" * 64
        with self.assertRaises(RuntimeError):
            self.verify(observation=observation)

    def test_exact_original_inverse_and_actual_controller(self):
        record, derived = DRIVER["checked_controller"](ROOT)
        original = GATE["committed_bytes"](ROOT, DRIVER["ORIGINAL"])
        without_setter = derived.replace(DRIVER["ANCHOR"] + DRIVER["SETTER"],
                                         DRIVER["ANCHOR"], 1)
        self.assertEqual(without_setter, original.replace(DRIVER["R6_BEFORE"],
                                                         DRIVER["R6_AFTER"], 1))
        self.assertEqual(without_setter.replace(DRIVER["R6_AFTER"], DRIVER["R6_BEFORE"], 1), original)
        self.assertEqual(DRIVER["inverse"](derived), original)
        self.assertEqual(record["derived"]["sha256"], hashlib.sha256(derived).hexdigest())
        self.assertNotEqual(record["derived"]["sha256"], record["original"]["sha256"])
        with self.assertRaises(ValueError):
            DRIVER["derive"](original + b"\n")

    def test_original_r6_donor_and_exact_phase_delta(self):
        original = GATE["committed_bytes"](ROOT, DRIVER["ORIGINAL"])
        source = GATE["git"](ROOT, "show", DRIVER["R6_SOURCE"] + ":" + DRIVER["ORIGINAL"])
        record, derived = DRIVER["checked_controller"](ROOT)
        self.assertEqual(record["phase_support"], DRIVER["validate_r6_source"](source))
        self.assertEqual(record["original"]["sha256"], DRIVER["ORIGINAL_SHA256"])
        self.assertEqual(derived.count(DRIVER["R6_AFTER"]), 1)
        self.assertNotIn(DRIVER["R6_BEFORE"], derived)
        with self.assertRaises(ValueError):
            DRIVER["validate_r6_source"](source + b"\n")

    def test_closed_inverse_rejects_missing_or_duplicate_transforms(self):
        original = GATE["committed_bytes"](ROOT, DRIVER["ORIGINAL"])
        derived = DRIVER["derive"](original)
        for changed in [
            derived.replace(DRIVER["R6_AFTER"], DRIVER["R6_BEFORE"], 1),
            derived.replace(DRIVER["ANCHOR"] + DRIVER["SETTER"], DRIVER["ANCHOR"], 1),
            derived + DRIVER["R6_AFTER"],
            derived + DRIVER["ANCHOR"] + DRIVER["SETTER"],
        ]:
            with self.assertRaises(ValueError):
                DRIVER["inverse"](changed)

    def test_current_native_test_transition_cannot_be_missing_or_changed(self):
        missing = copy.deepcopy(self.observation)
        missing.pop("native_test_api_transition")
        changed = copy.deepcopy(self.observation)
        changed["native_test_api_transition"]["assertions_preserved"] = 0
        for observation in [missing, changed]:
            with self.assertRaises(RuntimeError):
                self.verify(observation=observation)

    def test_current_review_and_original_helpers_preserved(self):
        self.assertEqual(GATE["sha"](GATE["committed_bytes"](ROOT, CURRENT["REVIEW_PATH"])),
                         CURRENT["REVIEW_SHA256"])
        for path, digest in self.review["original_helpers"].items():
            self.assertEqual(GATE["sha"](GATE["committed_bytes"](ROOT, path)), digest)


if __name__ == "__main__":
    unittest.main(verbosity=2)
