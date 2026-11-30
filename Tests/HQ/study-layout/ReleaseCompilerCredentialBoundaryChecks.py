#!/usr/bin/env python3
"""Process controls for the remaining two original compiler launch sites.

The exact run() function and prototype xcodebuild statement are extracted.
Their surrounding native pipelines never execute. Children are explicit
test-only witnesses, not native build or SDK acceptance evidence.
"""
import argparse
import ast
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
PARSER = argparse.ArgumentParser()
PARSER.add_argument("--release-source", type=Path,
                    default=ROOT / "Scripts/CI/run-faithful-production-release.py")
PARSER.add_argument("--prototype-source", type=Path,
                    default=ROOT / "Scripts/CI/build-faithful-prototype-reference.py")
ARGS, UNITTEST_ARGS = PARSER.parse_known_args()
TOKEN_NAMES = tuple(prefix + name for prefix in ("", "SIMCTL_CHILD_", "TEST_RUNNER_")
                    for name in ("GH_TOKEN", "GITHUB_TOKEN"))


class ReleaseCompilerCredentialBoundaryChecks(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="otzaria-release-env-controls-")
        self.fixture = Path(self.temporary.name)
        self.environment = {name: "test-only-artificial-credential-" + str(index)
                            for index, name in enumerate(TOKEN_NAMES)}
        self.environment["OTZARIA_TEST_INVARIANT"] = "preserve-exactly"
        witness = ("#!" + sys.executable + "\n" +
                   "import json,os,sys\nfrom pathlib import Path\n" +
                   "names=" + repr(TOKEN_NAMES) + "\n" +
                   "value=json.dumps({'credential_present':{k:k in os.environ for k in names},"
                   "'invariant':os.environ.get('OTZARIA_TEST_INVARIANT')=='preserve-exactly',"
                   "'arguments':sys.argv[1:]})\n" +
                   "if os.environ.get('OTZARIA_TEST_RESULT_FILE'):\n"
                   " Path(os.environ['OTZARIA_TEST_RESULT_FILE']).write_text(value)\n"
                   "else:\n print(value)\n" +
                   "raise SystemExit(7 if '--fail-with-seven' in sys.argv else 0)\n")
        for name in ("xcodebuild", "fixture-installer"):
            target = self.fixture / name
            target.write_text(witness)
            target.chmod(0o700)
        nodes = [node for node in ast.parse(ARGS.release_source.read_text()).body
                 if isinstance(node, ast.FunctionDef) and node.name == "run"]
        self.assertEqual(len(nodes), 1)
        namespace = {"subprocess": subprocess, "runpy": runpy, "root": ROOT, "Path": Path}
        exec(compile(ast.Module(body=nodes, type_ignores=[]), str(ARGS.release_source), "exec"), namespace)
        self.actual_run = namespace["run"]

    def tearDown(self):
        self.temporary.cleanup()

    def assert_credentials(self, value, present):
        self.assertEqual(value["credential_present"], {name: present for name in TOKEN_NAMES})
        self.assertTrue(value["invariant"])

    def test_release_compiler_filters_only_its_child(self):
        before = dict(self.environment)
        arguments = ["build-for-testing", "ARCHS=arm64"]
        result = self.actual_run([str(self.fixture / "xcodebuild"), *arguments],
                                 env=self.environment, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0)
        self.assertTrue(self.environment == before, "Explicit environment changed")
        value = json.loads(result.stdout)
        self.assert_credentials(value, False)
        self.assertEqual(value["arguments"], arguments)

    def test_release_authenticated_installer_retains_credentials(self):
        result = self.actual_run([str(self.fixture / "fixture-installer")],
                                 env=self.environment, capture_output=True, text=True)
        self.assert_credentials(json.loads(result.stdout), True)

    def test_release_nonzero_compiler_exit_remains_failure(self):
        with self.assertRaises(subprocess.CalledProcessError) as raised:
            self.actual_run([str(self.fixture / "xcodebuild"), "--fail-with-seven"],
                            env=self.environment, capture_output=True, text=True)
        self.assertEqual(raised.exception.returncode, 7)
        self.assert_credentials(json.loads(raised.exception.stdout), False)

    def test_original_prototype_statement_filters_compiler_credentials(self):
        nodes = []
        for node in ast.parse(ARGS.prototype_source.read_text()).body:
            if not isinstance(node, ast.Expr) or not isinstance(node.value, ast.Call):
                continue
            call = node.value
            if not call.args or not isinstance(call.args[0], ast.List) or not call.args[0].elts:
                continue
            first = call.args[0].elts[0]
            if isinstance(first, ast.Constant) and first.value == "xcodebuild":
                nodes.append(node)
        self.assertEqual(len(nodes), 1)
        result_file = self.fixture / "prototype-result.json"
        environment = dict(self.environment)
        environment.update(PATH=str(self.fixture), OTZARIA_TEST_RESULT_FILE=str(result_file))
        namespace = {"subprocess": subprocess, "runpy": runpy, "root": ROOT,
                     "project": self.fixture / "Project.xcodeproj", "output": self.fixture}
        with patch.dict(os.environ, environment, clear=True):
            before = dict(os.environ)
            exec(compile(ast.Module(body=nodes, type_ignores=[]), str(ARGS.prototype_source), "exec"), namespace)
            self.assertTrue(dict(os.environ) == before, "Parent environment changed")
        value = json.loads(result_file.read_text())
        self.assert_credentials(value, False)
        self.assertEqual(value["arguments"][:2], ["build", "-project"])
        self.assertEqual(value["arguments"][-2:], ["CODE_SIGNING_ALLOWED=NO", "ARCHS=arm64"])


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], *UNITTEST_ARGS])
