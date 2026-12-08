#!/usr/bin/env python3
"""Source-contract controls; no SDK/native admission or runtime acceptance."""
from __future__ import annotations
import argparse
import ast
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import unittest

BASE = "e7441fbebbcd67b55ee51d3ef0ca0a5a1d924d2f"
DATA_SOURCE = "1ca82370c75b8b94e6ea292c8a54c76c25ad3be3"
MODULE = "Scripts/CI/original_expo_pod_inputs.py"
parser = argparse.ArgumentParser()
parser.add_argument("--root", type=Path, required=True)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
root = args.root.resolve(strict=True)
output = args.output.resolve()
if output.exists():
    raise RuntimeError("fresh source-control evidence path required")
output.mkdir(parents=True)
old = subprocess.check_output(["git", "show", BASE + ":" + MODULE], cwd=root)
new = (root / MODULE).read_bytes()
assert hashlib.sha256(old).hexdigest() == "0811d564fa6027d5d0482f14add72bb2dd9c297002b5d41cb69f020a32ac4b68"
assert hashlib.sha256(new).hexdigest() == "facd8ff4aed33bfbb70f43d3e4dc624e6b08a9d2b81a2344ef8c1523c2f9aaf3"
spec = importlib.util.spec_from_file_location("original_pod_inputs_candidate", root / MODULE)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
def functions(raw):
    text = raw.decode()
    return {node.name: node for node in ast.parse(text).body if isinstance(node, ast.FunctionDef)}
before, after = functions(old), functions(new)
def block(nodes, env):
    namespace = dict(vars(module))
    namespace.update(env)
    exec(compile(ast.fix_missing_locations(ast.Module(body=copy.deepcopy(nodes), type_ignores=[])),
                 str(root / MODULE) + ":EXACT_SOURCE_CONTRACT_BLOCK", "exec"), namespace)
    return namespace
def refusal(node, phrase):
    return (isinstance(node, ast.Expr) and isinstance(node.value, ast.Call)
            and isinstance(node.value.func, ast.Name) and node.value.func.id == "require"
            and len(node.value.args) > 1 and isinstance(node.value.args[1], ast.Constant)
            and node.value.args[1].value == phrase)
def direct_guard(func, phrase):
    matches = [node for node in func.body if refusal(node, phrase)]
    assert len(matches) == 1
    return matches[0]
def actual(name, expected):
    path = "Scripts/CI/" + name
    raw = subprocess.check_output(["git", "show", DATA_SOURCE + ":" + path], cwd=root)
    digest = hashlib.sha256(raw).hexdigest()
    assert digest == expected
    config = json.loads(raw)
    return {"admission_path": path, "admission_sha256": digest}, config, {
        "path": path, "sha256": digest, "source": DATA_SOURCE,
        "configuration": config["configuration"], "platform": config["platform"],
        "native_acceptance_in_this_test": False}
debug, debug_config, debug_record = actual(
    "original-editor-split-debug-917570b6.inputs.json",
    "360b37d6e91fabba70641520fc50f0dbdf9a382a8ca56f57dc2e2f74d83da2a8")
device, device_config, device_record = actual(
    "original-editor-split-release-device-917570b6.inputs.json",
    "aa36da5942113f847d7675580b489f5ad0fb77a6961979cb17707ee0445989f5")
simulator = {
    "admission_path": "Scripts/CI/original-editor-split-release-simulator-917570b6.inputs.json",
    "admission_sha256": hashlib.sha256(b"UNQUALIFIED_RELEASE_SIMULATOR_CONTROL_FIXTURE").hexdigest()}
simulator_config = {"configuration": "Release", "platform": "iphonesimulator"}
assert subprocess.run(["git", "cat-file", "-e", "HEAD:" + simulator["admission_path"]],
                      cwd=root, capture_output=True).returncode != 0
