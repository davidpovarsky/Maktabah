"""Source-only live admission controls on real Git repositories.

The accepted final-verifier result below is an explicit boundary double. These
controls test dispatch, immutable input binding and fail-closed propagation;
they do not recreate or claim the separate final source verifier's acceptance.
No Apple executable, provider, credential, SDK or native fixture is invoked.
"""
import copy
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent
LIVE = runpy.run_path(str(HERE / "runtime27-hanlin-live.py"))
ORIGINAL_VERIFIER = runpy.run_path(str(HERE / "final_integration_source.py"))
ADMIT = LIVE["application_source_admission"]
INPUTS = "Scripts/CI/hq-stage2-focused-apple.inputs.json"
MANIFEST = "Scripts/CI/final-integration-source.inputs.json"
VERIFIER = "Scripts/CI/final_integration_source.py"
RUNNER = "Scripts/CI/runtime27-hanlin-live.py"
PRODUCTS = {"Source": "app.swift", "Vendor": "original.txt",
            "Maktabah.xcodeproj": "project.pbxproj", "Maktabah-iOSUITests": "OriginalTest.swift"}


def encoded(value):
    return (json.dumps(value, sort_keys=True, indent=2) + "\n").encode()


class RealGitLiveSourceAdmission(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="otzaria-live-source-control-")
        self.root = Path(self.temp.name)
        self.env = {**os.environ, "GIT_AUTHOR_NAME": "Source control",
                    "GIT_AUTHOR_EMAIL": "control@example.invalid",
                    "GIT_COMMITTER_NAME": "Source control",
                    "GIT_COMMITTER_EMAIL": "control@example.invalid",
                    "GIT_ALLOW_PROTOCOL": "file", "GIT_NO_LAZY_FETCH": "1"}
        self.git("init", "-q")
        for root, leaf in PRODUCTS.items():
            path = self.root / root / leaf
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("historical original\n")
        (self.root / VERIFIER).parent.mkdir(parents=True, exist_ok=True)
        (self.root / VERIFIER).write_bytes((HERE / "final_integration_source.py").read_bytes())
        (self.root / RUNNER).write_bytes((HERE / "runtime27-hanlin-live.py").read_bytes())
        self.historical = self.commit("historical source fixture")
        (self.root / "Source/app.swift").write_text("explicit reviewed source fixture\n")
        self.product = self.commit("changed product fixture")
        manifest = encoded({"fixture": "explicit final-verifier boundary double"})
        (self.root / MANIFEST).write_bytes(manifest)
        self.reference = {"manifest": MANIFEST, "sha256": hashlib.sha256(manifest).hexdigest()}
        self.config = {"application_source_sha": self.product, "final_product_source": self.reference}
        self.save_config(self.config)
        self.head = self.commit("immutable binding fixture")
        self.proof = {
            "previous_application_source": self.historical,
            "manifest_sha256": self.reference["sha256"],
            "application_source_sha": self.product,
            "application_trees": {root: self.git("rev-parse", self.product + ":" + root)
                                  for root in PRODUCTS},
            "build_input_sha256": hashlib.sha256((self.root / INPUTS).read_bytes()).hexdigest(),
            "native_stageb_qualified": False,
        }

    def tearDown(self):
        self.temp.cleanup()

    def git(self, *args):
        return subprocess.check_output(["git", "-c", "commit.gpgsign=false", *args],
                                       cwd=self.root, env=self.env, stderr=subprocess.PIPE,
                                       text=True).strip()

    def commit(self, message):
        self.git("add", ".")
        self.git("commit", "-qm", message)
        return self.git("rev-parse", "HEAD")

    def save_config(self, value):
        (self.root / INPUTS).write_bytes(encoded(value))

    def verifier_double(self, verify):
        # Real original committed_bytes/strict_json retain their full Git/file
        # checks. Only the separately qualified verifier boundary is doubled.
        return {**ORIGINAL_VERIFIER, "HISTORICAL_SOURCE": self.historical, "verify": verify}

    def call(self, *, selected=True, verify=None, head=None):
        verify = verify if verify is not None else mock.Mock(return_value=copy.deepcopy(self.proof))
        with mock.patch.dict(ADMIT.__globals__, {"ROOT": self.root, "REVIEWED_SOURCE": self.historical}), \
                mock.patch.object(runpy, "run_path", return_value=self.verifier_double(verify)):
            result = ADMIT(head or self.git("rev-parse", "HEAD"), final_product_source=selected)
        return result, verify

    def test_historical_route_keeps_exact_original_trees_without_final_verifier(self):
        self.git("checkout", "-q", self.historical)
        verify = mock.Mock(side_effect=AssertionError("legacy route invoked final verification"))
        result, _ = self.call(selected=False, verify=verify)
        self.assertIsNone(result)
        verify.assert_not_called()

    def test_each_changed_product_tree_requires_explicit_route(self):
        for root, leaf in PRODUCTS.items():
            with self.subTest(root=root):
                self.git("checkout", "-q", self.historical)
                (self.root / root / leaf).write_text("changed without explicit admission\n")
                self.commit("unselected product drift")
                with self.assertRaisesRegex(ValueError, "Reviewed live application or test tree changed"):
                    self.call(selected=False)

    def test_final_selection_calls_original_verifier_with_exact_committed_binding(self):
        result, verify = self.call()
        verify.assert_called_once_with(self.root, self.root / MANIFEST, self.reference["sha256"])
        self.assertEqual(result["verification"], self.proof)
        self.assertEqual(result["verifier_sha256"], hashlib.sha256((HERE / "final_integration_source.py").read_bytes()).hexdigest())
        self.assertFalse(result["verification"]["native_stageb_qualified"])

    def test_uncommitted_verifier_cannot_run(self):
        (self.root / VERIFIER).write_bytes((self.root / VERIFIER).read_bytes() + b"\n# changed\n")
        verify = mock.Mock()
        with self.assertRaisesRegex(ValueError, "verifier differs from committed source"):
            self.call(verify=verify)
        verify.assert_not_called()

    def test_uncommitted_focused_inputs_are_refused_by_original_git_check(self):
        (self.root / INPUTS).write_bytes((self.root / INPUTS).read_bytes() + b" ")
        verify = mock.Mock()
        with self.assertRaisesRegex(RuntimeError, "Uncommitted admission input"):
            self.call(verify=verify)
        verify.assert_not_called()

    def test_missing_substituted_or_unfrozen_manifest_binding_is_refused(self):
        values = [None, {**self.reference, "manifest": "build/alternate.json"},
                  {**self.reference, "sha256": "unfrozen"},
                  {**self.reference, "sha256": 123}, {**self.reference, "extra": True}]
        for reference in values:
            with self.subTest(reference=reference):
                self.save_config({**self.config, "final_product_source": reference})
                self.commit("invalid explicit binding")
                verify = mock.Mock()
                with self.assertRaisesRegex(ValueError, "exact committed manifest binding"):
                    self.call(verify=verify)
                verify.assert_not_called()

    def test_duplicate_config_key_is_not_silently_collapsed(self):
        (self.root / INPUTS).write_text('{"final_product_source":null,"final_product_source":{}}\n')
        self.commit("duplicate binding key")
        verify = mock.Mock()
        with self.assertRaisesRegex(RuntimeError, "Duplicate source contract key"):
            self.call(verify=verify)
        verify.assert_not_called()

    def test_original_full_verifier_failure_propagates_without_fallback(self):
        verify = mock.Mock(side_effect=RuntimeError("original full source verifier refusal"))
        with self.assertRaisesRegex(RuntimeError, "original full source verifier refusal"):
            self.call(verify=verify)
        verify.assert_called_once()

    def test_final_proof_cannot_change_identity_or_grant_native_credit(self):
        for field, value in [("previous_application_source", "0" * 40),
                             ("manifest_sha256", "0" * 64),
                             ("application_source_sha", "0" * 40),
                             ("native_stageb_qualified", True)]:
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "source-only scope"):
                self.call(verify=mock.Mock(return_value={**self.proof, field: value}))

    def test_checkout_change_during_verification_is_refused(self):
        def moved_head(*unused):
            (self.root / "later-evidence.txt").write_text("new checkout identity\n")
            self.commit("concurrent checkout change")
            return self.proof
        with self.assertRaisesRegex(ValueError, "checkout changed during final source admission"):
            self.call(verify=mock.Mock(side_effect=moved_head), head=self.head)

    def test_final_verification_is_repeated_for_each_source_observation(self):
        verify = mock.Mock(side_effect=[copy.deepcopy(self.proof), RuntimeError("changed final source")])
        self.call(verify=verify)
        with self.assertRaisesRegex(RuntimeError, "changed final source"):
            self.call(verify=verify)
        self.assertEqual(verify.call_count, 2)

    def test_retained_build_binds_final_proof_and_rejects_removal_or_change(self):
        admission, _ = self.call()
        prior = {"checkout_sha": self.head, "reviewed_source_sha": self.product,
                 "application_source_sha": self.product, "application_trees": self.proof["application_trees"],
                 "original_build_status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS",
                 "original_build_receipt_sha256": "unchanged actual build receipt",
                 "qualified_sdk_route": {"admission_sha256": "unchanged original SDK proof"},
                 "final_product_source": admission,
                 "generated_project_sha256": "original project", "workspace_sha256": "original workspace",
                 "execution_inputs": {RUNNER: {"sha256": "before"}, VERIFIER: {"sha256": admission["verifier_sha256"]}},
                 "binaries": {"Maktabah.app/Maktabah.debug.dylib": "same built image"}}
        path = self.root / "build/prior-source.json"
        path.parent.mkdir()
        path.write_bytes(encoded(prior))
        (self.root / RUNNER).write_bytes((self.root / RUNNER).read_bytes() + b"\n# collector-only fixture\n")
        self.git("add", RUNNER)
        self.git("commit", "-qm", "reviewed collector-only fixture")
        current = copy.deepcopy(prior)
        current["checkout_sha"] = self.git("rev-parse", "HEAD")
        current["execution_inputs"][RUNNER] = {"sha256": "after"}
        env = {"OTZARIA_HANLIN_RETAINED_SOURCE": "build/prior-source.json",
               "OTZARIA_HANLIN_RETAINED_SOURCE_SHA256": hashlib.sha256(path.read_bytes()).hexdigest()}
        bind = LIVE["bind_original_build"]
        with mock.patch.dict(bind.__globals__, {"ROOT": self.root}), mock.patch.dict(os.environ, env):
            result = bind(current, {"checkout_sha": self.head})
            self.assertTrue(result["native_build_reused"])
            for value in [None, {**admission, "sha256": "0" * 64}]:
                with self.subTest(value=value), self.assertRaisesRegex(ValueError, "Retained native source or image differs"):
                    bind({**current, "final_product_source": value}, {"checkout_sha": self.head})


class ExplicitLiveInvocation(unittest.TestCase):
    def test_existing_invocations_preserve_historical_selection(self):
        self.assertEqual(LIVE["invocation_options"]([]), {"key_from_stdin": False, "final_product_source": False})
        self.assertEqual(LIVE["invocation_options"](["--api-key-stdin"]),
                         {"key_from_stdin": True, "final_product_source": False})

    def test_private_stdin_and_final_source_are_independent_explicit_flags(self):
        for args in [["--api-key-stdin", "--final-product-source"],
                     ["--final-product-source", "--api-key-stdin"]]:
            self.assertEqual(LIVE["invocation_options"](args),
                             {"key_from_stdin": True, "final_product_source": True})

    def test_unknown_and_repeated_flags_are_refused(self):
        for args in [["--final-product-source", "--final-product-source"],
                     ["--api-key-stdin", "--api-key-stdin"], ["--skip-source-check"],
                     ["--final-product-source", "unfrozen.json"]]:
            with self.subTest(arguments=args), self.assertRaisesRegex(ValueError, "Unexpected live-runner arguments"):
                LIVE["invocation_options"](args)


if __name__ == "__main__":
    unittest.main()
