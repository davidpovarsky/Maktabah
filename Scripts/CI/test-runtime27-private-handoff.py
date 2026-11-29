#!/usr/bin/env python3
"""Real archive/filesystem and original-validator controls with a GitHub API double.

These controls perform no network transfer, Apple build or native acceptance.
"""
import copy
import hashlib
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import runtime27_release_handoff as original
import runtime27_release_private_handoff as private

CI = Path(__file__).resolve().parent
FIXTURE = runpy.run_path(str(CI / "test-runtime27-release-handoff.py"))
STAGES = runpy.run_path(str(CI / "runtime27-release-stages.py"))


class API:
    def __init__(self, context):
        self.context = context
        self.run = {"id": context["run_id"], "run_attempt": context["run_attempt"],
                    "head_sha": context["checkout_sha"], "event": "workflow_dispatch", "path": original.WORKFLOW,
                    "repository": {"id": original.REPOSITORY_ID, "full_name": original.REPOSITORY},
                    "head_repository": {"id": original.REPOSITORY_ID, "full_name": original.REPOSITORY}}
        self.jobs = [{"id": number, "name": row[1], "run_id": context["run_id"],
                      "run_attempt": context["run_attempt"], "head_sha": context["checkout_sha"],
                      "status": "in_progress", "conclusion": None, "started_at": "2026-11-29T12:00:00Z",
                      "completed_at": None} for number, row in enumerate(original.KINDS.values(), 300)]
        self.releases, self.assets, self.bytes, self.requests = [], [], {}, []
        self.after_download = None

    def request(self, endpoint, method="GET", payload=None):
        self.requests.append((method, endpoint))
        base = private.API_BASE
        if endpoint == base + "/actions/runs/" + str(self.context["run_id"]):
            return copy.deepcopy(self.run)
        if endpoint.endswith("/jobs?per_page=100"):
            return {"total_count": len(self.jobs), "jobs": copy.deepcopy(self.jobs)}
        if endpoint == base + "/commits/" + self.context["checkout_sha"]:
            return {"sha": self.context["checkout_sha"]}
        if endpoint == base + "/releases" and method == "POST":
            release = {**copy.deepcopy(payload), "id": 900 + len(self.releases), "published_at": None,
                       "created_at": "2026-11-29T12:01:00Z"}
            self.releases.append(release)
            return copy.deepcopy(release)
        for row in self.releases:
            if endpoint == base + "/releases/" + str(row["id"]):
                return copy.deepcopy(row)
        raise AssertionError("Unexpected API boundary: " + endpoint)

    def paged(self, endpoint):
        if endpoint == private.API_BASE + "/releases":
            return copy.deepcopy(self.releases)
        if endpoint.endswith("/assets"):
            return copy.deepcopy(self.assets)
        raise AssertionError(endpoint)

    def upload(self, release_id, path, name):
        data = path.read_bytes()
        row = {"id": 1000 + len(self.assets), "name": name, "size": len(data),
               "digest": "sha256:" + hashlib.sha256(data).hexdigest(), "state": "uploaded",
               "created_at": "2026-11-29T12:02:00Z", "updated_at": "2026-11-29T12:02:00Z"}
        self.assets.append(row)
        self.bytes[row["id"]] = data
        return copy.deepcopy(row)

    def readback(self, asset):
        data = self.bytes[asset["id"]]
        return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}

    def download(self, asset, path):
        data = self.bytes[asset["id"]]
        if len(data) != asset["size"] or "sha256:" + hashlib.sha256(data).hexdigest() != asset["digest"]:
            raise ValueError("Private handoff download bytes differ from the real asset")
        with path.open("xb") as stream:
            stream.write(data)
        if self.after_download:
            self.after_download(asset, path)

    def complete(self):
        for job in self.jobs:
            job.update(status="completed", conclusion="success", completed_at="2026-11-29T12:05:00Z")


