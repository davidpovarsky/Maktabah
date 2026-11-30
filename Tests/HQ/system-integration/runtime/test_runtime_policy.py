#!/usr/bin/env python3
"""Adversarial policy fixtures and real loopback HTTP controls, NOT native UI evidence."""
import copy
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import shutil
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
import uuid

import runtime_policy as policy
from foreign_host import Host, LANGUAGES, ThreadingHTTPServer

REPO = Path(__file__).resolve().parents[4]
REVISION = "1" * 40
DEVICE = "11111111-2222-4333-8444-555555555555"
UI_GUARD = runpy.run_path(str(REPO / "tools/verify_xcresult_zero_skips.py"))["verify"]
HOSTED_GUARD = runpy.run_path(str(REPO / "Scripts/CI/verify-hosted-native-xctest.py"))["verify"]


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def raw_result(selector, hosted=False):
    """Synthetic verifier input, kept only in this disposable control directory."""
    name, method = selector.split("/")
    target = "Maktabah-iOSNativeTests" if hosted else "Maktabah-iOSUITests"
    summary = {"result": "Passed", "totalTestCount": 1, "passedTests": 1, "failedTests": 0,
               "skippedTests": 0, "expectedFailures": 0, "testFailures": []}
    tree = {"devices": [{"deviceId": DEVICE, "osVersion": "27.0"}], "testNodes": [{
        "name": target, "nodeType": "Unit test bundle" if hosted else "UI test bundle", "children": [{
            "name": name, "nodeType": "Test Suite", "children": [{"name": method + "()",
                "nodeType": "Test Case", "nodeIdentifier": selector + "()", "result": "Passed"}]}]}]}
    module = target.replace("-", "_")
    log = f"Test Case '-[{module}.{name} {method}]' passed (1.0 seconds).\nExecuted 1 test, with 0 failures\n** TEST EXECUTE SUCCEEDED **\n"
    return summary, tree, log


class PhasePolicyControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="system-policy-control-")
        self.addCleanup(self.temporary.cleanup)
        self.repo = Path(self.temporary.name) / "source"
        self.build = Path(self.temporary.name) / "build"
        self.output = self.build / policy.OUTPUT
        inputs = set(policy.RUNTIME_SOURCES) | {policy.MANIFEST, policy.SELECTION}
        manifest = json.loads((REPO / policy.MANIFEST).read_bytes())
        legacy = None
        if manifest.get("releasePhase") == "R6":
            # Keep exercising the exact preceding contract after the product
            # adds R6; none of the original assertions/29 cases is replaced.
            raw = (Path(__file__).parent / "fixtures/r5-policy-source.json").read_bytes()
            self.assertEqual(hashlib.sha256(raw).hexdigest(),
                "420fb030cb620669b1ca1c6c87b30366b3e57ddbf2e194746edad8649de2fd7d")
            legacy = json.loads(raw)
            self.assertEqual(legacy["source"], "45622786c57526d9707d80385bcb8a325f70c369")
            manifest = legacy["manifest"]
        if manifest.get("engineSources"):
            inputs.add(manifest["engineSources"])
        inputs.update(item["catalog"] for item in policy.required_catalogs(REPO).values())
        for relative in inputs:
            path = self.repo / relative; path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / relative, path)
        if legacy is not None:
            write(self.repo / policy.MANIFEST, manifest)
            (self.repo / manifest["engineSources"]).write_text(legacy["engineSources"], encoding="utf-8")
        self.result = self.fixture()

    def retain(self, name, value):
        path = self.output / name
        if isinstance(value, bytes):
            path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(value)
        else:
            write(path, value)
        return policy.record(path, self.build)

    def replace_retained(self, record, value):
        path = self.build / record["path"]
        if isinstance(value, bytes): path.write_bytes(value)
        else: write(path, value)
        record.update(policy.record(path, self.build))

    def fixture(self):
        selection = policy.plan(self.repo)
        admission = {"sourceRevision": REVISION, "simulatorUDID": DEVICE,
            "originalBuildStatus": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "profile": "production",
            "runtimeSources": policy.source_bindings(self.repo), "builtProducts": {"policy-only": "not-a-product"},
            "installedProducts": {"policy-only": "not-a-product"}, "extensionTargets": selection["targets"],
            "corpus": {"databaseSHA256": policy.V40_SHA, "bytes": 4_355_063_808, "bookCount": 8259}}
        catalogs = {}
        for index, (name, contract) in enumerate(policy.required_catalogs(self.repo).items()):
            catalogs[name] = {"source": contract,
                "compiled": self.retain(f"catalog-{index}.plist", plistlib.dumps(contract["values"]))}
        language = {"identifier": "he", "locale": "he_IL", "direction": "rightToLeft",
                    "actualGlobalLanguages": ["he", "en"], "resourceEvidence": catalogs}
        result = {"version": 2, "status": "SYSTEM_SURFACES_EXECUTED_PASS", "sourceRevision": REVISION,
            "plan": selection, "simulatorUDID": DEVICE, "osVersion": "27.0",
            "nativeUIAcceptance": True, "fullReleaseAcceptance": False,
            "admission": self.retain("admission.json", admission), "language": self.retain("language.json", language),
            "originalLanguagePreferencesRestored": True, "originalInputs": [], "cases": [],
            "fixtureScope": "Synthetic adversarial verifier input only; NEVER an execution receipt"}
        sources = {}
        for backend in policy.BACKENDS:
            text = "שָׁלוֹם שָׁלוֹם — e\u0301"
            sources[backend] = {"backend": backend, "text": text, "projectedText": text,
                "sourceSHA256": hashlib.sha256(text.encode()).hexdigest(),
                "projectedSHA256": hashlib.sha256(text.encode()).hexdigest()}
            original = {"status": "ORIGINAL_OWNER_INPUT_EXPORTED", "sourceRevision": REVISION,
                "backend": backend, "profile": "production", "preferredLanguages": ["he"], "source": sources[backend]}
            summary, tree, log = raw_result(policy.NATIVE_CASE, hosted=True)
            result["originalInputs"].append({"backend": backend,
                "input": self.retain(backend + "/input.json", original),
                "hostedVerification": self.retain(backend + "/hosted.json",
                    HOSTED_GUARD(summary, tree, log, [policy.NATIVE_CASE], expected_device=DEVICE)),
                "hostedRaw": {"summary": self.retain(backend + "/summary.json", summary),
                    "tests": self.retain(backend + "/tests.json", tree),
                    "log": self.retain(backend + "/native.log", log.encode())}})
        for index, case in enumerate(selection["cases"]):
            summary, tree, log = raw_result(case["selector"])
            incoming = {"sourceRevision": REVISION, "simulatorUDID": DEVICE, "phase": selection["phase"],
                "source": sources[case["backend"]], "language": {"identifier": "he"}}
            process = {"version": 1, "actualApplicationPath": "/policy/CoreSimulator/Devices/" + DEVICE
                + "/data/Containers/Bundle/Application/policy/Maktabah.app", "error": None,
                "samples": [{"monotonicSeconds": 1, "processes": []}]}
            result["cases"].append({"id": case["id"], "status": "EXECUTED_PASS", "xcodebuildExit": 0,
                "runtimeInput": self.retain(f"case-{index}/input.json", incoming),
                "summary": self.retain(f"case-{index}/summary.json", summary),
                "tests": self.retain(f"case-{index}/tests.json", tree),
                "log": self.retain(f"case-{index}/native.log", log.encode()),
                "attachments": [self.retain(f"case-{index}/fixture.txt", b"POLICY FIXTURE ONLY")],
                "processObservation": self.retain(f"case-{index}/process.json", process)})
        return result

    def verify(self):
        write(self.output / "RESULT.json", self.result)
        return policy.verify_result(self.build, self.repo, REVISION, UI_GUARD, HOSTED_GUARD)

    def test_phase_selection_preserves_earlier_cases_and_all_engines(self):
        manifest = json.loads((self.repo / policy.MANIFEST).read_bytes())
        for phase, count in [("R2", 6), ("R3", 9), ("R4", 15), ("R5", 29)]:
            document = copy.deepcopy(manifest)
            document["targets"] = [r for r in document["targets"] if r["name"] in policy.PHASE_TARGETS[phase]]
            write(self.repo / policy.MANIFEST, document)
            actual = policy.plan(self.repo)
            self.assertEqual((actual["phase"], len(actual["cases"])), (phase, count))
            self.assertTrue(all(int(r["phase"][1:]) <= int(phase[1:]) for r in actual["cases"]))
            budget = policy.orchestration_budget(self.repo)
            expected = {"R2": 16_920, "R3": 20_880, "R4": 28_980, "R5": 47_640}
            self.assertEqual(budget["additionalSeconds"], expected[phase])
            self.assertEqual(budget["caseCount"], count)

    def test_main_only_remains_original_without_additional_evidence(self):
        (self.repo / policy.MANIFEST).unlink()
        self.assertIsNone(policy.plan(self.repo))
        self.assertEqual(policy.orchestration_budget(self.repo)["additionalSeconds"], 0)
        self.assertEqual(self.verify(), {"status": "NOT_APPLICABLE_MAIN_ONLY", "additional_ui_executed": 0})

    def test_optional_recording_cannot_be_required_from_main_evidence(self):
        case = self.result["cases"][0]
        video = self.retain("case-0/optional.mp4", b"POLICY FIXTURE, NOT A RECORDING")
        case["attachments"].append(video)
        with self.assertRaisesRegex(ValueError, "separate original captures"):
            self.verify()
        case["attachments"].remove(video)
        case["optionalRecordings"] = {"artifact": "runtime27-release-production-captures", "files": [video]}
        (self.build / video["path"]).unlink()
        self.assertEqual(self.verify()["status"], "SYSTEM_SURFACES_EXECUTED_PASS")

    def test_complete_synthetic_contract_only_qualifies_policy(self):
        self.assertEqual(self.verify()["additional_ui_executed"], 29)

    def test_missing_duplicate_or_later_phase_case_is_rejected(self):
        original = copy.deepcopy(self.result)
        for edit in [lambda r: r["cases"].pop(), lambda r: r["cases"].append(copy.deepcopy(r["cases"][0])),
                     lambda r: r["plan"].update(phase="R2"),
                     lambda r: r.update(failedCases=[{"status": "FAIL"}])]:
            with self.subTest(edit=edit):
                self.result = copy.deepcopy(original); edit(self.result)
                with self.assertRaises(ValueError): self.verify()

    def test_unavailable_backend_cannot_be_hidden_by_other_backends(self):
        self.result["originalInputs"].pop()
        with self.assertRaises(ValueError): self.verify()

    def test_wrong_source_product_or_corpus_is_rejected(self):
        record = self.result["admission"]
        original = json.loads(policy.read_record(self.build, record))
        changes = [("sourceRevision", "2" * 40), ("installedProducts", {}), ("profile", "miniTest10"),
                   ("runtimeSources", {}), ("corpus", {"databaseSHA256": policy.V40_SHA, "bookCount": 10}),
                   ("extensionTargets", ["MaktabahSystemIntents"])]
        for key, value in changes:
            with self.subTest(key=key):
                self.replace_retained(record, {**original, key: value})
                with self.assertRaises(ValueError): self.verify()

    def test_compiled_language_must_match_original_catalog_values(self):
        record = self.result["language"]
        original = json.loads(policy.read_record(self.build, record))
        for edit in [lambda v: v.update(actualGlobalLanguages=["en"]),
                     lambda v: v.update(direction="leftToRight"),
                     lambda v: v.update(resourceEvidence={})]:
            value = copy.deepcopy(original); edit(value); self.replace_retained(record, value)
            with self.assertRaises(ValueError): self.verify()
        self.replace_retained(record, original)
        name = next(iter(original["resourceEvidence"]))
        evidence = original["resourceEvidence"][name]["compiled"]
        wrong = plistlib.loads(policy.read_record(self.build, evidence))
        wrong[next(iter(wrong))] = "Wrong compiled translation"
        self.replace_retained(evidence, plistlib.dumps(wrong)); self.replace_retained(record, original)
        with self.assertRaises(ValueError): self.verify()

    def test_raw_ui_fail_skip_wrong_device_and_unit_bundle_rejected(self):
        case = self.result["cases"][0]
        for field, key, value in [("summary", "result", "Failed"), ("summary", "skippedTests", 1),
                                  ("tests", "devices", [{"deviceId": "other", "osVersion": "27.0"}]),
                                  ("tests", "testNodes", [{"name": "Maktabah-iOSNativeTests", "nodeType": "Unit test bundle"}])]:
            record = case[field]; original = policy.read_record(self.build, record)
            self.replace_retained(record, {**json.loads(original), key: value})
            with self.assertRaises(ValueError): self.verify()
            self.replace_retained(record, original)

    def test_hosted_log_or_ui_log_cannot_be_replaced_with_build_success(self):
        for record in [self.result["originalInputs"][0]["hostedRaw"]["log"], self.result["cases"][0]["log"]]:
            original = policy.read_record(self.build, record)
            self.replace_retained(record, b"** TEST BUILD SUCCEEDED **\n")
            with self.assertRaises(ValueError): self.verify()
            self.replace_retained(record, original)

    def test_missing_process_capture_or_unrestored_preferences_rejected(self):
        self.result["originalLanguagePreferencesRestored"] = False
        with self.assertRaises(ValueError): self.verify()
        self.result["originalLanguagePreferencesRestored"] = True
        del self.result["cases"][0]["processObservation"]
        with self.assertRaises(ValueError): self.verify()

    def test_source_byte_change_cannot_hide_behind_prepared_input(self):
        record = self.result["cases"][0]["runtimeInput"]
        value = json.loads(policy.read_record(self.build, record))
        value["source"]["text"] += " changed"
        self.replace_retained(record, value)
        with self.assertRaises(ValueError): self.verify()

    def test_record_path_escape_and_changed_bytes_rejected(self):
        record = self.result["cases"][0]["log"]
        for path in ["../outside", "/absolute", "a\\b"]:
            with self.subTest(path=path), self.assertRaises(ValueError):
                policy.read_record(self.build, {**record, "path": path})
        (self.build / record["path"]).write_bytes(b"changed")
        with self.assertRaises(ValueError): self.verify()


