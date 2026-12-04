import ast
import datetime
import hashlib
import importlib.util
import json
import pathlib
import subprocess
import sys
import unittest

root = pathlib.Path("/mnt/development/projects/worktrees/Maktabah-otz-final05-ios-workflow-contract-20261204")
evidence = pathlib.Path("/mnt/development/projects/evidence/otz-final05-host-20261203/normal-ios-workflow-contract")
phase, expected_test_sha256 = sys.argv[1:3]
assert phase in {"red", "green"}
evidence.mkdir(parents=True, exist_ok=True)
assert not (evidence / f"{phase.upper()}.json").exists(), "Existing execution is preserved; do not rerun"
paths = [
    "Scripts/CI/test-normal-ios-toolchain.py",
    ".github/workflows/ios-build.yml",
    "Scripts/run-ipad-simulator-acceptance.sh",
    "Scripts/CI/select-runtime27-toolchain.py",
    "docs/hq-integration/otz-final05-original-sdk-ci-20261203/SOURCE-REVIEW.json",
]

def git(*arguments):
    return subprocess.check_output(["git", "-C", str(root), *arguments], timeout=5)

def snapshot():
    result = {}
    for path in paths:
        data = (root / path).read_bytes()
        result[path] = {
            "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
            "git_blob": hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest(),
        }
    return result

before = snapshot()
assert before[paths[0]]["sha256"] == expected_test_sha256
review = json.loads((root / paths[-1]).read_text())
assert review["source_base"] == "d7bf37267f4a26878146a45133292a5352f9ae3d"
assert before[paths[1]]["sha256"] == review["after_sha256"]
workflow_before = git("show", review["source_base"] + ":" + paths[1])
assert hashlib.sha256(workflow_before).hexdigest() == review["before_sha256"]
assert git("rev-parse", review["source_base"] + ":" + paths[1]).decode().strip() == review["original_blob"]
source = (root / paths[0]).read_text()
module_ast = ast.parse(source)
runtime_ast = next(node for node in module_ast.body if isinstance(node, ast.ClassDef) and node.name == "RuntimeSelectionContract")
runtime_methods = [node.name for node in runtime_ast.body if isinstance(node, ast.FunctionDef) and node.name.startswith("test_")]
runtime_source = ast.get_source_segment(source, runtime_ast).encode()
assert len(runtime_methods) == 24

spec = importlib.util.spec_from_file_location("normal_ios_workflow_contract", root / paths[0])
module = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = module
spec.loader.exec_module(module)
module.WORKFLOW_TEXT = (root / paths[1]).read_text(encoding="utf-8")
suite = unittest.defaultTestLoader.loadTestsFromTestCase(module.WorkflowContract)
selected = [test.id() for test in suite]
assert len(selected) == (5 if phase == "red" else 6)
assert all(".WorkflowContract." in name for name in selected)
started = datetime.datetime.now(datetime.timezone.utc).isoformat()
with (evidence / f"{phase}.log").open("w") as stream:
    result = unittest.TextTestRunner(stream=stream, verbosity=2, resultclass=module.Result).run(suite)
after = snapshot()
assert before == after
report = {
    "schema": "otz-final05-normal-ios-workflow-contract-run/1",
    "phase": phase,
    "status": "PASS_SOURCE_CONTRACT_ONLY" if result.wasSuccessful() else "FAIL_SOURCE_CONTRACT",
    "started_at": started,
    "completed_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "source_root": str(root),
    "actual_git_head": git("rev-parse", "HEAD").decode().strip(),
    "actual_git_tree": git("rev-parse", "HEAD^{tree}").decode().strip(),
    "public_pr36_base": "8b9fa36cfa24e657128a67ebd834e27558cf3e64",
    "public_pr36_base_tree": "ee4a6ff7a064361579e9395eadd109aa2b0a5c35",
    "original_local_base": "66bf937266b232869fa029af927882b66a649e28",
    "original_local_base_tree": git("rev-parse", "66bf937266b232869fa029af927882b66a649e28^{tree}").decode().strip(),
    "inputs_before": before,
    "inputs_after": after,
    "inputs_unchanged": before == after,
    "actual_workflow_preimage_ref": review["source_base"],
    "actual_workflow_preimage_sha256": hashlib.sha256(workflow_before).hexdigest(),
    "original_source_review_blob": before[paths[-1]]["git_blob"],
    "selected_methods": selected,
    "test_methods_run": result.testsRun,
    "passed_methods": result.passed,
    "failures": [{"id": test.id(), "detail": detail} for test, detail in result.failures],
    "errors": [{"id": test.id(), "detail": detail} for test, detail in result.errors],
    "skipped": result.skipped,
    "runtime_class_sha256": hashlib.sha256(runtime_source).hexdigest(),
    "runtime_test_methods_declared": runtime_methods,
    "runtime_test_methods_executed": 0,
    "native_executed": 0,
    "apple_compiles": 0,
    "workflow_dispatches": 0,
    "scope": "Only the actual original WorkflowContract class, loaded with unchanged Result; real immutable Git baseline reads and parsed actual PR36 YAML. No RuntimeSelectionContract, selector execution, Xcode, simctl, installer, build, signing or upload.",
}
assert report["original_local_base_tree"] == report["public_pr36_base_tree"]
report["raw_log_sha256"] = hashlib.sha256((evidence / f"{phase}.log").read_bytes()).hexdigest()
(evidence / f"{phase.upper()}.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps({key: report[key] for key in ["phase", "status", "actual_git_head", "test_methods_run", "passed_methods", "inputs_unchanged", "runtime_class_sha256", "runtime_test_methods_executed", "raw_log_sha256"]}, indent=2))
print(json.dumps({"failure_ids": [item["id"] for item in report["failures"]], "error_ids": [item["id"] for item in report["errors"]]}))
raise SystemExit(0 if result.wasSuccessful() else 1)
