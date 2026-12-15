"""The two attribution leaves must never admit changes to producer or test files."""
from pathlib import Path
import json
import runpy
import unittest

gate = runpy.run_path(str(Path(__file__).with_name("hq-stage2-focused-apple.py")))
root = gate["OTZARIA_ROOT"]


class AttributionTests(unittest.TestCase):
    def test_current_checkout(self):
        result = gate["verify_otzaria_test_additions"](json.loads(gate["INPUTS"].read_text()))
        self.assertEqual(result["reviewed_attribution_files"], 2)
        self.assertEqual(result["binary_attribution"], "PRODUCER_TREE_ONLY_NOT_CURRENT_WHOLE_TREE")

    def test_exact_leaves_only(self):
        entries = gate["git_tree_entries"]("HEAD", root)
        verify = gate["reviewed_attribution"]
        for leaf in ("LICENSE", "PROVENANCE.md"):
            path = root + "/" + leaf
            for field, value in (("blob", "0"*40), ("mode", "120000"), ("type", "tree")):
                with self.subTest(leaf=leaf, field=field), self.assertRaises(RuntimeError):
                    verify({**entries, path: {**entries[path], field: value}})
            with self.assertRaises(RuntimeError):
                verify({k:v for k,v in entries.items() if k != path})
        extra = root + "/LICENSE.swift"
        filtered = verify({**entries, extra: entries[root + "/LICENSE"]})
        self.assertIn(extra, filtered)
        manifest = json.loads(gate["TEST_ADDITIONS_MANIFEST"].read_text())
        producer = gate["git_tree_entries"](manifest["producer_sha"], root)
        with self.assertRaises(RuntimeError):
            gate["validate_test_additions"](producer, filtered, manifest)


if __name__ == "__main__":
    unittest.main()
