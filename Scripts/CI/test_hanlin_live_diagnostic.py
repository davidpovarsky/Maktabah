"""Strict admission and actual Git continuation controls; not native acceptance."""
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import tempfile
import unittest
import uuid
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
MODULE = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-hanlin-live.py"))
VALIDATE = MODULE["validate_connection_diagnostic"]
BIND = MODULE["bind_original_build"]
RUNNER = "Scripts/CI/runtime27-hanlin-live.py"
TEST = "Scripts/CI/test_hanlin_live_diagnostic.py"


def packet(events):
    return json.dumps({"schemaVersion": 1, "overflow": False,
                       "events": [{"sequence": 1, "stage": "inputConsumed",
                                   "reason": "none", "flags": {}}, *events]}).encode()


class DiagnosticAdmission(unittest.TestCase):
    def test_exact_original_swift_enum_coverage(self):
        source = (ROOT / "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift").read_text()
        for enum, field in [("Stage", "STAGES"), ("Reason", "REASONS"), ("Flag", "FLAGS")]:
            body = re.search(r"    enum " + enum + r": String \{(.*?)\n    \}", source, re.S).group(1)
            values = {item.strip() for line in body.splitlines()
                      if line.strip().startswith("case ")
                      for item in line.strip()[5:].split(",")}
            self.assertEqual(MODULE["CONNECTION_DIAGNOSTIC_" + field], values)

    def test_actual_stream_and_failure_observations_are_admitted(self):
        data = packet([
            {"sequence": 2, "stage": "streamStepStarted", "reason": "none",
             "flags": {"hasActiveTools": True, "searchAdvertised": True,
                       "referenceAdvertised": True, "hasVisibleSchemas": True}},
            {"sequence": 3, "stage": "runCompletionObserved", "reason": "emptyProviderResponse",
             "flags": {"matchingSession": True, "completionSucceeded": False,
                       "completionCancelled": False, "completionFailed": True}},
            {"sequence": 4, "stage": "sendSettled", "reason": "none",
             "flags": {"hasSources": False, "hasActivities": False,
                       "hasAssistantText": False, "hasReasoning": False}},
        ])
        self.assertEqual(len(VALIDATE(data)["events"]), 4)

    def test_free_text_and_nonboolean_payloads_still_refused(self):
        original = {"sequence": 2, "stage": "streamFailed",
                    "reason": "otherError", "flags": {"hasSources": False}}
        for change in [
            {"stage": "provider raw response"}, {"reason": "credential=value"},
            {"flags": {"hasSources": "false"}}, {"flags": {"rawPayload": True}},
        ]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                VALIDATE(packet([{**original, **change}]))

    def test_duplicate_keys_bounds_and_input_reuse_still_refused(self):
        malformed = [
            b'{"schemaVersion":1,"schemaVersion":1,"overflow":false,"events":[]}',
            packet([{"sequence": 2, "stage": "inputConsumed", "reason": "none", "flags": {}}]),
            packet([{"sequence": 3, "stage": "streamOpened", "reason": "none", "flags": {}}]),
            b" " * 65537,
        ]
        for raw in malformed:
            with self.subTest(size=len(raw)), self.assertRaises(ValueError):
                VALIDATE(raw)