class ForeignDocumentControls(unittest.TestCase):
    def test_real_loopback_unicode_oversized_and_hebrew_document(self):
        server = ThreadingHTTPServer(("127.0.0.1", 0), Host); server.fixture_language = "he"
        thread = threading.Thread(target=server.serve_forever, daemon=True); thread.start()
        try:
            origin = "http://127.0.0.1:" + str(server.server_address[1])
            for kind in ["normal", "oversized"]:
                token = str(uuid.uuid4())
                with urllib.request.urlopen(origin + "/case/" + token + ".json?kind=" + kind, timeout=5) as response:
                    document = json.load(response)
                with urllib.request.urlopen(document["url"], timeout=5) as response:
                    page = response.read().decode()
                self.assertIn('lang="he" dir="rtl"', page)
                self.assertIn(LANGUAGES["he"]["select"], page)
                self.assertIn("e\u0301", document["note"])
                self.assertIn("👩🏽‍💻", document["note"])
                self.assertIn(token, document["note"])
                self.assertLess(len(document["note"].encode()), 256 * 1024)
                if kind == "oversized": self.assertGreater(len(document["note"].encode()), 65_536)
            with self.assertRaises(urllib.error.HTTPError):
                urllib.request.urlopen(origin + "/case/not-a-token", timeout=5)
        finally:
            server.shutdown(); server.server_close(); thread.join(timeout=5)


if __name__ == "__main__":
    unittest.main(verbosity=2)