class PrivateTransport(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.folder = Path(self.temporary.name).resolve()
        self.root = self.folder / "producer"
        self.root.mkdir()
        self.context = FIXTURE["fixture_context"]()
        self.api = API(self.context)
        FIXTURE["products"](self.root)
        framework = self.root / original.PRODUCT_ROOTS[0] / "Debug-iphonesimulator/Maktabah.app/Frameworks/AnytypeOriginalEditor.framework/AnytypeOriginalEditor"
        FIXTURE["write"](framework, b"SYNTHETIC PRIVATE FRAMEWORK CONTROL", 0o755)
        self.receipt = original.pack(self.root, self.root / "build/runtime27-handoff/build", "build",
            [self.root / name for name in original.PRODUCT_ROOTS], self.context, "RELEASE_BUILD_ONLY_PASS",
            products=original.product_inventory(self.root))
        self.archive = self.root / "build/runtime27-handoff/build/build.tar.gz"
        self.before = self.archive.read_bytes()
        self.environment = patch.dict(os.environ, {"RUNTIME27_HANDOFF_TRANSPORT": private.TRANSPORT,
                                                   "GITHUB_JOB": "runtime27"}, clear=True)
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.context_patch = patch.object(original, "context", return_value=self.context)
        self.context_patch.start()
        self.addCleanup(self.context_patch.stop)

    def publish(self):
        self.proof = private.publish(self.root, "build", api=self.api)
        self.api.complete()
        self.index = json.loads(self.api.bytes[self.proof["index_asset_id"]])
        return self.proof

    def fetch(self, destination=None):
        destination = destination or self.folder / "consumer"
        destination.mkdir(exist_ok=True)
        receipt = private.fetch(destination, "build", self.proof["release_id"], self.proof["index_asset_id"],
                                self.proof["index_sha256"], self.proof["archive_sha256"], "native", api=self.api)
        return destination, receipt

    def test_exact_original_packet_roundtrip_has_real_private_identity_and_no_public_artifact_call(self):
        self.publish()
        target, receipt = self.fetch()
        self.assertEqual(receipt, self.receipt)
        self.assertEqual(self.archive.read_bytes(), self.before)
        self.assertEqual(original.product_inventory(target), self.receipt["products"])
        self.assertEqual(original.original_xctestrun(target, receipt).read_bytes(), original.original_xctestrun(self.root, receipt).read_bytes())
        self.assertFalse(any("/actions/artifacts" in endpoint for _, endpoint in self.api.requests))
        report = json.loads((target / "build/artifacts/runtime27/handoff-build-import-native.json").read_bytes())
        self.assertEqual(report["artifact_kind"], "private-release-asset")
        self.assertNotIn("artifact_metadata", report)
        self.assertFalse(report["full_release_acceptance"])

    def test_actual_native_evidence_packet_uses_same_original_protocol_without_product_substitution(self):
        root = self.folder / "native-producer"
        root.mkdir()
        path = FIXTURE["write"](root / "build/artifacts/runtime27/release-native-result.json", b'{"synthetic":"partial only"}')
        receipt = original.pack(root, root / "build/runtime27-handoff/native", "native", [path], self.context,
                                "RELEASE_NATIVE_MATRIX_ONLY_PASS")
        with patch.dict(os.environ, {"GITHUB_JOB": "runtime27-release-native"}):
            proof = private.publish(root, "native", api=self.api)
        self.api.complete()
        target = self.folder / "native-consumer"
        target.mkdir()
        actual = private.fetch(target, "native", proof["release_id"], proof["index_asset_id"], proof["index_sha256"],
                               proof["archive_sha256"], "production", api=self.api)
        self.assertEqual(actual, receipt)
        self.assertEqual((target / path.relative_to(root)).read_bytes(), path.read_bytes())

    def test_multiple_authenticated_parts_reassemble_the_unchanged_original_archive(self):
        self.assertEqual(private.PART_BYTES, 512 * 1024**2)
        # Exercise real boundaries with bounded fixture parts, not a 512 MiB test allocation.
        with patch.object(private, "PART_BYTES", 128):
            self.publish()
            self.assertGreater(len(self.index["parts"]), 1)
            self.assertEqual([row["offset"] for row in self.index["parts"]],
                             [number * 128 for number in range(len(self.index["parts"]))])
            target, receipt = self.fetch()
        self.assertEqual(receipt, self.receipt)
        self.assertEqual(original.product_inventory(target), self.receipt["products"])
        self.assertEqual(self.archive.read_bytes(), self.before)

    def test_private_selector_cannot_downgrade_hosted_sdk_or_mix_action_ids(self):
        for environment in ({"ORIGINAL_EDITOR_HOSTED_ROUTES": "private.json"},
                            {"ORIGINAL_EDITOR_HOSTED_ADMISSION": "private.json", "RUNTIME27_HANDOFF_TRANSPORT": "actions"}):
            with self.subTest(environment=environment), self.assertRaises(ValueError):
                private.transport_selected(environment)
        with self.assertRaisesRegex(ValueError, "explicit private"):
            STAGES["import_handoff"]("build", 123, "a" * 64, "native", lambda *a, **k: 0, None)
        with patch.dict(os.environ, {}, clear=True), self.assertRaisesRegex(ValueError, "cannot contain private"):
            STAGES["import_handoff"]("build", 123, "a" * 64, "native", lambda *a, **k: 0, None,
                                     private_release=9, private_index=10, private_index_sha="b" * 64)

    def test_real_private_cli_dispatch_preserves_original_archive_sha_and_error(self):
        calls = []
        def run(command, *args, **kwargs):
            calls.append(command)
            return 65
        with self.assertRaisesRegex(ValueError, "Authenticated predecessor"):
            STAGES["import_handoff"]("build", None, "a" * 64, "native", run, None,
                                     private_release=900, private_index=1001, private_index_sha="b" * 64)
        self.assertNotIn("--artifact", calls[0])
        self.assertIn("--private-release", calls[0])
        self.assertEqual(calls[0][calls[0].index("--archive-sha") + 1], "a" * 64)

    def test_published_or_moved_draft_is_refused_before_any_extraction(self):
        self.publish()
        original_release = copy.deepcopy(self.api.releases[0])
        for field, value in (("draft", False), ("published_at", "2026-11-29T12:04:00Z"),
                             ("target_commitish", "f" * 40), ("tag_name", "foreign")):
            self.api.releases[0] = {**copy.deepcopy(original_release), field: value}
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "draft"):
                self.fetch(self.folder / ("refused-" + field))
            self.assertFalse((self.folder / ("refused-" + field) / original.PRODUCT_ROOTS[0]).exists())

    def test_failed_incomplete_or_foreign_predecessor_never_restores(self):
        self.publish()
        original_job = copy.deepcopy(self.api.jobs[0])
        for field, value in (("conclusion", "failure"), ("status", "in_progress"), ("head_sha", "f" * 40), ("run_attempt", 3)):
            self.api.jobs[0] = {**copy.deepcopy(original_job), field: value}
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.fetch(self.folder / ("refused-" + field))
        self.api.jobs[0] = original_job
        self.api.run["head_repository"]["id"] = 1
        with self.assertRaisesRegex(ValueError, "fork"):
            self.fetch(self.folder / "refused-fork")

    def test_asset_upload_after_successful_job_interval_is_refused(self):
        self.publish()
        self.api.assets[0]["updated_at"] = "2026-11-29T12:06:00Z"
        with self.assertRaisesRegex(ValueError, "outside"):
            self.fetch()

    def test_missing_duplicated_extra_or_replaced_assets_are_refused(self):
        self.publish()
        pristine = copy.deepcopy(self.api.assets)
        mutations = [lambda rows: rows.pop(0), lambda rows: rows.append(copy.deepcopy(rows[0])),
                     lambda rows: rows.append({**rows[0], "id": 9999, "name": "foreign.bin"}),
                     lambda rows: rows[0].update(digest="sha256:" + "f" * 64)]
        for number, mutate in enumerate(mutations):
            self.api.assets = copy.deepcopy(pristine)
            mutate(self.api.assets)
            with self.subTest(number=number), self.assertRaises(ValueError):
                self.fetch(self.folder / ("asset-refusal-" + str(number)))

    def test_private_index_context_parts_and_acceptance_cannot_be_relabelled(self):
        self.publish()
        edits = [lambda v: v.update(artifact_kind="actions-artifact"),
                 lambda v: v.update(full_release_acceptance=True),
                 lambda v: v["context"].update(checkout_sha="f" * 40),
                 lambda v: v["context"]["runtime"].update(build="other"),
                 lambda v: v["parts"][0].update(offset=1),
                 lambda v: v["parts"][0].update(sequence=2),
                 lambda v: v["parts"].append(copy.deepcopy(v["parts"][0])),
                 lambda v: v["parts"][0]["asset"].update(id=v["receipt"]["id"]),
                 lambda v: v["archive"].update(sha256="f" * 64)]
        for number, mutate in enumerate(edits):
            value = copy.deepcopy(self.index)
            mutate(value)
            with self.subTest(number=number), self.assertRaises(ValueError):
                private.validate_index(value, self.context, "build", self.proof["release_id"], self.proof["archive_sha256"])

    def test_corrupt_authenticated_bytes_do_not_reach_original_products(self):
        self.publish()
        asset = self.index["parts"][0]["asset"]
        self.api.bytes[asset["id"]] += b"changed"
        with self.assertRaisesRegex(ValueError, "bytes differ"):
            self.fetch()
        self.assertFalse((self.folder / "consumer" / original.PRODUCT_ROOTS[0]).exists())

    def test_draft_or_asset_change_during_download_is_rechecked_before_extract(self):
        self.publish()
        def change(asset, path):
            if asset["name"].endswith("part0001"):
                self.api.releases[0]["draft"] = False
        self.api.after_download = change
        with self.assertRaisesRegex(ValueError, "draft"):
            self.fetch()
        self.assertFalse((self.folder / "consumer" / original.PRODUCT_ROOTS[0]).exists())

    def test_existing_conflicting_product_and_prior_publication_are_never_overwritten(self):
        self.publish()
        target = self.folder / "consumer"
        target.mkdir()
        existing = FIXTURE["write"](target / original.PRODUCT_ROOTS[0] / "Debug-iphonesimulator/Maktabah.app/Maktabah", b"retain this other original")
        with self.assertRaisesRegex(ValueError, "Refusing to replace"):
            self.fetch(target)
        self.assertEqual(existing.read_bytes(), b"retain this other original")
        self.api.jobs[0].update(status="in_progress", conclusion=None)
        with self.assertRaises(FileExistsError):
            private.publish(self.root, "build", api=self.api)
        self.assertEqual(self.archive.read_bytes(), self.before)

    def test_actual_pipe_downloader_checks_size_digest_and_exit(self):
        data = b"bounded actual OS-pipe bytes"
        asset = {"id": 10, "size": len(data), "digest": "sha256:" + hashlib.sha256(data).hexdigest()}
        actual_popen = subprocess.Popen
        def process(command, **kwargs):
            return actual_popen([sys.executable, "-c", "import sys;sys.stdout.buffer.write(" + repr(data) + ")"], **kwargs)
        with patch.object(private.subprocess, "Popen", side_effect=process):
            path = self.folder / "pipe.bin"
            private.GitHub().download(asset, path)
            self.assertEqual(path.read_bytes(), data)
            for number, edited in enumerate(({**asset, "size": len(data) - 1}, {**asset, "digest": "sha256:" + "f" * 64})):
                with self.subTest(number=number), self.assertRaises(ValueError):
                    private.GitHub().download(edited, self.folder / ("bad-pipe-" + str(number)))


