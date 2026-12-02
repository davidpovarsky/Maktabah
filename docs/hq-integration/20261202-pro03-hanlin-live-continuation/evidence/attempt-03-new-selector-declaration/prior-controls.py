"""New continuation-mode policy controls; synthetic records are never native/provider evidence."""
import hashlib
import json
from pathlib import Path
import re
import runpy
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
MODULE = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-hanlin-live.py"))
DEFAULT = "HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderUsesCanonicalCoreAndRevokesReadConsent"
CONTINUATION = "HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities"
NONCE = "6A4139A1-3046-40A8-9D9B-FB79FCAFE302"
WORK_KEY, SECTION = "book:37", "12"
QUESTION = ('For continuation challenge ' + NONCE
            + ', resolve the current reference again: call otzaria_catalog_resolve_reference exactly once with '
            + '{"backend":"otzaria","section":"12","workRef":{"backend":"otzaria","workKey":"book:37"}}'
            + '. Use no other tools. After its actual successful result, reply with exactly '
            + 'OTZARIA_CONTINUATION_DONE_' + NONCE + ' as plain text and nothing else.')
KEY = "synthetic-control-credential-never-a-provider-key"


def diagnostic():
    # Explicit synthetic finite-journal policy input, not a claimed app observation.
    events = [{"stage": name, "reason": "none", "flags": {}}
              for name in ("inputConsumed", "configurationCompleted", "openIssued")]
    for _ in range(2):
        events.extend([
            {"stage": "streamOpening", "reason": "none", "flags": {}},
            {"stage": "runCompletionObserved", "reason": "none", "flags": {
                "matchingSession": True, "completionSucceeded": True,
                "completionCancelled": False, "completionFailed": False}},
            {"stage": "streamFinished", "reason": "none", "flags": {}},
            {"stage": "sendSettled", "reason": "none", "flags": {}},
        ])
    return {"schemaVersion": 1, "overflow": False,
            "events": [{"sequence": index, **event} for index, event in enumerate(events, 1)]}


def witness():
    # All IDs and capability values here are declared synthetic guard inputs.
    return {
        "status": "NATIVE_ASSERTIONS_COMPLETED", "selector": CONTINUATION,
        "nonce": NONCE, "model": "gemini-3.5-flash-lite",
        "conversationID": "5f37f1a7-7a4d-442f-99d5-ff421f573639",
        "sessionID": "af6d2938-d027-4091-9e14-27ca46c84e14",
        "runIDs": ["eb5c7805-8804-43cd-bc3b-15ea5ea22cdd", "fd5c6e02-b5b3-4e3a-a1cb-ad3fa5681b81"],
        "renderTarget": "swiftui", "openUIContainer": "hanlin-openui-swiftui-0",
        "followUpButtonLabel": "Continue " + NONCE, "followUpQuestion": QUESTION,
        "capabilityPickerIdentifier": "hanlin-capability-attach-5:skill13:hanlin.skills5:study",
        "capabilityID": "study", "attachmentID": "bb92aeaf-19e6-442d-9281-78187788f5ce",
        "capabilityRevision": "a" * 64, "nativeFollowUpActivations": 1, "completedOriginalRuns": 2,
        "unsentDraftPreserved": True, "unsentCapabilityPreserved": True,
        "savedMessageCapabilityAttachmentsAbsent": True, "providerWireBodyInspected": False,
        "credentialTypedOrExported": False, "workspacePreserved": True,
    }


def validate(proof=None, journal=None, **expected):
    return MODULE["validate_continuation_witness"](
        json.dumps(witness() if proof is None else proof).encode(),
        nonce=NONCE, work_key=expected.get("work_key", WORK_KEY), section=expected.get("section", SECTION),
        diagnostic=diagnostic() if journal is None else journal)


