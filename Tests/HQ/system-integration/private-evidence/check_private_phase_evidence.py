#!/usr/bin/env python3
"""Real Git/files/archive controls with an explicit synthetic GitHub boundary.

Fixtures are not app products, actual XCTest results or native acceptance. No
network, Apple compiler, simulator, source corpus or distribution is exercised.
"""
import copy
import hashlib
import io
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest.mock import patch

REPO = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(REPO / "Scripts/CI"))
import system_phase_evidence_packet as packet
import system_phase_private_evidence as private


class API:
    """Synthetic authenticated metadata/bytes, never a service observation."""
    def __init__(self, source):
        self.source, self.releases, self.assets, self.blobs = source, [], [], {}
        self.after_download = None
        self.run = {"id": 42, "run_attempt": 2, "head_sha": source, "head_branch": "transport-control",
            "event": "workflow_dispatch", "path": private.original.WORKFLOW,
            "status": "in_progress", "conclusion": None,
            "repository": {"id": private.original.REPOSITORY_ID, "full_name": private.original.REPOSITORY},
            "head_repository": {"id": private.original.REPOSITORY_ID, "full_name": private.original.REPOSITORY}}
        self.job = {"id": 802, "name": private.PRODUCTION_NAME, "run_id": 42, "run_attempt": 2,
            "head_sha": source, "status": "in_progress", "conclusion": None,
            "started_at": "2026-11-29T12:00:00Z", "completed_at": None, "runner_id": 17,
            "runner_name": "synthetic-transport-control", "labels": ["self-hosted", "macOS", "ARM64",
                "otzaria-system-integration-20261130"]}

    def request(self, endpoint, method="GET", payload=None):
        base = private.transfer.API_BASE
        if endpoint == base + "/actions/runs/42":
            return copy.deepcopy(self.run)
        if endpoint == base + "/actions/runs/42/attempts/2/jobs?per_page=100&page=1":
            return {"total_count": 1, "jobs": [copy.deepcopy(self.job)]}
        if endpoint == base + "/commits/" + self.source:
            return {"sha": self.source}
        if endpoint == base + "/releases" and method == "POST":
            value = {**copy.deepcopy(payload), "id": 901, "published_at": None}
            self.releases.append(value)
            return copy.deepcopy(value)
        if endpoint == base + "/releases/901":
            return copy.deepcopy(self.releases[0])
        raise AssertionError("Unexpected synthetic API boundary: " + endpoint)

    def paged(self, endpoint):
        if endpoint == private.transfer.API_BASE + "/releases":
            return copy.deepcopy(self.releases)
        if endpoint == private.transfer.API_BASE + "/releases/901/assets":
            return copy.deepcopy(self.assets)
        raise AssertionError(endpoint)

    def upload(self, release_id, path, name):
        assert release_id == 901
        raw = Path(path).read_bytes()
        row = {"id": 1000 + len(self.assets), "name": name, "size": len(raw), "state": "uploaded",
            "digest": "sha256:" + hashlib.sha256(raw).hexdigest(),
            "created_at": "2026-11-29T12:01:00Z", "updated_at": "2026-11-29T12:01:00Z"}
        self.assets.append(row); self.blobs[row["id"]] = raw
        return copy.deepcopy(row)

    def readback(self, asset):
        raw = self.blobs[asset["id"]]
        return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}

    def download(self, asset, destination):
        raw = self.blobs[asset["id"]]
        packet.require(len(raw) == asset["size"] and "sha256:" + hashlib.sha256(raw).hexdigest() == asset["digest"],
                       "Synthetic download violates the original authenticated byte contract")
        with Path(destination).open("xb") as output:
            output.write(raw)
        if self.after_download:
            callback, self.after_download = self.after_download, None
            callback()

    def succeed(self):
        self.run.update(status="completed", conclusion="success")
        self.job.update(status="completed", conclusion="success", completed_at="2026-11-29T12:05:00Z")


class PrivateEvidenceControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="system-private-transport-control-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        policy = private.policy(REPO)
        names = {*policy["RUNTIME_SOURCES"], private.TARGETS, private.SCRIPT, private.PACKET, private.RETENTION,
            "Scripts/CI/runtime27_release_private_handoff.py", "Scripts/CI/runtime27_release_handoff.py",
            "Scripts/CI/retain-current-miniapps-evidence.py", "Scripts/CI/runtime27-release-stages.py",
            "Scripts/CI/verify-runtime27-release-gate.py", "Scripts/CI/runtime27.py",
            "Scripts/CI/runtime27_interruption.py", private.original.WORKFLOW}
        for name in names:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((REPO / name).read_bytes())
        self.git("init", "-q")
        self.git("config", "user.name", "Private transport control")
        self.git("config", "user.email", "transport-control@example.invalid")
        self.git("config", "core.autocrlf", "false")
        self.git("add", "."); self.git("commit", "-qm", "Explicit synthetic transport fixture")
        self.source = self.git("rev-parse", "HEAD").strip()
        self.build = self.root / "build"; self.build.mkdir()
        self.api = API(self.source)
        self.retention = private.module(self.root, private.RETENTION)
        self.primitives = self.retention["load_transport"](self.root)
        self.plan = private.selected(self.root)
        self.bindings = private.input_bindings(self.root, self.source)
        self.make_files()

    def git(self, *arguments):
        return subprocess.check_output(["git", "-C", str(self.root), *arguments],
            env=dict(os.environ, GIT_ATTR_NOSYSTEM="1"), stderr=subprocess.DEVNULL).decode()

    def write(self, name, value):
        path = self.build / name; path.parent.mkdir(parents=True, exist_ok=True)
        raw = value if isinstance(value, bytes) else packet.encoded(value)
        path.write_bytes(raw)
        return {"path": name, "sha256": packet.sha(path), "bytes": len(raw)}

    def absolute(self, record):
        return {"path": str(self.build / record["path"]), "sha256": record["sha256"]}

    def make_files(self):
        prefix = packet.SYSTEM_ROOT
        build = self.write("hq-stage2/result.json", {"scope": "Synthetic transport data; no app build"})
        hosted = self.write("artifacts/runtime27-hosted/hosted-build-receipt.json", {"scope": "No hosted execution"})
        install = self.write("artifacts/production-native-fixture-install.json", {"scope": "No real corpus"})
        admission = self.write(prefix + "/admission.json", {"buildReceipt": build, "hostedBuildReceipt": hosted})
        compiled = self.write(prefix + "/compiled-he/control.strings",
                              plistlib.dumps({"control": "עברית"}, fmt=plistlib.FMT_BINARY))
        language_value = {"resourceEvidence": {"control": {"compiled": compiled}},
                          "compiledCatalogs": [self.absolute(compiled)]}
        language = self.write(prefix + "/language.json", language_value)
        owner = self.write(prefix + "/original-control/input.json", {"scope": "Synthetic source bytes only"})
        verification = self.write(prefix + "/original-control/verification.json", {"scope": "No XCTest verdict"})
        raw = {key: self.write(prefix + "/original-control/" + key + ".json", {"scope": "Synthetic " + key})
               for key in ("summary", "tests", "log")}
        incoming = self.write(prefix + "/case-00/runtime-input.json", {
            "installationReport": self.absolute(install), "provenance": self.absolute(owner), "language": language_value})
        case = {"runtimeInput": incoming}
        for key in ("summary", "tests", "log", "processObservation"):
            case[key] = self.write(prefix + "/case-00/" + key + ".json", {"scope": "No native execution: " + key})
        case["attachments"] = [self.write(prefix + "/case-00/screenshot.png", b"\x89PNG\r\nTRANSPORT-CONTROL\0\xff")]
        # Optional video is retained by the original raw-evidence owner, not required by the additional gate.
        case["optionalRecordings"] = {"files": [self.write(prefix + "/case-00/optional.mp4", b"not-a-native-recording")]}
        self.result = {"version": 2, "status": "SYSTEM_SURFACES_EXECUTED_PASS", "sourceRevision": self.source,
            "scope": "EXPLICIT SYNTHETIC TRANSPORT FIXTURE; NOT AN ACCEPTANCE RESULT",
            "admission": admission, "language": language,
            "originalInputs": [{"input": owner, "hostedVerification": verification, "hostedRaw": raw}], "cases": [case]}
        self.write(packet.RESULT, self.result)
        self.entries = packet.inventory(self.build, self.source)

    def packet(self):
        environment = {"GITHUB_ACTIONS": "true", "GITHUB_EVENT_NAME": "workflow_dispatch",
            "GITHUB_REPOSITORY": private.original.REPOSITORY, "RUNNER_OS": "macOS", "RUNNER_ARCH": "ARM64",
            "RUNTIME27_HANDOFF_TRANSPORT": "private-release-assets", "GITHUB_JOB": private.PRODUCTION_JOB,
            "GITHUB_REF": "refs/heads/transport-control", "GITHUB_SHA": self.source, "EXPECTED_CHECKOUT_SHA": self.source,
            "GITHUB_RUN_ID": "42", "GITHUB_RUN_ATTEMPT": "2", "RUNNER_NAME": self.api.job["runner_name"],
            "GITHUB_WORKFLOW_REF": private.original.REPOSITORY + "/" + private.original.WORKFLOW + "@refs/heads/transport-control"}
        event = {"inputs": {"runner_route": "system-integration", "runtime27_mode": "release", "hq_stage2_expected_sha": self.source}}
        context = self.retention["identity"](self.root, environment, self.api.run, [self.api.job], event)
        tag = private.tag_for(self.source, 42, 2, self.plan["phase"])
        directory = self.root / "control-packet"; directory.mkdir()
        release_id = self.retention["create_draft"](self.api, context, tag, self.primitives)
        publisher = self.primitives.Publisher(self.api, context, tag, release_id)
        parts = self.primitives.Parts(directory, tag, publisher, limit=private.PART_BYTES)
        self.primitives.archive(self.build, self.entries, parts)
        archive = {"bytes": parts.position, "sha256": parts.hash.hexdigest()}
        index = {"schema": private.SCHEMA, "context": context, "phase": self.plan["phase"], "plan": self.plan,
            "source_inputs": self.bindings, "producer_job": private.job_identity(self.api.job), "release_id": release_id,
            "tag_name": tag, "producer_build_root": str(self.build), "archive": archive, "parts": parts.parts,
            "files": self.entries, "acceptance": "NONE_TRANSPORT_ONLY"}
        path = directory / (tag + "-INDEX.json"); path.write_bytes(packet.encoded(index))
        asset = publisher.publish(path, path.name)["asset"]
        pointer = {"schema": private.POINTER_SCHEMA, "artifact_kind": "private-release-asset", "source_sha": self.source,
            "phase": self.plan["phase"], "run_id": 42, "run_attempt": 2, "producer_job": private.job_identity(self.api.job),
            "release_id": release_id, "tag_name": tag, "index": asset, "archive": archive,
            "source_inputs_sha256": private.canonical_sha(self.bindings), "plan_sha256": private.canonical_sha(self.plan),
            "acceptance": "NONE_TRANSPORT_ONLY"}
        return pointer, index

    def destination(self, label):
        return self.root / private.PRIVATE_ROOT / label

    def test_real_regular_file_roundtrip_keeps_binary_and_nested_receipts(self):
        pointer, _ = self.packet(); self.api.succeed()
        restored = private.download(self.root, pointer, self.destination("roundtrip"), completed=True, api=self.api)
        self.assertEqual(packet.verify_tree(restored, self.entries)["files"], len(self.entries))
        self.assertEqual((restored / packet.RESULT).read_bytes(), (self.build / packet.RESULT).read_bytes())
        self.assertIn("hq-stage2/result.json", self.entries)
        self.assertIn("artifacts/runtime27-hosted/hosted-build-receipt.json", self.entries)
        self.assertTrue(any(name.endswith(".strings") for name in self.entries))
        self.assertTrue(any(name.endswith(".png") for name in self.entries))
        self.assertFalse(any(name.endswith(".mp4") for name in self.entries))

    def test_wrong_source_run_attempt_phase_or_pointer_fields_refused(self):
        pointer, _ = self.packet()
        for key, value in [("source_sha", "0" * 40), ("run_id", 7), ("run_attempt", 3), ("phase", "R5"),
                           ("unreviewedRoot", "/tmp/anything")]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                private.validate_pointer({**pointer, key: value}, self.source, self.plan["phase"], 42, 2)

    def test_failed_running_wrong_repository_or_worker_producer_refused(self):
        pointer, _ = self.packet(); self.api.succeed()
        mutations = [(self.api.run, "conclusion", "failure"), (self.api.job, "status", "in_progress"),
                     (self.api.run, "repository", {"id": 1, "full_name": "someone/fork"}),
                     (self.api.job, "labels", ["ubuntu-latest"])]
        for number, (row, key, value) in enumerate(mutations):
            before = copy.deepcopy(row[key]); row[key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                private.download(self.root, pointer, self.destination("authority-" + str(number)), completed=True, api=self.api)
            row[key] = before

    def test_in_progress_same_job_download_does_not_claim_success(self):
        pointer, _ = self.packet()
        destination = self.destination("current-producer")
        private.download(self.root, pointer, destination, completed=False, api=self.api)
        receipt = packet.read_json(destination / "RESTORED.json")
        self.assertFalse(receipt["producer_completed"])
        self.assertEqual(receipt["acceptance"], "NONE_TRANSPORT_ONLY")

    def test_asset_timestamps_must_fit_actual_completed_job(self):
        pointer, _ = self.packet(); self.api.succeed()
        self.api.assets[-1]["updated_at"] = "2026-11-29T12:06:00Z"
        with self.assertRaises(ValueError):
            private.download(self.root, pointer, self.destination("late"), completed=True, api=self.api)

    def test_published_replaced_or_wrong_source_draft_refused(self):
        pointer, _ = self.packet(); self.api.succeed()
        for key, value in [("draft", False), ("target_commitish", "f" * 40), ("tag_name", "other"),
                           ("published_at", "2026-11-29T12:04:00Z")]:
            previous = self.api.releases[0][key]; self.api.releases[0][key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                private.download(self.root, pointer, self.destination("draft-" + key), completed=True, api=self.api)
            self.api.releases[0][key] = previous

    def test_missing_extra_or_replaced_assets_refused(self):
        pointer, _ = self.packet(); self.api.succeed(); original = copy.deepcopy(self.api.assets)
        candidates = [original[:-1], original + [{**original[0], "id": 9999, "name": "extra"}],
                      [{**original[0], "digest": "sha256:" + "0" * 64}, *original[1:]]]
        for number, rows in enumerate(candidates):
            self.api.assets = copy.deepcopy(rows)
            with self.subTest(number=number), self.assertRaises((ValueError, RuntimeError)):
                private.download(self.root, pointer, self.destination("assets-" + str(number)), completed=True, api=self.api)
        self.api.assets = original

    def test_corrupt_private_download_is_not_accepted(self):
        pointer, _ = self.packet(); self.api.succeed()
        self.api.blobs[self.api.assets[0]["id"]] += b"changed"
        with self.assertRaises(ValueError):
            private.download(self.root, pointer, self.destination("corrupt"), completed=True, api=self.api)

    def test_changed_transitive_reference_fails_closed(self):
        (self.build / "artifacts/runtime27-hosted/hosted-build-receipt.json").write_bytes(b"changed")
        with self.assertRaises(ValueError):
            packet.inventory(self.build, self.source)

    def test_archive_member_escape_duplicate_link_and_extra_are_refused(self):
        for number, kind in enumerate(("extra", "duplicate", "traversal", "symlink", "hardlink", "missing")):
            archive = self.root / (kind + ".tar.gz")
            with tarfile.open(archive, "w:gz") as out:
                names = list(self.entries)
                if kind == "missing": names = names[:-1]
                for name in names:
                    row = self.entries[name]
                    item = tarfile.TarInfo(name); item.size = row["bytes"]; item.mode = row["mode"]
                    if kind in ("symlink", "hardlink") and name == names[0]:
                        item.type = tarfile.SYMTYPE if kind == "symlink" else tarfile.LNKTYPE
                        item.linkname = "../escape"
                        out.addfile(item)
                        continue
                    out.addfile(item, io.BytesIO((self.build / name).read_bytes()))
                if kind not in ("missing", "symlink", "hardlink"):
                    name = names[0] if kind == "duplicate" else "../escape" if kind == "traversal" else packet.SYSTEM_ROOT + "/extra"
                    item = tarfile.TarInfo(name); item.mode = 0o600
                    out.addfile(item, io.BytesIO())
            destination = self.root / ("extract-" + str(number))
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                packet.extract(archive, self.entries, destination, archive.stat().st_size, packet.sha(archive))
            self.assertFalse(destination.exists(), "All members are checked before any restore")

    def test_new_source_bytes_and_producer_changes_during_fetch_are_refused(self):
        pointer, _ = self.packet(); self.api.succeed()
        source_path = self.root / private.PACKET
        before = source_path.read_bytes()
        self.api.after_download = lambda: source_path.write_bytes(before + b"\n# changed control\n")
        with self.assertRaises(ValueError):
            private.download(self.root, pointer, self.destination("changed-source"), completed=True, api=self.api)

    def test_each_historical_fetch_reobserves_live_successful_run(self):
        pointer, _ = self.packet(); self.api.succeed()
        private.download(self.root, pointer, self.destination("first"), completed=True, api=self.api)
        self.api.run["conclusion"] = "cancelled"
        with self.assertRaises(ValueError):
            private.download(self.root, pointer, self.destination("second"), completed=True, api=self.api)

    def test_index_cannot_replace_phase_selection_or_add_arbitrary_source(self):
        pointer, index = self.packet()
        for key, value in [("plan", {**self.plan, "phase": "R5"}), ("source_inputs", {}),
                           ("producer_job", {**index["producer_job"], "id": 1})]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                private.validate_index({**index, key: value}, pointer, self.plan, self.bindings)

    def test_missing_partial_publication_never_produces_a_gate_root(self):
        pointer, _ = self.packet(); self.api.succeed()
        self.api.assets.pop()  # No authenticated final INDEX was published.
        with self.assertRaises((ValueError, RuntimeError)):
            private.download(self.root, pointer, self.destination("partial"), completed=True, api=self.api)
        self.assertFalse((self.destination("partial") / "RESTORED.json").exists())

    def test_main_only_is_noop_and_missing_tracked_manifest_is_refused(self):
        manifest = self.root / private.TARGETS
        manifest.unlink()
        with self.assertRaises(ValueError):
            private.selected(self.root)
        self.git("add", "-u"); self.git("commit", "-qm", "Main-only synthetic control")
        self.assertIsNone(private.restore_for_gate(self.root, self.root / "nonexistent-public", {}))
        self.assertEqual(private.publish(self.root)["status"], "NOT_APPLICABLE_MAIN_ONLY")

    def test_explicit_transfer_caps_fit_original_job_margin(self):
        original_margin = 300 * 60 - 7200 - 4200
        self.assertEqual(private.PUBLICATION_SECONDS + private.LOCAL_RECHECK_SECONDS, private.PRODUCER_MARGIN_SECONDS)
        self.assertLessEqual(private.PRODUCER_MARGIN_SECONDS, original_margin)
        self.assertEqual(private.CONSUMER_FETCH_SECONDS, 900)
        self.assertEqual(packet.MAX_TRANSFER_BYTES, private.original.MAX_TRANSFER_BYTES)
        self.assertEqual(packet.MAX_UNPACKED_BYTES, private.original.MAX_UNPACKED_BYTES)


if __name__ == "__main__":
    unittest.main(verbosity=2)
