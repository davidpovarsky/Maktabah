"""Focused pure transport controls; synthetic inputs NEVER represent an actual run.

No publication, GitHub/HTTP request, Mac access, listener, SDK build, or original
qualification test is performed. Only source reads, AST checks and temporary
local file-custody controls run.
"""
import base64
import copy
import importlib.util
import json
from pathlib import Path
import shlex
import socket
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import urllib.request

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("sentinel_transport", HERE / "sentinel_transport.py")
adapter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(adapter)


class TransportSourceControls(unittest.TestCase):
    @staticmethod
    def packet():
        # Plain synthetic transport bytes, not a plan, run, registration or receipt.
        data = {name: ("SYNTHETIC CONTRACT INPUT: " + name).encode() for name in adapter.FILES}
        payload = json.dumps({name: base64.b64encode(raw).decode() for name, raw in data.items()}).encode()
        return data, payload

    @staticmethod
    def responses():
        # These dictionaries are in-memory validator controls only.
        launch = {"ok": True, "host": adapter.MAC_HOST, "tool": "exec",
                  "status": "running", "job_id": "job_SYNTHETICCONTROLONLY"}
        notification = {"ok": True, "job": {"id": launch["job_id"], "host": adapter.MAC_HOST,
            "tool": "exec", "type": "job_result", "status": "succeeded", "exit_code": 0,
            "started_at": "2000-01-01T00:00:00+00:00", "finished_at": "2000-01-01T00:00:01+00:00",
            "output": "SYNTHETIC CONTRACT OUTPUT ONLY", "output_truncated": False}}
        return launch, notification

    def test_five_original_source_hashes_and_all_nontransport_statements_are_preserved(self):
        value = adapter.validate_sources()
        self.assertEqual(len(value["originals"]), 5)
        self.assertGreater(value["unchanged_top_level_statement_count"], 20)
        self.assertEqual(value["changed_function_body_only"], "ssh")
        self.assertFalse(value["sdkAcceptance"])
        raw = adapter.read(adapter.ORIGINAL)
        with self.assertRaises(ValueError):
            adapter.transform_launcher(raw + b"\n# altered source\n")

    def test_source_validation_never_creates_process_network_or_actual_run_directory(self):
        forbidden = AssertionError("Source validation attempted an external side effect")
        with patch.object(subprocess, "Popen", side_effect=forbidden), \
             patch.object(subprocess, "run", side_effect=forbidden), \
             patch.object(urllib.request, "urlopen", side_effect=forbidden), \
             patch.object(socket, "socket", side_effect=forbidden), \
             patch.object(Path, "mkdir", side_effect=forbidden), \
             patch.object(adapter.os, "link", side_effect=forbidden):
            value = adapter.validate_sources()
        self.assertFalse(value["listenerStarted"])
        self.assertFalse(value["publicationAttempted"])

    def test_exact_five_names_and_exact_bytes_hashes_are_required(self):
        data, payload = self.packet()
        hashes = {name: adapter.sha(raw) for name, raw in data.items()}
        self.assertEqual(adapter.decode_packet(payload, hashes), (data, hashes))
        bad = dict(hashes)
        bad[adapter.FILES[0]] = "0" * 64
        with self.assertRaises(ValueError):
            adapter.decode_packet(payload, bad)
        document = json.loads(payload)
        for edit in (lambda value: value.pop(adapter.FILES[0]),
                     lambda value: value.update(extra="eA=="),
                     lambda value: value.update({"../PLAN.json": "eA=="})):
            value = dict(document)
            edit(value)
            with self.assertRaises(ValueError):
                adapter.decode_packet(json.dumps(value).encode())

    def test_duplicate_json_base64_empty_and_oversized_packets_are_rejected(self):
        _, payload = self.packet()
        duplicate = b'{"PLAN.json":"eA==","PLAN.json":"eQ=="}'
        invalid = json.loads(payload)
        invalid[adapter.FILES[0]] = "%%%invalid-base64%%%"
        empty = json.loads(payload)
        empty[adapter.FILES[0]] = ""
        for value in (duplicate, json.dumps(invalid).encode(), json.dumps(empty).encode(),
                      b"x" * (adapter.PACKET_LIMIT + 1), b""):
            with self.subTest(bytes=len(value)), self.assertRaises(ValueError):
                adapter.decode_packet(value)

    def test_only_fixed_mac_target_and_positive_exact_integer_identity_are_allowed(self):
        self.assertEqual(adapter.stage_path(1), adapter.MAC_STAGE + "/1/debug")
        for value in (True, False, 0, -1, "1", 1 << 63):
            with self.subTest(value=value), self.assertRaises(ValueError):
                adapter.stage_path(value)
        for target in ("/tmp/1/debug", adapter.MAC_STAGE + "/1/iphoneos", adapter.MAC_STAGE + "/../1/debug"):
            with self.subTest(target=target), self.assertRaises(ValueError):
                adapter.validate_target(target, 1)

    def test_launch_uses_exact_physical_python_and_unchanged_bootstrap_bytes(self):
        data, _ = self.packet()
        hashes = {name: adapter.sha(raw) for name, raw in data.items()}
        bootstrap = adapter.read(adapter.BASE / "listener-launch-v1/listener_bootstrap.py")
        command = adapter.launch_command(1, hashes, bootstrap)
        argv = shlex.split(command)
        self.assertEqual(argv[:3], [adapter.MAC_PYTHON, "-B", "-c"])
        self.assertIn(repr(adapter.MAC_STAGE + "/1/debug"), argv[3])
        self.assertIn(base64.b64encode(bootstrap).decode(), argv[3])
        compile(argv[3], "<transport-stdin-shim-source-only>", "exec")
        with self.assertRaises(ValueError):
            adapter.launch_command(1, hashes, bootstrap + b"\n")
        with self.assertRaises(ValueError):
            adapter.launch_command(1, {}, bootstrap)

    def test_actual_terminal_matching_job_is_required_for_transport_return(self):
        launch, notification = self.responses()
        self.assertEqual(adapter.classify_terminal(launch, notification),
                         (0, b"SYNTHETIC CONTRACT OUTPUT ONLY"))
        failure = copy.deepcopy(notification)
        failure["job"].update(status="failed", exit_code=1)
        self.assertEqual(adapter.classify_terminal(launch, failure)[0], 1)

    def test_running_timeout_cancelled_truncated_or_mismatched_job_is_unknown(self):
        launch, notification = self.responses()
        edits = [lambda job: job.update(status="running", finished_at=None),
                 lambda job: job.update(status="timeout", exit_code=124),
                 lambda job: job.update(status="cancelled", exit_code=143),
                 lambda job: job.update(output_truncated=True),
                 lambda job: job.update(id="job_OTHER_CONTROL"),
                 lambda job: job.update(host="WRONG_HOST"),
                 lambda job: job.update(tool="script_run"),
                 lambda job: job.update(exit_code=True),
                 lambda job: job.update(exit_code=1),
                 lambda job: job.update(finished_at="1999-01-01T00:00:00+00:00"),
                 lambda job: job.update(output="x" * (adapter.OUTPUT_LIMIT + 1))]
        for edit in edits:
            bad = copy.deepcopy(notification)
            edit(bad["job"])
            with self.subTest(edit=edit), self.assertRaises(ValueError):
                adapter.classify_terminal(launch, bad)
        with self.assertRaises(ValueError):
            adapter.classify_terminal(launch, {"ok": False})

    def test_missing_or_null_truncation_metadata_cannot_enable_observation(self):
        launch, original = self.responses()
        for metadata in ("missing", "null"):
            with self.subTest(metadata=metadata):
                notification = copy.deepcopy(original)
                if metadata == "missing":
                    notification["job"].pop("output_truncated")
                else:
                    notification["job"]["output_truncated"] = None
                session = adapter.TransportSession()
                session.seen.add("launch")
                with self.assertRaises(ValueError):
                    adapter.classify_terminal(launch, notification)
                    session.bootstrap_terminal = True
                with self.assertRaisesRegex(ValueError, "Uncertain bootstrap"):
                    session.call("post-launch-observation", "", None, 60, {})

    def test_no_observe_after_unknown_bootstrap_and_no_second_launch(self):
        session = adapter.TransportSession()
        session.seen.add("launch")
        with self.assertRaisesRegex(ValueError, "Uncertain bootstrap"):
            session.call("post-launch-observation", "", None, 60, {})
        with self.assertRaisesRegex(ValueError, "One exact finite"):
            session.call("launch", "", b"", 210, {})

    def test_command_bounds_cannot_be_widened(self):
        for name, bound in adapter.BOUNDS.items():
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "One exact finite"):
                adapter.TransportSession().call(name, "", None, bound + 1, {})

    def test_complete_file_publication_never_overwrites_an_existing_attempt(self):
        with tempfile.TemporaryDirectory(prefix="sentinel-contract-control-") as folder:
            path = Path(folder) / "CONTROL.json"
            adapter.save_new(path, b"complete synthetic control bytes")
            self.assertEqual(path.read_bytes(), b"complete synthetic control bytes")
            with self.assertRaises(FileExistsError):
                adapter.save_new(path, b"second synthetic control bytes")
            self.assertEqual(path.read_bytes(), b"complete synthetic control bytes")
            self.assertEqual(path.with_name("CONTROL.json.pending").read_bytes(),
                             b"second synthetic control bytes")


if __name__ == "__main__":
    unittest.main(verbosity=2)
