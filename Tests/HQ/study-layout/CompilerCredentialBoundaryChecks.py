#!/usr/bin/env python3
"""Actual child-process controls for the CI credential environment boundary.

The executable witnesses below are test-only processes, not Apple compilers,
native applications, SDK fixtures, or release acceptance evidence. They print
only presence flags for artificial credentials, never credential values.
"""
import argparse
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


PARSER = argparse.ArgumentParser()
PARSER.add_argument("--source", type=Path, default=Path(__file__).resolve().parents[3] /
                    "Scripts/CI/hq-stage2-focused-apple.py")
ARGS, UNITTEST_ARGS = PARSER.parse_known_args()
SPEC = importlib.util.spec_from_file_location("actual_hq_build_controller", ARGS.source)
CONTROLLER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CONTROLLER)
TOKEN_NAMES = tuple(prefix + name for prefix in ("", "SIMCTL_CHILD_", "TEST_RUNNER_")
                    for name in ("GH_TOKEN", "GITHUB_TOKEN"))
ARTIFICIAL = {name: "test-only-artificial-credential-" + str(index)
              for index, name in enumerate(TOKEN_NAMES)}
INVARIANTS = {"OTZARIA_TEST_INVARIANT": "preserve-exactly",
              "RCT_NO_LAUNCH_PACKAGER": "1", "GIT_ATTR_NOSYSTEM": "1"}


class CompilerCredentialBoundaryChecks(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="otzaria-credential-controls-")
        self.root = Path(self.temporary.name)
        self.output = self.root / "logs"
        self.output.mkdir()
        self.previous_root, self.previous_output = CONTROLLER.ROOT, CONTROLLER.OUT
        CONTROLLER.ROOT, CONTROLLER.OUT = self.root, self.output
        witness = ("#!" + sys.executable + "\n" +
                   "import json,os,sys\n" +
                   "names=" + repr(TOKEN_NAMES) + "\n" +
                   "invariants=" + repr(INVARIANTS) + "\n" +
                   "print(json.dumps({'credential_present':{k:k in os.environ for k in names},"
                   "'invariants':{k:os.environ.get(k)==v for k,v in invariants.items()},"
                   "'arguments':sys.argv[1:]}))\n" +
                   "raise SystemExit(7 if '--fail-with-seven' in sys.argv else 0)\n")
        for name in ("xcodebuild", "fixture-installer", "xcodebuild-probe"):
            target = self.root / name
            target.write_text(witness)
            target.chmod(0o700)
        self.environment = {}
        self.environment.update(ARTIFICIAL)
        self.environment.update(INVARIANTS)

    def tearDown(self):
        CONTROLLER.ROOT, CONTROLLER.OUT = self.previous_root, self.previous_output
        self.temporary.cleanup()

    def invoke(self, executable, environment=None, arguments=None):
        command = [str(self.root / executable), *(arguments or [])]
        report = {}
        with contextlib.redirect_stdout(io.StringIO()):
            code = CONTROLLER.logged(command, "child.log", report, env=environment)
        self.assertEqual(code, 0)
        self.assertEqual(report["commands"], [command])
        return json.loads((self.output / "child.log").read_text())

    def assert_credentials(self, result, present):
        self.assertEqual(result["credential_present"], {name: present for name in TOKEN_NAMES})

    def test_inherited_compiler_environment_excludes_credentials_preserves_parent(self):
        arguments = ["build-for-testing", "ARCHS=arm64"]
        with patch.dict(os.environ, self.environment, clear=True):
            parent_before = dict(os.environ)
            result = self.invoke("xcodebuild", arguments=arguments)
            self.assertTrue(dict(os.environ) == parent_before, "Parent environment changed")
        self.assert_credentials(result, False)
        self.assertEqual(result["invariants"], {key: True for key in INVARIANTS})
        self.assertEqual(result["arguments"], arguments)

    def test_explicit_compiler_environment_is_copied_and_filtered(self):
        explicit = dict(self.environment)
        before = dict(explicit)
        result = self.invoke("xcodebuild", environment=explicit)
        self.assertTrue(explicit == before, "Explicit environment was mutated")
        self.assert_credentials(result, False)
        self.assertEqual(result["invariants"], {key: True for key in INVARIANTS})

    def test_explicit_empty_environment_does_not_inherit_parent(self):
        with patch.dict(os.environ, self.environment, clear=True):
            result = self.invoke("xcodebuild", environment={})
        self.assert_credentials(result, False)
        self.assertEqual(result["invariants"], {key: False for key in INVARIANTS})

    def test_original_authenticated_helper_retains_inherited_credentials(self):
        with patch.dict(os.environ, self.environment, clear=True):
            parent_before = dict(os.environ)
            result = self.invoke("fixture-installer")
            self.assertTrue(dict(os.environ) == parent_before, "Parent environment changed")
        self.assert_credentials(result, True)

    def test_original_authenticated_helper_retains_explicit_credentials(self):
        explicit = dict(self.environment)
        before = dict(explicit)
        result = self.invoke("fixture-installer", environment=explicit)
        self.assertTrue(explicit == before, "Explicit environment was mutated")
        self.assert_credentials(result, True)

    def test_command_classification_does_not_strip_unrelated_helpers(self):
        result = self.invoke("xcodebuild-probe", environment=self.environment)
        self.assert_credentials(result, True)

    def test_original_nonzero_command_gate_still_rejects_failure(self):
        command = [str(self.root / "xcodebuild"), "--fail-with-seven"]
        report = {}
        with contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaisesRegex(RuntimeError, "Focused command failed"):
                CONTROLLER.logged(command, "failure.log", report, env=self.environment)
        self.assertEqual(report["commands"], [command])
        self.assert_credentials(json.loads((self.output / "failure.log").read_text()), False)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], *UNITTEST_ARGS])
