"""Validate evidence pins against actual Git blobs, including negative controls."""
import hashlib
import json
from pathlib import Path
import runpy
import subprocess
import unittest

HERE = Path(__file__).resolve().parent
CORE = runpy.run_path(str(HERE / "reader-full-v32-ui-observation.py"))
read = CORE["archived_input"]


class ArchivedInputs(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        removed = subprocess.check_output(
            ["git", "diff", "--diff-filter=D", "--name-only", CORE["PRE_OFFLOAD"],
             CORE["OFFLOAD"], "--", "docs/hq-integration"], cwd=CORE["ROOT"], text=True)
        cls.pins = {}
        for version in ("v32", "v40"):
            config = json.loads((HERE / f"reader-full-{version}-ui-observation.inputs.json").read_text())
            for name in set(config["execution_input_paths"]).intersection(removed.splitlines()):
                pin = config["input_sha256"][name]
                if cls.pins.setdefault(name, pin) != pin:
                    raise AssertionError(name)

    def test_all_historical_pins(self):
        self.assertEqual(len(self.pins), 41)
        for name, pin in self.pins.items():
            with self.subTest(name=name):
                self.assertEqual(hashlib.sha256(read(name, pin)).hexdigest(), pin)

    def test_wrong_pin(self):
        with self.assertRaisesRegex(ValueError, "byte pin changed"):
            read(next(iter(self.pins)), "0" * 64)

    def test_no_fallback_for_sources_or_untracked_paths(self):
        for name in ("Source/Missing.swift", "docs/hq-integration/../missing",
                     "docs/hq-integration/never-tracked.json", "docs/hq-integration/missing/../other"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                read(name, "0" * 64)


if __name__ == "__main__":
    unittest.main()
