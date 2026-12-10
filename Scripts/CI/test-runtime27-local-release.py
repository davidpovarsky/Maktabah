#!/usr/bin/env python3
"""Local provenance controls with synthetic XCTest fixtures; never native acceptance."""
import ast
import copy
from datetime import datetime, timedelta, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import plistlib
import runpy
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr
from unittest.mock import patch
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts/CI"))
sys.path.insert(0, str(ROOT / "Tests/HQ/system-integration/runtime"))
gate = runpy.run_path(str(ROOT / "Scripts/CI/verify-runtime27-release-gate.py"))
runtime = runpy.run_path(str(ROOT / "Scripts/CI/runtime27.py"))
handoff = runpy.run_path(str(ROOT / "Scripts/CI/runtime27_release_handoff.py"))
system_fixture = runpy.run_path(str(ROOT / "Tests/HQ/system-integration/runtime/test_runtime_policy.py"))
hanlin_fixture = runpy.run_path(str(ROOT / "Tests/HQ/system-integration/runtime/test_hanlin_runtime.py"))
dependencies = runpy.run_path(str(ROOT / "Scripts/CI/test-runtime27-release-gate.py"))["dependency_fixture"]
SCOPE = "SYNTHETIC LOCAL PROVENANCE CONTROL; NEVER NATIVE/UI/SDK ACCEPTANCE"