class ContinuationSourceContract(unittest.TestCase):
    def test_continuation_stage_literals_match_original_diagnostic_enum(self):
        source = (ROOT / "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift").read_text()
        enum = re.search(r"    enum Stage: String \{(.*?)\n    \}", source, re.S).group(1)
        allowed = {item.strip() for line in enum.splitlines() if line.strip().startswith("case ")
                   for item in line.strip()[5:].split(",")}
        ui = (ROOT / "Maktabah-iOSUITests/HanlinConsumerAcceptanceTests.swift").read_text()
        start = ui.index("    func " + CONTINUATION.split("/")[1] + "(")
        body = ui[start:ui.index("\n    }\n", start) + 7]
        requested = set(re.findall(r'stages\("([A-Za-z]+)"\)', body))
        self.assertTrue(requested)
        self.assertEqual(sorted(requested - allowed), [], "New native test requests an event the original producer cannot emit")
        self.assertIn(".record(.configurationCompleted", source)

    def test_existing_live_method_and_shared_saved_conversation_remain_exact(self):
        source = (ROOT / "Maktabah-iOSUITests/HanlinConsumerAcceptanceTests.swift").read_bytes()
        for start_text, expected in (
            ("    func " + DEFAULT.split("/")[1] + "(", "879cbc1cd500c0c3fd35c88a90a8fa80492c78ce47640dad10ce504570638af3"),
            ("    private func savedConversation(", "5ad884631fa5b475cd6752c71d2029711432b1adb6c2a3bf7b1dda27689169f8"),
        ):
            start = source.index(start_text.encode())
            body = source[start:source.index(b"\n    }\n", start) + 7]
            self.assertEqual(hashlib.sha256(body).hexdigest(), expected)


class ContinuationModeAdmission(unittest.TestCase):
    def test_explicit_final_source_required_before_any_dispatch(self):
        options = MODULE["invocation_options"]
        self.assertEqual(options([]), {"key_from_stdin": False, "final_product_source": False, "continuation_case": False})
        self.assertEqual(options(["--continuation-case", "--api-key-stdin", "--final-product-source"]),
                         {"key_from_stdin": True, "final_product_source": True, "continuation_case": True})
        for args in (["--continuation-case"], ["--continuation-case", "--api-key-stdin"],
                     ["--continuation-case", "--continuation-case", "--final-product-source"],
                     ["--final-product-source", "--selector=" + CONTINUATION]):
            with self.subTest(args=args), self.assertRaises(ValueError):
                options(args)
        with self.assertRaisesRegex(ValueError, "explicit final product source"):
            MODULE["main"](continuation_case=True)

    def test_modes_cannot_cross_select_or_import_baseline_release(self):
        for enabled, selected, other in ((False, DEFAULT, CONTINUATION), (True, CONTINUATION, DEFAULT)):
            live = MODULE["LiveAcceptance"](KEY, continuation_case=enabled)
            self.assertEqual(live.selector, selected)
            live.validate_selection(False, None, [selected])
            for baseline, release, selection in ((False, None, [other]), (False, None, [selected, other]),
                                                  (True, None, [selected]), (False, "release.json", [selected]),
                                                  (False, None, [])):
                with self.subTest(enabled=enabled, selection=selection), self.assertRaises(ValueError):
                    live.validate_selection(baseline, release, selection)
            with self.assertRaisesRegex(ValueError, "Unexpected second live stage"):
                live.stage("not-a-device", "not-a-container", "11", [other])
        for invalid in (1, "true", None):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                MODULE["live_selector"](invalid)

    def test_original_declaration_and_runtime_contract_select_exactly_one_case(self):
        prepare = MODULE["prepare_selection"]
        for enabled, selector in ((False, DEFAULT), (True, CONTINUATION)):
            with tempfile.TemporaryDirectory() as temporary, patch.dict(prepare.__globals__, {"WORK": Path(temporary)}):
                # Calls only the genuine original declaration and execution-group validators.
                # No matrix main, native process, provider or simulator is invoked.
                prepare(continuation_case=enabled)
                contract = json.loads((Path(temporary) / "selection.json").read_text())
                self.assertEqual(contract["execution_case_ids"], [selector])
                self.assertEqual(contract["cases"], [{"case_id": selector, "device": "ipad11"}])
                self.assertEqual(contract["required_nonzero_cases"], 1)
                self.assertTrue(contract["diagnostic_only"])


