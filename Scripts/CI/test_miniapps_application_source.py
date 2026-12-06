"""Original MiniApps source-routing controls; no installed SDK or native/UI claim.

The original pending graph reader, committed-byte reader and proof-format reader
are real. Complete installed inspection, legacy equivalence, App source trees,
editor admission and the deliberately stopped native collector are explicit
routing doubles. No original installer, generator, Swift or native call is used.
"""
import copy
import json
import os
from pathlib import Path
import plistlib
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch


CI = Path(__file__).resolve().parent
PIN = "99cee455f07354153d12e5213e0be68b5bfc37ca"
OLD_PRODUCER = "9565a9e4775901a4cee6f0402d7fd2978fab6612"
OLD_CONSUMER = "9bcdecfc829d446a773a78b249e894e204b1bcaa"
HEAD = "1" * 40
PROFILE = "Scripts/CI/miniapps-application-routing-fixture.inputs.json"
GIT_OVERRIDES = ("GIT_DIR", "GIT_COMMON_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE",
                 "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES")
GRAPH_SHA256 = "d40a65a9b848525843b4636e844e802b8f775990df33ae2ce1ea074f7862b4d9"


class MiniAppsApplicationSourceControls(unittest.TestCase):
    def setUp(self):
        if any(name in os.environ for name in GIT_OVERRIDES):
            raise RuntimeError("Refuse inherited Git routing/object overrides in the original-source fixture")
        environment = dict(os.environ)
        environment.pop("OTZARIA_MINIAPPS_PRODUCER_INPUTS", None)
        loader = runpy.run_path
        with patch.dict(os.environ, environment, clear=True):
            self.api = loader(str(CI / "otzaria-miniapps-native.py"))
        self.original = loader(str(CI / "hanlin_application_source.py"))
        self.adapter = loader(str(CI / "runtime27_hanlin_source.py"))
        self.temporary = tempfile.TemporaryDirectory(prefix="miniapps-application-routing-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        self.config = {"producer_source_sha": PIN, "consumer_sdk_source_sha": PIN,
                       "consumer_source_mode": "application-v1"}
        self.inputs = {"hanlin_gitlink": PIN, "hanlin_source_mode": "application-v1",
                       "application_source_sha": HEAD, "application_trees": {"Source": "2" * 40}}
        self.profile = self.root / PROFILE
        self.build_inputs = self.root / "Scripts/CI/hq-stage2-focused-apple.inputs.json"
        self.put_json(self.profile, self.config)
        self.put_json(self.build_inputs, self.inputs)
        graph_name = self.original["GRAPH_CONTRACT"]
        graph = (CI / "fixtures/miniapps-original-unbound-graph.inputs.json").read_bytes()
        import hashlib
        self.assertEqual(hashlib.sha256(graph).hexdigest(), GRAPH_SHA256)
        target = self.root / graph_name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(graph)
        self.fixture_git("init", "--quiet")
        self.fixture_git("add", "Scripts/CI")
        self.fixture_git("-c", "user.name=Original MiniApps routing fixture",
                         "-c", "user.email=fixture@example.invalid", "-c", "commit.gpgsign=false",
                         "-c", "core.hooksPath=/dev/null", "commit", "--quiet", "-m", "Exact original pending graph input")
        self.calls = []
        self.last_admission = None
        self.inspection = "routing-positive"
        self.proof = {"hanlin_source_mode": "application-v1", "hanlin_application_contract": "source-v1",
                      "hanlin_sdk_source": {
                          "schema": "maktabah-hanlin-original-application-source-v1",
                          "mode": "application-v1", "revision": PIN,
                          "nativeAcceptance": False, "originalAppAdmission": False,
                          "inventory": {"routing-fixture-only": {"sha256": "3" * 64}},
                          "fixture_scope": "INSTALLED_INSPECTION_DOUBLE_NOT_A_MANAGED_SDK"}}
        self.adapter["verify_application_source"] = self.inspect
        self.legacy_review = {"routing_fixture": "unchanged original review return"}
        self.legacy_proof = {"routing_fixture": "unchanged original verification return"}
        self.legacy = {"read_miniapps_review": self.legacy_read,
                       "verify_miniapps_sources": self.legacy_verify}
        self.globals = self.api["miniapps_source_admission"].__globals__
        self.out = self.root / "build/artifacts/miniapps-native"
        self.guard(patch.dict(self.globals, {
            "ROOT": self.root, "INPUTS": self.profile, "BUILD_INPUTS": self.build_inputs,
            "OUT": self.out, "MANIFEST": self.out / "selection.json",
            "git": self.source_git, "configuration": lambda: copy.deepcopy(self.config),
            "original_editor_admission": lambda _: {"fixture_scope": "EDITOR_ADMISSION_DOUBLE"}}))
        self.guard(patch.dict(os.environ, {"OTZARIA_MINIAPPS_PRODUCER_INPUTS": PROFILE,
                                          "EXPECTED_CHECKOUT_SHA": HEAD}))
        self.guard(patch.object(runpy, "run_path", side_effect=self.dispatch))

    def guard(self, guard):
        guard.start()
        self.addCleanup(guard.stop)

    def fixture_git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, stderr=subprocess.PIPE, timeout=20)

    @staticmethod
    def put_json(path, value):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value, sort_keys=True) + "\n")

    def source_git(self, *args):
        if args == ("rev-parse", "HEAD:Vendor/HanlinSDK"):
            return self.inputs["hanlin_gitlink"]
        if args == ("rev-parse", "HEAD"):
            return HEAD
        if len(args) == 2 and args[0] == "rev-parse" and ":" in args[1]:
            return "2" * 40
        raise AssertionError("Unexpected source-tree fixture request: " + repr(args))

    def inspect(self, root, config):
        self.calls.append({"operation": "verify_application_source", "root": str(root),
                           "config": copy.deepcopy(config), "scope": self.inspection})
        self.assertEqual(root, self.root)
        self.assertEqual(config, self.inputs)
        if self.inspection == "original-unbound-reader":
            return self.original["read_graph_contract"](root)
        return copy.deepcopy(self.proof)

    def legacy_read(self, *args):
        self.calls.append({"operation": "legacy_read", "arguments": args})
        return self.legacy_review

    def legacy_verify(self, *args):
        self.calls.append({"operation": "legacy_verify", "arguments": args})
        return self.legacy_proof

    def dispatch(self, path, *args, **kwargs):
        name = Path(path).name
        if name == "runtime27_hanlin_source.py":
            return self.adapter
        if name == "original_editor_hanlin_equivalence.py":
            return self.legacy
        if name == "completion-focused-native.py":
            return {"exact_working_inputs": lambda _: {"fixture_scope": "SOURCE_INPUT_ROUTING_ONLY"}}
        if name == "hq-stage2-focused-apple.py" and hasattr(self, "hq"):
            return self.hq
        if name == "runtime27.py" and hasattr(self, "runtime"):
            return self.runtime
        raise AssertionError("Unexpected original module outside this routing fixture: " + str(path))

    def admit(self, config=None, inputs=None):
        self.last_admission = self.api["miniapps_source_admission"](
            self.config if config is None else config, self.inputs if inputs is None else inputs)
        return self.last_admission

    def test_application_profile_reaches_original_unbound_reader(self):
        # Baseline selects ONLY this method. The old driver accepts same-pin
        # source admission without entering the real pending-contract reader.
        self.inspection = "original-unbound-reader"
        with self.assertRaisesRegex(ValueError, "Current package graph contract is unbound"):
            self.admit()
        self.assertEqual([row["operation"] for row in self.calls], ["verify_application_source"])

    def test_whole_application_proof_context_ownership_and_build_comparison(self):
        for selection, schema in self.adapter["APPLICATION_SCHEMAS"].items():
            with self.subTest(selection=selection):
                self.proof["hanlin_application_contract"] = selection
                self.proof["hanlin_sdk_source"]["schema"] = schema
                self.assertEqual(self.admit(), self.proof)
                actual = self.api["verify_miniapps_source_ownership"]()
                self.assertEqual(actual["application_source"], self.proof)
                self.assertFalse(actual["new_native_acceptance"])
                real_run = subprocess.run
                def source_ancestor_only(args, *positional, **keywords):
                    if args[:3] == ["git", "merge-base", "--is-ancestor"]:
                        return subprocess.CompletedProcess(args, 0)
                    return real_run(args, *positional, **keywords)
                with patch.object(subprocess, "run", side_effect=source_ancestor_only), \
                        patch.dict(self.globals, {"digest": lambda _: "4" * 64}):
                    context = self.api["source_context"]()
                self.assertIsNone(context["miniapps_bridge_source_equivalence"])
                self.assertEqual(context["miniapps_application_source"], self.proof)
                build = {"hanlin_gitlink": PIN, "hanlin_sdk_source": copy.deepcopy(self.proof["hanlin_sdk_source"])}
                self.api["require_application_build_source"](context, build)
                build["hanlin_sdk_source"]["inventory"]["routing-fixture-only"]["sha256"] = "5" * 64
                with self.assertRaisesRegex(RuntimeError, "complete current application source proof"):
                    self.api["require_application_build_source"](context, build)
        self.assertFalse(any(row["operation"].startswith("legacy_") for row in self.calls))

    def test_explicit_mode_profile_and_producer_boundaries_refuse_before_inspection(self):
        cases = [
            ({**self.config, "consumer_source_mode": "other"}, self.inputs, "Unknown MiniApps"),
            ({k: v for k, v in self.config.items() if k != "consumer_source_mode"}, self.inputs, "consumer mode differs"),
            (self.config, {"hanlin_gitlink": PIN}, "consumer mode differs"),
            ({**self.config, "producer_source_sha": OLD_PRODUCER}, self.inputs, "same-revision original producer"),
            ({**self.config, "miniapps_source_equivalence": None}, self.inputs, "same-revision original producer"),
            ({k: v for k, v in self.config.items() if k != "consumer_sdk_source_sha"}, self.inputs, "same-revision original producer"),
        ]
        for config, inputs, error in cases:
            with self.subTest(config=config, inputs=inputs), self.assertRaisesRegex(RuntimeError, error):
                self.admit(config, inputs)
        with patch.dict(os.environ, {"OTZARIA_MINIAPPS_PRODUCER_INPUTS": ""}), \
                self.assertRaisesRegex(RuntimeError, "explicit committed producer profile"):
            self.admit()
        self.assertEqual(self.calls, [])

    def test_original_committed_reader_refuses_profile_drift(self):
        self.profile.write_text(self.profile.read_text() + " ")
        with self.assertRaisesRegex(ValueError, "Uncommitted Hanlin consumer input"):
            self.admit()
        self.assertEqual(self.calls, [])

    def test_pre_export_build_inventory_mismatch_stops_before_product_work(self):
        context = {"producer_inputs": self.config, "miniapps_application_source": copy.deepcopy(self.proof)}
        build = {"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "checkout_sha": HEAD,
                 "hanlin_gitlink": PIN, "hanlin_sdk_source": copy.deepcopy(self.proof["hanlin_sdk_source"])}
        build["hanlin_sdk_source"]["inventory"]["routing-fixture-only"]["sha256"] = "5" * 64
        self.put_json(self.root / "build/hq-stage2/result.json", build)
        self.put_json(self.out / "source-before.json", context)
        with patch.dict(self.globals, {"source_context": lambda: context}), \
                self.assertRaisesRegex(RuntimeError, "complete current application source proof"):
            self.api["export_built_products"]()
        self.assertFalse((self.out / "Maktabah-MiniApps-native-products.tar.gz").exists())

    def test_post_ui_application_recheck_preserves_exclusive_original_hq_output(self):
        context = {"checkout_sha": HEAD, "producer_inputs": self.config,
                   "miniapps_application_source": copy.deepcopy(self.proof)}
        info = self.root / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app/Info.plist"
        info.parent.mkdir(parents=True)
        info.write_bytes(plistlib.dumps({"OtzariaDefaultDataProfile": "miniTest10"}))
        project = self.root / "Maktabah.xcodeproj/project.pbxproj"
        workspace = self.root / "Maktabah.xcworkspace/contents.xcworkspacedata"
        for path in (project, workspace):
            path.parent.mkdir(parents=True)
            path.write_bytes(b"explicit product-file routing fixture\n")
        build = {"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "checkout_sha": HEAD,
                 "hanlin_gitlink": PIN, "hanlin_sdk_source": copy.deepcopy(self.proof["hanlin_sdk_source"]),
                 "simulator_embedded_data_profile": "miniTest10", "built_app_info_sha256": self.api["digest"](info),
                 "native_context": {"generated_project_sha256": self.api["digest"](project),
                                    "workspace_sha256": self.api["digest"](workspace)}}
        self.put_json(self.root / "build/hq-stage2/result.json", build)
        after = self.root / "build/hq-stage2/hanlin-sdk-inputs-after.json"
        after.write_bytes(b"original exclusive producer proof remains byte-identical\n")
        original_bytes = after.read_bytes()
        self.put_json(self.out / "source-before.json", context)
        self.put_json(self.out / "built-binaries.json", {"fixture_scope": "NO_NATIVE_BINARIES"})
        self.put_json(self.out / "selection.json", {})
        def exclusive_original_output(*_args, **_kwargs):
            # This writer is an explicitly labelled output-boundary double.
            # Its exclusive behavior is the separately reviewed original CLI rule.
            self.calls.append({"operation": "legacy_hq_writer"})
            with after.open("x") as stream:
                stream.write("must not replace the original output")
        def stop_before_native(*_args):
            raise RuntimeError("ROUTING_FIXTURE_STOP_BEFORE_NATIVE_COLLECTION")
        self.hq = {"verify_actual_sources": lambda _: self.calls.append({"operation": "source_packages_double"}),
                   "prepare_original_hanlin": exclusive_original_output}
        self.runtime = {"collect_cases": stop_before_native}
        with patch.dict(self.globals, {"source_context": lambda: context,
                                     "binaries": lambda: {"fixture_scope": "NO_NATIVE_BINARIES"}}):
            self.assertEqual(self.api["collect"](), 1)
        result = json.loads((self.out / "result.json").read_text())
        self.assertEqual(result["error"], "RuntimeError: ROUTING_FIXTURE_STOP_BEFORE_NATIVE_COLLECTION")
        self.assertEqual(after.read_bytes(), original_bytes)
        self.assertEqual(json.loads((self.out / "original-post-ui-application-source-audit.json").read_text()), self.proof)
        self.assertFalse(any(row["operation"] == "legacy_hq_writer" for row in self.calls))
        self.assertEqual(result["status"], "FAILED")

    def test_legacy_default_and_explicit_packages_keep_original_delegation(self):
        for explicit in (False, True):
            with self.subTest(explicit=explicit):
                self.calls.clear()
                self.config = {"producer_source_sha": OLD_PRODUCER, "consumer_sdk_source_sha": OLD_CONSUMER,
                               "miniapps_source_equivalence": {"fixture_scope": "ORIGINAL_PIN_ROUTING_ONLY"}}
                self.inputs = {"hanlin_gitlink": OLD_CONSUMER}
                if explicit:
                    self.config["consumer_source_mode"] = "packages-v1"
                    self.inputs["hanlin_source_mode"] = "packages-v1"
                self.put_json(self.build_inputs, self.inputs)
                self.assertIs(self.admit(), self.legacy_review)
                self.assertIs(self.api["verify_miniapps_source_ownership"](), self.legacy_proof)
                self.assertEqual([row["operation"] for row in self.calls], ["legacy_read", "legacy_read", "legacy_verify"])
                self.assertEqual(self.calls[-1]["arguments"], (self.root, OLD_PRODUCER, OLD_CONSUMER, self.legacy_review))


    def test_pre_export_selector_drift_refuses_before_product_work(self):
        original_config = copy.deepcopy(self.config)
        original_inputs = copy.deepcopy(self.inputs)
        context = {"producer_inputs": original_config,
                   "miniapps_application_source": copy.deepcopy(self.proof)}
        build = {"status": "SIMULATOR_BUILD_FOR_REAL_UI_PASS", "checkout_sha": HEAD,
                 "hanlin_gitlink": PIN, "hanlin_sdk_source": copy.deepcopy(self.proof["hanlin_sdk_source"])}
        self.put_json(self.root / "build/hq-stage2/result.json", build)
        self.put_json(self.out / "source-before.json", context)
        no_mode_config = {key: value for key, value in original_config.items() if key != "consumer_source_mode"}
        no_mode_inputs = {key: value for key, value in original_inputs.items() if key != "hanlin_source_mode"}
        cases = [
            ("profile mode removed", no_mode_config, original_inputs, "consumer mode differs"),
            ("profile mode unknown", {**original_config, "consumer_source_mode": "unknown"},
             original_inputs, "Unknown MiniApps consumer source mode"),
            ("profile mode downgraded", {**original_config, "consumer_source_mode": "packages-v1"},
             original_inputs, "consumer mode differs"),
            ("profile and build inputs both lose mode", no_mode_config, no_mode_inputs, "consumer mode differs"),
            ("profile and build inputs both downgrade", {**original_config, "consumer_source_mode": "packages-v1"},
             {**original_inputs, "hanlin_source_mode": "packages-v1"}, "consumer mode differs"),
        ]
        product_boundaries = []
        source_rechecks = []
        def forbidden_product(*args, **kwargs):
            product_boundaries.append({"args": repr(args), "kwargs": repr(kwargs)})
            raise AssertionError("SELECTOR_DRIFT_REACHED_PRODUCT_CLOSURE_OR_ARCHIVE")
        def forbidden_source_recheck():
            source_rechecks.append(True)
            raise AssertionError("SELECTOR_DRIFT_MUST_REFUSE_BEFORE_APPLICATION_RECHECK")
        for label, config, inputs, error in cases:
            with self.subTest(drift=label):
                self.config = copy.deepcopy(config)
                self.inputs = copy.deepcopy(inputs)
                self.put_json(self.build_inputs, self.inputs)
                with patch.dict(self.globals, {
                        "source_context": forbidden_source_recheck,
                        "original_product_reference_closure": forbidden_product,
                        "product_entries": forbidden_product}), \
                        patch.object(runpy, "run_path", side_effect=forbidden_product), \
                        patch.object(self.globals["tarfile"], "open", side_effect=forbidden_product), \
                        self.assertRaisesRegex(RuntimeError, error):
                    self.api["export_built_products"]()
                self.assertEqual(product_boundaries, [])
                self.assertEqual(source_rechecks, [])
                self.assertEqual(json.loads((self.out / "source-before.json").read_text()), context)
                self.assertFalse((self.out / "Maktabah-MiniApps-native-products.tar.gz").exists())



if __name__ == "__main__":
    unittest.main()