class RetainedBuildAdmission(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.environment = {"GIT_AUTHOR_NAME": "Admission control",
                            "GIT_AUTHOR_EMAIL": "control@example.invalid",
                            "GIT_COMMITTER_NAME": "Admission control",
                            "GIT_COMMITTER_EMAIL": "control@example.invalid"}
        self.git("init", "-q")
        for name, value in [(RUNNER, "original runner"), ("Source/app.swift", "original app")]:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(value)
        self.git("add", ".")
        self.git("commit", "-qm", "original native source")
        self.base = self.git("rev-parse", "HEAD")
        self.prior = {"checkout_sha": self.base, "reviewed_source_sha": "original",
                      "application_source_sha": "original", "application_trees": {"Source": "tree"},
                      "original_build_status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS",
                      "original_build_receipt_sha256": "unchanged original build receipt",
                      "qualified_sdk_route": {"sdk_source_sha": "qualified SDK", "admission_sha256": "admitted distribution"},
                      "generated_project_sha256": "project", "workspace_sha256": "workspace",
                      "execution_inputs": {RUNNER: {"sha256": "prior"}, "tools/guard.py": {"sha256": "retained"}},
                      "binaries": {"Maktabah.app/Maktabah.debug.dylib": "unchanged image"}}
        (self.root / RUNNER).write_text("reviewed collector")
        self.git("add", ".")
        self.git("commit", "-qm", "bounded collector correction")
        self.head = self.git("rev-parse", "HEAD")
        self.current = copy.deepcopy(self.prior)
        self.current["checkout_sha"] = self.head
        self.current["execution_inputs"][RUNNER] = {"sha256": "current"}
        self.proof = self.root / "build/prior-source.json"
        self.proof.parent.mkdir()
        self.proof.write_text(json.dumps(self.prior))
        self.env = {"OTZARIA_HANLIN_RETAINED_SOURCE": "build/prior-source.json",
                    "OTZARIA_HANLIN_RETAINED_SOURCE_SHA256": hashlib.sha256(self.proof.read_bytes()).hexdigest()}
        self.previous_root = BIND.__globals__["ROOT"]
        BIND.__globals__["ROOT"] = self.root

    def tearDown(self):
        BIND.__globals__["ROOT"] = self.previous_root
        self.temp.cleanup()

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, env={**os.environ, **self.environment},
                                       stderr=subprocess.PIPE, text=True).strip()

    def call(self, context=None):
        with patch.dict(os.environ, self.env):
            return BIND(context or self.current, {"checkout_sha": self.base})

    def test_real_git_ci_only_delta_preserves_original_build_identity(self):
        result = self.call()
        self.assertEqual(result["original_build_checkout_sha"], self.base)
        self.assertEqual(result["harness_only_delta"], [RUNNER])
        self.assertTrue(result["native_build_reused"])
        self.assertNotEqual(self.current["checkout_sha"], result["original_build_checkout_sha"])

    def test_real_git_product_delta_refused(self):
        (self.root / "Source/app.swift").write_text("changed app")
        self.git("add", ".")
        self.git("commit", "-qm", "unqualified app delta")
        self.current["checkout_sha"] = self.git("rev-parse", "HEAD")
        with self.assertRaisesRegex(ValueError, "non-harness"):
            self.call()

    def test_changed_debug_image_or_unrelated_execution_input_refused(self):
        for field in ["binaries", "execution_inputs"]:
            current = copy.deepcopy(self.current)
            name = "Maktabah.app/Maktabah.debug.dylib" if field == "binaries" else "tools/guard.py"
            current[field][name] = "tampered"
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.call(current)

    def test_retained_sdk_admission_and_build_receipt_must_be_identical(self):
        for field in ["qualified_sdk_route", "original_build_receipt_sha256"]:
            current = copy.deepcopy(self.current)
            current[field] = "another SDK admission or build receipt"
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "Retained native source or image differs"):
                self.call(current)

    def test_changed_proof_or_missing_explicit_binding_refused(self):
        self.proof.write_text(self.proof.read_text() + " ")
        with self.assertRaisesRegex(ValueError, "proof changed"):
            self.call()
        with patch.dict(os.environ, {"OTZARIA_HANLIN_RETAINED_SOURCE": "",
                                     "OTZARIA_HANLIN_RETAINED_SOURCE_SHA256": ""}):
            with self.assertRaisesRegex(ValueError, "explicit immutable"):
                BIND(self.current, {"checkout_sha": self.base})


