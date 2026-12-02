#!/usr/bin/env python3
"""Portable controls with real files/Git and explicit GitHub/transport doubles.

These controls do not observe a hosted runner, execute Apple tools, or qualify
the original SDK or application. Their synthetic metadata is never a receipt.
"""
import copy
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest.mock import Mock, patch

import yaml

CI = Path(__file__).resolve().parent
ROOT = CI.parents[1]
sys.path.insert(0, str(CI))
BASE = "d2a67f49747e398d8ee3da8c71cd4508781c85a1"
ADMISSION = "Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json"
WORKFLOW = ".github/workflows/sefaria-embedded-validation.yml"
CONSUMER = "Scripts/CI/runtime27-debug-consumer.py"
JOB = "runtime27-debug-build"
JOB_NAME = "Original Debug App build only (no native acceptance)"


def module(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), CI / (name + ".py"))
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


retainer = module("retain-runtime27-release-evidence")
consumer = module("runtime27-debug-consumer")
prior = module("test-retain-runtime27-release-evidence")


class CurrentRunAPI(prior.FakeAPI):
    """Explicit current-run metadata double; no genuine hosted observation."""
    def request(self, endpoint, method="GET", payload=None):
        result = super().request(endpoint, method, payload)
        if "/actions/runs/" in endpoint and "/jobs?" not in endpoint:
            result.update(status="in_progress", conclusion=None)
        return result


