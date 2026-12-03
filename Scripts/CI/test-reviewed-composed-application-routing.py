#!/usr/bin/env python3
"""Focused composed-guard routing controls; no SDK installation or qualification.

The pending-contract case uses the unchanged original reader and a real local
Git commit. The positive cases are explicit protocol fixtures: original reader
selection is real, while returned contracts, profile and installed inspection
are doubled. They cannot establish a bound graph or a physically installed SDK.
"""

import argparse
from contextlib import contextmanager
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch


parser = argparse.ArgumentParser(add_help=False)
parser.add_argument("--source-root", type=Path, default=Path(__file__).resolve().parents[2])
parser.add_argument("--guard", type=Path, default=Path(__file__).with_name(
    "reviewed_composed_notebook_vendor.py"))
options, remaining = parser.parse_known_args()


def load_module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


guard = load_module(options.guard, "composed_application_routing_guard")
helper_path = options.source_root / "Scripts/CI/hanlin_application_source.py"
original = load_module(helper_path, "composed_application_routing_original")
HELPER_BYTES = helper_path.read_bytes()
OMITTED = object()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def encoded(value):
    return (json.dumps(value, sort_keys=True) + "\n").encode()


def gate_for_files():
    return {"require": original.require, "sha": sha,
            "committed_bytes": lambda root, name: (root / name).read_bytes()}


