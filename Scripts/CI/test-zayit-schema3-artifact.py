"""Exercise a real reviewed checkout and Mac archive without modifying either.

Run on macOS with Python 3.11+ and ZAYIT_SCHEMA3_TAR pointing at the retained tar.
The current Git HEAD must contain the reviewed schema 3 inputs.
"""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

import zayit_schema3_artifact as admission


@unittest.skipUnless(os.environ.get("ZAYIT_SCHEMA3_TAR"), "requires the reviewed Mac artifact")
class SchemaThree(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        scratch = tempfile.TemporaryDirectory()
        cls.addClassCleanup(scratch.cleanup)
        cls.root = Path(scratch.name) / "fixture"
        cls.tar = Path(os.environ["ZAYIT_SCHEMA3_TAR"]).resolve(strict=True)
        source = Path(__file__).resolve().parents[2]
        subprocess.run(["git", "clone", "-q", "--shared", "--no-checkout", str(source), str(cls.root)], check=True)
        subprocess.run(["git", "-C", str(cls.root), "checkout", "HEAD", "--",
                        admission.PORT, admission.REVIEW, admission.VERIFIER], check=True)
        cls.build = cls.root / admission.PORT / "build"
        cls.build.mkdir()
        # Authenticate the immutable tar before unpacking into an empty private directory.
        import runpy
        gate = runpy.run_path(str(cls.root / admission.VERIFIER))
        gate["inspect_archive"](cls.tar, admission.artifact())
        subprocess.run(["tar", "-xf", str(cls.tar), "-C", str(cls.build)], check=True)

    def test_real_framework(self):
        result = admission.verify(self.root, self.tar)
        self.assertEqual(len(result["built_files_sha256"]), 7)
        self.assertEqual(result["architectures"], {"ios-arm64": ["arm64"],
                         "ios-arm64_x86_64-simulator": ["arm64", "x86_64"]})
        for key in ("native_acceptance", "app_acceptance", "release_acceptance"):
            self.assertIs(result[key], False)

    def changed(self, path, error):
        old = path.read_bytes()
        try:
            path.write_bytes(old + b" ")
            with self.assertRaisesRegex(RuntimeError, error):
                admission.verify(self.root, self.tar)
        finally:
            path.write_bytes(old)

    def test_physical_source(self):
        self.changed(self.root / admission.PORT / "Rust/src/index_schema.rs", "physical Zayit input")

    def test_review(self):
        self.changed(self.root / admission.REVIEW, "Committed engine admission input changed")

    def test_verifier(self):
        self.changed(self.root / admission.VERIFIER, "Unexpected local engine verifier")

    def test_installed_header(self):
        self.changed(self.build / admission.FRAMEWORK / "ios-arm64/Headers/module.modulemap",
                     "Installed local framework is stale")

    def test_foreign_archive(self):
        wrong = self.root / self.tar.name
        wrong.write_bytes(b"wrong")
        with self.assertRaisesRegex(RuntimeError, "archive is stale"):
            admission.verify(self.root, wrong)

    def test_colliding_archive_link(self):
        with tempfile.TemporaryDirectory() as directory:
            alias = Path(directory) / self.tar.name
            alias.symlink_to(self.tar)
            with self.assertRaisesRegex(RuntimeError, "symbolic link"):
                admission.verify(self.root, alias)


if __name__ == "__main__":
    unittest.main()