pairs = [(debug, debug_config), (simulator, simulator_config), (device, device_config)]
frameworks = [*module.FRAMEWORKS, *module.STATIC_FRAMEWORKS]
def comparisons():
    result, expected = [], {}
    for admitted, config in pairs:
        identity = module.admission_comparison_identity(admitted, config)
        for name in frameworks:
            entry = {"framework": name, **identity,
                     "normalized": "UNIT_NORMALIZED/" + identity["platform"] + "/" + name,
                     "sdk": "UNIT_SDK/" + identity["configuration"] + "/" + identity["platform"] + "/" + name,
                     "inventory": {"UNIT_METADATA": "NO_NATIVE_FRAMEWORK"}}
            result.append(entry)
            expected[module.comparison_key(entry)] = (entry["normalized"], entry["sdk"])
    return result, expected
old_prepare_guard = direct_guard(before["prepare"], "Duplicate SDK platform admission")
new_prepare_guard = direct_guard(after["prepare"], "Duplicate SDK configuration/platform admission")
keyset_guard = direct_guard(after["verify"], "Incomplete normalized framework ownership proof")
verify_loop = next(n for n in after["verify"].body if isinstance(n, ast.For)
                   and isinstance(n.target, ast.Name) and n.target.id == "admission")
identity_start = next(i for i,n in enumerate(verify_loop.body)
                      if isinstance(n, ast.Assign) and any(isinstance(t,ast.Name) and t.id=="identity" for t in n.targets))
variant_block = verify_loop.body[identity_start:identity_start+5]
assert any(refusal(n, "Duplicate SDK configuration/platform admission") for n in variant_block)
inventory_loop = next(n for n in after["verify"].body if isinstance(n,ast.For)
                      and isinstance(n.target,ast.Name) and n.target.id=="comparison")
observations = []
class ContractControls(unittest.TestCase):
    def test_original_platform_collision_and_actual_new_variant_guard(self):
        rows, _ = comparisons()
        with self.assertRaisesRegex(RuntimeError, "Duplicate SDK platform admission"):
            block([old_prepare_guard], {"comparisons": rows, "admissions": pairs})
        block([new_prepare_guard], {"comparisons": rows, "admissions": pairs})
        for pair in [pairs[:1], pairs[2:]]:
            identity = module.admission_comparison_identity(*pair[0])
            block([new_prepare_guard], {"comparisons": [{"framework": n, **identity} for n in frameworks],
                                        "admissions": pair})
        observations.append({"case": "old_actual_platform_guard", "before": "REJECTS_3_VARIANTS",
                             "after": "ACCEPTS_DISTINCT_CONFIGURATION_PLATFORM",
                             "release_simulator": "UNQUALIFIED_CONTROL_FIXTURE_ONLY"})
    def test_exact_admission_identity_keeps_all_27_comparisons(self):
        rows, expected = comparisons()
        self.assertEqual(len(rows), 27)
        self.assertEqual(len(expected), 27)
        block([keyset_guard], {"receipt": {"wholeFrameworkComparisons": rows},
                              "expected_comparisons": expected})
        self.assertNotEqual(module.comparison_key(rows[0]), module.comparison_key(rows[9]))
    def test_wrong_admission_configuration_platform_or_framework_is_refused(self):
        rows, expected = comparisons()
        for field,value in [("admissionPath", "WRONG_PATH"), ("admissionSHA256", "f"*64),
                            ("configuration", "Debug"), ("platform", "iphoneos"),
                            ("framework", "OTHER_FRAMEWORK")]:
            mutated = copy.deepcopy(rows)
            mutated[9][field] = value
            with self.subTest(field=field), self.assertRaisesRegex(RuntimeError, "Incomplete normalized"):
                block([keyset_guard], {"receipt": {"wholeFrameworkComparisons": mutated},
                                      "expected_comparisons": expected})
        for mutated in [rows[:-1], rows[:-1]+[rows[0]]]:
            with self.assertRaisesRegex(RuntimeError, "Incomplete normalized"):
                block([keyset_guard], {"receipt": {"wholeFrameworkComparisons": mutated},
                                      "expected_comparisons": expected})
    def test_duplicate_variant_is_refused_even_with_distinct_admission_hash(self):
        variants = set()
        for admitted,config in pairs:
            block(variant_block, {"admitted": admitted, "config": config, "variants": variants})
        duplicate = {**debug, "admission_path": "DIFFERENT_PATH", "admission_sha256": "e"*64}
        with self.assertRaisesRegex(RuntimeError, "Duplicate SDK configuration/platform"):
            block(variant_block, {"admitted": duplicate, "config": debug_config, "variants": variants})
        rows,_ = comparisons()
        duplicate_rows = rows + [{**r, "admissionPath": "DIFFERENT_PATH", "admissionSHA256": "e"*64}
                                  for r in rows[:9]]
        with self.assertRaisesRegex(RuntimeError, "Duplicate SDK configuration/platform"):
            block([new_prepare_guard], {"comparisons": duplicate_rows, "admissions": [*pairs, duplicate]})
    def test_original_framework_path_and_full_inventory_guards_are_retained(self):
        rows,expected = comparisons()
        trees = {p: {"UNIT_METADATA": "NO_NATIVE_FRAMEWORK"} for pair in expected.values() for p in pair}
        env={"receipt":{"wholeFrameworkComparisons":rows},"expected_comparisons":expected,
             "tree_inventory":lambda path: trees[path]}
        block([inventory_loop],env)
        wrong_path=copy.deepcopy(rows)
        wrong_path[9]["sdk"]="DIFFERENT_OWNER"
        with self.assertRaisesRegex(RuntimeError,"Shared framework owner paths changed"):
            block([inventory_loop],{**env,"receipt":{"wholeFrameworkComparisons":wrong_path}})
        wrong_inventory=copy.deepcopy(rows)
        wrong_inventory[9]["inventory"]={"UNIT_METADATA":"CHANGED"}
        with self.assertRaisesRegex(RuntimeError,"Normalized shared framework ownership changed"):
            block([inventory_loop],{**env,"receipt":{"wholeFrameworkComparisons":wrong_inventory}})
    def test_unknown_configuration_or_unqualified_device_debug_is_refused(self):
        for config in [{}, {"configuration":"Other"}, {"configuration":"Debug","platform":"iphoneos"},
                       {"configuration":"Release","platform":"macosx"}]:
            with self.subTest(config=config), self.assertRaisesRegex(RuntimeError,"Unsupported original"):
                module.admission_comparison_identity(debug,config)
    def test_original_admission_static_owner_and_catalog_functions_are_unchanged(self):
        old_text,new_text=old.decode(),new.decode()
        changed=[name for name in before
                 if ast.get_source_segment(old_text,before[name]) != ast.get_source_segment(new_text,after[name])]
        self.assertEqual(changed,["prepare","verify"])
        self.assertEqual(set(after)-set(before),{"admission_comparison_identity","comparison_key"})
        self.assertEqual(before["static_ownership_for_admission"].lineno,
                         after["static_ownership_for_admission"].lineno)
