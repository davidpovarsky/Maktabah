#!/usr/bin/env python3
"""Regression controls for the real provider source-verification boundary."""
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest


spec = importlib.util.spec_from_file_location(
    "verify_packet", Path(__file__).with_name("verify_packet.py"))
verifier = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verifier)


class ProviderInputTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.module = "Modules/UnifiedDocumentsProvenance"
        self.source = self.root / self.module / "Sources" / "Carrier.swift"
        self.source.parent.mkdir(parents=True)
        self.source.write_bytes(b"public struct OriginalCarrier {}\n")
        self.manifest = self.root / self.module / "Package.swift"
        self.manifest.write_bytes(b"// exact original package fixture\n")
        self.git("init", "--quiet")
        self.git("add", ".")
        self.git("-c", "user.name=Provider input regression",
                 "-c", "user.email=provider-input-regression@localhost",
                 "commit", "--quiet", "-m", "Original provider fixture")
        self.dependencies = {"providerModules": {
            self.module: self.git("rev-parse", "HEAD:" + self.module).strip()}}

    def git(self, *arguments):
        return subprocess.run(["git", "-C", str(self.root), *arguments],
                              capture_output=True, text=True, check=True).stdout

    def skip(self, path):
        self.git("update-index", "--skip-worktree", str(path.relative_to(self.root)))

    def verify(self):
        return verifier.verify_provider(self.root, self.dependencies)

    def test_complete_original_provider_is_accepted(self):
        self.assertEqual(self.verify(), "VERIFIED_ORIGINAL_MODULE_TREES")

    def test_sparse_missing_source_is_refused(self):
        self.skip(self.source)
        self.source.unlink()
        self.assertEqual(self.git("diff", "--name-only", "HEAD"), "")
        with self.assertRaisesRegex(RuntimeError, "input is missing"):
            self.verify()

    def test_sparse_missing_package_manifest_is_refused(self):
        self.skip(self.manifest)
        self.manifest.unlink()
        with self.assertRaisesRegex(RuntimeError, "input is missing"):
            self.verify()

    def test_skipped_changed_source_is_refused(self):
        self.skip(self.source)
        self.source.write_bytes(b"public struct ChangedCarrier {}\n")
        self.assertEqual(self.git("diff", "--name-only", "HEAD"), "")
        with self.assertRaisesRegex(RuntimeError, "physical bytes differ"):
            self.verify()

    def test_executable_drift_is_refused_when_git_ignores_modes(self):
        self.git("config", "core.filemode", "false")
        self.source.chmod(0o755)
        self.assertEqual(self.git("diff", "--name-only", "HEAD"), "")
        with self.assertRaisesRegex(RuntimeError, "executable mode differs"):
            self.verify()

    def test_symlink_to_identical_source_bytes_is_refused(self):
        self.skip(self.source)
        saved = self.root / "source-outside-module.swift"
        self.source.rename(saved)
        self.source.symlink_to(saved)
        with self.assertRaisesRegex(RuntimeError, "input is missing or redirected"):
            self.verify()

    def test_redirected_source_directory_is_refused(self):
        self.skip(self.source)
        saved = self.root / "source-outside-module"
        self.source.parent.rename(saved)
        self.source.parent.symlink_to(saved, target_is_directory=True)
        with self.assertRaisesRegex(RuntimeError, "directory is missing or redirected"):
            self.verify()

    def test_ignored_extra_source_is_still_refused(self):
        self.git("config", "core.excludesFile", str(self.root / "provider-ignore"))
        (self.root / "provider-ignore").write_text("Extra.swift\n")
        (self.source.parent / "Extra.swift").write_text("public struct Extra {}\n")
        with self.assertRaisesRegex(RuntimeError, "ignored extra inputs"):
            self.verify()


if __name__ == "__main__":
    unittest.main()
