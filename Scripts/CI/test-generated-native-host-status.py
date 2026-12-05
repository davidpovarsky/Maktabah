#!/usr/bin/env python3
"""Real-Git regression controls; fixture results are not native app acceptance."""
import importlib.util
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "reviewed_composed", ROOT / "Scripts/CI/reviewed_composed_notebook_vendor.py")
HELPER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(HELPER)


class GeneratedNativeInputs(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="otz-native-input-control-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve() / "host"
        self.root.mkdir()
        self.vendor = self.root / "Vendor/SefariaMobile/Upstream"
        self.vendor.mkdir(parents=True)
        self.env = dict(os.environ, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null")
        self.git(self.vendor, "init", "-q")
        for name in ("package.json", "app.json", "metro.config.js", "babel.config.js",
                     "package-lock.json"):
            (self.vendor / name).write_text('{"original":"' + name + '"}\n')
        (self.vendor / ".gitignore").write_text("/node_modules/\n/ios/GoogleService-Info.plist\n")
        (self.vendor / "ios").mkdir()
        (self.vendor / "ios/.keep").write_text("")
        self.git(self.vendor, "add", ".")
        self.commit(self.vendor, "Original React fixture")
        revision = self.git(self.vendor, "rev-parse", "HEAD").decode().strip()
        self.git(self.root, "init", "-q")
        (self.root / "Source").mkdir()
        (self.root / "Source/GoogleService-Info.plist").write_bytes(b"original public fixture")
        (self.root / "Source/marker.swift").write_text("let original = true\n")
        self.git(self.root, "add", "Source")
        self.git(self.root, "update-index", "--add", "--cacheinfo",
                 "160000," + revision + ",Vendor/SefariaMobile/Upstream")
        self.commit(self.root, "Original host fixture")
        self.gate = {"git": self.git, "require": self.require}

    def git(self, root, *args):
        result = subprocess.run(["git", *args], cwd=root, env=self.env,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if result.returncode:
            raise RuntimeError(result.stderr.decode())
        return result.stdout

    def commit(self, root, message):
        self.git(root, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", message)

    @staticmethod
    def require(value, message):
        if not value:
            raise RuntimeError(message)

    def prepare(self):
        modules = self.vendor / "node_modules"
        modules.mkdir()
        for name in ("package.json", "app.json", "metro.config.js", "babel.config.js",
                     "node_modules"):
            (self.root / name).symlink_to(self.vendor / name)
        (self.root.parent / "node_modules").symlink_to(modules)
        for copied in (self.root / "GoogleService-Info.plist",
                       self.vendor / "ios/GoogleService-Info.plist"):
            copied.write_bytes((self.root / "Source/GoogleService-Info.plist").read_bytes())

    def observe(self):
        return HELPER.application_host_status(self.root, self.gate)

    def rejected(self):
        with self.assertRaises(RuntimeError):
            self.observe()

    def test_clean_original_source(self):
        self.assertEqual(self.observe(), "")

    def test_exact_original_outputs_preserve_source_status(self):
        self.prepare()
        self.assertEqual(self.observe(), "")
        self.assertEqual(len(HELPER.verify_generated_react_inputs(self.root, self.gate)), 6)

    def test_original_hanlin_indicator_is_preserved(self):
        self.prepare()
        actual_git = self.git
        def with_hanlin(root, *args):
            raw = actual_git(root, *args)
            return b" M Vendor/HanlinSDK\0" + raw if args and args[0] == "status" else raw
        self.gate["git"] = with_hanlin
        self.assertEqual(self.observe(), " M Vendor/HanlinSDK\0")

    def test_unrelated_untracked_file_rejected(self):
        self.prepare()
        (self.root / "unexpected.swift").write_text("unreviewed")
        self.rejected()

    def test_unrelated_tracked_change_rejected(self):
        self.prepare()
        (self.root / "Source/marker.swift").write_text("changed")
        self.rejected()

    def test_staged_change_rejected(self):
        self.prepare()
        (self.root / "Source/marker.swift").write_text("changed")
        self.git(self.root, "add", "Source/marker.swift")
        self.rejected()

    def test_partial_generated_set_rejected(self):
        self.prepare()
        (self.root / "app.json").unlink()
        self.rejected()

    def test_wrong_config_link_rejected(self):
        self.prepare()
        (self.root / "app.json").unlink()
        (self.root / "app.json").symlink_to(self.vendor / "package.json")
        self.rejected()

    def test_config_copy_is_not_original_link(self):
        self.prepare()
        path = self.root / "app.json"
        raw = path.read_bytes()
        path.unlink()
        path.write_bytes(raw)
        self.rejected()

    def test_dangling_link_rejected(self):
        self.prepare()
        (self.root / "app.json").unlink()
        (self.root / "app.json").symlink_to(self.root / "missing")
        self.rejected()

    def test_wrong_parent_modules_link_rejected(self):
        self.prepare()
        link = self.root.parent / "node_modules"
        link.unlink()
        link.symlink_to(self.root)
        self.rejected()

    def test_missing_parent_modules_link_rejected(self):
        self.prepare()
        (self.root.parent / "node_modules").unlink()
        self.rejected()

    def test_modules_directory_alias_rejected(self):
        self.prepare()
        modules = self.vendor / "node_modules"
        modules.rmdir()
        modules.symlink_to(self.root)
        self.rejected()

    def test_changed_vendor_configuration_rejected(self):
        self.prepare()
        (self.vendor / "app.json").write_text("changed")
        self.rejected()

    def test_changed_npm_lock_rejected(self):
        self.prepare()
        (self.vendor / "package-lock.json").write_text("changed")
        self.rejected()

    def test_changed_vendor_revision_rejected(self):
        self.prepare()
        self.git(self.vendor, "-c", "user.name=Fixture",
                 "-c", "user.email=fixture@example.invalid",
                 "commit", "--allow-empty", "-qm", "Different source")
        self.rejected()

    def test_changed_root_copy_rejected(self):
        self.prepare()
        (self.root / "GoogleService-Info.plist").write_bytes(b"different")
        self.rejected()

    def test_changed_vendor_copy_rejected(self):
        self.prepare()
        (self.vendor / "ios/GoogleService-Info.plist").write_bytes(b"different")
        self.rejected()

    def test_symlinked_service_copy_rejected(self):
        self.prepare()
        target = self.root / "GoogleService-Info.plist"
        target.unlink()
        target.symlink_to(self.root / "Source/GoogleService-Info.plist")
        self.rejected()

    def test_changed_source_and_matching_copies_rejected(self):
        self.prepare()
        for name in ("Source/GoogleService-Info.plist", "GoogleService-Info.plist",
                     "Vendor/SefariaMobile/Upstream/ios/GoogleService-Info.plist"):
            (self.root / name).write_bytes(b"all changed")
        self.rejected()

    def test_locally_ignored_generated_inputs_still_verified(self):
        self.prepare()
        ignore = self.root / ".git/info/exclude"
        ignore.write_text(ignore.read_text() + "\n/GoogleService-Info.plist\n")
        (self.root / "GoogleService-Info.plist").write_bytes(b"hidden change")
        self.rejected()

    def test_unexpected_porcelain_status_rejected(self):
        self.prepare()
        actual_git = self.git
        def staged_output(root, *args):
            return b" M app.json\0" if args and args[0] == "status" else actual_git(root, *args)
        self.gate["git"] = staged_output
        self.rejected()

    def test_duplicate_porcelain_entry_rejected(self):
        self.prepare()
        actual_git = self.git
        def duplicated(root, *args):
            raw = actual_git(root, *args)
            return raw + b"?? app.json\0" if args and args[0] == "status" else raw
        self.gate["git"] = duplicated
        self.rejected()


if __name__ == "__main__":
    unittest.main(verbosity=2)
