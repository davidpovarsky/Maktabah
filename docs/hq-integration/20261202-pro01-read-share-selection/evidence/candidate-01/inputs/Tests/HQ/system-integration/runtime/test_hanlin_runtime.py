#!/usr/bin/env python3
"""R6 policy/real TLS-peer controls. Never native, model or release acceptance."""
import copy
import hashlib
import http.client
import json
import os
from pathlib import Path
import plistlib
import runpy
import shutil
import ssl
import tempfile
import time
import unittest
import uuid

import runtime_policy as policy
import hanlin_runtime_evidence as evidence
from hanlin_https_fixture import HTTPSPeer, generate_certificates, atomic_json

REPO = Path(__file__).resolve().parents[4]
REVISION = "1" * 40
DEVICE = "11111111-2222-4333-8444-555555555555"
TEXT = "שָׁלוֹם — source bytes e\u0301"
PACKET = runpy.run_path(str(REPO / "Scripts/CI/system_phase_evidence_packet.py"))


def owner(repo):
    return {"schema": evidence.SCHEMA, "status": evidence.OWNER_STATUS, "sourceRevision": REVISION,
        "driver": evidence.DRIVER, "driverSHA256": evidence.digest(repo / evidence.DRIVER),
        "driverPID": 123, "invocationID": str(uuid.uuid4()), "simulatorUDID": DEVICE,
        "runtimeIdentifier": "com.apple.CoreSimulator.SimRuntime.iOS-27-0",
        "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch",
        "creation": {"command": ["xcrun", "simctl", "create", "Faithful Release fixture",
            "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch", "com.apple.CoreSimulator.SimRuntime.iOS-27-0"],
            "exitCode": 0, "stdout": DEVICE + "\n", "startedAt": 90, "finishedAt": 100}}


class HanlinPhaseControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="r6-policy-control-")
        self.addCleanup(self.temporary.cleanup)
        self.repo = Path(self.temporary.name)
        source = Path(os.environ.get("MAKTABAH_R6_TARGET_MANIFEST", str(REPO / policy.MANIFEST)))
        self.document = json.loads(source.read_bytes())
        self.assertEqual(self.document.get("releasePhase"), "R6",
                         "Supply the actual source-owned R6 manifest, not a manufactured target list")
        inputs = set(policy.RUNTIME_SOURCES) | set(policy.R6_RUNTIME_SOURCES) | {self.document["engineSources"]}
        share = policy.share_surface_contract(REPO, self.document)
        if share is not None:
            inputs.update(share["sourceBindings"])
        for relative in inputs:
            target = self.repo / relative; target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / relative, target)
        atomic_json(self.repo / policy.MANIFEST, self.document)

    def test_actual_r6_target_plan_preserves_44_and_adds_all_eight(self):
        planned = policy.plan(self.repo)
        self.assertEqual(planned["phase"], "R6")
        self.assertEqual(len(planned["cases"]), 52)
        self.assertEqual(sum(row["phase"] == "R6" for row in planned["cases"]), 8)
        self.assertEqual(policy.orchestration_budget(self.repo)["additionalSeconds"], 79_440)
        self.assertEqual(300 + 79_440 // 60, 1624)
        self.assertEqual(set(policy.runtime_sources(self.repo)),
            set(policy.RUNTIME_SOURCES) | set(policy.R6_RUNTIME_SOURCES)
            | set(planned["shareSurface"]["sourceBindings"]))
        self.assertEqual(planned["shareSurface"]["principalClass"], "MaktabahSaveShareViewController")

    def test_shipped_hanlin_or_snippet_cannot_downgrade_or_infer_r5(self):
        for declared in [None, "R5", "R2", "R7"]:
            document = copy.deepcopy(self.document)
            if declared is None: document.pop("releasePhase")
            else: document["releasePhase"] = declared
            atomic_json(self.repo / policy.MANIFEST, document)
            with self.assertRaises(ValueError): policy.plan(self.repo)
        document = copy.deepcopy(self.document)
        for key in ["appSources"]:
            document[key] = [p for p in document.get(key, []) if "/Snippets/" not in p]
        for target in document["targets"]:
            target["sources"] = [p for p in target.get("sources", []) if "/Snippets/" not in p]
        atomic_json(self.repo / policy.MANIFEST, document)
        with self.assertRaises(ValueError): policy.plan(self.repo)

    def test_missing_or_changed_original_or_r6_case_fails_closed(self):
        original = json.loads((self.repo / policy.SELECTION).read_bytes())
        for mutate in [lambda v: v["cases"].pop(),
                       lambda v: v["cases"].pop(0),
                       lambda v: v["cases"][-1].update(allowanceSeconds=299),
                       lambda v: v["cases"][-1].update(backends=["sefaria"]),
                       lambda v: v["cases"].append(copy.deepcopy(v["cases"][-1]))]:
            value = copy.deepcopy(original); mutate(value)
            atomic_json(self.repo / policy.SELECTION, value)
            with self.assertRaises(ValueError): policy.plan(self.repo)

    def test_whole_v3_selection_preserves_both_historical_cohorts_without_filtering_admission(self):
        selection = json.loads((self.repo / policy.SELECTION).read_bytes())
        read_share = {selector for selector, _ in policy.READ_SHARE_CASES}
        v2 = [row for row in selection["cases"]
              if row["phase"] != "R6" and row["selector"] not in read_share]
        self.assertEqual(sum(len(row["backends"]) for row in v2), 35)
        self.assertEqual(hashlib.sha256(json.dumps(v2, sort_keys=True,
            separators=(",", ":")).encode()).hexdigest(), evidence.R2_R5_SELECTION_V2_SHA256)
        historical = [row for row in v2 if row["selector"] not in policy.READ_ACTION_SELECTORS]
        self.assertEqual(sum(len(row["backends"]) for row in historical), 29)
        self.assertEqual(hashlib.sha256(json.dumps(historical, sort_keys=True,
            separators=(",", ":")).encode()).hexdigest(), evidence.LEGACY_SELECTION_SHA256)
        # Only these explicit historical-metadata assertions filter rows.
        # The real validator always receives the complete current selection.
        evidence.validate_selection(selection)
        current = [row for row in selection["cases"] if row["phase"] != "R6"]
        self.assertEqual(sum(len(row["backends"]) for row in current), 44)
        self.assertEqual(hashlib.sha256(json.dumps(current, sort_keys=True,
            separators=(",", ":")).encode()).hexdigest(), evidence.R2_R5_SELECTION_V3_SHA256)

    def test_every_old_new_and_r6_row_is_bound_with_order_phase_backend_and_allowance(self):
        original = json.loads((self.repo / policy.SELECTION).read_bytes())
        for index, row in enumerate(original["cases"]):
            for change in ("missing", "duplicate", "selector", "phase", "backend", "allowance", "order"):
                with self.subTest(selector=row["selector"], change=change):
                    value = copy.deepcopy(original)
                    if change == "missing": value["cases"].pop(index)
                    elif change == "duplicate": value["cases"].append(copy.deepcopy(value["cases"][index]))
                    elif change == "selector": value["cases"][index]["selector"] += "Altered"
                    elif change == "phase": value["cases"][index]["phase"] = "R3" if row["phase"] != "R3" else "R2"
                    elif change == "backend": value["cases"][index]["backends"] = ["sefaria"]
                    elif change == "allowance": value["cases"][index]["allowanceSeconds"] -= 1
                    else:
                        other = (index + 1) % len(value["cases"])
                        value["cases"][index], value["cases"][other] = value["cases"][other], value["cases"][index]
                    atomic_json(self.repo / policy.SELECTION, value)
                    with self.assertRaises(ValueError): policy.plan(self.repo)

    def test_actual_52_case_plan_rejects_every_omitted_or_duplicated_execution(self):
        planned = policy.plan(self.repo)
        # Identity-coverage control only; no fabricated native PASS record.
        records = [{"id": case["id"]} for case in planned["cases"]]
        self.assertEqual(len(records), 52)
        self.assertEqual(set(policy.required_case_bindings(records, planned)), {row["id"] for row in records})
        for index, row in enumerate(records):
            with self.subTest(identifier=row["id"]):
                absent = copy.deepcopy(records); absent.pop(index)
                with self.assertRaises(ValueError): policy.required_case_bindings(absent, planned)
                duplicate = copy.deepcopy(records)
                duplicate[index] = copy.deepcopy(duplicate[(index + 1) % len(duplicate)])
                with self.assertRaises(ValueError): policy.required_case_bindings(duplicate, planned)

    def test_fresh_owner_rejects_wrong_source_parent_golden_stale_or_failed_create(self):
        value = owner(self.repo)
        evidence.validate_owner(value, self.repo, REVISION, DEVICE, parent_pid=123, now=110)
        for mutate in [lambda v: v.update(sourceRevision="2" * 40),
                       lambda v: v.update(driverPID=124),
                       lambda v: v.update(driverSHA256="0" * 64),
                       lambda v: v.update(simulatorUDID=evidence.FORBIDDEN_DEVICE),
                       lambda v: v["creation"].update(exitCode=1),
                       lambda v: v["creation"].update(stdout="another-device"),
                       lambda v: v["creation"].update(finishedAt=-10_000),
                       lambda v: v["creation"]["command"].__setitem__(2, "boot")]:
            bad = copy.deepcopy(value); mutate(bad)
            with self.assertRaises(ValueError):
                evidence.validate_owner(bad, self.repo, REVISION, DEVICE, parent_pid=123, now=110)

    def test_deadline_requires_bounded_caller_and_real_disconnect_without_explicit_cancel(self):
        # Pure negative-control fixture; it is never native execution evidence.
        requests = [{"scenario": "stall", "status": "CLIENT_DISCONNECTED",
                     "startedMonotonic": 101.0, "endedMonotonic": 125.1}]
        events = [
            {"name": "before-deadline-expiration", "requestCount": 3,
             "activeRequests": 0, "monotonicSeconds": 100.0},
            {"name": "after-deadline-expiration", "requestCount": 4,
             "activeRequests": 0, "monotonicSeconds": 125.3, "callerElapsedSeconds": 25.2},
        ]
        evidence.verify_deadline_expiration(requests, events)
        for mutate in [lambda r, e: r[-1].update(status="SERVER_BOUND_REACHED"),
                       lambda r, e: r[-1].update(endedMonotonic=136.0),
                       lambda r, e: r[-1].update(endedMonotonic=102.0),
                       lambda r, e: r[-1].update(startedMonotonic=99.0),
                       lambda r, e: e.pop(),
                       lambda r, e: e[-1].update(callerElapsedSeconds=1.0),
                       lambda r, e: e[-1].update(callerElapsedSeconds=35.1),
                       lambda r, e: e[-1].update(callerElapsedSeconds=float("nan")),
                       lambda r, e: e[-1].update(requestCount=3),
                       lambda r, e: e[-1].update(monotonicSeconds=101.0),
                       lambda r, e: e.append({"name": "before-native-cancel"})]:
            bad_requests, bad_events = copy.deepcopy(requests), copy.deepcopy(events)
            mutate(bad_requests, bad_events)
            with self.assertRaises(ValueError):
                evidence.verify_deadline_expiration(bad_requests, bad_events)

    def test_private_packet_retains_all_new_transitive_records_and_refuses_missing_bytes(self):
        build = self.repo / "build"; root = build / policy.OUTPUT; root.mkdir(parents=True)
        def record(name, value):
            path = root / name; path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(value if isinstance(value, bytes) else json.dumps(value).encode())
            return policy.record(path, build)
        dummy = record("fixture.txt", b"COMPONENT CONTROL ONLY; NO NATIVE EXECUTION")
        def absolute(r): return {"path": str(build / r["path"]), "sha256": r["sha256"]}
        request = record("hanlin-https/request.json", b'{"protocolFixtureOnly":true}')
        observation = record("hanlin-https/observation.json", {"requests": [{"retainedRequest": request}]})
        transport = record("hanlin-https/transport.json", {key: dummy for key in
            ["freshOwner", "actualDevice", "trustCommand", "ca", "serverCertificate"]})
        system = record("hanlin-system-ui/0.strings", plistlib.dumps({"Done": "סיום"}))
        language = record("language.json", {"resourceEvidence": {}, "compiledCatalogs": [],
                                           "r6SystemUI": {"fixture.strings": system}})
        admission = record("admission.json", {"buildReceipt": dummy, "hostedBuildReceipt": dummy})
        incoming = record("case/input.json", {"installationReport": absolute(dummy),
            "provenance": absolute(dummy), "language": {"compiledCatalogs": []}, "hanlin": {"fixtureOnly": True}})
        value = {"version": 2, "status": "SYSTEM_SURFACES_EXECUTED_PASS", "sourceRevision": REVISION,
            "plan": {"phase": "R6"}, "admission": admission, "language": language,
            "originalInputs": [], "hanlinTransport": transport, "cases": [{"runtimeInput": incoming,
                "summary": dummy, "tests": dummy, "log": dummy, "processObservation": dummy,
                "attachments": [dummy], "hanlinObservation": observation}],
            "scope": "Synthetic packet-graph fixture; NEVER accepted as a native execution receipt"}
        atomic_json(root / "RESULT.json", value)
        inventory = PACKET["inventory"](build, REVISION)
        self.assertIn(request["path"], inventory)
        self.assertIn(system["path"], inventory)
        self.assertIn(observation["path"], inventory)
        (build / request["path"]).unlink()
        with self.assertRaises(ValueError): PACKET["inventory"](build, REVISION)


class RealHTTPSPeerControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix="r6-real-tls-component-")
        cls.root = Path(cls.temporary.name)
        cls.certificates = generate_certificates(cls.root / "private", cls.root / "public")
        cls.context = ssl.create_default_context(cafile=str(cls.certificates["ca"]))

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def setUp(self):
        self.peer = HTTPSPeer(self.root / str(uuid.uuid4()), self.certificates, REVISION, DEVICE)
        self.expected_refusal = False
        self.addCleanup(self.close_peer)
        self.case = self.peer.add_case({"id": "synthetic-protocol-control"}, {"source": {
            "text": TEXT, "sourceSHA256": hashlib.sha256(TEXT.encode()).hexdigest()}})

    def close_peer(self):
        deadline = time.monotonic() + 5
        while self.peer.snapshot(self.case["token"])["activeRequests"] and time.monotonic() < deadline:
            time.sleep(0.02)
        if self.expected_refusal:
            with self.assertRaises(ValueError): self.peer.stop()
        else: self.peer.stop()

    def body(self, text=TEXT):
        return json.dumps({"model": self.case["modelID"], "stream": True, "max_tokens": 1024,
            "messages": [{"role": "system", "content": "Synthetic protocol control"}, {"role": "user",
                "content": "Question:\n" + self.case["question"] + "\n\nPassage reference:\nfixture\n\nPassage:\n" + text}]}).encode()

    def request(self, *, context=None, body=None):
        connection = http.client.HTTPSConnection("127.0.0.1", self.peer.server.server_port,
            timeout=5, context=context or self.context)
        connection.request("POST", "/model/" + self.case["token"] + "/v1/chat/completions",
            body=self.body() if body is None else body,
            headers={"Authorization": "Bearer " + self.case["credential"], "Content-Type": "application/json"})
        return connection, connection.getresponse()

    def test_trusted_tls_retains_exact_request_and_complete_sse(self):
        body = self.body(); connection, response = self.request(body=body)
        self.assertEqual(response.status, 200)
        wire = response.read(); response.close(); connection.close()
        self.assertIn(self.case["answer"].encode(), wire)
        self.assertIn(b'"finish_reason": "stop"', wire)
        self.assertTrue(wire.endswith(b"data: [DONE]\n\n"))
        value = self.peer.snapshot(self.case["token"])
        row = value["requests"][0]
        self.assertEqual(row["status"], "FINISH_SENT")
        self.assertEqual((self.peer.evidence_root / row["retainedRequest"]["path"]).read_bytes(), body)
        self.assertIn(row["tlsVersion"], {"TLSv1.2", "TLSv1.3"})
        self.assertEqual(value["modelAttemptCount"], 1)

    def test_untrusted_ca_fails_without_http_admission(self):
        with self.assertRaises(ssl.SSLCertVerificationError): self.request(context=ssl.create_default_context())
        self.assertEqual(self.peer.snapshot(self.case["token"])["modelAttemptCount"], 0)

    def test_eof_length_and_oversize_are_distinct_actual_wire_outcomes(self):
        for scenario in ["eof", "length", "oversize"]:
            self.peer.control(self.case["token"], {"scenario": scenario})
            connection, response = self.request(); wire = response.read(); response.close(); connection.close()
            if scenario == "eof": self.assertNotIn(b"[DONE]", wire)
            elif scenario == "length": self.assertIn(b'"finish_reason": "length"', wire)
            else: self.assertIn(b"X" * 24_577, wire)
        self.assertEqual([r["scenario"] for r in self.peer.snapshot(self.case["token"])["requests"]],
                         ["eof", "length", "oversize"])

    def test_actual_peer_disconnect_is_not_a_server_timeout(self):
        self.peer.control(self.case["token"], {"scenario": "stall"})
        connection, response = self.request(); self.assertEqual(response.status, 200)
        response.read(20)
        self.peer.control(self.case["token"], {"event": "before-native-cancel"})
        response.close(); connection.close()
        deadline = time.monotonic() + 5
        while self.peer.snapshot(self.case["token"])["activeRequests"] and time.monotonic() < deadline:
            time.sleep(0.02)
        self.assertEqual(self.peer.snapshot(self.case["token"])["requests"][0]["status"], "CLIENT_DISCONNECTED")

    def test_wrong_source_bytes_are_refused_and_counted_not_hidden(self):
        self.expected_refusal = True
        connection, response = self.request(body=self.body("different passage"))
        self.assertEqual(response.status, 400); response.read(); response.close(); connection.close()
        value = self.peer.snapshot(self.case["token"])
        self.assertEqual(value["modelAttemptCount"], 1)
        self.assertEqual(value["refusals"], ["MODEL_REQUEST_REFUSED"])
        self.assertEqual(value["requests"], [])

    def test_retained_request_parser_rejects_changed_source_model_history_tools_and_limit(self):
        evidence.validate_original_request(self.body(), self.case, TEXT)
        original = json.loads(self.body())
        for change in [lambda v: v.update(model="another-model"),
                       lambda v: v.update(max_tokens=2048),
                       lambda v: v.update(tools=[{"type": "function"}]),
                       lambda v: v["messages"].append({"role": "assistant", "content": "unrelated history"}),
                       lambda v: v["messages"][1].update(content="different passage")]:
            value = copy.deepcopy(original); change(value)
            with self.assertRaises(ValueError):
                evidence.validate_original_request(json.dumps(value).encode(), self.case, TEXT)


if __name__ == "__main__": unittest.main()
