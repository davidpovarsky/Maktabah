#!/usr/bin/env python3
"""Exercise the exact Vendor successor with original Git objects and files."""
import io
from pathlib import Path
import runpy
import subprocess
import tarfile
import tempfile
import unittest
from unittest import mock


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GATE = runpy.run_path(str(HERE / "final_integration_source.py"))
KIT = runpy.run_path(str(HERE / "reviewed_communication_vendor.py"))
SOURCE = GATE["text"](ROOT, "rev-parse", "HEAD")
MODULE = KIT["MODULE_PATH"]
PACKAGE = KIT["KIT_PATH"]


class CommunicationVendorTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.checkout = Path(temporary.name).resolve()
        self.git("init", "-q")
        objects = GATE["text"](ROOT, "rev-parse", "--path-format=absolute", "--git-path", "objects")
        (self.checkout / ".git/objects/info/alternates").write_text(objects + "\n")
        self.git("read-tree", SOURCE)
        self.git("update-ref", "HEAD", SOURCE)
        archive = GATE["git"](ROOT, "archive", "--format=tar", SOURCE, "--", MODULE, PACKAGE)
        with tarfile.open(fileobj=io.BytesIO(archive), mode="r:") as stream:
            for member in stream:
                relative = Path(member.name)
                self.assertFalse(relative.is_absolute())
                self.assertNotIn("..", relative.parts)
                self.assertTrue(member.isdir() or member.isfile())
                path = self.checkout / relative
                if member.isdir():
                    path.mkdir(parents=True, exist_ok=True)
                else:
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_bytes(stream.extractfile(member).read())
                    path.chmod(member.mode & 0o777)

    def git(self, *args, data=None):
        return subprocess.run(["git", *args], cwd=self.checkout, input=data,
                              capture_output=True, check=True, timeout=10).stdout

    def admit(self, source=SOURCE):
        return GATE["communication_vendor_admission"](self.checkout, source, GATE)

    def new_head(self, path, data):
        blob = self.git("hash-object", "-w", "--stdin", data=data).decode().strip()
        self.git("update-index", "--add", "--cacheinfo", "100644", blob, path)
        tree = self.git("write-tree").decode().strip()
        head = self.git("-c", "user.name=Source Binding Test", "-c", "user.email=source@example.test",
                        "commit-tree", tree, "-p", SOURCE, "-m", "Unreviewed fixture").decode().strip()
        self.git("update-ref", "HEAD", head)
        return head

    def test_exact_inverse_preserves_actual_checkout_and_scoped_producer_trees(self):
        admission = self.admit()
        original = GATE["vendor_entries"](self.checkout, KIT["PREVIOUS"])
        self.assertEqual(len(admission.physical), 32)
        self.assertEqual(GATE["text"](self.checkout, "rev-parse", "HEAD:Vendor"), KIT["VENDOR"])
        self.assertEqual(admission.gate["text"](self.checkout, "rev-parse", "HEAD"), SOURCE)
        self.assertEqual(admission.gate["text"](self.checkout, "rev-parse", "HEAD:Vendor"), KIT["PREVIOUS_VENDOR"])
        self.assertEqual(admission.gate["vendor_entries"](self.checkout, SOURCE), original)
        self.assertEqual(admission.gate["vendor_entries"](self.checkout, SOURCE, PACKAGE),
                         GATE["vendor_entries"](self.checkout, SOURCE, PACKAGE))
        self.assertEqual(admission.gate["text"](self.checkout, "rev-parse", "HEAD:" + PACKAGE), KIT["KIT_TREE"])

    def test_original_verifier_failure_is_propagated(self):
        def original(root, source, reference, predecessor_gate, *_):
            self.assertEqual(root, self.checkout)
            self.assertEqual(source, SOURCE)
            self.assertEqual(predecessor_gate["text"](root, "rev-parse", "HEAD:Vendor"), KIT["PREVIOUS_VENDOR"])
            raise RuntimeError("Original verifier rejected retained source")

        current = {"required": lambda *_: True, "REFERENCE": {}, "verify_vendor": original}
        with mock.patch.dict(GATE["verify_reviewed_vendor"].__globals__, current_native15_module=lambda: current):
            with self.assertRaisesRegex(RuntimeError, "Original verifier rejected"):
                GATE["verify_reviewed_vendor"](self.checkout, SOURCE, {})

    def test_projection_receipt_round_trip_and_recheck(self):
        admission = self.admit()
        previous = {"vendor_tree": KIT["PREVIOUS_VENDOR"], "native_qualified": False,
                    "physical_source_sha256": {"Vendor/retained": "predecessor digest"}}
        accepted = admission.report(previous)
        self.assertEqual(accepted["vendor_tree"], KIT["VENDOR"])
        self.assertEqual(admission.recheck(accepted), previous)
        self.assertEqual(KIT["observed_kit_hashes"](accepted), admission.physical)
        accepted["physical_source_sha256"][PACKAGE + "/Package.swift"] = "changed"
        with self.assertRaisesRegex(RuntimeError, "previously admitted Communication Kit changed"):
            admission.recheck(accepted)

    def test_old_source_cannot_be_declared_with_successor_head(self):
        with self.assertRaises(RuntimeError):
            self.admit(KIT["PREVIOUS"])

    def test_other_vendor_addition_is_rejected(self):
        bad = self.new_head("Vendor/other-source.txt", b"new Vendor leaf")
        with self.assertRaisesRegex(RuntimeError, "Vendor changed beyond"):
            self.admit(bad)

    def test_modified_committed_kit_leaf_is_rejected(self):
        bad = self.new_head(PACKAGE + "/Package.swift", b"not the reviewed package")
        with self.assertRaisesRegex(RuntimeError, "Vendor changed beyond"):
            self.admit(bad)

    def test_modified_working_kit_leaf_and_mode_are_rejected(self):
        path = self.checkout / PACKAGE / "Package.swift"
        original = path.read_bytes()
        path.write_bytes(original + b"\n")
        with self.assertRaisesRegex(RuntimeError, "Actual source bytes or mode"):
            self.admit()
        path.write_bytes(original)
        path.chmod(0o755)
        with self.assertRaisesRegex(RuntimeError, "Actual source bytes or mode"):
            self.admit()

    def test_untracked_kit_source_is_rejected(self):
        (self.checkout / PACKAGE / "Sources" / "Added.swift").write_text("let unrelated = true\n")
        with self.assertRaisesRegex(RuntimeError, "Unreviewed files"):
            self.admit()

    def test_original_checkout_metadata_only_binds_owned_code(self):
        (self.checkout / MODULE).write_text("raise RuntimeError('uncommitted code ran')\n")
        with self.assertRaisesRegex(RuntimeError, "Uncommitted admission input"):
            self.admit()


if __name__ == "__main__":
    unittest.main()
