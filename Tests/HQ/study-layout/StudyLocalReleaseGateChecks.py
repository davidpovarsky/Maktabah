#!/usr/bin/env python3
"""Synthetic local provenance fault controls; no native or release acceptance."""
import copy
from datetime import datetime, timedelta, timezone
import io
import json
import os
from pathlib import Path
import runpy
import shutil
import stat
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock
import uuid
import zipfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
import study_layout_gate as gate

OLD = runpy.run_path(str(Path(__file__).with_name("StudyReleaseGateChecks.py")))
HANDOFF = runpy.run_path(str(ROOT / "Scripts/CI/runtime27_release_handoff.py"))
PRODUCER = runpy.run_path(str(ROOT / "Scripts/CI/study-layout-native.py"))


def sealed(root, path):
    row = gate.local_record(root, path)
    return {**row, "kind": "file", "mode": stat.S_IMODE(path.stat().st_mode),
            "mtime_ns": path.stat().st_mtime_ns}


class LocalEnvelopeControls(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="TEST_ONLY_LOCAL_STUDY_")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.base = self.root / "build/study-layout-local01"
        self.core = self.base / "evidence"
        self.raw = self.base / "raw"
        self.fixture = self.base / "fixture-work"
        for path in (self.core, self.raw, self.fixture):
            path.mkdir(parents=True)
        (self.raw / "execution.log").write_bytes(b"TEST_ONLY_NOT_NATIVE\n")
        (self.raw / "empty.stderr").touch()
        (self.fixture / "fixture.json").write_bytes(b'{"test_only":true}')
        self.executions = {}
        for role, label in (("ipad", "13"), ("iphone", "phone")):
            folder = self.fixture / role
            path = folder / ("build/artifacts/miniTest10-native-fixture-install-" + label + ".json")
            path.parent.mkdir(parents=True)
            path.write_bytes(b'{"test_only":"original fixture"}')
            (self.core / role).mkdir()
            shutil.copyfile(path, self.core / role / "fixture.json")
            udid = str(uuid.uuid4())
            (folder / "sim_udid.txt").write_text(udid)
            self.executions[role] = {"device": {"udid": udid}}
        self.source = {"checkout_sha": "a" * 40}
        self.now = datetime.now(timezone.utc)
        self.parent = {"repository": str(self.root), "execution_id": str(uuid.uuid4()),
                       "provenance": {"path": "build/parent.json", "sha256": "b" * 64, "bytes": 10},
                       "identity": {"kind": "LOCAL_MAC_EXECUTION", "machine_sha256": "c" * 64},
                       "source": self.source, "completed_at": (self.now - timedelta(minutes=3)).isoformat()}
        self.api = mock.patch.object(gate, "local_api", return_value=HANDOFF)
        self.api.start()
        self.addCleanup(self.api.stop)
        self.result = {"started_at": (self.now - timedelta(minutes=2)).isoformat(),
                       "completed_at": (self.now - timedelta(minutes=1)).isoformat(),
                       "executions": self.executions,
                       "local_producer": {"kind": gate.LOCAL_STUDY_KIND, "execution_id": str(uuid.uuid4()),
                                          "producer_pid": 12345, "parent_execution_id": self.parent["execution_id"],
                                          "parent_provenance": self.parent["provenance"], "identity": self.parent["identity"]},
                       "local_raw": gate.local_raw_binding(self.root, self.raw, (self.fixture,))}

    def verify(self):
        gate.verify_local_producer(self.core, self.source, self.result, self.parent, now=self.now)

    def test_real_file_inventory_accepts_empty_native_stderr_without_native_credit(self):
        self.verify()
        empty = next(row for row in self.result["local_raw"]["members"] if row["path"].endswith("empty.stderr"))
        self.assertEqual(empty["bytes"], 0)

    def test_wrong_parent_machine_uuid_pid_and_invented_workflow_are_rejected(self):
        for key, value in (("parent_execution_id", str(uuid.uuid4())),
                           ("execution_id", self.parent["execution_id"]), ("producer_pid", 0),
                           ("identity", {"machine_sha256": "d" * 64}),
                           ("parent_provenance", {"sha256": "d" * 64})):
            with self.subTest(key=key):
                previous = copy.deepcopy(self.result)
                self.result["local_producer"][key] = value
                with self.assertRaises(ValueError): self.verify()
                self.result = previous
        self.result["producer"] = {"run_id": 1}
        with self.assertRaisesRegex(ValueError, "invented hosted"): self.verify()

    def test_stale_and_before_parent_execution_are_rejected(self):
        self.result["started_at"] = (self.now - timedelta(minutes=4)).isoformat()
        with self.assertRaisesRegex(ValueError, "execution time"): self.verify()
        self.result["started_at"] = self.result["completed_at"]
        with self.assertRaisesRegex(ValueError, "execution time"):
            gate.verify_local_producer(self.core, self.source, self.result, self.parent,
                                       now=self.now + timedelta(days=2))

    def test_raw_and_fixture_byte_tampering_is_rejected(self):
        for path in (self.raw / "execution.log", self.fixture / "fixture.json"):
            original = path.read_bytes()
            path.write_bytes(original + b"tampered")
            with self.assertRaisesRegex(ValueError, "raw/fixture"): self.verify()
            path.write_bytes(original)
        (self.raw / "empty.stderr").unlink()
        with self.assertRaisesRegex(ValueError, "raw/fixture"): self.verify()

    def test_failed_shutdown_cannot_be_hidden_by_resealing_raw_inventory(self):
        (self.raw / "shutdown-TEST_ONLY.json").write_text('{"error":"TimeoutExpired"}')
        with self.assertRaisesRegex(ValueError, "cleanup failed"):
            gate.local_raw_binding(self.root, self.raw, (self.fixture,))
        with self.assertRaisesRegex(ValueError, "cleanup failed"): self.verify()

    def test_resealed_raw_fixture_cannot_replace_carried_copy_or_device(self):
        path = self.core / "ipad/fixture.json"
        original = path.read_bytes()
        path.write_bytes(b'{"test_only":"substituted"}')
        with self.assertRaisesRegex(ValueError, "Carried fixture"): self.verify()
        path.write_bytes(original)
        (self.fixture / "iphone/sim_udid.txt").write_text(str(uuid.uuid4()))
        self.result["local_raw"] = gate.local_raw_binding(self.root, self.raw, (self.fixture,))
        with self.assertRaisesRegex(ValueError, "device marker"): self.verify()

    def test_raw_alias_and_foreign_fixture_owner_are_rejected(self):
        (self.raw / "alias").symlink_to(self.fixture / "fixture.json")
        with self.assertRaisesRegex(ValueError, "alias"): self.verify()
        (self.raw / "alias").unlink()
        foreign = self.root / "build/foreign-fixtures"
        foreign.mkdir()
        with self.assertRaisesRegex(ValueError, "exact raw"):
            gate.local_raw_binding(self.root, self.raw, (foreign,))

    def test_local_output_cannot_alias_or_overwrite_parent_roots(self):
        parent = self.root / "build/artifacts"
        parent.mkdir()
        with self.assertRaisesRegex(ValueError, "separate owned"):
            gate.local_study_base(self.root, parent, "evidence")
        alias = self.root / "build/study-layout-local02"
        alias.symlink_to(self.base, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "aliased"):
            gate.local_study_base(self.root, alias / "evidence", "evidence")


