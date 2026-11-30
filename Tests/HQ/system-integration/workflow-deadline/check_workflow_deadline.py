#!/usr/bin/env python3
"""Exercise the real deadline helper against exact policy/workflow source bytes.

Temporary Git repositories contain configuration mutations only. These controls
neither execute a native test nor create a runtime acceptance result.
"""
from contextlib import contextmanager
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[4]
HELPER_PATH = ROOT / "Scripts/CI/system-phase-workflow-deadline.py"
SPEC = importlib.util.spec_from_file_location("system_workflow_deadline", HELPER_PATH)
API = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(API)
EXPECTED = {"R2": (16920, 582), "R3": (20880, 648), "R4": (28980, 783), "R5": (47640, 1094)}
TARGETS = ("MaktabahSystemIntents", "MaktabahAction", "MaktabahSpotlightPreview", "MaktabahShare")
SUFFIXES = ("SystemIntents", "Action", "SpotlightPreview", "Share")


def git(repo, *args):
    env = dict(os.environ, GIT_ATTR_NOSYSTEM="1")
    return subprocess.check_output(["git", *args], cwd=repo, env=env, stderr=subprocess.PIPE)


def commit(repo):
    git(repo, "add", "--all")
    git(repo, "commit", "-q", "-m", "Isolated structural control")


def write(repo, relative, data):
    target = repo / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(data)


def phase_manifest(phase):
    count = int(phase[1:]) - 1
    return {"schemaVersion": 1, "targets": [
        {"name": name, "bundleIdentifier": "com.davidpovarsky.chavrusatext." + suffix}
        for name, suffix in zip(TARGETS[:count], SUFFIXES[:count])
    ]}


@contextmanager
def fixture(phase="R2"):
    with tempfile.TemporaryDirectory(prefix="system-workflow-deadline-") as name:
        repo = Path(name)
        git(repo, "init", "-q")
        git(repo, "config", "user.name", "Structural fixture")
        git(repo, "config", "user.email", "structural-fixture@invalid")
        git(repo, "config", "core.autocrlf", "false")
        for relative in (API.POLICY, API.SELECTION, API.STAGES):
            write(repo, relative, git(ROOT, "show", "HEAD:" + relative))
        write(repo, API.SELF_PATH, HELPER_PATH.read_bytes())
        write(repo, API.WORKFLOW, git(ROOT, "show", API.BASE_SOURCE + ":" + API.WORKFLOW))
        if phase:
            write(repo, API.MANIFEST, (json.dumps(phase_manifest(phase)) + "\n").encode())
        commit(repo)
        yield repo


def github_environment(repo, source=None):
    return {
        "GITHUB_ACTIONS": "true", "GITHUB_JOB": API.JOB,
        "GITHUB_REPOSITORY": "davidpovarsky/Maktabah",
        "SYSTEM_RUNNER_ENVIRONMENT": "self-hosted", "SYSTEM_RUNNER_ROUTE": "system-integration",
        "SYSTEM_WORKFLOW_SOURCE_SHA": source or git(repo, "rev-parse", "HEAD").decode().strip(),
        "SYSTEM_WORKFLOW_REF": "davidpovarsky/Maktabah/" + API.WORKFLOW + "@refs/heads/structural-control",
    }


