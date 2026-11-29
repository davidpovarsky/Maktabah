"""Portable route provenance controls; these execute no native acceptance case."""

import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch


resolve_inputs = runpy.run_path(str(Path(__file__).with_name("miniapps_producer_routes.py")))["resolve_inputs"]
VARIABLE = "OTZARIA_MINIAPPS_PRODUCER_INPUTS"


class ProducerRoutes(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="miniapps-producer-route-")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name).resolve()
        (self.root / "Scripts/CI").mkdir(parents=True)
        self.name = "Scripts/CI/reviewed.inputs.json"
        self.path = self.root / self.name
        self.path.write_bytes(b'{"producer_source_sha":"actual-review-fixture"}\n')
        self.historical = self.root / "Scripts/CI/historical.inputs.json"
        self.git("init", "-q")
        self.git("add", self.name)
        self.git("-c", "user.name=Route fixture", "-c", "user.email=route@example.invalid",
                 "commit", "-qm", "Bind fixture bytes")

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, check=True,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)

    def selected(self, name):
        with patch.dict(os.environ, {VARIABLE: name}):
            return resolve_inputs(self.root, self.historical)

    def test_historical_default_unchanged(self):
        with patch.dict(os.environ, {}, clear=True):
            self.assertEqual(resolve_inputs(self.root, self.historical), self.historical)

    def test_exact_committed_route(self):
        self.assertEqual(self.selected(self.name), self.path)

    def test_changed_route_is_rejected(self):
        self.path.write_bytes(b'{}\n')
        with self.assertRaisesRegex(RuntimeError, "exact committed"):
            self.selected(self.name)

    def test_untracked_route_is_rejected(self):
        other = self.root / "Scripts/CI/untracked.json"
        other.write_bytes(self.path.read_bytes())
        with self.assertRaisesRegex(RuntimeError, "exact committed"):
            self.selected(str(other.relative_to(self.root)))

    def test_unsafe_route_paths_are_rejected(self):
        for name in ("", str(self.path), "Scripts/CI/../CI/reviewed.inputs.json",
                     "Scripts//CI/reviewed.inputs.json", "Scripts/CI/reviewed.inputs.json\n",
                     "Scripts\\CI\\reviewed.inputs.json", "Scripts/CI/subdir/input.json"):
            with self.subTest(name=name), self.assertRaises(RuntimeError):
                self.selected(name)

    def test_symlink_is_rejected(self):
        alias = self.root / "Scripts/CI/alias.json"
        alias.symlink_to(self.path.name)
        with self.assertRaisesRegex(RuntimeError, "canonical regular"):
            self.selected(str(alias.relative_to(self.root)))

    def test_aliased_parent_is_rejected(self):
        actual = self.root / "ActualCI"
        (self.root / "Scripts/CI").rename(actual)
        (self.root / "Scripts/CI").symlink_to(actual)
        with self.assertRaisesRegex(RuntimeError, "canonical regular"):
            self.selected(self.name)


if __name__ == "__main__":
    unittest.main()