class OriginalContinuationAdmission(unittest.TestCase):
    continuation = "HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities"
    key = "constructed-private-control-key-not-a-credential"

    def proof(self):
        nonce = str(uuid.uuid4()).upper()
        capability = "original.skill"
        reference = "".join(str(len(part.encode("utf-8"))) + ":" + part
                            for part in ["skill", "hanlin.skills", capability])
        return nonce, {
            "status": "NATIVE_ASSERTIONS_COMPLETED", "selector": self.continuation,
            "nonce": nonce, "model": MODULE["MODEL"], "conversationID": str(uuid.uuid4()),
            "sessionID": str(uuid.uuid4()), "runIDs": [str(uuid.uuid4()), str(uuid.uuid4())],
            "renderTarget": "swiftui", "openUIContainer": "hanlin-openui-swiftui-0",
            "followUpButtonLabel": "Continue " + nonce,
            "followUpQuestion": "Explicit original continuation " + nonce,
            "capabilityPickerIdentifier": "hanlin-capability-attach-" + reference,
            "capabilityID": capability, "attachmentID": str(uuid.uuid4()),
            "capabilityRevision": "a" * 64, "nativeFollowUpActivations": 1,
            "completedOriginalRuns": 2, "unsentDraftPreserved": True,
            "unsentCapabilityPreserved": True, "savedMessageCapabilityAttachmentsAbsent": True,
            "providerWireBodyInspected": False, "credentialTypedOrExported": False,
            "workspacePreserved": True,
        }

    def diagnostic(self):
        stages = ["configurationCompleted", "openIssued"]
        stages += ["streamOpening", "streamFinished", "sendSettled", "runCompletionObserved"] * 2
        return packet([{"sequence": index, "stage": stage, "reason": "none",
                        "flags": {"matchingSession": True, "completionSucceeded": True,
                                  "completionCancelled": False, "completionFailed": False}
                        if stage == "runCompletionObserved" else {}}
                       for index, stage in enumerate(stages, 2)])

    def test_explicit_original_continuation_option_is_admitted(self):
        self.assertEqual(MODULE["invocation_options"]([]),
                         {"key_from_stdin": False, "final_product_source": False})
        selected = MODULE["invocation_options"](["--continuation", "--final-product-source"])
        self.assertEqual(selected, {"key_from_stdin": False, "final_product_source": True,
                                    "continuation": True})
        for arguments in [["--continuation", "--continuation"], ["--selector", self.continuation]]:
            with self.subTest(arguments=arguments), self.assertRaises(ValueError):
                MODULE["invocation_options"](arguments)

    def test_original_continuation_diagnostic_uses_real_session_stages(self):
        source = (ROOT / "Maktabah-iOSUITests/HanlinConsumerAcceptanceTests.swift").read_text()
        body = source[source.index("    func testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities"):]
        stages = set(re.findall(r'stages\("([^\"]+)"\)', body))
        self.assertTrue(stages)
        self.assertFalse(stages - MODULE["CONNECTION_DIAGNOSTIC_STAGES"])
        self.assertIn("configurationCompleted", stages)
        self.assertNotIn("configureCompleted", stages)

    def test_private_input_remains_bound_to_one_explicit_native_selector(self):
        for continuation in [False, True]:
            live = MODULE["LiveAcceptance"](self.key, continuation=continuation)
            selected = self.continuation if continuation else MODULE["SELECTOR"]
            other = MODULE["SELECTOR"] if continuation else self.continuation
            live.validate_selection(False, None, [selected])
            for baseline, release, selections in [
                (True, None, [selected]), (False, {}, [selected]),
                (False, None, [other]), (False, None, [selected, other]), (False, None, []),
            ]:
                with self.subTest(continuation=continuation, selections=selections), self.assertRaises(ValueError):
                    live.validate_selection(baseline, release, selections)
        with self.assertRaises(ValueError):
            MODULE["LiveAcceptance"](self.key, continuation="1")

    def test_native_environment_contains_only_public_nonce_model_and_fixture_values(self):
        for continuation in [False, True]:
            live = MODULE["LiveAcceptance"](self.key, continuation=continuation)
            actual = live.native_test_environment("query", "42")
            expected = {"TEST_RUNNER_OTZARIA_HANLIN_LIVE_PROVIDER_CASE": "1",
                        "TEST_RUNNER_OTZARIA_HANLIN_LIVE_NONCE": live.nonce,
                        "TEST_RUNNER_OTZARIA_HANLIN_LIVE_MODEL": MODULE["MODEL"],
                        "TEST_RUNNER_OTZARIA_HANLIN_LIVE_QUERY": "query",
                        "TEST_RUNNER_OTZARIA_HANLIN_LIVE_SECTION": "42"}
            if continuation:
                expected["TEST_RUNNER_OTZARIA_HANLIN_LIVE_CONTINUATION_CASE"] = "1"
            self.assertEqual(actual, expected)
            self.assertNotIn(self.key, json.dumps(actual))

    def test_continuation_admits_exact_original_witness_shape(self):
        nonce, proof = self.proof()
        MODULE["validate_native_witness"](proof, nonce=nonce, continuation=True)
        for key in proof:
            changed = copy.deepcopy(proof)
            del changed[key]
            with self.subTest(missing=key), self.assertRaises(ValueError):
                MODULE["validate_native_witness"](changed, nonce=nonce, continuation=True)

    def test_continuation_rejects_crossed_identity_scope_and_false_completion(self):
        nonce, proof = self.proof()
        for key, value in [
            ("selector", MODULE["SELECTOR"]), ("nonce", str(uuid.uuid4())), ("model", "another-model"),
            ("nativeFollowUpActivations", True), ("nativeFollowUpActivations", 2),
            ("completedOriginalRuns", 1), ("runIDs", [proof["runIDs"][0]] * 2),
            ("runIDs", ["unknown", proof["runIDs"][1]]), ("sessionID", "unknown"),
            ("renderTarget", "html"), ("openUIContainer", "another-view"),
            ("followUpButtonLabel", "Continue another-run"),
            ("capabilityRevision", "not-an-original-revision"),
            ("capabilityPickerIdentifier", "unrelated-control"),
            ("unsentDraftPreserved", False), ("unsentCapabilityPreserved", False),
            ("savedMessageCapabilityAttachmentsAbsent", False), ("workspacePreserved", False),
            ("credentialTypedOrExported", True), ("providerWireBodyInspected", True),
        ]:
            changed = {**proof, key: value}
            with self.subTest(field=key, value=value), self.assertRaises(ValueError):
                MODULE["validate_native_witness"](changed, nonce=nonce, continuation=True)

    def test_legacy_witness_still_requires_real_consent_revoke_and_reader_receipt(self):
        nonce, continuation = self.proof()
        proof = {"status": "NATIVE_ASSERTIONS_COMPLETED", "nonce": nonce, "model": MODULE["MODEL"],
                 "nativeConsentGranted": True, "nativeConsentRevoked": True, "workspacePreserved": True,
                 "credentialTypedOrExported": False, "nativeReaderReceipt": {"original": "receipt"}}
        MODULE["validate_native_witness"](proof, nonce=nonce)
        for key in ["nativeConsentGranted", "nativeConsentRevoked", "nativeReaderReceipt"]:
            with self.subTest(field=key), self.assertRaises(ValueError):
                MODULE["validate_native_witness"]({**proof, key: False}, nonce=nonce)
        with self.assertRaises(ValueError):
            MODULE["validate_native_witness"](continuation, nonce=nonce)
        with self.assertRaises(ValueError):
            MODULE["validate_native_witness"](proof, nonce=nonce, continuation=True)

    def test_two_turn_journal_requires_each_actual_completion_and_no_failure(self):
        raw = self.diagnostic()
        MODULE["validate_continuation_diagnostic"](raw)
        for change in ["overflow", "missing-turn", "failed-completion", "invalidated-session"]:
            value = json.loads(raw)
            if change == "overflow":
                value["overflow"] = True
            elif change == "missing-turn":
                value["events"] = value["events"][:-4]
            elif change == "failed-completion":
                value["events"][-1]["flags"]["completionFailed"] = True
            else:
                value["events"].append({"sequence": len(value["events"]) + 1,
                                        "stage": "sessionInvalidated", "reason": "none", "flags": {}})
            with self.subTest(change=change), self.assertRaises(ValueError):
                MODULE["validate_continuation_diagnostic"](json.dumps(value).encode())

    def capture_fixture(self, *, legacy_filename=False):
        # Constructed files exercise only original collector wiring. The actual
        # Mac container/corpus authority is explicitly doubled, never certified.
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            owned, work = base / "owned", base / "work"
            documents = owned / "constructed-app-container" / "Documents"
            documents.mkdir(parents=True)
            work.mkdir()
            nonce, proof = self.proof()
            prefix = "otzaria-hanlin-live-" if legacy_filename else "otzaria-hanlin-live-continuation-"
            witness = documents / (prefix + nonce + ".json")
            witness.write_text(json.dumps(proof))
            diagnostic = documents / (MODULE["CONNECTION_DIAGNOSTIC_PREFIX"] + nonce + ".json")
            diagnostic.write_bytes(self.diagnostic())
            diagnostic.chmod(0o600)
            live = MODULE["LiveAcceptance"](self.key, continuation=True)
            live.udid, live.nonce = "constructed-device", nonce
            live.database_relative, live.database_sha256 = MODULE["FIXTURE_RELATIVE"], "b" * 64
            namespace = live.capture.__func__.__globals__
            with patch.dict(namespace, {"WORK": work}), \
                    patch.dict(namespace, {"owned_application_root": lambda udid: owned}), \
                    patch.dict(namespace, {"owned_fixture_database": lambda *args: (base / "fixture", base / "group")}):
                if legacy_filename:
                    with self.assertRaisesRegex(ValueError, "native live witness did not complete"):
                        live.capture(live.udid, "11")
                    self.assertIsNone(live.witness)
                    self.assertFalse((work / "native-witness.json").exists())
                else:
                    live.capture(live.udid, "11")
                    self.assertEqual(live.witness, proof)
                    self.assertEqual((work / "native-witness.json").read_bytes(), witness.read_bytes())
                    self.assertEqual((work / "connection-stages.json").read_bytes(), diagnostic.read_bytes())
                    self.assertEqual(live.connection_diagnostic_status, "OBSERVED")

    def test_capture_selects_original_continuation_receipt_and_two_turn_journal(self):
        self.capture_fixture()

    def test_capture_never_substitutes_the_legacy_witness_for_continuation(self):
        self.capture_fixture(legacy_filename=True)


if __name__ == "__main__":
    unittest.main()