class LocalParentControls(unittest.TestCase):
    def test_existing_local_gate_output_is_preserved_before_any_authentication(self):
        with tempfile.TemporaryDirectory(prefix="TEST_ONLY_LOCAL_GATE_OUTPUT_") as directory:
            output = Path(directory) / "prior.json"
            original = b'{"test_only":"retained prior gate"}'
            output.write_bytes(original)
            result = subprocess.run([sys.executable, "-B", str(ROOT / "Scripts/CI/verify-study-layout-release-gate.py"),
                "--local-provenance", "build/study-layout-local01/evidence/RESULT.json",
                "--local-provenance-sha256", "a" * 64, "--expected-sha", "b" * 40,
                "--original-gate", str(output), "--out", str(output)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 2)
            self.assertIn("Preserve the previous", result.stderr)
            self.assertEqual(output.read_bytes(), original)

    def test_exact_parent_is_delegated_to_original_full_verifier_and_failure_propagates(self):
        with tempfile.TemporaryDirectory(prefix="TEST_ONLY_LOCAL_PARENT_") as directory:
            root = Path(directory).resolve()
            path = root / "build/artifacts/runtime27/local-release-provenance.json"
            path.parent.mkdir(parents=True)
            receipt = {"context": {"path": "build/context.json", "bytes": 1, "sha256": "e" * 64},
                       "completed_at": "2026-12-08T00:00:00+00:00", "products": [], "evidence": []}
            path.write_text(json.dumps(receipt))
            context = {"execution_id": str(uuid.uuid4()), "identity": {"uid": 501}}
            full = mock.Mock(return_value={"status": "RELEASE_UI_GATE_PASS"})
            api = {"verify_local_release": full, "read_local_release_context": mock.Mock(return_value=context)}
            with mock.patch.object(gate, "source_identity", return_value={"checkout_sha": "a" * 40}), \
                 mock.patch.object(gate, "local_api", return_value=api), \
                 mock.patch.object(os, "getuid", return_value=501), mock.patch.object(os, "geteuid", return_value=501), \
                 mock.patch.dict(os.environ, {}, clear=True):
                result = gate.local_release_parent(root, path, gate.digest(path))
                full.assert_called_once_with(root, path, gate.digest(path), "a" * 40)
                self.assertEqual(result["execution_id"], context["execution_id"])
                full.side_effect = ValueError("Original full136 failure")
                with self.assertRaisesRegex(ValueError, "full136"):
                    gate.local_release_parent(root, path, gate.digest(path))
                with mock.patch.dict(os.environ, {"ORIGINAL_EDITOR_HOSTED_ADMISSION": "old.json"}):
                    with self.assertRaisesRegex(ValueError, "hosted execution"):
                        gate.local_release_parent(root, path, gate.digest(path))

    def test_sealed_provider_bytes_and_mtime_both_bind_original_parent(self):
        with tempfile.TemporaryDirectory(prefix="TEST_ONLY_LOCAL_SEAL_") as directory:
            root = Path(directory).resolve()
            path = root / "original.json"
            path.write_text('{"test_only":true}')
            parent = {"evidence": [sealed(root, path)]}
            self.assertEqual(gate.local_sealed_record(root, parent, path)["sha256"], gate.digest(path))
            info = path.stat()
            os.utime(path, ns=(info.st_atime_ns, info.st_mtime_ns + 1000000000))
            with self.assertRaisesRegex(ValueError, "sealed parent"):
                gate.local_sealed_record(root, parent, path)


class LocalSourceControls(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="TEST_ONLY_LOCAL_SOURCE_")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        fixture = OLD["Fixture"](self.root / "synthetic-core")
        self.source = fixture.source
        self.original = self.root / "build/study-layout-source-oracle"
        shutil.copytree(fixture.root / "source", self.original)
        self.embedded = self.root / "build/artifacts/original-embedded"
        self.embedded.mkdir(parents=True)
        for p in self.original.glob("embedded-original-*"):
            shutil.copyfile(p, self.embedded / p.name.removeprefix("embedded-original-"))
        self.parent = {"source": self.source, "provenance": {"sha256": "c" * 64},
                       "evidence": [sealed(self.root, p) for folder in (self.original, self.embedded)
                                    for p in sorted(folder.rglob("*")) if p.is_file()]}
        self.oracle = self.original / "study-layout-oracle.json"
        self.base = self.root / "build/study-layout-local01"
        self.base.mkdir()
        self.extracted = self.base / "evidence/source"
        self.producer = dict(PRODUCER)
        self.scope = mock.patch.dict(PRODUCER["package_inputs"].__globals__, ROOT=self.root)
        self.scope.start(); self.addCleanup(self.scope.stop)
        self.identity = mock.patch.object(gate, "source_identity", return_value=self.source)
        self.identity.start(); self.addCleanup(self.identity.stop)
        self.api = mock.patch.object(gate, "local_api", return_value=self.producer)
        self.api.start(); self.addCleanup(self.api.stop)
        destination = self.root / "build/original-package"
        with gate.redirect_stdout(io.StringIO()):
            PRODUCER["package_inputs"](SimpleNamespace(oracle=str(self.oracle), embedded=str(self.embedded), output=str(destination)))
        self.archive = self.base / "original-source-package.zip"
        shutil.copyfile(destination.with_suffix(".zip"), self.archive)
        gate.extract_archive(self.archive, self.extracted, flat=True)

    def verify(self):
        return gate.local_source_binding(self.root, self.parent, self.archive, gate.digest(self.archive),
            self.oracle.relative_to(self.root).as_posix(), self.embedded.relative_to(self.root).as_posix(), self.extracted)

    def test_original_pure_package_roundtrip_accepts_only_same_sealed_bytes(self):
        before = {p: p.read_bytes() for folder in (self.original, self.embedded) for p in folder.iterdir()}
        result = self.verify()
        self.assertEqual(result["files"], gate.inventory(self.extracted, exclude=()))
        self.assertEqual(before, {p: p.read_bytes() for p in before})

    def test_mutated_original_provider_rejected_without_trusting_new_package_hash(self):
        (self.original / "otzaria.json").write_text('{"test_only":"changed"}')
        with self.assertRaisesRegex(ValueError, "sealed parent"): self.verify()

    def test_different_resealed_oracle_rejected_by_original_packaging_reproduction(self):
        oracle = json.loads((self.extracted / "study-layout-oracle.json").read_bytes())
        oracle["cases"][0]["first"]["sourceExcerpt"] = "TEST_ONLY_MUTATION"
        OLD["write"](self.extracted, "study-layout-oracle.json", oracle)
        package = gate.read(self.extracted, "STUDY_INPUTS.json")
        package["oracle"] = gate.record(self.extracted, "study-layout-oracle.json")
        package["files"] = gate.inventory(self.extracted, exclude=("STUDY_INPUTS.json",))
        OLD["write"](self.extracted, "STUDY_INPUTS.json", package)
        with zipfile.ZipFile(self.archive, "w", compression=zipfile.ZIP_DEFLATED) as zipped:
            for path in sorted(self.extracted.iterdir()): zipped.write(path, path.name)
        with self.assertRaisesRegex(ValueError, "sealed original provider"): self.verify()

    def test_archive_cannot_claim_unrelated_extracted_members(self):
        with zipfile.ZipFile(self.archive, "w", compression=zipfile.ZIP_DEFLATED) as zipped:
            zipped.writestr("unrelated.json", '{"test_only":true}')
        with self.assertRaisesRegex(ValueError, "archive and extracted"): self.verify()


class LocalNativePredicateControls(unittest.TestCase):
    def test_local_envelope_still_runs_original_twenty_two_and_observer_predicates(self):
        with tempfile.TemporaryDirectory(prefix="TEST_ONLY_LOCAL_BODY_") as directory:
            fixture = OLD["Fixture"](Path(directory))
            fixture.result.pop("producer")
            fixture.result.pop("raw_artifact")
            fixture.result.update(status="LOCAL_STUDY_LAYOUT_ACCEPTANCE_PASS",
                                  local_producer={"execution_id": str(uuid.uuid4())})
            fixture.reindex()
            parent = {"execution_id": str(uuid.uuid4())}
            observer = gate.read(fixture.root, "build/observer-build.json")
            context = {"runtime": fixture.runtime}
            with mock.patch.object(gate, "verify_local_producer") as envelope, \
                 mock.patch.object(gate, "verify_local_build_binding", return_value=(observer, context, {"test_only": True})):
                result = gate.verify_evidence(fixture.root, fixture.source, None, local_parent=parent)
                self.assertEqual(result["required_ui_passed"], 22)
                self.assertEqual(result["separate_original_observer_passed"], 1)
                self.assertNotIn("acceptance_run", result)
                envelope.assert_called_once()
                fixture.result["executions"]["ipad"]["selectors"] = list(gate.PAD[:13])
                fixture.reindex()
                with self.assertRaisesRegex(ValueError, "selector set"):
                    gate.verify_evidence(fixture.root, fixture.source, None, local_parent=parent)


if __name__ == "__main__":
    unittest.main(verbosity=2)
