#!/usr/bin/env python3
"""Bounded source-only regression controls for the exact LegacyIdentity test transition."""
from copy import deepcopy
from functools import lru_cache
from pathlib import Path
import os
import runpy
import unittest

os.environ["GIT_ATTR_NOSYSTEM"] = "1"
ROOT = Path(__file__).resolve().parents[2]
CURRENT = runpy.run_path(str(ROOT / "Scripts/CI/reviewed_current_native15_vendor.py"))
ORIGINAL = runpy.run_path(str(ROOT / "Scripts/CI/final_integration_source.py"))


class NativeTestTransitionControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = CURRENT["NATIVE_TEST_COMPONENT"]
        cls.gate = dict(ORIGINAL)
        for name in ("text", "git", "source_object", "source_is_ancestor"):
            cls.gate[name] = lru_cache(maxsize=None)(ORIGINAL[name])
        cls.proof = CURRENT["verify_native_test_transition"](
            ROOT, cls.source, cls.source, cls.gate)

    def verify(self, gate):
        return CURRENT["verify_native_test_transition"](
            ROOT, self.source, self.source, gate)

    def test_current_source_and_consumer_record(self):
        self.assertEqual(self.proof, CURRENT["native_test_review"]())
        observation = {"vendor_tree": CURRENT["NATIVE_TEST_TREE"],
                       "native_test_api_transition": self.proof}
        self.assertEqual(CURRENT["observation_vendor_tree"](observation, self.gate),
                         CURRENT["NATIVE_TEST_TREE"])

    def test_original_source_and_consumer_record_remain_valid(self):
        source = CURRENT["SOURCE"]
        self.assertIsNone(CURRENT["verify_native_test_transition"](
            ROOT, source, source, self.gate))
        self.assertEqual(CURRENT["observation_vendor_tree"](
            {"vendor_tree": CURRENT["TREE"]}, self.gate), CURRENT["TREE"])

    def test_rejects_another_vendor_tree(self):
        gate = dict(self.gate)
        real = gate["text"]
        gate["text"] = lambda root, *args: (
            "0" * 40 if args == ("rev-parse", self.source + ":Vendor")
            else real(root, *args))
        with self.assertRaisesRegex(RuntimeError, "Vendor tree"):
            self.verify(gate)

    def test_rejects_unreviewed_component_parent_tree(self):
        gate = dict(self.gate)
        real = gate["text"]
        gate["text"] = lambda root, *args: (
            "0" * 40 if args == ("rev-parse", self.source + "^:Vendor")
            else real(root, *args))
        with self.assertRaisesRegex(RuntimeError, "Vendor tree"):
            self.verify(gate)

    def test_rejects_missing_actual_component_ancestry(self):
        gate = dict(self.gate)
        real = gate["source_is_ancestor"]
        gate["source_is_ancestor"] = lambda root, before, after: (
            False if before == CURRENT["NATIVE_TEST_COMPONENT"]
            else real(root, before, after))
        with self.assertRaisesRegex(RuntimeError, "ancestry"):
            self.verify(gate)

    def test_rejects_different_leaf_mode(self):
        gate = dict(self.gate)
        real = gate["source_object"]
        gate["source_object"] = lambda root, revision, path: (
            dict(real(root, revision, path), mode="100755")
            if revision == self.source else real(root, revision, path))
        with self.assertRaisesRegex(RuntimeError, "Git leaf"):
            self.verify(gate)

    def test_requires_complete_original_leaf_schema(self):
        gate = dict(self.gate)
        real = gate["source_object"]
        gate["source_object"] = lambda root, revision, path: (
            {key: value for key, value in real(root, revision, path).items()
             if key not in {"bytes", "sha256"}}
            if revision == self.source else real(root, revision, path))
        with self.assertRaisesRegex(RuntimeError, "Git leaf"):
            self.verify(gate)

    def test_rejects_changed_original_test_bytes(self):
        gate = dict(self.gate)
        real = gate["git"]
        target = self.source + ":" + CURRENT["NATIVE_TEST_PATH"]
        gate["git"] = lambda root, *args: (
            real(root, *args).replace(b"Set(firstIDs).count == locators.count",
                                     b"Set(firstIDs).count >= 0", 1)
            if args == ("show", target) else real(root, *args))
        with self.assertRaisesRegex(RuntimeError, "assertion inventory"):
            self.verify(gate)

    def test_successor_observation_requires_exact_component(self):
        proof = deepcopy(self.proof)
        proof["application_component"] = "0" * 40
        with self.assertRaisesRegex(RuntimeError, "consumer plan"):
            CURRENT["observation_vendor_tree"](
                {"vendor_tree": CURRENT["NATIVE_TEST_TREE"],
                 "native_test_api_transition": proof}, self.gate)

    def test_source_transition_cannot_claim_native_acceptance(self):
        proof = deepcopy(self.proof)
        proof["native_acceptance"] = True
        with self.assertRaisesRegex(RuntimeError, "consumer plan"):
            CURRENT["observation_vendor_tree"](
                {"vendor_tree": CURRENT["NATIVE_TEST_TREE"],
                 "native_test_api_transition": proof}, self.gate)

    def test_rejects_missing_or_relabelled_successor_record(self):
        for observation in (
                {"vendor_tree": CURRENT["NATIVE_TEST_TREE"]},
                {"vendor_tree": CURRENT["TREE"], "native_test_api_transition": self.proof}):
            with self.subTest(observation=observation):
                with self.assertRaisesRegex(RuntimeError, "consumer plan"):
                    CURRENT["observation_vendor_tree"](observation, self.gate)


if __name__ == "__main__":
    unittest.main()