class PublicGateMetadata(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        fixture_api = runpy.run_path(str(CI / "test-runtime27-release-gate.py"))
        fixture = fixture_api["ReleaseGateTests"]("test_complete_positive_fixture")
        fixture.setUp()
        self.addCleanup(fixture.doCleanups)
        self.fixture = fixture
        self.gate = fixture_api["gate"]
        self.gate["candidate_dependency_requirements"] = lambda: fixture.required_inputs
        self.put("Scripts/CI/runtime27-release-manifest.json", json.dumps(fixture.manifest).encode())
        self.put("Scripts/CI/verify-runtime27-release-gate.py", (CI / "verify-runtime27-release-gate.py").read_bytes())
        fixture.result["release_manifest_sha256"] = original.digest(self.root / "Scripts/CI/runtime27-release-manifest.json")
        for field, name in (("summary_path", "summary.json"), ("tests_path", "tests.json"),
                            ("log_path", "test.log"), ("data_evidence_path", "data.json")):
            fixture.actual[field] = "artifacts/" + name
        lock = b"SYNTHETIC ORIGINAL POD LOCK\n"
        fixture.build["native_context"] = {"pod_lock_sha256": hashlib.sha256(lock).hexdigest()}
        self.put("build/hq-stage2/resolved-Podfile.lock", lock)
        for name, value in (("artifacts/runtime27/result.json", fixture.result), ("hq-stage2/result.json", fixture.build),
                            ("hq-stage2/hanlin-sdk-inputs.json", fixture.sdk_before), ("hq-stage2/hanlin-sdk-inputs-after.json", fixture.sdk_after),
                            ("artifacts/summary.json", fixture.summary), ("artifacts/tests.json", fixture.tree), ("artifacts/data.json", fixture.data)):
            self.put("build/" + name, json.dumps(value).encode())
        self.put("build/artifacts/test.log", fixture.log.encode())
        self.put("build/artifacts/secret.tar.gz", b"SYNTHETIC PRIVATE ARCHIVE")
        self.put("build/artifacts/test.xcresult/Data/binary", b"SYNTHETIC RAW RESULT")
        self.put("build/artifacts/visual-private/frame.png", b"SYNTHETIC CAPTURE")
        self.environment = patch.dict(os.environ, {"RUNTIME27_HANDOFF_TRANSPORT": private.TRANSPORT,
            "GITHUB_EVENT_NAME": "workflow_dispatch", "EXPECTED_CHECKOUT_SHA": fixture.sha, "GITHUB_SHA": fixture.sha}, clear=True)
        self.environment.start()
        self.addCleanup(self.environment.stop)
        def capture(root, *command):
            self.assertEqual(command[:2], ("git", "rev-parse"))
            return fixture.sha if command[2] == "HEAD" else fixture.trees[command[2].removeprefix("HEAD:")]
        self.capture = patch.object(original, "capture", side_effect=capture)
        self.capture.start()
        self.addCleanup(self.capture.stop)

    def put(self, name, raw):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)

    def stage(self):
        with patch.object(private.runpy, "run_path", return_value=self.gate):
            return private.stage_public_gate(self.root)

    def test_only_original_gate_metadata_is_copied_and_real_original_validator_rechecks_it(self):
        result = self.stage()
        self.assertEqual(len(result["files"]), 9)
        copied = {path.relative_to(self.root / "build/runtime27-public-gate").as_posix()
                  for path in (self.root / "build/runtime27-public-gate").rglob("*") if path.is_file()}
        self.assertEqual(copied, set(result["files"]))
        self.assertFalse(any("secret" in path or ".xcresult" in path or "visual-" in path for path in copied))
        for path in copied:
            self.assertEqual((self.root / "build" / path).read_bytes(), (self.root / "build/runtime27-public-gate" / path).read_bytes())
        with self.assertRaises(FileExistsError):
            self.stage()

    def test_incomplete_original_report_is_rejected_before_public_staging(self):
        self.fixture.result["full_release_acceptance"] = False
        self.put("build/artifacts/runtime27/result.json", json.dumps(self.fixture.result).encode())
        with self.assertRaisesRegex(ValueError, "Missing full"):
            self.stage()
        self.assertFalse((self.root / "build/runtime27-public-gate").exists())

    def test_wrong_original_lock_is_rejected_before_public_staging(self):
        self.put("build/hq-stage2/resolved-Podfile.lock", b"other bytes")
        with self.assertRaisesRegex(ValueError, "Podfile.lock"):
            self.stage()

    def test_original_gate_summary_failure_is_not_relabeled_as_transport_success(self):
        self.fixture.summary["failedTests"] = 1
        self.put("build/artifacts/summary.json", json.dumps(self.fixture.summary).encode())
        with self.assertRaises(ValueError):
            self.stage()

    def test_binary_or_raw_capture_reference_cannot_enter_public_metadata(self):
        original_validator = self.gate["verify_artifact_evidence"]
        self.gate["verify_artifact_evidence"] = lambda *args, **kwargs: None
        self.addCleanup(self.gate.__setitem__, "verify_artifact_evidence", original_validator)
        self.fixture.actual["log_path"] = "artifacts/secret.tar.gz"
        self.put("build/artifacts/runtime27/result.json", json.dumps(self.fixture.result).encode())
        with self.assertRaisesRegex(ValueError, "allowed text"):
            self.stage()

    def test_binary_log_payload_is_refused_even_if_original_test_results_are_valid(self):
        self.put("build/artifacts/test.log", b"\0unrelated binary payload\n" + self.fixture.log.encode())
        with self.assertRaisesRegex(ValueError, "Binary data"):
            self.stage()


if __name__ == "__main__":
    unittest.main(verbosity=2)