class HostedIdentity(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="otz-debug-hosted-fixture-")
        self.root = Path(self.temporary.name).resolve()
        names = (retainer.SCRIPT, retainer.TRANSPORT, WORKFLOW, CONSUMER, ADMISSION,
                 "Scripts/CI/final-integration-source.inputs.json",
                 "Scripts/CI/select-runtime27-toolchain.py",
                 "Scripts/CI/restore-original-editor-hosted-distribution.py")
        for name in names:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((ROOT / name).read_bytes())
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        for args in (("config", "user.name", "Synthetic boundary fixture"),
                     ("config", "user.email", "fixture@example.invalid"),
                     ("add", "."), ("commit", "-qm", "Explicit synthetic GitHub boundary fixture")):
            subprocess.run(["git", "-C", str(self.root), *args], check=True)
        self.head = subprocess.check_output(["git", "-C", str(self.root), "rev-parse", "HEAD"]).decode().strip()
        self.env = {"GITHUB_ACTIONS": "true", "GITHUB_EVENT_NAME": "workflow_dispatch",
                    "GITHUB_REPOSITORY": retainer.REPOSITORY, "RUNNER_OS": "macOS", "RUNNER_ARCH": "ARM64",
                    "RUNNER_ENVIRONMENT": "github-hosted", "RUNNER_NAME": "Synthetic Actions worker",
                    "GITHUB_JOB": JOB, "GITHUB_RUN_ID": "77", "GITHUB_RUN_ATTEMPT": "1",
                    "GITHUB_REF": "refs/heads/fixture", "GITHUB_SHA": self.head, "GITHUB_WORKFLOW_SHA": self.head,
                    "GITHUB_WORKFLOW_REF": retainer.REPOSITORY + "/" + WORKFLOW + "@refs/heads/fixture",
                    "EXPECTED_CHECKOUT_SHA": self.head, "RUNTIME27_HANDOFF_TRANSPORT": "private-release-assets",
                    "ORIGINAL_EDITOR_HOSTED_ROUTES": "", "ORIGINAL_EDITOR_HOSTED_ADMISSION": ADMISSION}
        self.event = {"inputs": {"runtime27_mode": "debug-build", "hq_stage2_expected_sha": self.head,
                                 "runner_route": "standard", "validation_runner": "xcode-27",
                                 "run_simulator_tests": "false", "run_production_release": "false",
                                 "ui_sdk_check_only": "false", "books_updates_check_only": "false",
                                 "hq_stage2_focused": "false", "source_ref": "", "study_source_asset": "",
                                 "ui_diagnostic_cases": ""}}
        self.job = {"id": 201, "name": JOB_NAME, "run_id": 77, "run_attempt": 1, "head_sha": self.head,
                    "runner_id": 3, "runner_name": self.env["RUNNER_NAME"], "runner_group_id": 0,
                    "runner_group_name": "GitHub Actions", "labels": ["xcode-27"],
                    "status": "in_progress", "conclusion": None}
        self.api = CurrentRunAPI({"source_sha": self.head, "run_id": 77, "run_attempt": 1,
                                  "workflow_path": WORKFLOW, "event": "workflow_dispatch",
                                  "head_branch": "fixture"}, self.job)
        self.run = self.api.request("repos/" + retainer.REPOSITORY + "/actions/runs/77")
        self.transport = retainer.load_transport(self.root)

    def tearDown(self):
        self.temporary.cleanup()

    def identity(self, **changes):
        args = dict(root=self.root, environment=self.env, run=self.run, jobs=[self.job], event=self.event)
        args.update(changes)
        return retainer.identity(**args)

    def test_explicit_debug_identity_binds_real_fixture_head(self):
        context = self.identity()
        self.assertEqual(context["source_sha"], self.head)
        self.assertEqual(context["stage"], "debug-build")
        self.assertEqual(context["execution_origin"], "AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD")
        self.assertEqual(context["job_id"], 201)
        self.assertEqual(context["runner_name"], self.env["RUNNER_NAME"])
        self.assertEqual(context["execution_inputs"][retainer.TRANSPORT]["sha256"], retainer.TRANSPORT_SHA256)

    def test_source_workflow_attempt_and_repository_changes_are_refused(self):
        for key, value in (("GITHUB_SHA", "a" * 40), ("GITHUB_WORKFLOW_SHA", "b" * 40),
                           ("EXPECTED_CHECKOUT_SHA", "c" * 40), ("GITHUB_RUN_ATTEMPT", "2"),
                           ("GITHUB_RUN_ID", "88"), ("GITHUB_EVENT_NAME", "push"),
                           ("GITHUB_REPOSITORY", "foreign/repository"), ("GITHUB_WORKFLOW_REF", "foreign"),
                           ("GITHUB_JOB", "runtime27-release-native"), ("GITHUB_REF", "refs/tags/fixture")):
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.identity(environment={**self.env, key: value})
        for key, value in (("head_sha", "a" * 40), ("run_attempt", 2), ("id", 88),
                           ("path", "foreign.yml"), ("event", "push"), ("head_branch", "foreign"),
                           ("status", "completed"), ("conclusion", "failure"),
                           ("repository", {"full_name": "foreign/repository"}),
                           ("head_repository", {"full_name": "foreign/repository"})):
            with self.subTest(run=key), self.assertRaises(RuntimeError):
                self.identity(run={**self.run, key: value})

    def test_runner_identity_cannot_be_local_larger_or_ambiguous(self):
        for key, value in (("RUNNER_ENVIRONMENT", "self-hosted"), ("RUNNER_NAME", "different"),
                           ("RUNNER_OS", "Linux"), ("RUNNER_ARCH", "X64"), ("GITHUB_ACTIONS", "false")):
            with self.subTest(env=key), self.assertRaises(RuntimeError):
                self.identity(environment={**self.env, key: value})
        for key, value in (("id", True), ("runner_id", 0), ("runner_group_id", 1),
                           ("runner_group_name", "Default"), ("runner_name", "different"),
                           ("labels", ["xcode-27", "self-hosted"]), ("labels", ["macos-26"]),
                           ("run_id", 88), ("run_attempt", 2), ("head_sha", "a" * 40),
                           ("status", "completed"), ("conclusion", "success")):
            with self.subTest(job=key), self.assertRaises(RuntimeError):
                self.identity(jobs=[{**self.job, key: value}])
        for jobs in ([], [self.job, {**self.job, "id": 202}]):
            with self.subTest(jobs=len(jobs)), self.assertRaises(RuntimeError):
                self.identity(jobs=jobs)

    def test_release_routes_and_sentinel_selection_are_not_silently_removed(self):
        for key, value in (("ORIGINAL_EDITOR_HOSTED_ROUTES", "all-three.json"),
                           ("ORIGINAL_EDITOR_HOSTED_ADMISSION", "Release.json"),
                           ("OTZARIA_DEBUG_MIRROR_TRANSPORT", "sentinel-fresh-get-v1"),
                           ("OTZARIA_DEBUG_MIRROR_TRANSPORT", ""),
                           ("CONFIGURATION", "Release"), ("PLATFORM_NAME", "iphoneos"),
                           ("FAITHFUL_RUNTIME27_RELEASE_MANIFEST", "release.json"),
                           ("RUNTIME27_HANDOFF_TRANSPORT", "public")):
            changed = {**self.env, key: value}
            with self.subTest(key=key, value=value), self.assertRaises(RuntimeError):
                self.identity(environment=changed)
            self.assertEqual(changed[key], value)

    def test_other_acceptance_modes_and_unreviewed_runner_inputs_are_refused(self):
        for key, value in (("run_simulator_tests", "true"), ("run_production_release", "true"),
                           ("hq_stage2_focused", "true"), ("books_updates_check_only", "true"),
                           ("ui_sdk_check_only", "true"), ("source_ref", "a" * 40),
                           ("study_source_asset", "{}"), ("ui_diagnostic_cases", "Suite/testMethod"),
                           ("runner_route", "study-release"), ("validation_runner", "macos-26"),
                           ("hq_stage2_expected_sha", "a" * 40)):
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.identity(event={"inputs": {**self.event["inputs"], key: value}})

    def test_physical_execution_input_edit_is_refused(self):
        path = self.root / CONSUMER
        path.write_bytes(path.read_bytes() + b"\n# changed fixture\n")
        with self.assertRaises(RuntimeError):
            self.identity()

    def files(self):
        paths = {"build/artifacts/runtime27-debug-consumer/build/RESULT.json": b'{"status":"FAIL"}\n',
                 "build/original-editor-hosted-metadata/debug-simulator/current-private-mirror.json": b"{}\n",
                 "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app/Maktabah": b"synthetic binary",
                 "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app/Runner": b"synthetic runner",
                 "build/DerivedData/Build/Products/Maktabah-iOS_iphonesimulator27.0-arm64.xctestrun": b"synthetic plist",
                 "build/DerivedData/ModuleCache.noindex/excluded": b"cache",
                 "build/original-editor-hosted-debug-job-38d21777/assets/framework_archive.zip": b"excluded SDK"}
        for name, raw in paths.items():
            p = self.root / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(raw)
        app = self.root / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
        (app / "Maktabah").chmod(0o755)
        (app / "OwnedLink").symlink_to("Maktabah")
        return paths

    def test_debug_retention_adds_metadata_and_exact_products_only(self):
        self.files()
        old = retainer.inventory(self.root, self.transport)
        new = retainer.inventory(self.root, self.transport, debug_build=True)
        self.assertNotIn("build/original-editor-hosted-metadata", old)
        self.assertFalse(any("DerivedData" in name for name in old))
        self.assertIn("build/original-editor-hosted-metadata/debug-simulator/current-private-mirror.json", new)
        executable = "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app/Maktabah"
        self.assertEqual(new[executable]["mode"], 0o755)
        self.assertEqual(new[executable.rsplit("/", 1)[0] + "/OwnedLink"]["kind"], "symlink")
        self.assertFalse(any("ModuleCache" in name or "/assets/" in name for name in new))
        self.assertEqual({name: new[name] for name in old}, old)

    def test_debug_inventory_rejects_credential_and_escaping_product_links(self):
        self.files()
        app = self.root / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
        secret = app / "AuthKey_fixture.p8"
        secret.write_text("synthetic forbidden filename, not credentials")
        with self.assertRaises(RuntimeError):
            retainer.inventory(self.root, self.transport, debug_build=True)
        secret.unlink()
        (app / "escape").symlink_to(self.root / "AGENTS.md")
        with self.assertRaises((RuntimeError, FileNotFoundError)):
            retainer.inventory(self.root, self.transport, debug_build=True)

    def test_failed_original_result_is_privately_retained_without_acceptance(self):
        paths = self.files()
        with patch.object(retainer.shutil, "disk_usage", return_value=Mock(free=40 * 1024**3)):
            receipt, folder = retainer.retain(self.root, self.env, self.api, self.event, self.transport)
        self.assertEqual(receipt["stage"], "debug-build")
        self.assertFalse(receipt["native_acceptance_inferred"])
        self.assertFalse(receipt["full_release_acceptance_inferred"])
        self.assertFalse(receipt["testflight_acceptance_inferred"])
        self.assertTrue(folder.name.startswith("otzaria-runtime27-debug-build-"))
        self.assertTrue((folder / "CAPACITY.json").is_file())
        retained = b"".join(self.api.payloads[p["asset"]["id"]] for p in receipt["parts"])
        with tarfile.open(fileobj=io.BytesIO(retained), mode="r:gz") as archive:
            name = "build/artifacts/runtime27-debug-consumer/build/RESULT.json"
            self.assertEqual(archive.extractfile(name).read(), paths[name])
            executable = "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app/Maktabah"
            self.assertEqual(archive.getmember(executable).mode, 0o755)
            self.assertTrue(archive.getmember(executable.rsplit("/", 1)[0] + "/OwnedLink").issym())

    def test_retention_space_is_separate_and_refuses_before_upload(self):
        self.files()
        with patch.object(retainer.shutil, "disk_usage", return_value=Mock(free=1)), self.assertRaises(RuntimeError):
            retainer.retain(self.root, self.env, self.api, self.event, self.transport)
        self.assertIsNone(self.api.release)

    def test_consumer_reobserves_original_paginated_identity_and_retains_refusal(self):
        event = self.root / "fixture-event.json"
        event.write_text(json.dumps(self.event))
        evidence = self.root / "build/artifacts/fixture"
        evidence.mkdir(parents=True)
        api = self.api
        actual_load = retainer.load_transport

        def transport(root):
            original = actual_load(root)
            original.GitHub = lambda: api  # Explicit metadata double; never an authenticated observation.
            return original

        functions = {**retainer.__dict__, "load_transport": transport}
        with patch.dict(os.environ, {**self.env, "GITHUB_EVENT_PATH": str(event), "GH_TOKEN": "synthetic-fixture"}, clear=True), \
                patch.object(consumer.sys, "platform", "darwin"), patch.object(consumer, "module", return_value=functions):
            before = consumer.authenticated_hosted(self.root, ADMISSION, evidence, "before")
            self.assertEqual(before["job_id"], 201)
            api.job = {**self.job, "head_sha": "a" * 40}
            with self.assertRaises(RuntimeError):
                consumer.authenticated_hosted(self.root, ADMISSION, evidence, "after")
        self.assertEqual(api.job_reads, 2)
        rejected = json.loads((evidence / "hosted-identity-after.json").read_bytes())
        self.assertEqual(rejected["status"], "OBSERVED_IDENTITY_UNVERIFIED")
        self.assertEqual(rejected["observed_jobs"][0]["head_sha"], "a" * 40)
        self.assertNotIn("context", rejected)

    def test_product_claim_must_match_original_source_and_fresh_fingerprint(self):
        self.files()
        context = self.identity()
        path = self.root / "build/artifacts/runtime27-debug-consumer/build/RESULT.json"
        fingerprint = {"fixture": "explicit original-function double, not a native product"}
        report = {"status": "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS", "operation": "build",
                  "native_cases_executed": 0, "context_before": {"github_actions": context},
                  "context_after": {"github_actions": context}, "products_after": fingerprint}
        path.write_text(json.dumps(report))
        entries = retainer.inventory(self.root, self.transport, debug_build=True)
        with patch.object(retainer.runpy, "run_path", return_value={"product_fingerprint": lambda root: fingerprint}):
            proof = retainer.debug_product_binding(self.root, entries, context)
        self.assertEqual(proof["status"], "MATCHED_ORIGINAL_BUILD_PRODUCT_FINGERPRINT")
        self.assertFalse(proof["successful_product_usability_inferred"])
        with patch.object(retainer.runpy, "run_path", return_value={"product_fingerprint": lambda root: {"changed": True}}):
            proof = retainer.debug_product_binding(self.root, entries, context)
        self.assertEqual(proof["status"], "ORIGINAL_BUILD_PRODUCT_FINGERPRINT_UNVERIFIED")
        self.assertFalse(proof["successful_product_usability_inferred"])