class ComposedApplicationRoutingTests(unittest.TestCase):
    @contextmanager
    def protocol(self, selection=OMITTED, *, wrong_path=False,
                 wrong_schema=False, marker_drift=False):
        """A routing fixture, explicitly not an installed SDK or bound graph."""
        selected = "source-v1" if selection is OMITTED else selection
        with tempfile.TemporaryDirectory(prefix="composed-routing-protocol-") as temporary:
            root = Path(temporary)
            helper = root / "Scripts/CI/hanlin_application_source.py"
            helper.parent.mkdir(parents=True)
            helper.write_bytes(HELPER_BYTES)
            profile = {
                "generatedSHA256": {"Package.swift": "1" * 64},
                "nativePreparedSourceQualification": {
                    "filesSHA256": {"fixture-support.txt": "2" * 64},
                    "bindingSHA256": "3" * 64},
            }
            contracts = {}
            for mode, path, schema in (
                    ("source-v1", original.CONTRACT, original.SCHEMA),
                    ("package-graph-v1", original.GRAPH_CONTRACT, original.GRAPH_SCHEMA)):
                value = {"schema": schema, "revision": "a" * 40,
                         "tree": "b" * 40, "products": ["protocol-fixture-only"]}
                raw = encoded(value)
                (root / path).write_bytes(raw)
                contracts[mode] = (value, raw, path)
            contract, raw, contract_path = contracts[selected]
            if wrong_path:
                _, raw, contract_path = contracts["source-v1"]
            application = {
                "verifier": {"path": "Scripts/CI/hanlin_application_source.py",
                             "sha256": sha(HELPER_BYTES)},
                "contract": {"path": contract_path, "sha256": sha(raw)},
                "revision": contract["revision"], "tree": contract["tree"],
                "products": contract["products"], "mode": "application-v1",
                "generated_sha256": profile["generatedSHA256"],
                "native_prepared_source_sha256": profile[
                    "nativePreparedSourceQualification"]["filesSHA256"],
                "native_prepared_binding_sha256": profile[
                    "nativePreparedSourceQualification"]["bindingSHA256"],
                "acceptance": "ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY",
            }
            if selection is not OMITTED:
                application["application_contract"] = selection
            checkout = root / original.DESTINATION
            marker = checkout / original.MARKER
            marker.parent.mkdir(parents=True)
            observed = {
                "schema": "wrong-fixture-schema" if wrong_schema else contract["schema"],
                "mode": "application-v1", "revision": contract["revision"],
                "tree": contract["tree"], "products": contract["products"],
                "contractSHA256": sha(raw), "profileQualification": profile,
                "nativeManagedSourceSHA256": application["native_prepared_source_sha256"],
                "acceptance": application["acceptance"],
                "nativeAcceptance": False, "originalAppAdmission": False,
                "inventory": {"declared_protocol_fixture": True},
            }
            marker.write_bytes(encoded(observed))

            def inspect(*args, **kwargs):
                if marker_drift:
                    marker.write_bytes(encoded({**observed, "changed_after_capture": True}))
                return observed

            prepare = Mock(side_effect=inspect)
            namespace = dict(vars(original))
            namespace.update({
                "qualified_profile": lambda value: profile,
                "parent_destination_guard": lambda host, value: checkout,
                "prepare_application": prepare,
                # The old guard's direct read is retained for genuine baseline
                # routing comparison; no replacement selector is introduced.
                "read_contract": lambda host: original.read_contract(host),
            })
            with patch.object(original, "read_contract", return_value=contracts["source-v1"][:2]) as legacy, \
                    patch.object(original, "read_graph_contract", return_value=contracts["package-graph-v1"][:2]) as graph, \
                    patch.object(guard.runpy, "run_path", return_value=namespace):
                yield root, {"application": application}, observed, prepare, legacy, graph, marker

    def test_default_and_explicit_source_keep_original_source_route(self):
        for selection in (OMITTED, "source-v1"):
            with self.subTest(explicit=selection is not OMITTED), self.protocol(selection) as values:
                root, review, expected, prepare, legacy, graph, marker = values
                observed, marker_sha = guard.original_application_observation(root, review, gate_for_files())
                self.assertEqual(observed, expected)
                self.assertEqual(marker_sha, sha(marker.read_bytes()))
                legacy.assert_called_once_with(root)
                graph.assert_not_called()
                prepare.assert_called_once_with(root, review["application"]["revision"],
                                                check=True, application_contract="source-v1")

    def test_explicit_graph_routes_reader_and_installed_check_together(self):
        with self.protocol("package-graph-v1") as values:
            root, review, expected, prepare, legacy, graph, marker = values
            observed, marker_sha = guard.original_application_observation(root, review, gate_for_files())
            self.assertEqual(observed, expected)
            self.assertEqual(marker_sha, sha(marker.read_bytes()))
            graph.assert_called_once_with(root)
            legacy.assert_not_called()
            prepare.assert_called_once_with(root, review["application"]["revision"],
                                            check=True, application_contract="package-graph-v1")

    def test_original_unbound_graph_reader_refuses_before_sdk_inspection(self):
        with tempfile.TemporaryDirectory(prefix="composed-routing-pending-") as temporary:
            root = Path(temporary)
            helper = root / "Scripts/CI/hanlin_application_source.py"
            helper.parent.mkdir(parents=True)
            helper.write_bytes(HELPER_BYTES)
            pending = encoded({"schema": original.GRAPH_SCHEMA,
                               "bindingStatus": "PENDING_ORIGINAL_GRAPH_QUALIFICATION"})
            (root / original.GRAPH_CONTRACT).write_bytes(pending)
            env = os.environ.copy()
            env.update({"GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull,
                        "GIT_TERMINAL_PROMPT": "0", "GIT_NO_LAZY_FETCH": "1"})
            for arguments in (("-c", "init.templateDir=", "init", "--quiet"),
                              ("add", "Scripts"),
                              ("-c", "user.name=Routing Fixture", "-c",
                               "user.email=routing-fixture@example.invalid", "commit",
                               "--quiet", "--no-gpg-sign", "-m", "pending original contract fixture")):
                subprocess.run(["git", "-C", str(root), *arguments], check=True,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, timeout=10)
            review = {"application": {
                "application_contract": "package-graph-v1",
                "verifier": {"path": "Scripts/CI/hanlin_application_source.py", "sha256": sha(HELPER_BYTES)},
                "contract": {"path": original.GRAPH_CONTRACT, "sha256": sha(pending)},
            }}
            # The actual helper module and original Git-backed reader execute.
            # Its pending-contract refusal happens before any SDK path/check.
            with self.assertRaisesRegex(ValueError, "contract is unbound"):
                guard.original_application_observation(root, review, gate_for_files())
            self.assertFalse((root / original.DESTINATION).exists())

    def test_unknown_selection_refuses_before_loading_verifier(self):
        for selection in (None, "packages-v1", "package-graph", 1, []):
            with self.subTest(selection=selection), patch.object(guard.runpy, "run_path") as load:
                with self.assertRaisesRegex(ValueError, "Unknown explicit composed application contract"):
                    guard.original_application_observation(Path("unused"),
                        {"application": {"application_contract": selection}},
                        {"require": original.require})
                load.assert_not_called()

    def test_selected_contract_path_cannot_name_the_other_original_contract(self):
        with self.protocol("package-graph-v1", wrong_path=True) as values:
            root, review, _, prepare, legacy, graph, _ = values
            with self.assertRaisesRegex(ValueError, "contract path differs"):
                guard.original_application_observation(root, review, gate_for_files())
            legacy.assert_not_called()
            graph.assert_not_called()
            prepare.assert_not_called()

    def test_full_marker_and_selected_schema_remain_required(self):
        for changes in ({"marker_drift": True}, {"wrong_schema": True}):
            with self.subTest(changes=changes), self.protocol("package-graph-v1", **changes) as values:
                root, review, _, prepare, _, _, _ = values
                with self.assertRaisesRegex(ValueError, "observation or marker changed"):
                    guard.original_application_observation(root, review, gate_for_files())
                prepare.assert_called_once()


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0], *remaining])