suite=unittest.defaultTestLoader.loadTestsFromTestCase(ContractControls)
with (output/"controls.log").open("x") as log:
    result=unittest.TextTestRunner(stream=log,verbosity=2).run(suite)
record={"schema":"otzaria.original-expo-multivariant-source-controls/1",
        "scope":"EXACT_PRODUCTION_CONTRACT_BLOCKS_ONLY_NO_NATIVE_OR_SDK_ADMISSION",
        "source":subprocess.check_output(["git","rev-parse","HEAD"],cwd=root,text=True).strip(),
        "base":BASE,"base_module_sha256":hashlib.sha256(old).hexdigest(),
        "candidate_module_sha256":hashlib.sha256(new).hexdigest(),
        "test_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "tests_run":result.testsRun,"failures":len(result.failures),"errors":len(result.errors),
        "state":"PASS" if result.wasSuccessful() else "FAILED",
        "actual_committed_identity_inputs":[debug_record,device_record],
        "release_simulator_input":"ABSENT_UNREGISTERED_EXPLICIT_SYNTHETIC_IDENTITY_ONLY",
        "observations":observations,"sdk_admission_executions":0,"native_executions":0,
        "whole_native_inventory_validation_executions":0,"previous_receipts_modified":False,
        "python":sys.version}
(output/"RESULT.json").write_text(json.dumps(record,indent=2,sort_keys=True)+"\n")
print(json.dumps(record,sort_keys=True))
raise SystemExit(0 if result.wasSuccessful() else 1)