class ConsumerBoundaries(unittest.TestCase):
    def test_explicit_build_flag_only_for_build(self):
        args = consumer.arguments(["build", "--debug-admission", ADMISSION, "--github-hosted-build"])
        self.assertTrue(args.github_hosted_build)
        with self.assertRaises(RuntimeError):
            consumer.arguments(["hosted", "--debug-admission", ADMISSION, "--github-hosted-build"])
        for flag in ("--compiler-capacity-plans", "--prepared-inputs-manifest"):
            with self.subTest(flag=flag), self.assertRaises(RuntimeError):
                consumer.arguments(["build", "--debug-admission", ADMISSION, "--github-hosted-build", flag, "borrowed"])

    def test_local_build_defaults_remain_unselected(self):
        args = consumer.arguments(["build", "--debug-admission", ADMISSION])
        self.assertFalse(args.github_hosted_build)

    def test_capacity_uses_actual_free_bytes_and_unchanged_twenty_gib_forecast(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            evidence = root / "build/artifacts/fixture"
            evidence.mkdir(parents=True)
            with patch.object(consumer.shutil, "disk_usage", return_value=Mock(free=40 * 1024**3)):
                plan = consumer.hosted_capacity(root, evidence, {"source_sha": "a" * 40})
            actual = json.loads((root / plan / "0001.json").read_bytes())
            self.assertEqual(actual["compiler_remaining_bytes"], 20 * 1024**3)
            self.assertEqual(actual["margin_bytes"], 10 * 1024**3)
            self.assertEqual(actual["other_phases"], [])
            self.assertEqual(actual["checkout_sha"], "a" * 40)

    def test_nominal_fourteen_gib_is_refused_and_real_observation_retained(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            evidence = root / "build/artifacts/fixture"
            evidence.mkdir(parents=True)
            with patch.object(consumer.shutil, "disk_usage", return_value=Mock(free=14 * 1024**3)):
                with self.assertRaises(RuntimeError):
                    consumer.hosted_capacity(root, evidence, {"source_sha": "a" * 40})
            observed = json.loads((evidence / "hosted-initial-capacity.json").read_bytes())
            self.assertEqual(observed["free_bytes"], 14 * 1024**3)
            self.assertEqual(observed["required_bytes"], 30 * 1024**3)
            self.assertEqual(observed["status"], "REFUSED_INSUFFICIENT_CAPACITY")

    def hosted_execution(self, *, failed_restore=False, changed_identity=False):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            output = root / "build/artifacts/fixture"
            output.mkdir(parents=True)
            instance = consumer.Consumer.__new__(consumer.Consumer)
            instance.args = consumer.arguments(["build", "--debug-admission", ADMISSION, "--github-hosted-build"])
            instance.output, instance.report, instance.write = output, {}, Mock()
            commands = []

            def run(command, label, timeout):
                commands.append((command, label, timeout))
                if failed_restore and label == "original-sdk-restore":
                    raise RuntimeError("Explicit original restorer failure double")

            instance.run = run
            identity = {"source_sha": "a" * 40, "execution_origin": "AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD"}
            fresh = {**identity, "source_sha": "b" * 40} if changed_identity else identity
            context = {"checkout_sha": "a" * 40, "source": {"application_source_sha": "c" * 40}}
            verify = Mock(return_value=(None, None, {"scope": "explicit verifier double"}))
            with patch.object(consumer, "ROOT", root), \
                    patch.object(consumer, "authenticated_hosted", side_effect=[identity, fresh]), \
                    patch.object(consumer, "hosted_capacity", return_value="build/artifacts/fixture/compiler-capacity"), \
                    patch.object(consumer, "debug_context", side_effect=lambda *a, **k: copy.deepcopy(context)), \
                    patch.object(consumer, "verify_debug_sdk", verify), \
                    patch.object(consumer, "product_fingerprint", return_value={"explicit_fixture": True}):
                if failed_restore or changed_identity:
                    with self.assertRaises(RuntimeError):
                        instance.execute()
                else:
                    instance.execute()
            return commands, instance.report, verify

    def test_hosted_build_preserves_original_restorer_and_7200_second_child(self):
        commands, report, verify = self.hosted_execution()
        self.assertEqual([row[1:] for row in commands], [("original-sdk-restore", 1800), ("original-app-build", 7200)])
        build = commands[1][0]
        self.assertIn("Scripts/CI/hq-stage2-focused-apple.py", build)
        self.assertIn("--original-editor-admission", build)
        self.assertNotIn("--original-editor-routes", build)
        self.assertEqual(build[build.index("--simulator-data-profile") + 1], "miniTest10")
        self.assertEqual(report["status"], "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS")
        self.assertEqual(verify.call_args.kwargs["context"]["execution_origin"], "AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD")

    def test_failed_original_restorer_never_starts_compiler(self):
        commands, report, verify = self.hosted_execution(failed_restore=True)
        self.assertEqual(len(commands), 1)
        verify.assert_not_called()
        self.assertNotEqual(report.get("status"), "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS")

    def test_changed_fresh_identity_never_grants_build_pass(self):
        commands, report, verify = self.hosted_execution(changed_identity=True)
        self.assertEqual(len(commands), 2)
        verify.assert_not_called()
        self.assertNotEqual(report.get("status"), "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS")


class WorkflowBoundary(unittest.TestCase):
    def workflow(self):
        return yaml.load((ROOT / WORKFLOW).read_text(), Loader=yaml.BaseLoader)

    def test_new_job_is_explicit_isolated_and_has_private_failure_retention(self):
        value = self.workflow()
        job = value["jobs"][JOB]
        self.assertIn("inputs.runtime27_mode == 'debug-build'", job["if"])
        self.assertEqual(job["runs-on"], "xcode-27")
        self.assertEqual(job["env"]["ORIGINAL_EDITOR_HOSTED_ROUTES"], "")
        self.assertEqual(job["env"]["ORIGINAL_EDITOR_HOSTED_ADMISSION"], ADMISSION)
        self.assertEqual(job["permissions"], {"actions": "read", "contents": "write"})
        retain = [step for step in job["steps"] if "retain-runtime27-release-evidence.py" in step.get("run", "")]
        self.assertEqual(len(retain), 1)
        self.assertIn("always()", retain[0]["if"])
        self.assertEqual(retain[0]["timeout-minutes"], "30")
        self.assertFalse(any("upload-artifact" in step.get("uses", "") for step in job["steps"]))

    def test_original_parsed_defaults_and_old_jobs_are_unchanged(self):
        current = self.workflow()
        raw = subprocess.check_output(["git", "show", BASE + ":" + WORKFLOW], cwd=ROOT)
        original = yaml.load(raw, Loader=yaml.BaseLoader)
        self.assertIn("debug-build", current["on"]["workflow_dispatch"]["inputs"]["runtime27_mode"]["options"])
        current["on"]["workflow_dispatch"]["inputs"]["runtime27_mode"]["options"].remove("debug-build")
        current["on"]["workflow_dispatch"]["inputs"]["runtime27_mode"]["description"] = original["on"]["workflow_dispatch"]["inputs"]["runtime27_mode"]["description"]
        del current["jobs"][JOB]
        current["concurrency"]["group"] = current["concurrency"]["group"].replace("inputs.runtime27_mode == 'debug-build' && 'debug-build' || ", "")
        for job in current["jobs"].values():
            if "if" in job:
                job["if"] = job["if"].replace(" && inputs.runtime27_mode != 'debug-build'", "")
        self.assertEqual(current, original)


if __name__ == "__main__":
    unittest.main(verbosity=2)
