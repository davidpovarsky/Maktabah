#!/usr/bin/env python3
"""Negative controls for exact-source bundle admission; never runs Metro."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock


script = Path(os.environ.get("MAKTABAH_BUNDLE_ADMISSION_SCRIPT", ""))
if not script.is_file():
    script = Path(__file__).resolve().parents[5] / "Scripts/CI/prepare-system-embedded-bundle.py"
spec = importlib.util.spec_from_file_location("system_embedded_bundle", script)
admission = importlib.util.module_from_spec(spec)
spec.loader.exec_module(admission)


class BundleAdmissionTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name).resolve()

    def tearDown(self):
        self.temporary.cleanup()

    def repository(self):
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        subprocess.run(["git", "config", "user.email", "test@example.invalid"], cwd=self.root, check=True)
        subprocess.run(["git", "config", "user.name", "Admission test"], cwd=self.root, check=True)
        (self.root / "source.js").write_bytes(b"export const source = 'original';\n")
        subprocess.run(["git", "add", "source.js"], cwd=self.root, check=True)
        subprocess.run(["git", "commit", "-qm", "fixture"], cwd=self.root, check=True)

    def test_exact_git_bytes_detect_unstaged_and_staged_source_drift(self):
        self.repository()
        admitted = admission.tracked_snapshot(self.root, "HEAD", ["source.js"])
        self.assertEqual(admitted["source.js"]["sha256"], hashlib.sha256((self.root / "source.js").read_bytes()).hexdigest())
        (self.root / "source.js").write_bytes(b"export const source = 'changed';\n")
        with self.assertRaisesRegex(admission.AdmissionError, "Working bytes differ"):
            admission.tracked_snapshot(self.root, "HEAD", ["source.js"])
        subprocess.run(["git", "add", "source.js"], cwd=self.root, check=True)
        with self.assertRaisesRegex(admission.AdmissionError, "Working bytes differ"):
            admission.tracked_snapshot(self.root, "HEAD", ["source.js"])

    def test_source_symlink_cannot_redirect_committed_bytes(self):
        self.repository()
        (self.root / "source.js").rename(self.root / "outside.js")
        (self.root / "source.js").symlink_to("outside.js")
        with self.assertRaisesRegex(admission.AdmissionError, "Symlink input"):
            admission.tracked_snapshot(self.root, "HEAD", ["source.js"])

    def test_optional_platform_rules_do_not_admit_current_required_package(self):
        self.assertFalse(admission.platform_allows(["linux"], "darwin"))
        self.assertFalse(admission.platform_allows(["!darwin"], "darwin"))
        self.assertTrue(admission.platform_allows(["darwin", "linux"], "darwin"))
        self.assertTrue(admission.platform_allows(None, "darwin"))

    def dependencies(self):
        modules = self.root / "node_modules"
        (modules / "sample").mkdir(parents=True)
        identity = {"version": "1.0.0", "resolved": "https://example.invalid/sample.tgz", "integrity": "sha512-test"}
        packages = {"node_modules/sample": identity}
        for file, value in ((self.root / "package-lock.json", {"": {}, **packages}),
                            (modules / ".package-lock.json", packages)):
            file.write_text(json.dumps({"lockfileVersion": 3, "packages": value}))
        (modules / "sample/package.json").write_text(json.dumps({"name": "sample", "version": "1.0.0"}))
        return modules

    def probe(self, arguments, cwd):
        if arguments[0] == "npm":
            return b"11.0.0\n"
        return json.dumps({"node": "v22.0.0", "platform": "darwin", "arch": "arm64", "packages": {}}).encode()

    def test_matching_dependency_lock_rejects_changed_installed_package(self):
        modules = self.dependencies()
        with mock.patch.object(admission, "command", self.probe):
            self.assertEqual(admission.installed_dependencies(self.root)["installed_package_count"], 1)
            (modules / "sample/package.json").write_text('{"version":"9.0.0"}')
            with self.assertRaisesRegex(admission.AdmissionError, "package version differs"):
                admission.installed_dependencies(self.root)

    def test_matching_version_cannot_hide_different_lock_integrity(self):
        modules = self.dependencies()
        path = modules / ".package-lock.json"
        value = json.loads(path.read_text())
        value["packages"]["node_modules/sample"]["integrity"] = "sha512-other"
        path.write_text(json.dumps(value))
        with mock.patch.object(admission, "command", self.probe):
            with self.assertRaisesRegex(admission.AdmissionError, "lock identity differs"):
                admission.installed_dependencies(self.root)

    def test_absent_required_dependency_is_rejected(self):
        self.dependencies()
        path = self.root / "package-lock.json"
        value = json.loads(path.read_text())
        value["packages"]["node_modules/missing"] = {"version": "1.0.0"}
        path.write_text(json.dumps(value))
        with mock.patch.object(admission, "command", self.probe):
            with self.assertRaisesRegex(admission.AdmissionError, "Required npm package is absent"):
                admission.installed_dependencies(self.root)

    def test_bundle_manifest_binds_assets_and_rejects_symlink_output(self):
        (self.root / "main.jsbundle").write_bytes(b"original actual bundle")
        (self.root / "icon.png").write_bytes(b"asset bytes")
        manifest = admission.output_manifest(self.root)
        self.assertEqual(set(manifest), {"main.jsbundle", "icon.png"})
        (self.root / "redirect.js").symlink_to("main.jsbundle")
        with self.assertRaisesRegex(admission.AdmissionError, "must not contain a symlink"):
            admission.output_manifest(self.root)

    def test_no_empty_bundle_can_be_published_as_success(self):
        (self.root / "main.jsbundle").write_bytes(b"")
        with self.assertRaisesRegex(admission.AdmissionError, "nonempty main.jsbundle"):
            admission.output_manifest(self.root)


if __name__ == "__main__":
    unittest.main(verbosity=2)
