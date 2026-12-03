"""Actual restore predicates with explicit transport/product fixtures; no Apple or native PASS."""
import copy
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import shutil
import tempfile
import unittest
from unittest.mock import patch
import zipfile

CI = Path(__file__).resolve().parent
RESTORE = runpy.run_path(str(CI / "otzaria-miniapps-native.py"))["restore_producer"]


def put(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(value if isinstance(value, bytes) else (json.dumps(value) + "\n").encode())


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class OriginalProducerRestoreControls(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="miniapps-restore-control-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.artifact = self.root / "transport-fixture"
        self.final = self.artifact / "app-split-evidence"
        self.checkpoint = self.final / "consumer-build"
        self.out = self.root / "output"
        self.destination = self.root / "download"
        self.source = "a" * 40
        self.config = {"producer_repository": "davidpovarsky/hanlin-ai",
                       "producer_run_id": 123, "producer_artifact_name": "app-split-123",
                       "producer_source_sha": self.source}
        self.executable = b"PORTABLE RESTORE FIXTURE ONLY, NOT A MACH-O OR NATIVE PRODUCT"
        self.info = plistlib.dumps({"CFBundleIdentifier": "com.itorah.hanlinminiapps",
                                   "CFBundleExecutable": "HanlinMiniApps"})
        self.make_export(self.final, "TEST_FAILED")
        self.make_export(self.checkpoint, "NATIVE_ACCEPTANCE_RUNNING")
        self.run_head = self.source
        globals_patch = patch.dict(RESTORE.__globals__, {
            "ROOT": self.root, "OUT": self.out, "PRODUCER_DIR": self.destination,
            "configuration": lambda: self.config,
            # Source admission is a separate original gate, not this fixture's claim.
            "verify_miniapps_source_ownership": lambda: {"scope": "RESTORE_FIXTURE_ONLY"},
            "capture": self.capture})
        globals_patch.start(); self.addCleanup(globals_patch.stop)
        transport_patch = patch.object(RESTORE.__globals__["subprocess"], "run", self.transport)
        transport_patch.start(); self.addCleanup(transport_patch.stop)

    def make_export(self, folder, status):
        folder.mkdir(parents=True)
        identity = {"commit": self.source, "tracked_file_sha256": {
            "Fixture.swift": hashlib.sha256(b"SOURCE FIXTURE ONLY").hexdigest()}}
        put(folder / "source-identity.json", identity)
        put(folder / "build.log", b"BUILD LOG FIXTURE ONLY, NO XCODE EXECUTED\n")
        put(folder / "export-codesign.log", b"SIGNATURE LOG FIXTURE ONLY, NO SIGNING EXECUTED\n")
        receipt = {"sha": self.source, "build": "EXECUTED_PASS", "status": status,
                   "build_command": ["xcodebuild", "-scheme", "HanlinMiniApps", "build-for-testing"],
                   "source_identity_sha256": digest(folder / "source-identity.json"),
                   "architecture": "arm64", "runtime": {"version": "27.2"}}
        put(folder / "producer-build-receipt.json", receipt)
        put(folder / "commands.jsonl", {"argv": receipt["build_command"], "exit": 0,
            "log": "build.log", "sha256": digest(folder / "build.log")})
        self.archive(folder, self.executable)
        manifest = {"schema_version": 1, "execution_origin": "github-actions",
            "producer_sha": self.source, "run_id": "123", "bundle_id": "com.itorah.hanlinminiapps",
            "app_relative_path": "HanlinMiniApps.app", "executable_name": "HanlinMiniApps",
            "executable_sha256": hashlib.sha256(self.executable).hexdigest(),
            "archive_name": "HanlinMiniApps-simulator.zip",
            "archive_sha256": digest(folder / "HanlinMiniApps-simulator.zip"),
            "build_status": "EXECUTED_PASS", "native_acceptance_status": status,
            "architecture": "arm64", "sdk": "27.2",
            "physical_signing_status": "NOT_VALIDATED_BY_SIMULATOR",
            "build_receipt_name": "producer-build-receipt.json",
            "build_receipt_sha256": digest(folder / "producer-build-receipt.json"),
            "build_log_name": "build.log", "build_log_sha256": digest(folder / "build.log"),
            "source_identity": identity,
            "app_files": {"HanlinMiniApps": {"kind": "file", "bytes": len(self.executable),
                "sha256": hashlib.sha256(self.executable).hexdigest(), "mode": 0o755}},
            "codesign_verification": {"status": "EXECUTED_PASS", "log_name": "export-codesign.log",
                "log_sha256": digest(folder / "export-codesign.log")}}
        put(folder / "producer-manifest.json", manifest)

    def archive(self, folder, executable):
        with zipfile.ZipFile(folder / "HanlinMiniApps-simulator.zip", "w") as archive:
            archive.writestr("HanlinMiniApps.app/Info.plist", self.info)
            archive.writestr("HanlinMiniApps.app/HanlinMiniApps", executable)
            # Separate exports need not have byte-identical ZIP container metadata.
            archive.comment = folder.name.encode()

    def edit_manifest(self, folder, edit):
        path = folder / "producer-manifest.json"
        value = json.loads(path.read_text()); edit(value); put(path, value)

    def edit_receipt(self, folder, edit):
        path = folder / "producer-build-receipt.json"
        value = json.loads(path.read_text()); edit(value); put(path, value)
        self.edit_manifest(folder, lambda m: m.update(build_receipt_sha256=digest(path)))
        return value

    def capture(self, *args):
        self.assertEqual(args[:2], ("gh", "api"))
        if args[2].endswith("/artifacts?per_page=100"):
            return json.dumps({"artifacts": [{"id": 456, "name": "app-split-123", "expired": False}]})
        self.assertTrue(args[2].endswith("/actions/runs/123"))
        return json.dumps({"head_sha": self.run_head, "status": "completed"})

    def transport(self, command, **kwargs):
        if command[:3] == ["gh", "run", "download"]:
            shutil.copytree(self.artifact, self.destination, dirs_exist_ok=True, symlinks=True)
        elif command[:3] == ["ditto", "-x", "-k"]:
            with zipfile.ZipFile(command[3]) as archive:
                archive.extractall(command[4])
        else:
            self.fail("Unexpected native/network command: " + repr(command))

    def restore(self):
        RESTORE()
        return json.loads((self.out / "producer-admission.json").read_text())

    def test_original_final_and_checkpoint_restore_final_without_native_credit(self):
        value = self.restore()
        self.assertEqual(value["producer_manifest"]["native_acceptance_status"], "TEST_FAILED")
        self.assertEqual(value["producer_native_acceptance_status"], "TEST_FAILED")
        self.assertEqual(value["status"], "EXACT_ACTUAL_SIMULATOR_PRODUCT_RESTORED")
        self.assertEqual((self.destination / "HanlinMiniApps.app/HanlinMiniApps").read_bytes(), self.executable)
        self.assertIn("never promotes", value["note"])

    def test_historical_single_export_remains_supported(self):
        shutil.rmtree(self.checkpoint)
        self.assertEqual(self.restore()["producer_native_acceptance_status"], "TEST_FAILED")

    def test_unknown_third_manifest_is_rejected(self):
        put(self.artifact / "unrelated/producer-manifest.json", {})
        with self.assertRaises(RuntimeError): self.restore()

    def test_unrecognized_checkpoint_location_is_rejected(self):
        self.checkpoint.rename(self.final / "unrelated-copy")
        with self.assertRaises(RuntimeError): self.restore()

    def test_conflicting_source_run_app_or_build_identity_is_rejected(self):
        original = json.loads((self.checkpoint / "producer-manifest.json").read_text())
        for field, value in (("producer_sha", "b" * 40), ("run_id", "456"),
                             ("source_identity", {"commit": "b" * 40}),
                             ("app_files", {}), ("build_log_sha256", "0" * 64),
                             ("architecture", "x86_64"), ("sdk", "27.1")):
            with self.subTest(field=field):
                changed = copy.deepcopy(original); changed[field] = value
                put(self.checkpoint / "producer-manifest.json", changed)
                shutil.rmtree(self.destination, ignore_errors=True)
                with self.assertRaises(RuntimeError): self.restore()
        put(self.checkpoint / "producer-manifest.json", original)

    def test_checkpoint_must_be_original_build_only_snapshot(self):
        self.edit_manifest(self.checkpoint, lambda m: m.update(native_acceptance_status="EXECUTED_PASS"))
        with self.assertRaises(RuntimeError): self.restore()

    def test_changed_frozen_receipt_bytes_are_rejected(self):
        put(self.checkpoint / "producer-build-receipt.json", {})
        with self.assertRaises(RuntimeError): self.restore()

    def test_rehashed_receipt_cannot_claim_a_different_source(self):
        self.edit_receipt(self.checkpoint, lambda r: r.update(sha="b" * 40))
        with self.assertRaises(RuntimeError): self.restore()

    def test_rehashed_command_receipt_cannot_select_a_different_build(self):
        receipt = self.edit_receipt(self.checkpoint, lambda r: r.update(build_command=["different-build"]))
        put(self.checkpoint / "commands.jsonl", {"argv": receipt["build_command"], "exit": 0,
            "log": "build.log", "sha256": digest(self.checkpoint / "build.log")})
        with self.assertRaises(RuntimeError): self.restore()

    def test_changed_checkpoint_archive_is_rejected(self):
        put(self.checkpoint / "HanlinMiniApps-simulator.zip", b"CHANGED FIXTURE ARCHIVE")
        with self.assertRaises(RuntimeError): self.restore()

    def test_linked_checkpoint_manifest_is_rejected(self):
        path = self.checkpoint / "producer-manifest.json"
        original = path.read_bytes(); path.unlink()
        put(self.root / "outside-manifest.json", original)
        path.symlink_to(self.root / "outside-manifest.json")
        with self.assertRaises(RuntimeError): self.restore()

    def test_actual_github_run_head_gate_still_rejects_wrong_source(self):
        self.run_head = "b" * 40
        with self.assertRaisesRegex(RuntimeError, "different source"): self.restore()

    def test_final_archive_checksum_gate_remains_required(self):
        shutil.rmtree(self.checkpoint)
        put(self.final / "HanlinMiniApps-simulator.zip", b"CHANGED FIXTURE ARCHIVE")
        with self.assertRaisesRegex(RuntimeError, "archive bytes"): self.restore()

    def test_extracted_executable_gate_remains_required(self):
        shutil.rmtree(self.checkpoint)
        self.archive(self.final, b"CHANGED FIXTURE EXECUTABLE")
        self.edit_manifest(self.final, lambda m: m.update(
            archive_sha256=digest(self.final / "HanlinMiniApps-simulator.zip")))
        with self.assertRaisesRegex(RuntimeError, "executable changed"): self.restore()


if __name__ == "__main__":
    unittest.main()
