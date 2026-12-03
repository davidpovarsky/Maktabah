#!/usr/bin/env python3
"""HQ consumer controls; no installer, Apple command, SDK or native acceptance.

The host Git/index, committed application contract, original contract/profile
validators and filesystem reads are real. Only HQ's external `logged` command
boundary is replaced with constructed installed-receipt data. These controls
qualify dispatch and receipt rejection, not the physical SDK or its installer.
"""
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent
SUBJECT = Path(os.environ.get("HQ_HANLIN_TEST_SUBJECT", HERE / "hq-stage2-focused-apple.py"))
SPEC = importlib.util.spec_from_file_location("hq_hanlin_consumer", SUBJECT)
HQ = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(HQ)
CONTRACT_PATH = "Scripts/CI/hanlin-application-source.inputs.json"
HELPER_PATH = "Scripts/CI/hanlin_application_source.py"
SDK_PATH = "Vendor/HanlinSDK"
MARKER = ".hanlin-sdk/maktabah-application-source.json"


def checksum(data):
    return hashlib.sha256(data).hexdigest()


class HQApplicationProfile(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="hq-hanlin-consumer-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.out = self.root / "build/hq-fixture"
        self.out.mkdir(parents=True)
        self.contract_raw = (HERE / "hanlin-application-source.inputs.json").read_bytes()
        self.contract = json.loads(self.contract_raw)
        self.write(CONTRACT_PATH, self.contract_raw)
        self.write(HELPER_PATH, (HERE / "hanlin_application_source.py").read_bytes())
        self.write(".gitignore", ("/" + SDK_PATH + "/\n").encode())
        self.git("init", "--quiet")
        self.git("add", ".gitignore", CONTRACT_PATH, HELPER_PATH)
        self.git("update-index", "--add", "--cacheinfo",
                 "160000," + self.contract["revision"] + "," + SDK_PATH)
        self.git("-c", "user.name=HQ fixture", "-c", "user.email=hq@localhost",
                 "-c", "commit.gpgSign=false", "-c", "core.hooksPath=/dev/null",
                 "commit", "--quiet", "-m", "Constructed HQ consumer metadata fixture")
        self.installation = b'{"fixture":"constructed original installation receipt"}\n'
        self.native_installation = b'{"fixture":"constructed native receipt; no native acceptance"}\n'
        self.write(SDK_PATH + "/.hanlin-sdk/installation.json", self.installation)
        self.write(SDK_PATH + "/.hanlin-sdk/native-artifacts-installed.json", self.native_installation)
        self.receipt = {
            "schema": "maktabah-hanlin-original-application-source-v1", "mode": "application-v1",
            "repository": self.contract["repository"], "revision": self.contract["revision"],
            "tree": self.contract["tree"], "packageName": self.contract["packageName"],
            "products": self.contract["products"], "contractSHA256": checksum(self.contract_raw),
            "profileQualification": self.contract["profileQualification"],
            "originalInstallationSHA256": checksum(self.installation),
            "originalNativeInstallationSHA256": checksum(self.native_installation),
            "inventory": {"Fixture.swift": {"kind": "file", "mode": 0o644, "bytes": 0,
                                              "sha256": checksum(b"")}},
            "nativeManagedSourceSHA256": self.contract["profileQualification"]
                ["nativePreparedSourceQualification"]["filesSHA256"],
            "excludedInstallationMetadata": [".git", ".hanlin-sdk", "untracked SwiftPM cache members"],
            "acceptance": "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY",
            "nativeAcceptance": False, "originalAppAdmission": False,
        }
        self.config = {"hanlin_source_mode": "application-v1", "hanlin_gitlink": self.contract["revision"]}
        self.output = copy.deepcopy(self.receipt)
        self.seal_marker(self.receipt)
        self.calls = []
        self.report = {}

    def write(self, name, data):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return path

    def git(self, *arguments):
        env = {key: value for key, value in os.environ.items()
               if not key.startswith("GIT_")}
        env.update(GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0")
        return subprocess.run(["git", "-C", str(self.root), *arguments], check=True,
                              stdin=subprocess.DEVNULL, capture_output=True, timeout=20, env=env).stdout

    def seal_marker(self, receipt):
        self.write(SDK_PATH + "/" + MARKER, json.dumps(receipt, sort_keys=True).encode())

    def logged_fixture(self, argv, name, report):
        self.calls.append((list(argv), name))
        proof = Path(argv[argv.index("--output") + 1])
        with proof.open("x") as stream:
            json.dump(self.output, stream)

    def run_hq(self, *, after=False, config=None, report=None, out=None):
        with mock.patch.object(HQ, "ROOT", self.root), mock.patch.object(HQ, "OUT", out or self.out), \
                mock.patch.object(HQ, "logged", side_effect=self.logged_fixture):
            HQ.prepare_original_hanlin(self.config if config is None else config,
                                       self.report if report is None else report, verify_only=after)

    def test_managed_application_uses_original_verify_only_for_both_checks(self):
        self.run_hq()
        self.run_hq(after=True)
        self.assertEqual(self.report["hanlin_sdk_source"], self.receipt)
        for (argv, log), suffix in zip(self.calls, ("", "-after")):
            self.assertEqual(argv, [sys.executable, "Scripts/CI/prepare-hanlin-sdk.py",
                                   "--sha", self.contract["revision"], "--output",
                                   str(self.out / ("hanlin-sdk-inputs" + suffix + ".json")),
                                   "--mode", "application-v1", "--verify-only"])
            self.assertEqual(log, "hanlin-sdk" + suffix + ".log")

    def test_prepared_reuse_and_final_checks_have_distinct_original_cli_outputs(self):
        # Execute the two actual main call expressions, without its Apple/build
        # operations. The original CLI parser and exclusive output writer are
        # real; only physical SDK inspection returns the constructed fixture.
        import ast
        import runpy
        import types

        main = next(node for node in ast.parse(SUBJECT.read_text()).body
                    if isinstance(node, ast.FunctionDef) and node.name == "main")
        body = next(node for node in main.body if isinstance(node, ast.Try)).body
        reuse = next(node for node in body if isinstance(node, ast.If)
                     and isinstance(node.test, ast.Attribute)
                     and node.test.attr == "prepared_inputs_manifest")

        def hanlin_call(node):
            return (isinstance(node, ast.Expr) and isinstance(node.value, ast.Call)
                    and isinstance(node.value.func, ast.Name)
                    and node.value.func.id == "prepare_original_hanlin")

        before_call = next(node for node in reuse.body if hanlin_call(node))
        after_call = [node for node in body if hanlin_call(node)][-1]
        cli_path = self.write("Scripts/CI/prepare-hanlin-sdk.py",
                              (HERE / "prepare-hanlin-sdk.py").read_bytes())
        original_cli = runpy.run_path(str(cli_path))
        inspection = types.ModuleType("hanlin_application_source")
        inspection.prepare_application = mock.Mock(return_value=copy.deepcopy(self.receipt))
        self.report["hanlin_sdk_source"] = copy.deepcopy(self.receipt)
        retained = copy.deepcopy(self.report["hanlin_sdk_source"])

        def original_output_boundary(argv, name, report):
            self.calls.append((list(argv), name))
            with mock.patch.object(sys, "argv", argv[1:]), \
                    mock.patch.dict(sys.modules, {"hanlin_application_source": inspection}):
                original_cli["main"]()

        scope = {"prepare_original_hanlin": HQ.prepare_original_hanlin,
                 "config": self.config, "report": self.report}
        with mock.patch.object(HQ, "ROOT", self.root), mock.patch.object(HQ, "OUT", self.out), \
                mock.patch.object(HQ, "logged", side_effect=original_output_boundary):
            exec(compile(ast.Module(body=[before_call], type_ignores=[]), str(SUBJECT), "exec"), scope)
            first_path = Path(self.calls[0][0][self.calls[0][0].index("--output") + 1])
            first_bytes = first_path.read_bytes()
            exec(compile(ast.Module(body=[after_call], type_ignores=[]), str(SUBJECT), "exec"), scope)

        self.assertEqual([Path(argv[argv.index("--output") + 1]).name for argv, _ in self.calls],
                         ["hanlin-sdk-inputs-before-reuse.json", "hanlin-sdk-inputs-after.json"])
        self.assertEqual([name for _, name in self.calls],
                         ["hanlin-sdk-before-reuse.log", "hanlin-sdk-after.log"])
        self.assertEqual(first_path.read_bytes(), first_bytes)
        self.assertEqual(json.loads(first_bytes), self.receipt)
        self.assertEqual(json.loads((self.out / "hanlin-sdk-inputs-after.json").read_bytes()), self.receipt)
        self.assertEqual(self.report["hanlin_sdk_source"], retained)
        self.assertEqual(inspection.prepare_application.call_count, 2)
        for call in inspection.prepare_application.call_args_list:
            self.assertEqual(call.args, (self.root, self.contract["revision"]))
            self.assertEqual(call.kwargs, {"source": None, "cache": None, "source_cache": None,
                                           "check": True, "contract_only": False})

    def test_absent_or_unmanaged_installation_refuses_without_external_command(self):
        (self.root / SDK_PATH / MARKER).unlink()
        with self.assertRaisesRegex(RuntimeError, "separately authorized.*materialization"):
            self.run_hq()
        self.assertEqual(self.calls, [])
        self.assertNotIn("hanlin_sdk_source", self.report)

    def test_contract_only_receipt_is_not_installed_acceptance(self):
        self.output = {"schema": self.receipt["schema"], "mode": "application-v1",
                       "status": "SOURCE_CONTRACT_VERIFIED", "revision": self.contract["revision"],
                       "materializationExecuted": False, "nativeAcceptance": False, "originalAppAdmission": False}
        self.seal_marker(self.output)
        with self.assertRaisesRegex(RuntimeError, "complete original application installation"):
            self.run_hq()
        self.assertNotIn("hanlin_sdk_source", self.report)

    def test_truncated_or_wrong_profile_receipts_are_rejected(self):
        variants = []
        for key in ("inventory", "originalInstallationSHA256", "originalNativeInstallationSHA256"):
            receipt = copy.deepcopy(self.receipt)
            receipt.pop(key)
            variants.append((key, receipt))
        receipt = copy.deepcopy(self.receipt)
        receipt["profileQualification"]["targetCount"] -= 1
        variants.append(("changed profile", receipt))
        for key, value in (("inventory", {}), ("nativeManagedSourceSHA256", {}),
                           ("nativeAcceptance", 0), ("originalAppAdmission", True),
                           ("contractSHA256", "0" * 64), ("tree", "0" * 40)):
            receipt = copy.deepcopy(self.receipt)
            receipt[key] = value
            variants.append((key + " invalid", receipt))
        for index, (label, receipt) in enumerate(variants):
            with self.subTest(label=label):
                out = self.out / str(index)
                out.mkdir()
                self.output = receipt
                self.seal_marker(receipt)
                report = {}
                with self.assertRaises(RuntimeError):
                    self.run_hq(out=out, report=report)
                self.assertNotIn("hanlin_sdk_source", report)

    def test_returned_proof_must_equal_original_marker(self):
        self.output["inventory"]["Fixture.swift"]["bytes"] = 1
        with self.assertRaisesRegex(RuntimeError, "differs from the original managed"):
            self.run_hq()

    def test_original_installation_receipt_bytes_must_match(self):
        self.write(SDK_PATH + "/.hanlin-sdk/installation.json", b"changed fixture receipt\n")
        with self.assertRaisesRegex(RuntimeError, "differs from its original installation receipts"):
            self.run_hq()

    def test_changed_after_inventory_does_not_replace_before_proof(self):
        self.run_hq()
        before = copy.deepcopy(self.report["hanlin_sdk_source"])
        self.output["inventory"]["Fixture.swift"]["bytes"] = 1
        self.seal_marker(self.output)
        with self.assertRaisesRegex(RuntimeError, "changed during Apple compilation"):
            self.run_hq(after=True)
        self.assertEqual(self.report["hanlin_sdk_source"], before)

    def test_legacy_prepared_proof_cannot_be_promoted_to_application(self):
        legacy = {"sha": "9bcdecfc829d446a773a78b249e894e204b1bcaa", "layout": "fixture-packages"}
        self.report["hanlin_sdk_source"] = legacy
        with self.assertRaisesRegex(RuntimeError, "changed during Apple compilation"):
            self.run_hq(after=True)
        self.assertEqual(self.report["hanlin_sdk_source"], legacy)

    def test_unknown_mode_or_wrong_pin_refuses_before_external_command(self):
        for config in ({**self.config, "hanlin_source_mode": "application"},
                       {**self.config, "hanlin_gitlink": "0" * 40}):
            with self.subTest(config=config):
                with self.assertRaises(RuntimeError):
                    self.run_hq(config=config)
        self.assertEqual(self.calls, [])

    def test_legacy_default_and_explicit_packages_keep_original_arguments_and_proof(self):
        for index, mode in enumerate((None, "packages-v1")):
            with self.subTest(mode=mode):
                out = self.out / str(index)
                out.mkdir()
                config = {"hanlin_gitlink": "9bcdecfc829d446a773a78b249e894e204b1bcaa"}
                if mode is not None:
                    config["hanlin_source_mode"] = mode
                self.output = {"sha": config["hanlin_gitlink"], "layout": "legacy fixture; not SDK proof"}
                report = {}
                self.run_hq(config=config, report=report, out=out)
                self.run_hq(after=True, config=config, report=report, out=out)
                self.assertEqual(report["hanlin_sdk_source"], self.output)
                for (argv, _), suffix in zip(self.calls[-2:], ("", "-after")):
                    expected = [sys.executable, "Scripts/CI/prepare-hanlin-sdk.py", "--sha",
                                config["hanlin_gitlink"], "--output",
                                str(out / ("hanlin-sdk-inputs" + suffix + ".json"))]
                    if suffix:
                        expected.append("--verify-only")
                    self.assertEqual(argv, expected)

    def test_original_command_failure_never_publishes_source_proof(self):
        with mock.patch.object(HQ, "ROOT", self.root), mock.patch.object(HQ, "OUT", self.out), \
                mock.patch.object(HQ, "logged", side_effect=RuntimeError("original check failed")):
            with self.assertRaisesRegex(RuntimeError, "original check failed"):
                HQ.prepare_original_hanlin(self.config, self.report)
        self.assertNotIn("hanlin_sdk_source", self.report)


if __name__ == "__main__":
    unittest.main()