class WorkflowDeadlineChecks(unittest.TestCase):
    def test_original_main_only_bytes_and_300_minutes_are_preserved(self):
        with fixture(None) as repo:
            before = (repo / API.WORKFLOW).read_bytes()
            result = API.prepare(repo)
            self.assertFalse(result["changed"])
            self.assertEqual(result["jobMinutes"], 300)
            self.assertEqual(result["systemBudget"]["additionalSeconds"], 0)
            self.assertEqual((repo / API.WORKFLOW).read_bytes(), before)
            self.assertFalse(API.verify(repo)["requiresSelfHosted"])

    def test_all_four_exact_policy_envelopes_and_original_steps(self):
        for phase, (seconds, minutes) in EXPECTED.items():
            with self.subTest(phase=phase), fixture(phase) as repo:
                before = (repo / API.WORKFLOW).read_bytes()
                result = API.prepare(repo)
                self.assertEqual((result["systemBudget"]["additionalSeconds"], result["jobMinutes"]), (seconds, minutes))
                self.assertEqual(result["originalSetupArtifactMarginSeconds"], 6600)
                after = (repo / API.WORKFLOW).read_bytes()
                restored = after.replace(API.GUARD.encode(), b"").replace(
                    ("    timeout-minutes: " + str(minutes) + "\n").encode(), b"    timeout-minutes: 300\n")
                self.assertEqual(restored, before)
                self.assertEqual(after.count(API.GUARD.encode()), 1)

    def test_prepare_is_idempotent_before_and_after_commit(self):
        with fixture() as repo:
            self.assertTrue(API.prepare(repo)["changed"])
            self.assertFalse(API.prepare(repo)["changed"])
            commit(repo)
            self.assertFalse(API.prepare(repo)["changed"])
            self.assertEqual(API.verify(repo)["jobMinutes"], 582)

    def test_phase_requires_prepared_committed_workflow(self):
        with fixture() as repo:
            with self.assertRaisesRegex(ValueError, "not generated"):
                API.verify(repo)
            API.prepare(repo)
            with self.assertRaisesRegex(ValueError, "committed bytes"):
                API.verify(repo)

    def test_shortened_deadline_is_refused(self):
        with fixture() as repo:
            API.prepare(repo)
            path = repo / API.WORKFLOW
            path.write_bytes(path.read_bytes().replace(b"timeout-minutes: 582", b"timeout-minutes: 581"))
            commit(repo)
            with self.assertRaisesRegex(ValueError, "not generated"):
                API.verify(repo)

    def test_existing_command_or_assertion_change_is_refused_without_writes(self):
        with fixture() as repo:
            path = repo / API.WORKFLOW
            changed = path.read_bytes().replace(b'production "${args[@]}"', b'production --skip-native "${args[@]}"')
            self.assertNotEqual(changed, path.read_bytes())
            path.write_bytes(changed)
            commit(repo)
            with self.assertRaisesRegex(ValueError, "Original production steps"):
                API.prepare(repo)
            self.assertEqual(path.read_bytes(), changed)

    def test_explicit_six_hour_step_cap_is_refused(self):
        with fixture("R5") as repo:
            path = repo / API.WORKFLOW
            text = path.read_text().replace(
                "      - name: Run original native provisioning and same-container Release upgrade\n",
                "      - name: Run original native provisioning and same-container Release upgrade\n        timeout-minutes: 360\n")
            path.write_text(text, newline="\n")
            commit(repo)
            with self.assertRaisesRegex(ValueError, "Original production steps"):
                API.prepare(repo)

    def test_original_production_or_restore_bound_change_is_refused(self):
        with fixture() as repo:
            path = repo / API.STAGES
            path.write_bytes(path.read_bytes().replace(b"PRODUCTION_BUDGET_SECONDS = 7200", b"PRODUCTION_BUDGET_SECONDS = 7100"))
            commit(repo)
            with self.assertRaisesRegex(ValueError, "original production/restoration"):
                API.budget(repo)

    def test_wrong_and_duplicate_phase_targets_are_refused(self):
        with fixture() as repo:
            document = phase_manifest("R2")
            document["targets"].append(dict(document["targets"][0]))
            write(repo, API.MANIFEST, json.dumps(document).encode())
            commit(repo)
            with self.assertRaisesRegex(ValueError, "Duplicate shipping"):
                API.budget(repo)

    def test_removed_or_changed_committed_policy_inputs_are_refused(self):
        with fixture() as repo:
            path = repo / API.MANIFEST
            retained = path.read_bytes()
            path.unlink()
            with self.assertRaisesRegex(ValueError, "manifest presence"):
                API.budget(repo)
            path.write_bytes(retained)
            selection = repo / API.SELECTION
            selection.write_bytes(selection.read_bytes() + b"\n")
            with self.assertRaisesRegex(ValueError, "committed bytes"):
                API.budget(repo)

    def test_new_phase_cannot_reuse_old_job_deadline(self):
        with fixture() as repo:
            API.prepare(repo)
            write(repo, API.MANIFEST, json.dumps(phase_manifest("R5")).encode())
            commit(repo)
            with self.assertRaisesRegex(ValueError, "not generated"):
                API.verify(repo)

    def test_github_hosted_and_wrong_self_hosted_route_are_refused(self):
        with fixture() as repo:
            API.prepare(repo)
            commit(repo)
            environment = github_environment(repo)
            for key, bad in (("SYSTEM_RUNNER_ENVIRONMENT", "github-hosted"),
                             ("SYSTEM_RUNNER_ROUTE", "standard")):
                with self.subTest(key=key), self.assertRaisesRegex(ValueError, "self-hosted route"):
                    API.verify(repo, github=True, environment={**environment, key: bad})
            self.assertEqual(API.verify(repo, github=True, environment=environment)["github"]["runnerRoute"], "system-integration")

    def test_actual_workflow_definition_and_job_identity_are_bound(self):
        with fixture() as repo:
            old = git(repo, "rev-parse", "HEAD").decode().strip()
            API.prepare(repo)
            commit(repo)
            with self.assertRaisesRegex(ValueError, "Actual running workflow differs"):
                API.verify(repo, github=True, environment=github_environment(repo, old))
            environment = github_environment(repo)
            with self.assertRaisesRegex(ValueError, "original GitHub production job"):
                API.verify(repo, github=True, environment={**environment, "GITHUB_JOB": "another-job"})

    def test_token_lifetime_ceiling_and_fractional_minute_rounding(self):
        self.assertEqual(API.deadline(1), 301)
        self.assertEqual(API.deadline(61), 302)
        self.assertEqual(API.deadline(1139 * 60), 1439)
        for value in (1140 * 60, -1, True, 1.5):
            with self.subTest(value=value), self.assertRaises(ValueError):
                API.deadline(value)


if __name__ == "__main__":
    unittest.main(verbosity=2)