def complete_synthetic_r6(control, revision, certificates):
    """Extend only disposable control inputs; no simulator, trust or model call."""
    rules = hanlin_fixture["evidence"]
    result, policy = control.result, system_fixture["policy"]
    if result["plan"]["phase"] != "R6":
        raise ValueError("This current-source control requires the full R6 plan")
    with patch.dict(hanlin_fixture["owner"].__globals__, {"REVISION": revision}):
        owner = hanlin_fixture["owner"](ROOT)
    device = owner["simulatorUDID"]
    transport = {
        "version": 1, "sourceRevision": revision, "simulatorUDID": device,
        "fixtureID": "00000000-0000-4000-8000-000000000006",
        "origin": "https://127.0.0.1:47123", "productTLSChanges": False,
        "privateKeysRetained": False, "fixtureScope": SCOPE,
        "freshOwner": control.retain("hanlin-https/owner.json", owner),
        "actualDevice": control.retain("hanlin-https/device.json", {"devices": {
            owner["runtimeIdentifier"]: [{"udid": device, "state": "Booted",
                "deviceTypeIdentifier": owner["deviceTypeIdentifier"],
                "name": owner["creation"]["command"][3]}]}}),
        "trustCommand": control.retain("hanlin-https/trust.json", {
            "status": "FINISHED", "exitCode": 0, "fixtureScope": SCOPE,
            "command": ["xcrun", "simctl", "keychain", device, "add-root-cert",
                        "SYNTHETIC-CONTROL-ONLY.pem"]}),
    }
    for key, public in (("ca", "ca"), ("serverCertificate", "server")):
        transport[key] = control.retain("hanlin-https/" + public + ".pem",
            Path(certificates["public"][public]["path"]).read_bytes())
    language = json.loads(policy.read_record(control.build, result["language"]))
    language["systemLabels"], language["r6SystemUI"] = {}, {}
    for index, (relative, keys) in enumerate(rules.SYSTEM_UI_CATALOGS.items()):
        values = {key: SCOPE + ":" + label for label, key in keys.items()}
        language["systemLabels"].update({label: values[key] for label, key in keys.items()})
        language["r6SystemUI"][relative] = control.retain(
            f"hanlin-system-ui/{index}.strings", plistlib.dumps(values))
    control.replace_retained(result["language"], language)
    result["hanlinTransport"] = control.retain("hanlin-https/transport.json", transport)
    result["hanlinFixtureCleaned"] = True
    required = {row["id"]: row for row in result["plan"]["cases"]}
    for index, case in enumerate(result["cases"]):
        row = required[case["id"]]
        if row["phase"] != "R6":
            continue
        incoming = json.loads(policy.read_record(control.build, case["runtimeInput"]))
        value = {key: transport[key] for key in
                 ("version", "fixtureID", "sourceRevision", "simulatorUDID", "origin")}
        value.update(caseID=row["id"], token="synthetic-case-" + str(index),
            sourceSHA256=incoming["source"]["sourceSHA256"],
            modelID="synthetic-control-model", question=SCOPE)
        incoming["hanlin"] = value
        control.replace_retained(case["runtimeInput"], incoming)
        name = row["selector"].removeprefix(rules.CASE_PREFIX)
        scenarios, events = ["stop"], []
        if "IncompleteLimitedAndExpired" in name:
            scenarios = ["eof", "length", "oversize", "stall"]
            events = [
                {"name": "before-deadline-expiration", "requestCount": 3,
                 "activeRequests": 0, "monotonicSeconds": 100.0},
                {"name": "after-deadline-expiration", "requestCount": 4,
                 "activeRequests": 0, "monotonicSeconds": 125.3, "callerElapsedSeconds": 25.2},
            ]
        elif "UnavailableAndDisabled" in name:
            scenarios = []
            events = [{"name": name} for name in
                      ("after-unavailable-invocation", "after-disabled-invocation")]
        elif "StopsTransport" in name:
            scenarios = ["stop", "stall"]
        elif "UserCancel" in name:
            scenarios = ["stall"]
        requests = []
        for ordinal, scenario in enumerate(scenarios):
            raw = hanlin_fixture["RealHTTPSPeerControls"].body(
                SimpleNamespace(case=value), text=incoming["source"]["text"])
            requests.append({
                "scenario": scenario,
                "status": ("CLIENT_DISCONNECTED" if scenario == "stall" else
                           "INTENTIONAL_EOF_WITHOUT_FINISH" if scenario == "eof" else "FINISH_SENT"),
                "retainedRequest": control.retain(f"case-{index}/request-{ordinal}.json", raw),
                "requestSHA256": hashlib.sha256(raw).hexdigest(),
                "sourceSHA256": value["sourceSHA256"],
                "questionSHA256": hashlib.sha256(value["question"].encode()).hexdigest(),
                "tlsVersion": "TLSv1.3", "startedMonotonic": ordinal + 1,
                "endedMonotonic": ordinal + 2,
            })
        if "IncompleteLimitedAndExpired" in name:
            requests[-1].update(startedMonotonic=101.0, endedMonotonic=125.1)
        if "StopsTransport" in name or "UserCancel" in name:
            events.append({"name": "before-native-cancel",
                           "monotonicSeconds": requests[-1]["endedMonotonic"] - 0.5})
        if "SnippetToggle" in name:
            events = [{"name": name, "requestCount": 1, "activeRequests": 0,
                       "monotonicSeconds": ordinal + 3}
                      for ordinal, name in enumerate(("before-snippet-toggle", "after-snippet-toggle"))]
        case["hanlinObservation"] = control.retain(f"case-{index}/hanlin-observation.json", {
            "fixtureID": value["fixtureID"], "token": value["token"], "caseID": row["id"],
            "activeRequests": 0, "refusals": [], "modelAttemptCount": len(requests),
            "requests": requests, "events": events, "fixtureScope": SCOPE})


class LocalCompleteReleaseControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Reuse the original TLS control's real disposable certificate helper.
        # Private keys stay outside all retained synthetic build artifacts.
        cls.certificates_temporary = tempfile.TemporaryDirectory(prefix="local-r6-control-certificates-")
        cls.addClassCleanup(cls.certificates_temporary.cleanup)
        directory = Path(cls.certificates_temporary.name)
        cls.certificates = hanlin_fixture["generate_certificates"](
            directory / "private", directory / "public")

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        # This fixture owns a real temporary Git checkout so the unchanged
        # successful_build_report verifier reads its actual HEAD. All products,
        # XCTest reports and signing below remain explicitly synthetic.
        subprocess.run(["git", "init", "--quiet", str(self.root)], check=True)
        subprocess.run(["git", "-c", "user.name=Runtime27 Control",
                        "-c", "user.email=runtime27-control@example.invalid",
                        "-c", "commit.gpgsign=false", "commit", "--quiet",
                        "--allow-empty", "-m", SCOPE], cwd=self.root, check=True)
        self.sha = subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=self.root, text=True).strip()
        self.manifest = json.loads((ROOT / "Scripts/CI/runtime27-release-manifest.json").read_text())
        self.save("Scripts/CI/runtime27-release-manifest.json", self.manifest)
        self.manifest_sha = gate["sha256"](self.root / "Scripts/CI/runtime27-release-manifest.json")
        self.dependencies = dependencies()
        self.trees = {name: name + "-fixture" for name in ("Source", "Vendor", "Maktabah.xcodeproj")}
        self.identity = {"kind": "LOCAL_MAC_EXECUTION", "checkout_sha": self.sha,
                         "runtime": {"identifier": "fixture-only.27.2"}, "trees": self.trees}
        self.context = {"schema": gate["LOCAL_CONTEXT_SCHEMA"], "status": "LOCAL_MAC_RELEASE_STARTED",
                        "execution_id": "00000000-0000-4000-8000-000000000001", "producer_pid": os.getpid(),
                        "started_at": (datetime.now(timezone.utc) - timedelta(seconds=30)).isoformat(),
                        "identity": copy.deepcopy(self.identity), "fixture_scope": SCOPE}
        self.save(gate["LOCAL_CONTEXT_PATH"], self.context)
        self.record = gate["local_record"](self.root, gate["LOCAL_CONTEXT_PATH"])
        self.patch_environment = patch.dict(os.environ, {
            gate["LOCAL_CONTEXT_ENV"]: str(self.root / gate["LOCAL_CONTEXT_PATH"]),
            gate["LOCAL_CONTEXT_DIGEST_ENV"]: self.record["sha256"]})
        self.patch_environment.start()
        self.addCleanup(self.patch_environment.stop)
        self.binaries = {configuration: self.products(configuration) for configuration in ("Debug", "Release")}
        self.write(gate["LOCAL_PRODUCT_ROOTS"][-1] + "/Oracle", SCOPE.encode())
        self.write("build/study-layout-source-oracle/fixture.json", b'{"synthetic":true}')
        self.save("Source/ChavrusaText/SystemIntegration/Targets/targets.json", {})
        self.build = {"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "checkout_sha": self.sha,
                      "scope": "SIMULATOR_BUILD_FOR_REAL_UI",
                      "prepared_native_host_source": {"fixture_scope": SCOPE},
                      "application_trees": self.trees, "actual_source_inputs_verified": 1,
                      "package_pins": self.dependencies["package_pins"],
                      "package_resolved_sha256": self.dependencies["package_resolved_sha256"],
                      "actual_package_checkouts": {name: {"head": sha, "status": "CLEAN"}
                                                   for name, sha in self.dependencies["package_pins"].items()},
                      "hanlin_gitlink": self.dependencies["hanlin_sdk_source"]["sha"],
                      "hanlin_sdk_source": self.dependencies["hanlin_sdk_source"]}
        self.save("build/hq-stage2/result.json", self.build)
        for name in ("hanlin-sdk-inputs.json", "hanlin-sdk-inputs-after.json"):
            self.save("build/hq-stage2/" + name, self.dependencies["hanlin_sdk_source"])
        self.save("build/artifacts/runtime27-hosted/RESULT.json", {
            "status": "ORIGINAL_HOSTED_MENUS_AND_SOURCE_INPUTS_PASS", "native_ui_acceptance": False,
            "full_release_acceptance": False, "context": {**self.identity,
                "local_execution_id": self.context["execution_id"], "local_context": self.record}})
        self.result = {"status": "EXECUTED_PASS", "full_release_acceptance": True, "scope": "full-release-ui",
                       "checkout_sha": self.sha, "release_manifest_sha256": self.manifest_sha,
                       "local_execution_context": self.record, "built_binary_sha256": self.binaries["Debug"],
                       "configurations": [], "fixture_scope": SCOPE}
        for config in self.manifest["configurations"]:
            self.configuration(config)
        self.save("build/artifacts/production-release-acceptance.json",
                  {"built_binary_sha256": self.binaries["Release"], "fixture_scope": SCOPE})
        self.save("build/artifacts/runtime27/result.json", self.result)
        control = system_fixture["PhasePolicyControls"]()
        control.repo, control.build = ROOT, self.root / "build"
        control.output = control.build / system_fixture["policy"].OUTPUT
        with patch.dict(control.fixture.__globals__, {"REVISION": self.sha}):
            control.result = control.fixture()
        complete_synthetic_r6(control, self.sha, self.certificates)
        self.save("build/artifacts/system-surfaces/RESULT.json", control.result)
        self.globals = gate["seal_local_release"].__globals__
        self.prepared_reports = []
        def dependency_boundary(prepared_report):
            # Keep the real successful-HQ predicate and require the complete
            # source-bound document to reach the existing dependency double.
            self.assertEqual(prepared_report, json.loads(
                (self.root / "build/hq-stage2/result.json").read_text()))
            self.prepared_reports.append(copy.deepcopy(prepared_report))
            return copy.deepcopy(self.dependencies)
        native_boundary = patch.dict(self.globals, {
            "local_identity": lambda *args: copy.deepcopy(self.identity),
            # The dedicated SharedSettings source/custody tests exercise its
            # real verifier. This existing synthetic 136+2/R6 fixture keeps its
            # explicit native boundary double; it grants no native acceptance.
            "local_module": lambda root, name: (
                {"verify_local_release_shared_settings": lambda root, context: {
                    "executed_total": 8, "source_sha": context["checkout_sha"],
                    "native_ui_acceptance": False, "signed_keychain_acceptance": False,
                    "fixture_scope": SCOPE}}
                if name == "runtime27-hosted-source-inputs.py" else
                runpy.run_path(str(ROOT / "Scripts/CI" / name))),
            "candidate_dependency_requirements": dependency_boundary,
            "verify_prepared_inputs": lambda path: {"status": "RELEASE_UI_INPUTS_PASS", "fixture_scope": SCOPE},
        })
        native_boundary.start()
        self.addCleanup(native_boundary.stop)
        original_run = subprocess.run
        def synthetic_codesign(command, **kwargs):
            if command[0] != "codesign":
                return original_run(command, **kwargs)
            self.assertEqual(command[:4], ["codesign", "--verify", "--deep", "--strict"])
            return subprocess.CompletedProcess(command, 0, b"", b"")
        signing_boundary = patch.object(subprocess, "run", side_effect=synthetic_codesign)
        signing_boundary.start()
        self.addCleanup(signing_boundary.stop)

    def write(self, name, data):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data if isinstance(data, bytes) else data.encode())
        return path

    def save(self, name, value):
        return self.write(name, json.dumps(value, indent=2) + "\n")

    def products(self, configuration):
        data = "DerivedData" if configuration == "Debug" else "ReleaseDerivedData"
        base = f"build/{data}/Build/Products/{configuration}-iphonesimulator/"
        names = [base + "Maktabah.app", base + "Maktabah-iOSUITests-Runner.app",
                 base + "Maktabah-iOSUITests-Runner.app/PlugIns/Maktabah-iOSUITests.xctest"]
        hashes = {}
        for index, name in enumerate(names):
            executable = "SyntheticExecutable" + str(index)
            self.write(name + "/Info.plist", plistlib.dumps({"CFBundleExecutable": executable}))
            path = self.write(name + "/" + executable, SCOPE + configuration + str(index))
            hashes[name] = gate["sha256"](path)
        self.write(f"build/{data}/Build/Products/Synthetic.xctestrun", plistlib.dumps({"scope": SCOPE}))
        return hashes

    def configuration(self, required):
        identity = required["id"]
        configuration = "Release" if required["data_profile"] == "production" else "Debug"
        data = "ReleaseDerivedData" if configuration == "Release" else "DerivedData"
        base = f"build/{data}/Build/Products/{configuration}-iphonesimulator/"
        ids = required["required_ui_cases"] + required.get("required_oracle_cases", [])
        prefix = "artifacts/runtime27/" + identity
        actual = {"id": identity, "status": "EXECUTED_PASS", "device_size": required["device_size"],
                  "configuration": configuration, "data_profile": required["data_profile"],
                  "device_udid": "synthetic-" + identity, "os_version": "27.2", "os_build": "fixture-only",
                  "locale": "he_IL", "orientations": ["portrait", "landscape"],
                  "app_binary_sha256": self.binaries[configuration][base + "Maktabah.app"],
                  "test_binary_sha256": self.binaries[configuration][base + "Maktabah-iOSUITests-Runner.app/PlugIns/Maktabah-iOSUITests.xctest"],
                  "summary_path": prefix + ".summary.json", "tests_path": prefix + ".tests.json",
                  "log_path": prefix + ".log", "data_evidence_path": prefix + ".data.json"}
        if "content_size" in required:
            actual["content_size"] = required["content_size"]
        summary = {"result": "Passed", "totalTestCount": len(ids), "passedTests": len(ids), "failedTests": 0,
                   "skippedTests": 0, "expectedFailures": 0, "testFailures": []}
        tree = {"devices": [{"deviceId": actual["device_udid"], "osVersion": "27.2"}],
                "testNodes": [{"nodeType": "UI test bundle", "name": "Maktabah-iOSUITests", "children": [
                    {"nodeType": "Test Suite", "name": case.split("/")[0], "children": [
                        {"nodeType": "Test Case", "name": case.split("/")[1] + "()",
                         "nodeIdentifier": case + "()", "result": "Passed"}]} for case in ids]}]}
        log = "\n".join("Test Case '-[" + case.replace("/", " ") + "]' passed (1 second)" for case in ids)
        self.save("build/" + actual["summary_path"], summary)
        self.save("build/" + actual["tests_path"], tree)
        self.write("build/" + actual["log_path"], log + f"\nExecuted {len(ids)} tests\n** TEST SUCCEEDED **\n")
        self.save("build/" + actual["data_evidence_path"], {
            "passed": True, "profileID": required["data_profile"], "shaMatched": True,
            "expectedSHA256": "f" * 64, "actualSHA256": "f" * 64, "quickCheck": "ok",
            "bookCount": 8259 if configuration == "Release" else 10,
            "extractedBytes": 4355063808 if configuration == "Release" else 100000, "fixture_scope": SCOPE})
        self.result["configurations"].append(actual)

    def seal(self):
        return gate["seal_local_release"](self.root)

    def check(self, *, expected=None, now=None):
        path = self.root / gate["LOCAL_PROVENANCE_PATH"]
        return gate["verify_local_release"](self.root, path, gate["sha256"](path), expected or self.sha, now=now)

    def alter(self, name, change):
        path = self.root / name
        document = json.loads(path.read_text())
        change(document)
        self.save(name, document)

    def test_complete_fixture_reaches_unchanged_136_plus_2_and_r5_guards(self):
        self.seal()
        checked = self.check()
        self.assertEqual(checked["required_ui_passed"], 136)
        self.assertEqual(checked["separate_oracle_executed"], 2)
        self.assertEqual(checked["system_surfaces"]["additional_ui_executed"], 52)
        self.assertEqual(checked["system_surfaces"]["phase"], "R6")
        self.assertEqual(checked["provenance_kind"], "LOCAL_MAC_COMPLETE_RELEASE")
        self.assertEqual(checked["shared_settings"]["executed_total"], 8)
        self.assertFalse(checked["shared_settings"]["signed_keychain_acceptance"])
        self.assertEqual(self.prepared_reports, [self.build, self.build])

    def test_successful_hq_contract_refuses_missing_or_foreign_fields(self):
        changes = ({"status": "FAILED"}, {"scope": "PREPARED_INPUTS_ONLY"},
                   {"checkout_sha": "f" * 40}, {"prepared_native_host_source": None})
        for change in changes:
            with self.subTest(change=change):
                document = copy.deepcopy(self.build)
                document.update(change)
                if change.get("prepared_native_host_source", False) is None:
                    document.pop("prepared_native_host_source")
                self.save("build/hq-stage2/result.json", document)
                try:
                    with self.assertRaisesRegex(RuntimeError, "same-SHA successful HQ"):
                        self.seal()
                    self.assertEqual(self.prepared_reports, [])
                finally:
                    self.save("build/hq-stage2/result.json", self.build)

    def test_successful_hq_report_refuses_aliased_input(self):
        source = self.root / "build/hq-stage2/result.json"
        target = self.write("outside-hq.json", source.read_bytes())
        source.unlink()
        source.symlink_to(target)
        with self.assertRaisesRegex(RuntimeError, "aliased original prepared input"):
            self.seal()
        self.assertEqual(self.prepared_reports, [])

    def test_partial_five_configuration_matrix_never_seals(self):
        self.alter("build/artifacts/runtime27/result.json", lambda d: d["configurations"].pop())
        with self.assertRaisesRegex(ValueError, "configuration"):
            self.seal()

    def test_skipped_original_case_never_seals(self):
        name = "build/" + self.result["configurations"][0]["summary_path"]
        self.alter(name, lambda d: d.update(skippedTests=1))
        with self.assertRaises(ValueError):
            self.seal()

    def test_missing_separate_oracle_never_seals(self):
        name = "build/" + self.result["configurations"][0]["tests_path"]
        self.alter(name, lambda d: d["testNodes"][0]["children"].pop())
        with self.assertRaises(ValueError):
            self.seal()

    def test_wrong_original_os_and_device_never_seals(self):
        name = "build/" + self.result["configurations"][0]["tests_path"]
        self.alter(name, lambda d: d["devices"][0].update(deviceId="foreign"))
        with self.assertRaisesRegex(ValueError, "device"):
            self.seal()

    def test_missing_current_system_surfaces_never_borrows_136_pass(self):
        (self.root / "build/artifacts/system-surfaces/RESULT.json").unlink()
        with self.assertRaises(FileNotFoundError):
            self.seal()

    def test_missing_one_r5_backend_case_never_seals(self):
        path = "build/artifacts/system-surfaces/RESULT.json"
        original = json.loads((self.root / path).read_bytes())
        for phase in ("R5", "R6"):
            with self.subTest(missing_phase=phase):
                missing = next(row["id"] for row in original["plan"]["cases"]
                               if row["phase"] == phase)
                value = copy.deepcopy(original)
                value["cases"] = [row for row in value["cases"] if row["id"] != missing]
                self.save(path, value)
                with self.assertRaisesRegex(ValueError, "system case"):
                    self.seal()

    def test_production_miniature_database_never_seals(self):
        name = "build/" + self.result["configurations"][-1]["data_evidence_path"]
        self.alter(name, lambda d: d.update(bookCount=10, extractedBytes=100000))
        with self.assertRaisesRegex(ValueError, "full real corpus"):
            self.seal()

    def test_actual_binary_differs_from_report_never_seals(self):
        name = gate["LOCAL_PRODUCT_ROOTS"][0] + "/SyntheticExecutable0"
        self.write(name, b"substituted physical bytes")
        with self.assertRaisesRegex(ValueError, "Actual Debug/Release binaries"):
            self.seal()

    def test_unknown_binary_configuration_never_seals(self):
        self.alter("build/artifacts/runtime27/result.json",
                   lambda d: d["configurations"][0].update(configuration="Foreign"))
        with self.assertRaisesRegex(ValueError, "binary kind"):
            self.seal()

    def test_sealed_binary_and_raw_artifact_tampering_refuse(self):
        for kind in ("binary", "raw"):
            with self.subTest(kind=kind):
                self.seal()
                name = (gate["LOCAL_PRODUCT_ROOTS"][0] + "/SyntheticExecutable0" if kind == "binary"
                        else "build/" + self.result["configurations"][0]["summary_path"])
                path = self.root / name
                before = path.read_bytes()
                path.write_bytes(before + b" ")
                with self.assertRaises(ValueError):
                    self.check()
                path.write_bytes(before)
                (self.root / gate["LOCAL_PROVENANCE_PATH"]).unlink()

    def test_context_substitution_and_foreign_source_refuse(self):
        self.seal()
        self.alter(gate["LOCAL_CONTEXT_PATH"], lambda d: d["identity"].update(checkout_sha="f" * 40))
        with self.assertRaisesRegex(ValueError, "context"):
            self.check()

    def test_exact_candidate_required_even_for_documentation_descendant(self):
        self.seal()
        with self.assertRaisesRegex(ValueError, "exactly the tested candidate"):
            self.check(expected="f" * 40)

    def test_stale_and_future_completed_receipts_refuse(self):
        self.seal()
        receipt = json.loads((self.root / gate["LOCAL_PROVENANCE_PATH"]).read_text())
        completed = datetime.fromisoformat(receipt["completed_at"])
        for now in (completed + timedelta(hours=25), completed - timedelta(seconds=1)):
            with self.subTest(now=now), self.assertRaisesRegex(ValueError, "Stale/future"):
                self.check(now=now)

    def test_previous_native_raw_results_cannot_be_relabelled(self):
        path = self.root / ("build/" + self.result["configurations"][0]["log_path"])
        old = (datetime.now(timezone.utc) - timedelta(hours=1)).timestamp()
        os.utime(path, (old, old))
        with self.assertRaisesRegex(ValueError, "pre-existing"):
            self.seal()

    def test_failed_or_interrupted_full_report_never_seals(self):
        self.alter("build/artifacts/runtime27/result.json", lambda d: d.update(interrupted=True))
        with self.assertRaisesRegex(ValueError, "did not finish"):
            self.seal()

    def test_hosted_predecessor_cannot_change_execution(self):
        self.alter("build/artifacts/runtime27-hosted/RESULT.json",
                   lambda d: d["context"].update(local_execution_id="foreign"))
        with self.assertRaisesRegex(ValueError, "hosted predecessor"):
            self.seal()

    def test_sdk_source_drift_still_refused_by_original_guard(self):
        self.alter("build/hq-stage2/hanlin-sdk-inputs-after.json", lambda d: d.update(sha="f" * 40))
        with self.assertRaisesRegex(ValueError, "SDK source proof"):
            self.seal()

    def test_dependency_lock_drift_still_refused(self):
        self.alter("build/hq-stage2/result.json", lambda d: d.update(package_resolved_sha256="changed"))
        with self.assertRaisesRegex(ValueError, "Package lock"):
            self.seal()

    def test_raw_evidence_alias_refused_even_with_matching_bytes(self):
        source = self.root / ("build/" + self.result["configurations"][0]["log_path"])
        target = self.write("outside-evidence.log", source.read_bytes())
        source.unlink()
        source.symlink_to(target)
        with self.assertRaises(ValueError):
            self.seal()

    def test_no_external_envelope_import_or_unpinned_digest(self):
        self.seal()
        path = self.root / gate["LOCAL_PROVENANCE_PATH"]
        for envelope, digest in ((path, None), (self.root / "other.json", gate["sha256"](path))):
            with self.subTest(envelope=str(envelope)), self.assertRaises(ValueError):
                gate["verify_local_release"](self.root, envelope, digest, self.sha)

    def test_original_prepared_source_auditor_failure_remains_blocking(self):
        self.seal()
        with patch.dict(self.globals, {"verify_prepared_inputs": lambda path: (_ for _ in ()).throw(
                ValueError("Original source input changed"))}), self.assertRaisesRegex(ValueError, "Original source"):
            self.check()

    def test_preserve_previous_sealed_execution(self):
        self.seal()
        with self.assertRaisesRegex(ValueError, "Preserve"):
            self.seal()