class ContinuationWitnessAdmission(unittest.TestCase):
    def test_two_runs_one_session_policy_input_and_independent_question(self):
        self.assertEqual(validate(), witness())
        self.assertEqual(MODULE["continuation_question"](NONCE, WORK_KEY, SECTION), QUESTION)
        for expected in ({"work_key": "book:38"}, {"section": "13"}):
            with self.subTest(expected=expected), self.assertRaisesRegex(ValueError, "original fixture"):
                validate(**expected)

    def test_wrong_case_nonce_model_render_and_question_refused(self):
        for field, value in (("selector", DEFAULT), ("nonce", NONCE.lower()), ("model", "other-model"),
                             ("renderTarget", "web"), ("openUIContainer", "hanlin-openui-swiftui-1"),
                             ("followUpButtonLabel", "Retry"), ("followUpQuestion", QUESTION + " Again.")):
            proof = witness(); proof[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate(proof)

    def test_distinct_canonical_run_and_session_ids_required(self):
        for field, value in (("runIDs", []), ("runIDs", witness()["runIDs"][:1]),
                             ("runIDs", [witness()["runIDs"][0], witness()["runIDs"][0].upper()]),
                             ("runIDs", [witness()["runIDs"][0], "invented"]),
                             ("sessionID", "invented"), ("conversationID", ""),
                             ("attachmentID", witness()["attachmentID"].replace("-", ""))):
            proof = witness(); proof[field] = value
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                validate(proof)

    def test_one_activation_two_runs_and_boolean_preservation_are_strict(self):
        for field in ("nativeFollowUpActivations", "completedOriginalRuns"):
            for value in (True, "2", 0, 3):
                proof = witness(); proof[field] = value
                with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                    validate(proof)
        for field in ("unsentDraftPreserved", "unsentCapabilityPreserved", "savedMessageCapabilityAttachmentsAbsent",
                      "workspacePreserved", "providerWireBodyInspected", "credentialTypedOrExported"):
            proof = witness(); proof[field] = not proof[field]
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate(proof)
            proof[field] = int(not proof[field])
            with self.subTest(field=field, nonboolean=True), self.assertRaises(ValueError):
                validate(proof)

    def test_original_capability_reference_revision_and_utf8_identity(self):
        for field, value in (("capabilityID", ""), ("capabilityPickerIdentifier", "hanlin-capability-attach-model-output"),
                             ("capabilityRevision", "A" * 64), ("capabilityRevision", "a" * 63)):
            proof = witness(); proof[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate(proof)
        proof = witness(); proof["capabilityID"] = "לימוד"
        proof["capabilityPickerIdentifier"] = "hanlin-capability-attach-5:skill13:hanlin.skills10:לימוד"
        self.assertEqual(validate(proof), proof)

    def test_missing_overflow_and_incomplete_completion_diagnostics_refused(self):
        for change in ("overflow", "streamOpening", "streamFinished", "sendSettled", "configurationCompleted", "runCompletionObserved"):
            journal = diagnostic()
            if change == "overflow":
                journal["overflow"] = True
            else:
                index = next(i for i, event in enumerate(journal["events"]) if event["stage"] == change)
                journal["events"].pop(index)
                for i, event in enumerate(journal["events"], 1):
                    event["sequence"] = i
            with self.subTest(change=change), self.assertRaises(ValueError):
                validate(journal=journal)
        with self.assertRaises(ValueError):
            MODULE["validate_continuation_witness"](json.dumps(witness()).encode(), nonce=NONCE,
                work_key=WORK_KEY, section=SECTION, diagnostic=None)

    def test_failed_cancelled_foreign_session_and_invalidation_refused(self):
        for field in ("matchingSession", "completionSucceeded", "completionCancelled", "completionFailed"):
            journal = diagnostic()
            event = next(event for event in journal["events"] if event["stage"] == "runCompletionObserved")
            event["flags"][field] = not event["flags"][field]
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate(journal=journal)
        for stage in ("streamFailed", "sessionInvalidated"):
            journal = diagnostic()
            journal["events"].append({"sequence": len(journal["events"]) + 1, "stage": stage, "reason": "none", "flags": {}})
            with self.subTest(stage=stage), self.assertRaises(ValueError):
                validate(journal=journal)

    def test_old_extra_missing_duplicate_and_oversized_witnesses_refused(self):
        for proof in ({"status": "NATIVE_ASSERTIONS_COMPLETED", "nativeConsentRevoked": True},
                      {**witness(), "inventedWireBody": True},
                      {key: value for key, value in witness().items() if key != "sessionID"}):
            with self.subTest(keys=sorted(proof)), self.assertRaises(ValueError):
                validate(proof)
        original = json.dumps(witness()).encode()
        for raw in (b'{"nonce":"duplicate",' + original[1:], b" " * (1024 * 1024 + 1),
                    original.replace(b'"nativeFollowUpActivations": 1', b'"nativeFollowUpActivations": NaN')):
            with self.subTest(size=len(raw)), self.assertRaises(ValueError):
                MODULE["validate_continuation_witness"](raw, nonce=NONCE, work_key=WORK_KEY,
                    section=SECTION, diagnostic=diagnostic())


class ContinuationCaptureBoundary(unittest.TestCase):
    def setUp(self):
        # Only OS container/database resolution is replaced by an explicitly
        # synthetic local directory. The changed capture/scan/admission code runs.
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.apps = self.root / "Applications"
        self.documents = self.apps / "00000000-0000-4000-8000-000000000001" / "Documents"
        self.documents.mkdir(parents=True)
        self.work = self.root / "work"; self.work.mkdir()
        self.live = MODULE["LiveAcceptance"](KEY, continuation_case=True)
        self.live.udid, self.live.nonce = "synthetic-owned-device", NONCE
        self.live.database_relative = MODULE["FIXTURE_RELATIVE"]
        self.live.database_sha256 = "b" * 64
        self.live.continuation_source = {"work_key": WORK_KEY, "section": SECTION}
        self.proof = self.documents / ("otzaria-hanlin-live-continuation-" + NONCE + ".json")
        self.journal = self.documents / (MODULE["CONNECTION_DIAGNOSTIC_PREFIX"] + NONCE + ".json")
        for path, value in ((self.proof, witness()), (self.journal, diagnostic())):
            path.write_text(json.dumps(value)); path.chmod(0o600)
        self.boundary = patch.dict(self.live.capture.__globals__, {
            "WORK": self.work,
            "owned_application_root": lambda udid: self.apps,
            "owned_fixture_database": lambda *args: (self.root / "synthetic.db", self.root / "synthetic-group"),
        })
        self.boundary.start()

    def tearDown(self):
        self.boundary.stop()
        self.temp.cleanup()

    def test_exact_new_witness_and_finite_journal_are_retained(self):
        self.live.capture(self.live.udid, "11")
        self.assertEqual(self.live.witness, witness())
        self.assertEqual((self.work / "native-witness.json").read_bytes(), self.proof.read_bytes())
        self.assertEqual((self.work / "connection-stages.json").read_bytes(), self.journal.read_bytes())

    def test_old_case_filename_cannot_satisfy_new_case(self):
        self.proof.rename(self.documents / ("otzaria-hanlin-live-" + NONCE + ".json"))
        with self.assertRaisesRegex(ValueError, "native live witness did not complete"):
            self.live.capture(self.live.udid, "11")

    def test_missing_journal_is_not_native_success(self):
        self.journal.unlink()
        with self.assertRaisesRegex(ValueError, "complete original connection diagnostic"):
            self.live.capture(self.live.udid, "11")

    def test_witness_permissions_are_enforced(self):
        self.proof.chmod(0o644)
        with self.assertRaisesRegex(ValueError, "owned continuation witness file"):
            self.live.capture(self.live.udid, "11")

    def test_redirected_parent_is_refused(self):
        moved = self.apps / "redirect-target"
        self.documents.rename(moved)
        self.documents.symlink_to(moved, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "owned continuation witness file"):
            self.live.capture(self.live.udid, "11")

    def test_credential_scan_precedes_witness_admission(self):
        self.proof.write_text(json.dumps({**witness(), "followUpQuestion": KEY}))
        with self.assertRaisesRegex(ValueError, "Credential detected"):
            self.live.capture(self.live.udid, "11")
        self.assertFalse((self.work / "native-witness.json").exists())


if __name__ == "__main__":
    unittest.main()