class DispatchAndLegacyControls(unittest.TestCase):
    def test_original_hq_command_is_unchanged_without_explicit_option(self):
        self.assertEqual(runtime["original_build_command"](),
            [sys.executable, "Scripts/CI/hq-stage2-focused-apple.py", "--build-for-testing",
             "--derived-data", "build/DerivedData", "--original-editor-routes"])

    def test_forward_engine_directory_only_to_original_authenticated_hq(self):
        command = runtime["original_build_command"](Path("/actual/engines"))
        self.assertEqual(command[:-2], runtime["original_build_command"]())
        self.assertEqual(command[-2:], ["--local-engine-artifacts", "/actual/engines"])

    def test_local_option_rejects_probe_ui_and_partial_release(self):
        for mode, stage in (("probe", ""), ("ui", ""), ("release", "build")):
            with self.subTest(mode=mode), patch.dict(os.environ, {"RUNTIME27_MODE": mode,
                    "RUNTIME27_RELEASE_STAGE": stage}), redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                runtime["runtime_arguments"](["--local-release"])

    def test_malformed_local_context_never_falls_back_to_github(self):
        function = handoff["context"]
        with patch.dict(os.environ, {"OTZARIA_LOCAL_RELEASE_CONTEXT": "broken"}), \
                patch.dict(function.__globals__, {"_manual_context": lambda root: self.fail("legacy fallback")}), \
                self.assertRaises((ValueError, OSError)):
            function(ROOT)

    def test_github_environment_is_not_accepted_as_local_identity(self):
        with patch.dict(os.environ, {"GITHUB_RUN_ID": "123"}), self.assertRaisesRegex(ValueError, "impersonate"):
            gate["local_identity"](ROOT, "a" * 40, "synthetic")

    def test_original_gate_and_manual_context_functions_remain_byte_identical(self):
        previous = "7da5e4492a20040156751837fe00cbbee428c37d"
        # cad204 introduced the authenticated prepared-report route after the
        # original controls. Pin only its two changed functions to that exact
        # accepted source; keep every other original body on its original pin.
        prepared_source = "cad204c273a0b52f948efac8ac9145da8308d830"
        selections = [
            ("Scripts/CI/verify-runtime27-release-gate.py",
             ["verify", "verify_artifact_evidence"], previous),
            ("Scripts/CI/verify-runtime27-release-gate.py",
             ["candidate_dependency_requirements", "verify_prepared_inputs"], prepared_source),
            ("Scripts/CI/runtime27_release_handoff.py",
             ["_manual_context", "validate_receipt", "fetch"], previous),
        ]
        for path, names, previous in selections:
            old = subprocess.check_output(["git", "show", previous + ":" + path], cwd=ROOT, text=True)
            new = (ROOT / path).read_text()
            for name in names:
                def function(source):
                    return next(ast.get_source_segment(source, node) for node in ast.parse(source).body
                                if isinstance(node, ast.FunctionDef) and node.name == name)
                self.assertEqual(function(old), function(new), path + ":" + name)

    def test_original_r5_budget_preserves_all_case_deadlines(self):
        policy, rules = system_fixture["policy"], hanlin_fixture["evidence"]
        plan = policy.plan(ROOT)
        self.assertEqual((plan["phase"], len(plan["cases"])), ("R6", 52))
        self.assertEqual(sum(row["phase"] == "R6" for row in plan["cases"]), 8)
        selection = json.loads((ROOT / policy.SELECTION).read_bytes())
        rules.validate_selection(selection)
        original_selection = json.loads(subprocess.check_output(["git", "show",
            "7da5e4492a20040156751837fe00cbbee428c37d:" + policy.SELECTION],
            cwd=ROOT))
        original_selectors = {row["selector"] for row in original_selection["cases"]}
        historical = [row for row in selection["cases"] if row["selector"] in original_selectors]
        # Only this historical comparison selects a subset. Admission and the
        # positive complete fixture always consume all 52 current invocations.
        self.assertEqual(historical, original_selection["cases"])
        self.assertEqual(sum(len(row["backends"]) for row in historical), 29)
        self.assertEqual(hashlib.sha256(json.dumps(historical, sort_keys=True,
            separators=(",", ":")).encode()).hexdigest(), rules.LEGACY_SELECTION_SHA256)
        budget = policy.orchestration_budget(ROOT)
        self.assertEqual((budget["caseCount"], budget["additionalSeconds"]), (52, 79_440))
        path = "Tests/HQ/system-integration/runtime/runtime_policy.py"
        original = subprocess.check_output(["git", "show",
            "7da5e4492a20040156751837fe00cbbee428c37d:" + path], cwd=ROOT, text=True)
        current = (ROOT / path).read_text()
        for name in ("ORIGINAL_UI_HOST_OVERHEAD_SECONDS", "ORIGINAL_UI_VERIFICATION_SECONDS",
                     "ORIGINAL_UI_ATTACHMENT_EXPORT_SECONDS", "HOSTED_INPUT_SECONDS",
                     "HOSTED_VERIFICATION_SECONDS", "SHARED_SETUP_CLEANUP_SECONDS"):
            def constant(source):
                return next(ast.dump(node.value) for node in ast.parse(source).body
                    if isinstance(node, ast.Assign) and any(
                        isinstance(target, ast.Name) and target.id == name for target in node.targets))
            self.assertEqual(constant(original), constant(current), name)
        source = (ROOT / "Scripts/CI/runtime27-release.py").read_text()
        self.assertIn('production_budget += additional["additionalSeconds"]', source)
        self.assertIn('"release-production-driver.log", production_budget,', source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
